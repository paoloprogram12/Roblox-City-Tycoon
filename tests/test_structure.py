"""Run src/shared/Structure.luau on the real shack boards, without Studio.

pip install lupa, then: python -m unittest tests.test_structure
"""
import json
import unittest
from pathlib import Path

from lupa import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]


def load(level):
    lua = LuaRuntime(unpack_returned_tuples=True)
    structure = lua.execute((ROOT / "src/shared/Structure.luau").read_text())
    data = json.loads((ROOT / f"src/buildings/ShackLevel{level}.model.json").read_text())
    pieces = {}
    table = lua.table()
    for section in data["children"][0]["children"]:
        for part in section["children"]:
            p = part["properties"]
            frame, half = p["CFrame"]["CFrame"], [s / 2 for s in p["Size"]]
            pos, rot = frame["position"], frame["orientation"]
            ext = [sum(abs(rot[r][c]) * half[c] for c in range(3)) for r in range(3)]
            size = p["Size"]
            piece = lua.table(
                name=part["name"], section=section["name"], health=1,
                mass=size[0] * size[1] * size[2],
                min=lua.table(*[pos[i] - ext[i] for i in range(3)]),
                max=lua.table(*[pos[i] + ext[i] for i in range(3)]))
            pieces[part["name"]] = piece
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

    def test_losing_a_wall_drops_the_roof(self):
        structure, table, pieces, _ = load(1)
        back = [n for n in pieces if "CornerB" in n and "_Board" in n]
        history = collapse(structure, table, pieces, back)
        self.assertGreater(sum(d for _, d in history), 3)
        self.assertLess(len(standing(pieces, "RoofBoard")), 5)

    def test_all_walls_gone_leaves_only_floor(self):
        structure, table, pieces, _ = load(1)
        collapse(structure, table, pieces, [n for n in pieces if "Corner" in n])
        self.assertTrue(all("Floor" in n for n in standing(pieces)))


if __name__ == "__main__":
    unittest.main()
