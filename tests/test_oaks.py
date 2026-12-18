"""Check the actual cut faces in the Blender export against the Rojo log transforms."""
import json
from pathlib import Path
import struct
import unittest

ROOT = Path(__file__).resolve().parents[1]


class Oaks(unittest.TestCase):
    def test_fitted_logs(self):
        raw = (ROOT / 'blender/export/Trees.glb').read_bytes()
        end = 20 + struct.unpack_from('<I', raw, 12)[0]
        doc = json.loads(raw[20:end])
        nodes = {n['name']: n for n in doc['nodes']}
        models = json.loads((ROOT / 'src/shared/Oaks.model.json').read_text())['children']
        self.assertEqual(len(models), 5)
        for model in models:
            name = model['name']
            self.assertTrue(name.endswith('Oak'))
            logs = [p for p in model['children'] if p['attributes']['TreePart'] == 'Log']
            self.assertIn(len(logs), (3, 4))
            last = None
            for index, log in enumerate(logs, 1):
                node = nodes[f'{name}_{index}']
                mesh = doc['meshes'][node['mesh']]
                points = doc['accessors'][mesh['primitives'][0]['attributes']['POSITION']]
                view = doc['bufferViews'][points['bufferView']]
                start = end + 8 + view.get('byteOffset',0) + points.get('byteOffset',0)
                props = log['properties']
                pos = props['CFrame']['CFrame']['position']
                scale = node.get('scale', [1]*3)
                self.assertAlmostEqual(pos[1], node['translation'][1], places=4)
                for i in range(3):
                    self.assertAlmostEqual(props['Size'][i], props['InitialSize'][i]*scale[i], places=4)
                faces = [set(), set()]
                for v in range(points['count']):
                    xyz = struct.unpack_from('<fff', raw, start + v*view.get('byteStride',12))
                    for side, bound in enumerate(('min','max')):
                        if abs(xyz[1] - points[bound][1]) < .0001:
                            faces[side].add(tuple(round(xyz[i]*scale[i]+pos[i],4) for i in range(3)))
                self.assertGreaterEqual(len(faces[0]), 10)
                self.assertGreaterEqual(len(faces[1]), 10)
                if last is None:
                    self.assertEqual({p[1] for p in faces[0]}, {0})
                else:
                    # Both ends of the cut share the same bark perimeter.
                    self.assertEqual(last, faces[0], name)
                last = faces[1]


if __name__ == '__main__':
    unittest.main()
