"""Validate the live mineral templates against the Blender export."""
import json
import struct
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class Minerals(unittest.TestCase):
    def test_breakable_ore(self):
        self.check_deposits('IronOre', 'IronOre', 'OrePart', 'Metal')

    def test_breakable_stone(self):
        self.check_deposits('Stone', 'Stones', 'StonePart', 'Stone')

    def check_deposits(self, export, folder, attribute, material):
        raw = (ROOT/f'blender/export/{export}.glb').read_bytes()
        doc = json.loads(raw[20:20+struct.unpack_from('<I', raw, 12)[0]])
        nodes = {node['name']: node for node in doc['nodes']}
        assets = json.loads((ROOT/f'blender/export/{export}Assets.json').read_text())
        models = json.loads((ROOT/f'src/shared/{folder}.model.json').read_text())['children']
        self.assertEqual(len(models), 4)
        for index, model in enumerate(models):
            parts = model['children']
            self.assertIn(sum(p['attributes'][attribute]==material for p in parts), (2,3))
            if material == 'Stone':
                self.assertTrue(all(p['attributes'][attribute] == material for p in parts))
                props = [p['properties'] for p in parts]
                bottom = min(p['CFrame']['CFrame']['position'][1]-p['Size'][1]/2 for p in props)
                self.assertAlmostEqual(bottom, 0, places=4)
            for p in parts:
                name = p['name']
                node = nodes.pop(name)
                props = p['properties']
                self.assertEqual(props['MeshId'], assets['meshes'][name])
                self.assertEqual(props['TextureID'], assets['texture'])
                self.assertEqual(props['Size'], props['InitialSize'])
                x,y,z = node['translation']
                pos = props['CFrame']['CFrame']['position']
                primitive = doc['meshes'][node['mesh']]['primitives'][0]
                bounds = doc['accessors'][primitive['attributes']['POSITION']]
                for axis, expected in enumerate(((index-1.5)*8-x, y, -z)):
                    self.assertAlmostEqual(pos[axis], expected, places=4)
                    size = bounds['max'][axis]-bounds['min'][axis]
                    self.assertAlmostEqual(props['Size'][axis], size, places=4)
                if p['attributes'][attribute]=='Host':
                    self.assertAlmostEqual(pos[1]-props['Size'][1]/2, 0, places=4)
        self.assertFalse(nodes)


if __name__ == '__main__':
    unittest.main()
