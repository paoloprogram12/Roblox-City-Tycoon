"""Writes the hiring offices and the paint store you build by hand (src/buildings) from the exports of
hiring_offices.py, hiring_office_big.py and paint_store.py, and the uploaded ids.
Run it with plain python: python3 blender/sync_hiring_offices.py

Some things are different from the exports:
  * a window goes on with the wall it's in, so it falls with that wall (see shared/Structure)
  * the glass in a door isn't a piece of its own: HouseDoor puts it in, so it swings with the door
  * pieces with a hole or a corner in them say what boxes they're made of. The game would take them
    for one solid block otherwise (see shared/Structure)
"""
import json
from pathlib import Path
from sync_city_blocks import frame

ROOT = Path(__file__).resolve().parent
DEST = ROOT.parent / 'src/buildings'
# The big office's odd shapes, from hiring_office_big.py: boxes from 0 to 1 along Blender's x, y and z.
SHAPES = dict(
    Landing=[(0, 1, 7 / 12.5, 1, 0, 1), (0, 1 / 8, 0, 7 / 12.5, 0, 1), (7 / 8, 1, 0, 7 / 12.5, 0, 1)],
    Rim=[(0, 1, .92, 1, 0, 1), (.92, 1, 0, .92, 0, 1)],
    Entry=[(0, 1.5 / 12, 0, 1, 0, 1), (10.5 / 12, 1, 0, 1, 0, 1), (0, 1, 0, 1, 0, .65 / 11.5), (0, 1, 0, 1, 9.65 / 11.5, 1)])
INK, CREAM = [.2902, .1725, .0941], [1, .957, .871]


def label(text, color, pixels=50):
    return dict(name='Face', className='SurfaceGui',
                properties=dict(Face='Front', SizingMode='PixelsPerStud', PixelsPerStud=pixels, LightInfluence=1, MaxDistance=1000),
                children=[dict(name='Text', className='TextLabel', properties=dict(
                    BackgroundTransparency=1, Size=dict(UDim2=[[.9, 0], [.72, 0]]), Position=dict(UDim2=[[.05, 0], [.14, 0]]),
                    Text=text, Font='FredokaOne', TextScaled=True, TextColor3=color))])


def prop(name, center, size, color, text=None, ink=None, hangs=False):
    """A plain part that only decorates. The ones that hang fall off when the office is hit."""
    attributes = dict(Section='Decor', Stage=0, Kind=name, Role='Decor')
    if hangs:
        attributes['Hangs'] = True
    part = dict(name=name, className='Part', attributes=attributes, properties=dict(
        Size=size, Color=color, Material='SmoothPlastic', Anchored=True, CanCollide=False, CanTouch=False,
        CanQuery=False, CFrame=frame([round(n, 4) for n in center])))
    if name == 'Leaves':
        part['properties'].update(Shape='Ball', Size=[1.9, 1.9, 1.9])
    if text:
        part['children'] = [label(text, ink)]
    return part


def shape(boxes, w, d, h):
    """As text, in the part's own space: x y z and size x y z for each box."""
    out = []
    for x, X, y, Y, z, Z in boxes:
        out.append([w * (.5 - (x + X) / 2), h * ((z + Z) / 2 - .5), d * ((y + Y) / 2 - .5), w * (X - x), h * (Z - z), d * (Y - y)])
    return ';'.join(' '.join(str(round(n, 4)) for n in box) for box in out)


def props(x, z, desk, top=3.405, floor=.35):
    """`x` is where the notice board hangs, `z` the inside of the back wall, `desk` the desk's middle."""
    return [
        prop('Board', [x, 5.6, z - .06], [5.6, 2.9, .12], [.7686, .5725, .3608], hangs=True),
        prop('PosterA', [x + 1.8, 5.6, z - .15], [1.5, 2, .06], [.9804, .9412, .8392], 'HELP WANTED', [.7843, .2353, .1725], True),
        prop('PosterB', [x, 5.7, z - .15], [1.5, 1.7, .06], [.6196, .8157, .8863], 'GOOD PAY', [.1569, .2745, .3922], True),
        prop('PosterC', [x - 1.8, 5.55, z - .15], [1.5, 2, .06], [.7451, .8706, .549], 'JOIN US!', [.1961, .3294, .1569], True),
        prop('Clipboard', [1.2, top + .035, desk], [.95, .06, 1.25], [.5882, .3843, .2196]),
        prop('Paper', [1.2, top + .085, desk + .05], [.8, .04, 1], [.9882, .9725, .9255]),
        prop('Pot', [x - 2.1, floor + .55, z - 1.2], [1.1, 1.1, 1.1], [.302, .2039, .3373]),
        prop('Leaves', [x - 2.1, floor + 2, z - 1.2], [1.6, 1.9, 1.6], [.3843, .6275, .2824]),
    ]


def section(item, medium):
    if item['section'] in ('Front', 'Windows') and medium:
        # Blender's X points the other way.
        return 'FrontRight' if item['center'][0] < -.1 else 'FrontLeft'
    return item['section']


def generate(export, name, sign, decor, assets='HiringOfficeAssets', ink=CREAM):
    items = json.loads((ROOT / 'export' / (export + '.json')).read_text())
    kit = json.loads((ROOT / 'export' / (assets + '.json')).read_text())
    medium = export.endswith('Medium')
    sections, decorations = {}, dict(name='Decor', className='Folder', children=[])
    doors = {i['center'][0]: i for i in items if i['section'] == 'DoorGlass'}
    for item in items:
        if item['section'] == 'DoorGlass':
            continue
        x, y, z = item['center']
        w, d, h = item['size']
        if item['mesh'] == 'Awning':
            y, d = y + .065, d - .13  # or the whole store would take up another row of the grid
        where = section(item, medium)
        # The walls are boards, so you build them out of wood.
        material = 'Wood' if item['kind'] == 'Siding' and medium else item['material']
        attributes = dict(Section=where, Stage=item['stage'], Material=material, Kind=item['kind'],
                          Role=item['role'], Resource=material)
        solid = item['role'] != 'Decor'
        part = dict(name=item['name'], className='MeshPart', attributes=attributes, properties=dict(
            MeshId=kit['meshes'][item['mesh']], TextureID=kit['texture'], InitialSize=kit['sizes'][item['mesh']],
            Size=[w, h, d], Color=[1, 1, 1], Anchored=True, CanCollide=solid, CanTouch=False, CanQuery=solid,
            CFrame=frame([-x, z, y], item['turn'])))
        if item['mesh'] in SHAPES:
            attributes['Boxes'] = shape(SHAPES[item['mesh']], w, d, h)
            part['properties']['CollisionFidelity'] = 'PreciseConvexDecomposition'
        if item['kind'] == 'Stairs':
            part['properties']['CollisionFidelity'] = 'Hull'  # a ramp, which is easier to walk up
        if item['kind'] == 'RoofBoard' or where == 'SecondFloor':
            attributes['Span'] = True  # needs both beams, or it falls (shared/Structure)
        if item['kind'] == 'Glass':
            part['properties'].update(TextureID='', Transparency=.02, CastShadow=False)
            part['children'] = [dict(name='WindowFinish', className='SurfaceAppearance', properties=dict(
                ColorMap=kit['texture'], AlphaMode='Transparency'))]
        if item['kind'] == 'Door':
            glass = doors[x]
            if name == 'HiringOfficeBig':
                attributes['NailedTo'] = 'LowerFront'  # they only touch that wall, not a post
            gx, gy, gz = glass['center']
            attributes.update(
                Hinge=1 if item['mesh'] == 'DoorL' else -1,  # the side it turns on: 1 is +X
                GlassSize=dict(Vector3=[glass['size'][0], glass['size'][2], glass['size'][1]]),
                GlassAt=dict(Vector3=[x - gx, gz - z, gy - y]))
        if solid:
            sections.setdefault(where, dict(name=where, className='Folder', attributes=dict(Stage=item['stage'], Work=3), children=[]))['children'].append(part)
        else:
            attributes['Hangs'] = True
            if item['kind'] == 'Sign':
                part['children'] = [label(sign, ink, 28)]
            decorations['children'].append(part)
    decorations['children'] += decor
    model = dict(className='Model', properties=dict(WorldPivot=frame([0, 0, 0])), children=[
        dict(name='Pieces', className='Folder', children=list(sections.values())), decorations])
    (DEST / (name + '.model.json')).write_text(json.dumps(model, indent=2) + '\n')
    print(name, {k: len(v['children']) for k, v in sections.items()})


if __name__ == '__main__':
    generate('HiringOfficeSmall', 'HiringOffice', 'HIRING', props(-3.4, 7, 1.3))
    generate('HiringOfficeMedium', 'HiringOfficeMedium', 'HIRING OFFICE', props(-6.4, 7.6, 1.9))
    generate('PaintStore', 'PaintStore', 'PAINT STORE', [], 'PaintStoreAssets', INK)
    generate('HiringOfficeBig', 'HiringOfficeBig', 'HIRING OFFICE', props(10, 12.5, 2.2, 3.85, .65), 'HiringOfficeBigAssets')
