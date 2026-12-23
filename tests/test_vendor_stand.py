"""Check the Studio template against the Blender export, including the axis conversion."""
import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class VendorStand(unittest.TestCase):
    def test_template(self):
        items = json.loads((ROOT / "blender/export/VendorStand.json").read_text())
        assets = json.loads((ROOT / "blender/export/VendorStandAssets.json").read_text())
        model = json.loads((ROOT / "src/buildings/VendorStand.model.json").read_text())
        folders = {f["name"]: f for f in model["children"]}
        sections = folders["Pieces"]["children"]
        self.assertEqual([(f["name"], f["attributes"]["Stage"], len(f["children"])) for f in sections],
                         [("Frame", 1, 6), ("Counter", 2, 4), ("Roof", 3, 2)])
        self.assertEqual(len(folders["Decor"]["children"]), 3)
        by_name = {item["name"]: item for item in items}
        for folder in sections + [folders["Decor"]]:
            for part in folder["children"]:
                item = by_name.pop(part["name"])
                props = part["properties"]
                self.assertEqual(item["section"], folder["name"])
                self.assertEqual(item["stage"], folder["attributes"]["Stage"])
                for key in ("Section", "Stage", "Material", "Kind", "Role"):
                    self.assertEqual(item[key.lower()], part["attributes"][key])
                self.assertEqual(props["MeshId"], assets["meshes"][part["name"]])
                self.assertEqual(props["TextureID"], assets["texture"])
                x, y, z = item["center"]
                self.assertEqual(props["CFrame"]["CFrame"]["position"], [-x, z, y])
                w, d, h = item["size"]
                self.assertEqual(props["Size"], [w, h, d])
                self.assertEqual(props["InitialSize"], props["Size"])
        self.assertFalse(by_name)
