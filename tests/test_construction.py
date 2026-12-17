"""Check the Blender-to-Studio transform without running Blender or Studio."""
import json
from pathlib import Path
import struct
import unittest

ROOT = Path(__file__).resolve().parents[1]
EXPORT = ROOT / "blender/export"


class ShackLayout(unittest.TestCase):
    def test_exported_slots(self):
        raw = (EXPORT / "ConstructionKit.glb").read_bytes()
        gltf = json.loads(raw[20:20 + struct.unpack_from("<I", raw, 12)[0]])
        nodes = {n["name"]: n for n in gltf["nodes"] if "mesh" in n}
        expected = {n for n in nodes if n.startswith(("L1_", "L2_", "L3_"))}
        library = json.loads((EXPORT / "PlankAssets.json").read_text())
        seen = set()
        for level in (1, 2, 3):
            path = ROOT / f"src/buildings/ShackLevel{level}.model.json"
            sections = json.loads(path.read_text())["children"][0]["children"]
            self.assertEqual(len(sections), level * 4)
            for section in sections:
                if section["attributes"]["Stage"] == 1:
                    self.assertEqual(len(section["children"]), 6)
                for part in section["children"]:
                    name = part["name"]
                    self.assertNotIn(name, seen)
                    seen.add(name)
                    self.assertTrue(name.startswith(f"L{level}_{section['name']}_"))
                    node = nodes[name]
                    props = part["properties"]
                    # Remove the gallery spacing and mirror X/Z for Studio import.
                    x, y, z = node["translation"]
                    target = ((level - 2) * 32 - x, y, -z)
                    frame = props["CFrame"]["CFrame"]
                    self.assertEqual(frame["orientation"], [[1,0,0],[0,1,0],[0,0,1]])
                    self.assertEqual(props["InitialSize"], props["Size"])
                    if part["attributes"]["Resource"] == "Wood":
                        self.assertIn(props["MeshId"], library["meshes"].values())
                        self.assertEqual(props["TextureID"], "")
                        finish, = part["children"]
                        self.assertEqual(finish["className"], "SurfaceAppearance")
                        self.assertEqual(finish["properties"]["ColorMap"], library["texture"])
                        self.assertEqual(finish["properties"]["Color"], props["Color"])
                    primitives = gltf["meshes"][node["mesh"]]["primitives"]
                    bounds = [gltf["accessors"][p["attributes"]["POSITION"]] for p in primitives]
                    for axis in range(3):
                        self.assertAlmostEqual(frame["position"][axis], target[axis], delta=1e-4, msg=name)
                        lo = min(b["min"][axis] for b in bounds)
                        hi = max(b["max"][axis] for b in bounds)
                        self.assertAlmostEqual(props["Size"][axis], hi - lo, delta=1e-4, msg=name)
        self.assertEqual(seen, expected)


if __name__ == "__main__":
    unittest.main()
