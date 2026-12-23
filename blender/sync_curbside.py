"""Writes the Rojo templates for the shack's vacant sign and mailbox (src/buildings).

Needs export/Curbside.json (from curbside.py) and export/CurbsideAssets.json, the uploaded mesh IDs.
Each template stands on y = 0 with its front facing -Z, like the shacks.
"""
from pathlib import Path
import json

ROOT = Path(__file__).resolve().parent
FLAT = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]


def template(items, prop, assets):
    parts = []
    for item in items:
        if item['prop'] != prop:
            continue
        x, y, z = item['center']
        parts.append(dict(
            name=item['name'], className='MeshPart',
            attributes=dict(Resource=item['material'], Kind=item['kind']),
            properties=dict(
                MeshId=assets['meshes'][item['name']], TextureID=assets['texture'],
                InitialSize=item['size'], Size=item['size'], DoubleSided=True, Anchored=True,
                # The paint is in the texture. Color is only used for the chips and dust.
                Color=[round(int(item['color'][j:j + 2], 16) / 255, 5) for j in (0, 2, 4)],
                CFrame=dict(CFrame=dict(position=[-x, y, -z], orientation=FLAT)))))
    return dict(className='Model',
                properties=dict(WorldPivot=dict(CFrame=dict(position=[0, 0, 0], orientation=FLAT))),
                children=[dict(name='Pieces', className='Folder', children=parts)])


if __name__ == '__main__':
    items = json.loads((ROOT / 'export/Curbside.json').read_text())
    assets = json.loads((ROOT / 'export/CurbsideAssets.json').read_text())
    for prop in ('ShackSign', 'ShackMailbox'):
        path = ROOT.parent / f'src/buildings/{prop}.model.json'
        path.write_text(json.dumps(template(items, prop, assets), indent=2) + '\n')
