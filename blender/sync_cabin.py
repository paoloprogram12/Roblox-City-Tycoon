"""Writes the Rojo template for the log cabin (src/buildings/Cabin.model.json).

Needs export/Cabin.json (from cabin.py) and export/CabinAssets.json, the uploaded mesh IDs.
"""
from pathlib import Path
import json

ROOT = Path(__file__).resolve().parent
# These carry weight (shared/Structure.luau). Everything else is nailed to them.
FRAME = {'Plank', 'Log', 'Ridge'}
# These fall when the frame around them goes.
HELD_BY = {'Door': 'DoorFrame', 'Glass': 'WindowFrame'}
# These need a real hole. The rest is fine as a simple solid shape.
HOLES = {'DoorFrame', 'WindowFrame'}
# What the player carries for each stage.
SUPPLY = {'WallsLow': 'log', 'WallsMid': 'log', 'WallsTop': 'log', 'Openings': 'part'}


def frame(x, y, z):
    return dict(CFrame=dict(position=[x, y, z], orientation=[[1, 0, 0], [0, 1, 0], [0, 0, 1]]))


def template(items, assets):
    sections = {}
    for item in items:
        name = item['section']
        attributes = dict(Stage=item['stage'], Work=3)
        if name in SUPPLY:
            attributes['Supply'] = SUPPLY[name]
        folder = sections.setdefault(name, dict(name=name, className='Folder', attributes=attributes, children=[]))
        kind = item['kind']
        x, y, z = item['center']
        info = dict(Resource='Wood', Kind=kind, Role='Frame' if kind in FRAME else 'Skin')
        if kind in HELD_BY:
            info['SupportKind'] = HELD_BY[kind]
        properties = dict(
            MeshId=assets['meshes'][item['name']], InitialSize=item['size'], Size=item['size'],
            DoubleSided=True, Anchored=True, CFrame=frame(-x, y, -z))
        if kind == 'Glass':
            # See-through, like the house's windows.
            properties.update(Color=[0.698, 0.8706, 0.9412], Transparency=0.72, Reflectance=0.08, CastShadow=False)
        else:
            # The paint is in the texture. Color is only used for the chips and dust.
            properties.update(TextureID=assets['texture'],
                              Color=[round(int(item['color'][j:j + 2], 16) / 255, 5) for j in (0, 2, 4)])
        if kind in HOLES:
            properties['CollisionFidelity'] = 'PreciseConvexDecomposition'
        if kind == 'Door':
            properties['PivotOffset'] = frame(item['size'][0] / 2, 0, 0)  # the hinge
        folder['children'].append(dict(name=item['name'], className='MeshPart', attributes=info, properties=properties))
    return dict(className='Model', properties=dict(WorldPivot=frame(0, 0, 0)),
                children=[dict(name='Pieces', className='Folder', children=list(sections.values()))])


if __name__ == '__main__':
    load = lambda name: json.loads((ROOT / 'export' / name).read_text())
    model = template(load('Cabin.json'), load('CabinAssets.json'))
    (ROOT.parent / 'src/buildings/Cabin.model.json').write_text(json.dumps(model, indent=2) + '\n')
