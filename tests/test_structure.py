"""Run src/shared/Structure.luau on the real shack boards, without Studio.

pip install lupa, then: python -m unittest tests.test_structure
"""
import json
import sys
import unittest
from pathlib import Path

from lupa import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "blender"))
import sync_shacks


def load(level):
    lua = LuaRuntime(unpack_returned_tuples=True)
    structure = lua.execute((ROOT / "src/shared/Structure.luau").read_text())
    pieces = {}
    table = lua.table()
    for item in sync_shacks.load():
        if item["level"] != level:
            continue
        size, pos = item["size"], item["center"]
        piece = lua.table(
            name=item["name"], section=item["section"], health=1, skin=item["role"] == "Skin",
            mass=size[0] * size[1] * size[2],
            min=lua.table(*[pos[i] - size[i] / 2 for i in range(3)]),
            max=lua.table(*[pos[i] + size[i] / 2 for i in range(3)]))
        pieces[item["name"]] = piece
        table[len(pieces)] = piece
    floating = [p["name"] for p in structure.prepare(table).values()]
    return structure, table, pieces, floating


def collapse(structure, table, pieces, hit):
    """Knock out boards one at a time, letting the building settle after each."""
    history = []
    for name in hit:
        if pieces[name]["gone"]:
            continue
        pieces[name]["gone"] = True
        down = 0
        while True:
            falling, weight = structure.solve(table)
            batch = list(falling.values()) or [e["piece"] for e in list(structure.overloaded(table, weight).values())[:2]]
            if not batch:
                break
            for piece in batch:
                piece["gone"] = True
                down += 1
        history.append((name, down))
    return history


def standing(pieces, text=""):
    return [n for n, p in pieces.items() if not p["gone"] and text in n]


def load_stand():
    """The vendor stand, read from the template the game uses."""
    lua = LuaRuntime(unpack_returned_tuples=True)
    structure = lua.execute((ROOT / "src/shared/Structure.luau").read_text())
    model = json.loads((ROOT / "src/buildings/VendorStand.model.json").read_text())
    pieces, table = {}, lua.table()
    for section in model["children"][0]["children"]:
        for part in section["children"]:
            size, pos = part["properties"]["Size"], part["properties"]["CFrame"]["CFrame"]["position"]
            attrs = part["attributes"]
            piece = lua.table(
                name=part["name"], section=section["name"], health=1, skin=attrs["Role"] == "Skin",
                span=attrs.get("Span", False), mass=size[0] * size[1] * size[2],
                min=lua.table(*[pos[i] - size[i] / 2 for i in range(3)]),
                max=lua.table(*[pos[i] + size[i] / 2 for i in range(3)]))
            pieces[part["name"]] = piece
            table[len(pieces)] = piece
    floating = [p["name"] for p in structure.prepare(table).values()]
    return structure, table, pieces, floating


class VendorStand(unittest.TestCase):
    def test_intact_stands(self):
        structure, table, pieces, floating = load_stand()
        self.assertEqual(floating, [])
        self.assertFalse(any(p["trim"] for p in pieces.values()))
        _, weight = structure.solve(table)
        self.assertEqual(len(structure.overloaded(table, weight)), 0)

    def test_skin_strips_off_the_frame(self):
        structure, table, pieces, _ = load_stand()
        frame = [n for n, p in pieces.items() if not p["skin"]]
        collapse(structure, table, pieces, [n for n, p in pieces.items() if p["skin"]])
        self.assertEqual(standing(pieces), frame)

    def test_front_boards_break_one_at_a_time(self):
        for name in [n for n in load_stand()[2] if "Siding" in n]:
            structure, table, pieces, _ = load_stand()
            self.assertEqual(collapse(structure, table, pieces, [name]), [(name, 0)])

    def test_any_post_or_beam_drops_the_roof(self):
        for name in [n for n in load_stand()[2] if "Post" in n or "Beam" in n]:
            structure, table, pieces, _ = load_stand()
            collapse(structure, table, pieces, [name])
            self.assertEqual(standing(pieces, "Roof"), [], name)


class Collapse(unittest.TestCase):
    def test_intact_buildings_stand(self):
        for level in (1, 2, 3):
            structure, table, pieces, floating = load(level)
            self.assertEqual(floating, [], f"level {level}")
            _, weight = structure.solve(table)
            self.assertEqual(len(structure.overloaded(table, weight)), 0)

    def test_one_board_is_not_enough(self):
        for level in (1, 2, 3):
            names = load(level)[2]
            for name in names:
                if "Floor" in name:
                    continue
                structure, table, pieces, _ = load(level)
                (_, down), = collapse(structure, table, pieces, [name])
                self.assertLessEqual(down, len(names) / 3, name)

    def test_stripping_the_skin_leaves_the_frame(self):
        for level in (1, 2, 3):
            structure, table, pieces, _ = load(level)
            frame = [n for n, p in pieces.items() if not p["skin"]]
            collapse(structure, table, pieces, [n for n, p in pieces.items() if p["skin"]])
            self.assertEqual(standing(pieces), frame, f"level {level}")

    def test_stripping_the_walls_leaves_the_roof(self):
        for level in (1, 2, 3):
            structure, table, pieces, _ = load(level)
            roof = standing(pieces, "Roof")
            walls = [n for n, p in pieces.items() if p["skin"] and "Roof" not in n]
            collapse(structure, table, pieces, walls)
            self.assertGreaterEqual(len(standing(pieces, "Roof")), len(roof) * 0.9, f"level {level}")

    def test_losing_the_posts_drops_everything(self):
        for level in (1, 2, 3):
            structure, table, pieces, _ = load(level)
            collapse(structure, table, pieces, [n for n in pieces if n.endswith("_Post")])
            # A front step sits on the ground by itself, so it may stay with the floor.
            left = [n for n in standing(pieces) if "Floor" not in n and "Step" not in n]
            self.assertEqual(left, [], f"level {level}")

    def test_half_the_posts_does_damage(self):
        for level in (1, 2, 3):
            structure, table, pieces, _ = load(level)
            posts = [n for n in pieces if n.endswith("_Post")]
            history = collapse(structure, table, pieces, posts[: len(posts) // 2])
            self.assertGreater(sum(d for _, d in history), 5, f"level {level}")


if __name__ == "__main__":
    unittest.main()
