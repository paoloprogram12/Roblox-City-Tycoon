"""Check the framed shack templates against the meshes Blender exported."""
import json
import struct
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "blender"))
import sync_shacks


class Templates(unittest.TestCase):
    def test_templates_match_the_meshes(self):
        raw = (ROOT / "blender/export/Shacks.glb").read_bytes()
        gltf = json.loads(raw[20:20 + struct.unpack_from("<I", raw, 12)[0]])
        nodes = {n["name"]: n for n in gltf["nodes"]}
        assets = json.loads((ROOT / "blender/export/ShackAssets.json").read_text())
        items = sync_shacks.load()
        seen = set()
        for level in (1, 2, 3):
            saved = json.loads((ROOT / f"src/buildings/FramedShackLevel{level}.model.json").read_text())
            self.assertEqual(saved, sync_shacks.template(items, level, assets), "run blender/sync_shacks.py")
            sections = saved["children"][0]["children"]
            self.assertEqual(len(sections), level * 4 + 1)
            for section in sections:
                if section["attributes"]["Stage"] == 1:
                    self.assertEqual(len(section["children"]), 6)
                for part in section["children"]:
                    name, props = part["name"], part["properties"]
                    self.assertNotIn(name, seen)
                    seen.add(name)
                    node = nodes[name]
                    x, y, z = node.get("translation", [0, 0, 0])
                    target = ((level - 2) * 34 - x, y, -z)
                    bounds = [gltf["accessors"][p["attributes"]["POSITION"]]
                              for p in gltf["meshes"][node["mesh"]]["primitives"]]
                    for axis in range(3):
                        self.assertAlmostEqual(props["CFrame"]["CFrame"]["position"][axis], target[axis], delta=1e-3, msg=name)
                        size = max(b["max"][axis] for b in bounds) - min(b["min"][axis] for b in bounds)
                        self.assertAlmostEqual(props["Size"][axis], size, delta=1e-3, msg=name)
        self.assertEqual(seen, set(nodes))


if __name__ == "__main__":
    unittest.main()
