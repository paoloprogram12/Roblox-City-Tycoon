"""Generate the cabin rental props from the matching Blender and Roblox manifests."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent


def frame(x, y, z):
    return dict(CFrame=dict(position=[-x, y, -z], orientation=[[1,0,0],[0,1,0],[0,0,1]]))


def sync(name):
    items = json.loads((ROOT / 'export' / (name + '.json')).read_text())
    assets = json.loads((ROOT / 'export' / (name + 'Assets.json')).read_text())
    assert set(assets['meshes']) == {item['name'] for item in items}
    parts = []
    for row in items:
        kind, label = row['kind'], row['name']
        attrs = dict(Kind=kind, Resource=row['material'], Breakable=True)
        # All eight logs have identical local geometry. Reuse one verified mesh.
        mesh = name + '_03_Log' if kind == 'Log' else label
        props = dict(MeshId=assets['meshes'][mesh], Size=row['size'], InitialSize=row['size'],
                     Color=[int(row['color'][i:i+2],16)/255 for i in (0,2,4)],
                     CFrame=frame(*row['center']), Anchored=True, CanTouch=False, CanCollide=kind!='Flag')
        if kind in ('Door','Flag'):
            props['PivotOffset'] = frame(*(p-c for p,c in zip(row['pivot'],row['center'])))
        parts.append(dict(name=label, className='MeshPart', attributes=attrs, properties=props))
    model = dict(className='Model', properties=dict(WorldPivot=frame(0,0,0)),
                 children=[dict(name='Pieces', className='Folder', children=parts)])
    dest = ROOT.parent / 'src/buildings' / (name + '.model.json')
    dest.write_text(json.dumps(model, indent=2)+'\n')


if __name__ == '__main__':
    for name in ('CabinSign', 'CabinMailbox'):
        sync(name)
