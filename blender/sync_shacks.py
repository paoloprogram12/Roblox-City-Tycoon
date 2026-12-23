"""Writes the Rojo templates for the framed shacks (src/buildings/FramedShackLevel1-3).

Needs export/Shacks.json (from shacks.py) and export/ShackAssets.json, the uploaded mesh IDs.
The original ShackLevel1-3 are not touched.
"""
from pathlib import Path
import json

ROOT = Path(__file__).resolve().parent
# Frame pieces carry weight (shared/Structure.luau). Everything else is skin nailed to them.
FRAME = {'Plank', 'Post', 'Plate', 'Ridge', 'Beam', 'Rail', 'Rafter'}
PANEL = 5  # most skin pieces that go up in one trip


def load():
    """Every piece, with its Role, and the Panel it goes up with if it's skin."""
    items = json.loads((ROOT / 'export/Shacks.json').read_text())
    section, panel, run = None, 0, []
    for item in items:
        item['role'] = 'Frame' if item['kind'] in FRAME else 'Skin'
        if (item['level'], item['section']) != section:
            section, panel, run = (item['level'], item['section']), 0, []
        if item['role'] == 'Frame':
            continue
        if not run or len(run) == PANEL or run[-1] != item['material']:
            panel, run = panel + 1, []
        run.append(item['material'])
        item['panel'] = panel
    return items


def template(items, level, assets):
    sections = {}
    for item in items:
        if item['level'] != level:
            continue
        folder = sections.setdefault(item['section'], dict(
            name=item['section'], className='Folder', attributes=dict(Stage=item['stage'], Work=3), children=[]))
        x, y, z = item['center']
        info = dict(Resource=item['material'], Kind=item['kind'], Role=item['role'])
        if 'panel' in item:
            info['Panel'] = item['panel']
        folder['children'].append(dict(name=item['name'], className='MeshPart', attributes=info, properties=dict(
            MeshId=assets['meshes'][item['name']], TextureID=assets['texture'],
            InitialSize=item['size'], Size=item['size'], DoubleSided=True, Anchored=True,
            # The paint is in the texture. Color is only used for the chips and dust.
            Color=[round(int(item['color'][j:j + 2], 16) / 255, 5) for j in (0, 2, 4)],
            CFrame=dict(CFrame=dict(position=[-x, y, -z], orientation=[[1, 0, 0], [0, 1, 0], [0, 0, 1]])))))
    return dict(className='Model',
                properties=dict(WorldPivot=dict(CFrame=dict(position=[0, 0, 0], orientation=[[1, 0, 0], [0, 1, 0], [0, 0, 1]]))),
                children=[dict(name='Pieces', className='Folder', children=list(sections.values()))])


if __name__ == '__main__':
    assets = json.loads((ROOT / 'export/ShackAssets.json').read_text())
    items = load()
    for level in (1, 2, 3):
        path = ROOT.parent / f'src/buildings/FramedShackLevel{level}.model.json'
        path.write_text(json.dumps(template(items, level, assets), indent=2) + '\n')
