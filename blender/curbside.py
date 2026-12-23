"""The shack's vacant sign and mailbox, in breakable pieces. Houses and apartments get theirs later.

Run: blender --background --factory-startup --python curbside.py
Studs, z up, front faces -Y, standing on z = 0. Made like the framed shacks (shacks.py): the same
wood, tin and nail colours, planed edges and light grain, and every piece is its own mesh so it can
break off. The sign reads from both sides.
Writes export/Curbside.glb (meshes), export/Curbside.json (what each piece is), Curbside.blend, and
two pictures: Curbside.png (put together) and CurbsidePieces.png (pulled apart).
"""
import bpy, bmesh, json, math, random, sys
from mathutils import Matrix, Vector
from pathlib import Path

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parent
# From shacks.py.
WOODS = [('915331','A7653B'),('713F29','824C31'),('AA6235','BD733F'),
         ('854829','975633'),('B06B3E','C47E47'),('794830','895337')]
IRON = '837976'
RUST = ['AD4325','C9522B','B64825','D46031']
TIN = ['837F89','A29DA7','908D99','AEAAB4']
ROPE, ROPE_DARK = 'CBA66A', 'A07C47'
PAINT, PAPER, INK, RAG = 'F1E2C4', 'F4EAD3', '5B4636', 'C93F2C'
STONE, MOSS, GRASS = ['8D8A93','A5A2AA','97949D'], ['64813A','789647'], ['4F8A3C','69A64C']

pieces, palette = [], {}
rng = random.Random(7)
turn = Matrix()         # where whatever is being drawn sits
prop = None


class piece:
    """`with piece('Board'):` collects everything drawn inside into one breakable piece."""
    def __init__(self, kind, material='Wood', color=None):
        self.kind, self.material, self.color = kind, material, color
        self.solid, self.flat = ([],[],[]), ([],[],[])     # solid gets planed edges, flat doesn't
    def __enter__(self):
        global current
        current, self.prop = self, prop
        pieces.append(self)
    def __exit__(self, *_): pass


def add(group, points, faces, colors):
    vs, fs, ids = group
    start = len(vs)
    vs.extend(turn @ Vector(p) for p in points)
    for i, face in enumerate(faces):
        color = colors if isinstance(colors, str) else colors[i % len(colors)]
        if current.color is None: current.color = color
        fs.append([start+j for j in face])
        ids.append(palette.setdefault(color, len(palette)))


BOX = [(0,2,3,1),(4,5,7,6),(0,1,5,4),(1,3,7,5),(3,2,6,7),(2,0,4,6)]
def block(p, s, color, angle=0, axis='Y', planed=False):
    m = Matrix.Translation(p) @ Matrix.Rotation(angle, 4, axis)
    vs = [m @ Vector((x*s[0]/2,y*s[1]/2,z*s[2]/2)) for z in (-1,1) for y in (-1,1) for x in (-1,1)]
    add(current.solid if planed else current.flat, vs, BOX, color)
    return m


def grain(place, width, length, out, color):
    """The shacks' two tapered inlays. place(u, t) is a point on the face, out is the way it faces."""
    flip = rng.choice([-1,1])
    for end in (1,-1):
        run = length*rng.uniform(.48,.85)
        shape = [(-.36,0),(-.33,.36),(-.12,.68),(.08,1),(-.03,.59),(-.19,.31),(-.08,0)]
        pts = [Vector(place(flip*end*u*width, end*(-length/2+.07+t*run))) for u, t in shape]
        normal = Vector()
        for a, b in zip(pts, pts[1:]+pts[:1]): normal += a.cross(b)
        face = list(range(len(pts)))
        if normal.dot(out) < 0: face.reverse()
        add(current.flat, pts, [face], color)


def plank(p, s, wood, angle=0, axis='Y'):
    """A board with grain running along its long side."""
    m = block(p, s, wood[0], angle, axis, planed=True)
    thin, wide, long = sorted(range(3), key=lambda i: s[i])
    unit = [Vector([float(i==k) for k in range(3)]) for i in range(3)]
    faces = [(thin,wide)]+([(wide,thin)] if s[wide] < s[thin]*1.6 else [])
    for out, across in faces:
        for sign in (-1,1):
            grain(lambda u, t: m @ (unit[across]*u+unit[long]*t+unit[out]*sign*(s[out]/2+.004)),
                  s[across], s[long], m.to_3x3() @ (unit[out]*sign), wood[1])


def prism(group, outline, y0, y1, color):
    """An (x, z) outline pushed from y0 to y1."""
    n = len(outline)
    vs = [(x,y,z) for y in (y0,y1) for x, z in outline]
    add(group, vs, [list(range(n)), list(range(2*n-1,n-1,-1))]+[[i,i+n,(i+1)%n+n,(i+1)%n] for i in range(n)], color)


def rough(outline, y0, y1, wood, grains, upright=False):
    """A split board with ragged ends. grains: (x, z, length, width) on both faces."""
    prism(current.solid, outline, y0, y1, wood[0])
    for x, z, long, wide in grains:
        for y, s in ((y0-.004,-1),(y1+.004,1)):
            grain(lambda u, t: (x+u,y,z+t) if upright else (x+t,y,z+u), wide, long, Vector((0,s,0)), wood[1])


def nail(x, z, y, s=-1, r=.085):
    pts = [(x+r*math.cos(k*math.pi/4), y+s*d, z+r*math.sin(k*math.pi/4)) for d in (-.03,.05) for k in range(8)]
    add(current.flat, pts, [list(range(8)),list(range(8,16))]+[[k,(k+1)%8,(k+1)%8+8,k+8] for k in range(8)], IRON)


# Closed block letters with flat terminals. Each board carries its own letters
# and a short section of the painted border, including on the reverse face.
LETTERS = {
    'V': [[(0,1),(.28,1),(.5,.27),(.72,1),(1,1),(.68,0),(.32,0)]],
    'A': [[(0,0),(.31,1),(.69,1),(1,0),(.73,0),(.5,.79),(.27,0)],
          [(.32,.22),(.68,.22),(.63,.40),(.37,.40)]],
    'C': [[(1,.78),(.75,.67),(.67,.79),(.36,.79),(.27,.69),(.27,.31),
           (.36,.21),(.67,.21),(.75,.33),(1,.22),(.81,0),(.21,0),
           (0,.19),(0,.81),(.21,1),(.81,1)]],
    'N': [[(0,0),(0,1),(.26,1),(.74,.44),(.74,1),(1,1),(1,0),(.74,0),(.26,.56),(.26,0)]],
    'T': [[(0,1),(1,1),(1,.78),(.64,.78),(.64,0),(.36,0),(.36,.78),(0,.78)]],
}


def vacancy(indices, side):
    y = -.38 if side < 0 else .37
    for i in indices:
        x = (i-2.5)*.58
        for outline in LETTERS['VACANT'[i]]:
            for d, offset, color in [(.019,-.034,'522D23'),(.033,0,'FFF2CE')]:
                pts = [(-side*(x+(u-.5)*.46), (v-.5)*.665+.026+offset) for u,v in outline]
                prism(current.flat, pts, *sorted((y+side*.006,y+side*d)), color)
    for z in (-.428,.45):
        x = ((indices[0]+indices[-1])/2-2.5)*.58
        block((-side*x,y+side*.012,z), (len(indices)*.58-.14,.021,.027), 'E4B264')


def rocks(spots):
    """Stones: (x, y, z, size), flat underneath."""
    for i, (x, y, z, r) in enumerate(spots):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r)
        vs = []
        for k, v in enumerate(bm.verts):
            p = Matrix.Rotation(i*1.7,3,'Z') @ v.co*(1+.16*math.sin(k*2.3+i))
            vs.append((x+p.x, y+p.y*.9, z+max(p.z*.8+r*.3, 0)))
        add(current.flat, vs, [[v.index for v in f.verts] for f in bm.faces], STONE[i%3:]+STONE[:i%3])
        bm.free()


def rope(z, w, d, loops=3, thick=.08):
    """Coils pulled tight round a post w wide and d deep."""
    w, d, cut = w/2, d/2, .05
    ring = [(w,-d+cut),(w,d-cut),(w-cut,d),(-w+cut,d),(-w,d-cut),(-w,-d+cut),(-w+cut,-d),(w-cut,-d)]
    n = len(ring)
    for k in range(loops):
        vs = []
        for x, y in ring:
            grow = Vector((x,y)).normalized()*thick
            for r, h in ((0,-.5),(1,-.5),(1,.5),(0,.5)):
                vs.append((x+grow.x*r, y+grow.y*r, z+(k+h)*thick*1.1+x*(-1)**k*.12))
        faces = [[4*i+j,4*i+(j+1)%4,4*((i+1)%n)+(j+1)%4,4*((i+1)%n)+j] for i in range(n) for j in range(4)]
        add(current.flat, vs, faces, ROPE_DARK if k%2 else ROPE)


def tuft(x, y, blades=5, high=.55):
    for i in range(blades):
        a, h = i*2.4+x*3, high*(.65+.35*math.sin(i*2.1+1))
        c, s = math.cos(a), math.sin(a)
        base = [(x+c*.1+dx, y+s*.1+dy, 0) for dx, dy in ((-s*.07,c*.07),(s*.07,-c*.07),(c*.06,s*.06))]
        add(current.flat, base+[(x+c*.36, y+s*.36, h)], [(0,1,2),(0,1,3),(1,2,3),(2,0,3)], GRASS[i%2])


def moss(outline, y, s=-1, i=0):
    prism(current.flat, outline, *sorted((y-s*.02, y+s*.045)), MOSS[i])


def tin(x0, x1, folds, y0, y1, z, colors, skew=0):
    """Folded tin like the shack roofs, folds running front to back."""
    vs, faces, ids = [], [], []
    ridge = []
    for i in range(folds+1):
        x = x1 if i == folds else x0+(x1-x0)*i/folds
        height = z(x)+(i%2)*.125
        ridge.append((x, height))
        for y, d in ((y0+.07*(i%3==1),0),(y1,0),(y1,-.07),(y0+.07*(i%3==1),-.07)):
            vs.append((x, y+skew*(x-x0), height+d))
    for i in range(folds):
        for k in range(4):
            faces.append([4*i+k,4*i+(k+1)%4,4*i+4+(k+1)%4,4*i+4+k]); ids.append(colors[i%4])
    for e in (0, 4*folds): faces.append([e,e+1,e+2,e+3]); ids.append(colors[0])
    add(current.flat, vs, faces, ids)
    return ridge


def roof_deck(ridge, left, right):
    """Seat the roof on both wall tops, leaving just the exposed tin overhang."""
    def height_at(x):
        for (a, h), (b, k) in zip(ridge, ridge[1:]):
            if a <= x <= b:
                return h + (k-h)*(x-a)/(b-a)
        raise ValueError(x)

    # Follow every fold, embedding the wood 0.025 studs into the tin.
    xs = [left] + [x for x, _ in ridge if left < x < right] + [right]
    bottom = 1.01  # side boards end at 1.065, rear boards at 1.08
    outline = [(left,bottom),(right,bottom)] + [(x,height_at(x)-.045) for x in reversed(xs)]
    prism(current.flat, outline, -1.04, 1.045, WOODS[1][0])


def at(*parts):
    global turn
    turn = Matrix()
    for p in parts: turn = turn @ p
def move(x, y, z): return Matrix.Translation((x,y,z))
def spin(degrees, axis='Y'): return Matrix.Rotation(math.radians(degrees), 4, axis)


# ---------------------------------------------------------------- vacant sign
prop = 'ShackSign'
lean = spin(4)
at(lean)
snap = [(.21,2.02),(.1,2.24),(-.03,1.98),(-.13,2.27),(-.22,2.08)]       # the post broke here once
with piece('Post'):
    rough([(-.25,-.1),(.24,-.1)]+snap, -.18, .18, WOODS[1], [(0,1.0,1.9,.44)], True)
    rope(1.95, .44, .35, 4)
with piece('Post'):
    rough(snap[::-1]+[(.2,4.55),(.05,4.88),(-.05,4.62),(-.2,4.8)], -.18, .18, WOODS[1], [(0,3.35,2.2,.4)], True)
with piece('Brace'): plank((.03,.66,1.12), (.3,.19,2.45), WOODS[3], .42, 'X')
face = move(0,0,3.72) @ spin(-7)
a, b = [(-.62,-.6),(-.57,-.16),(-.63,.22),(-.58,.655)], [(.57,-.62),(.63,-.2),(.57,.2),(.62,.645)]
at(lean, face)
with piece('Board'):
    rough([(-2.05,-.58)]+a+[(-1.72,.66),(-1.98,.44),(-1.84,.2),(-2.16,-.06),(-1.92,-.3)], -.38, -.18, WOODS[4], [(-1.27,0,1.25,1.1)])
    vacancy((0,1), -1)
    nail(-1.86,-.13,-.38)
    moss([(-1.75,.68),(-.86,.67),(-.93,.55),(-1.05,.6),(-1.14,.5),(-1.3,.58),(-1.5,.52),(-1.62,.59),(-1.8,.55)], -.38)
with piece('Board'):
    rough(a+b[::-1], -.38, -.18, WOODS[4], [(0,0,1.1,1.1)])
    vacancy((2,3), -1)
    nail(0,.542,-.38,r=.055); nail(0,-.516,-.38,r=.055)
with piece('Board'):
    rough(b+[(2.06,.62),(1.94,.34),(2.12,.1),(1.82,-.12),(1.98,-.42),(1.7,-.64)], -.38, -.18, WOODS[4], [(1.24,0,1.2,1.1)])
    vacancy((4,5), -1)
    nail(1.83,.47,-.38)
split = [(.0,-.55),(-.05,-.2),(.04,.15),(-.02,.56)]                     # the back, on another scrap
with piece('Board'):
    rough([(-1.95,-.52)]+split+[(-1.8,.56),(-2.04,.2),(-1.88,-.1)], .18, .37, WOODS[2], [(-1.0,0,1.7,.95)])
    vacancy((3,4,5), 1)
    nail(-1.8,-.32,.37,1); nail(-.067,-.456,.37,1,r=.043)
with piece('Board'):
    rough(split+[(2.0,.55),(1.86,.08),(2.02,-.2),(1.9,-.56)], .18, .37, WOODS[2], [(1.0,0,1.7,.95)])
    vacancy((0,1,2), 1)
    nail(1.8,.4,.37,1); nail(.067,.455,.37,1,r=.043)
at(lean, face, move(.12,0,-.97), spin(13))
with piece('Scrap'):
    rough([(-1.25,-.21),(1.0,-.24),(1.18,-.02),(1.02,.2),(-1.12,.22),(-1.32,.05)], -.35, -.18, WOODS[0], [(-.05,0,2.1,.42)])
    block((-.86,-.36,0), (.5,.04,.36), TIN[1], .1); block((-.93,-.385,-.02), (.12,.02,.3), RUST[1], .1)
    for x, z in ((-1.04,.12),(-.68,.1),(-1.03,-.12),(-.7,-.14)): nail(x,z,-.385,r=.045)
    nail(-.08,.02,-.35); nail(.84,-.03,-.35)
at(lean, move(.03,0,1.32), spin(-9))
with piece('Flyer', color=PAPER):
    prism(current.flat, [(-.33,-.42),(.05,-.45),(.13,-.33),(.34,-.4),(.33,.42),(-.31,.44)], -.225, -.19, PAPER)
    block((0,-.23,.27), (.44,.015,.12), RAG)
    for k, long in enumerate((.42,.34,.42,.24)): block((-(.44-long)/2,-.23,.1-k*.11), (long,.015,.045), INK)
    nail(0,.38,-.225,r=.05)
at()
with piece('Rocks', 'Stone'):
    rocks([(-.45,-.2,0,.31),(.04,-.42,0,.35),(.48,-.12,0,.27),(.42,.32,0,.24),(-.36,.36,0,.32)])
with piece('Grass', 'Grass'):
    tuft(-.78,.12); tuft(.74,-.38,4,.45); tuft(-.15,-.8,4,.4)

# ---------------------------------------------------------------- mailbox
prop = 'ShackMailbox'
lean = spin(-5)
at(lean)
snap = [(.22,1.5),(.07,1.66),(-.06,1.44),(-.2,1.6)]
with piece('Post'): rough([(-.25,-.1),(.25,-.1)]+snap, -.2, .2, WOODS[1], [(0,.72,1.4,.46)], True)
with piece('Post'): rough(snap[::-1]+[(.2,2.92),(-.19,2.92)], -.2, .2, WOODS[1], [(0,2.25,1.2,.4)], True)
with piece('Splint'):                                                   # holds the broken post together
    plank((.02,-.28,1.52), (.27,.13,1.0), WOODS[4], .1)
    nail(-.02,1.86,-.345,r=.065); nail(.06,1.2,-.345,r=.065)
with piece('Brace'): plank((0,.62,2.4), (.24,.18,1.25), WOODS[3], -.8, 'X')
top = [lean, move(0,-.05,2.95), spin(9)]
at(*top)
with piece('Floor'): plank((0,0,.1), (1.56,2.05,.2), WOODS[0])
for s in (-1,1):
    for z, wood, y, tilt in (((.42,WOODS[4],-.02,.03),(.86,WOODS[2],.05,-.02)) if s < 0 else
                             ((.42,WOODS[2],.03,-.03),(.86,WOODS[5],-.04,.04))):
        with piece('Side'):
            plank((s*.67,y,z), (.18,1.98,.41), wood, tilt)
            for end in (-.79,.73):
                block((s*.764,end,z), (.045,.135,.39), TIN[0])
                block((s*.79,end,z), (.042,.074,.074), TIN[3], .4, 'X')
for x, wood in ((-.29,WOODS[3]),(.29,WOODS[0])):
    with piece('Back'): plank((x,.86,.64), (.56,.16,.88), wood)
# Short folded front lip, fastened at each corner. Keep the opening clear.
with piece('Lip', 'Metal', TIN[0]):
    block((0,-1.04,.215), (1.51,.075,.235), TIN[0])
    block((0,-1.06,.33), (1.55,.095,.055), TIN[3])
    for x in (-.64,.64):
        block((x,-1.083,.25), (.16,.032,.29), RUST[0])
        nail(x,.25,-1.102,r=.048)
with piece('Mail', color=PAPER):
    block((-.12,-.54,.24), (.78,.62,.06), PAPER, .07)
    block((.06,-.57,.31), (.82,.59,.055), PAINT, -.08)
    # Tuck a sealed envelope behind the lip.
    at(*top, move(-.03,-.84,.515), spin(-7), spin(-17,'X'))
    block((0,0,0), (.88,.055,.51), PAPER)
    prism(current.flat, [(-.44,.255),(0,-.098),(.44,.255)], -.039,-.025,'C79A61')
    prism(current.flat, [(-.44,.255),(0,-.052),(.44,.255)], -.045,-.037,'FFF2CE')
    block((.29,-.05,.13), (.15,.02,.162), RAG, .09)
    block((.29,-.062,.13), (.082,.01,.09), 'FFB66B', .09)
    for i,width in enumerate((.31,.22)):
        block((-.355+width/2,-.032,-.117-.063*i),(width,.016,.026),INK)
    at(*top)
line = lambda x: 1.17-.1*x
with piece('Tin', 'Metal', RUST[1]):
    ridge = tin(-1.05, .22, 7, -1.28, 1.12, lambda x: line(x)-.02, RUST, .03)
    roof_deck(ridge, -.80, .22)
with piece('Tin', 'Metal', TIN[1]):
    ridge = tin(.02, 1.04, 6, -1.12, 1.2, lambda x: line(x)+.085, TIN, -.05)
    roof_deck(ridge, .22, .80)
at(*top, move(-.3,.25,1.26), spin(4))
with piece('Rock', 'Stone'): rocks([(0,0,0,.33)])                       # keeps the roof on
at(*top)
with piece('Flag', color=RAG):
    block((1.0,-.35,1.12), (.11,.11,1.95), WOODS[1][0], .1)
    prism(current.flat, [(1.13,2.08),(1.52,2.12),(1.95,1.94),(1.7,1.74),(1.92,1.5),(1.46,1.6),(1.09,1.44)], -.39, -.32, RAG)
    prism(current.flat, [(1.18,2.04),(1.51,2.078),(1.81,1.954),(1.5,2.0),(1.18,1.973)], -.398,-.389,'F47544')
    turn = turn @ move(1.07,-.35,1.72) @ spin(6)
    for k in (-.18,.26): block((0,0,k), (.17,.17,.07), ROPE)
at()
with piece('Rocks', 'Stone'):
    rocks([(-.44,-.25,0,.32),(.1,-.45,0,.3),(.5,0,0,.34),(.12,.44,0,.3),(-.42,.32,0,.27)])
with piece('Grass', 'Grass'):
    tuft(-.8,-.1); tuft(.55,-.55,4,.45); tuft(.6,.5,4,.5)

# ---------------------------------------------------------------- meshes (as in shacks.py)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
assert len(palette) <= 64, len(palette)
image = bpy.data.images.new('Curbside paint', width=128, height=128, alpha=False)
codes = list(palette)+['FFFFFF']*(64-len(palette))
image.pixels[:] = [v for y in range(128) for x in range(128)
                   for v in [int(codes[y//16*8+x//16][k:k+2],16)/255 for k in (0,2,4)]+[1]]
image.pack()
paint = bpy.data.materials.new('Curbside paint')
paint.use_nodes = True
tree = paint.node_tree
node = tree.nodes.new('ShaderNodeTexImage')
node.image = image
shader = tree.nodes['Principled BSDF']
tree.links.new(node.outputs['Color'], shader.inputs['Base Color'])
shader.inputs['Roughness'].default_value = .83


def to_object(name, group, planed):
    vs, fs, ids = group
    data = bpy.data.meshes.new(name)
    data.from_pydata(vs, [], fs)
    uv = data.uv_layers.new(name='UVMap')
    for f, i in zip(data.polygons, ids):
        for loop in f.loop_indices: uv.data[loop].uv = ((i%8+.5)/8, (i//8+.5)/8)
    data.materials.append(paint)
    bm = bmesh.new(); bm.from_mesh(data)
    if planed:
        assert all(e.is_manifold for e in bm.edges), name
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    else:       # grain is already the right way round; only the closed bits need checking
        bmesh.ops.recalc_face_normals(bm, faces=[f for f in bm.faces if all(e.is_manifold for e in f.edges)])
    bm.to_mesh(data); bm.free()
    obj = bpy.data.objects.new(name, data)
    scene.collection.objects.link(obj)
    if planed:
        mod = obj.modifiers.new('Planed edges', 'BEVEL')
        mod.width, mod.segments, mod.harden_normals, mod.angle_limit = .045, 1, True, math.radians(35)
        obj.modifiers.new('Face normals', 'WEIGHTED_NORMAL')
        fresh = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        obj.modifiers.clear()
        obj.data = fresh
    return obj


items, counts, made = [], {}, []
axes = Matrix(((1,0,0),(0,0,1),(0,-1,0)))       # Blender to glTF
PLACE = {'ShackSign': -3, 'ShackMailbox': 3}    # side by side in the file; the JSON has each at 0
for part in pieces:
    counts[part.prop] = n = counts.get(part.prop,0)+1
    name = f'{part.prop}_{n:02}_{part.kind}'
    objects = []
    if part.solid[0]: objects.append(to_object(name, part.solid, True))
    if part.flat[0]: objects.append(to_object(name+'_detail', part.flat, False))
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects: obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    if len(objects) > 1: bpy.ops.object.join()
    obj = objects[0]
    obj.name = obj.data.name = name
    lo, hi = (Vector([f(v.co[i] for v in obj.data.vertices) for i in range(3)]) for f in (min,max))
    center = (lo+hi)/2
    obj.data.transform(Matrix.Translation(-center))
    obj.location = center+Vector((PLACE[part.prop],0,0))
    obj['Kind'] = part.kind
    obj.data.calc_loop_triangles()
    made.append((obj, part.prop, center))
    items.append(dict(name=name, prop=part.prop, kind=part.kind, material=part.material, color=part.color,
                      center=[round(v,5) for v in axes@center], size=[round(abs(v),5) for v in axes@(hi-lo)],
                      triangles=len(obj.data.loop_triangles)))
(ROOT/'export/Curbside.json').write_text(json.dumps(items, indent=1)+'\n')
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=str(ROOT/'export/Curbside.glb'), export_format='GLB', use_selection=True)
for p, n in counts.items():
    print('PROP', p, n, 'pieces', sum(i['triangles'] for i in items if i['prop']==p), 'triangles')
print('COLORS', len(palette))

# ---------------------------------------------------------------- pictures
ground = bpy.data.meshes.new('Ground')
ground.from_pydata([(-90,-90,0),(90,-90,0),(90,90,0),(-90,90,0)], [], [(0,1,2,3)])
floor = bpy.data.objects.new('Ground', ground)
scene.collection.objects.link(floor)
grass = bpy.data.materials.new('Lawn'); grass.use_nodes = True
grass.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (.13,.31,.14,1)
grass.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 1
ground.materials.append(grass)
sun = bpy.data.objects.new('Sun', bpy.data.lights.new('Sun','SUN'))
sun.data.energy, sun.data.angle = 3, .1
sun.rotation_euler = (math.radians(48), math.radians(8), math.radians(-32))
scene.collection.objects.link(sun)
world = bpy.data.worlds.new('Sky'); scene.world = world; world.use_nodes = True
world.node_tree.nodes['Background'].inputs[0].default_value = (.62,.78,.95,1)
world.node_tree.nodes['Background'].inputs[1].default_value = .6
cam = bpy.data.objects.new('Camera', bpy.data.cameras.new('Camera'))
scene.collection.objects.link(cam); scene.camera = cam
scene.render.engine = 'CYCLES'
scene.cycles.samples = 6
scene.cycles.use_denoising = True
scene.view_settings.view_transform = 'Standard'
scene.render.resolution_x, scene.render.resolution_y = 1800, 1000


def shoot(name, where, target, lens):
    cam.location, cam.data.lens = where, lens
    cam.rotation_euler = (Vector(target)-cam.location).to_track_quat('-Z','Y').to_euler()
    scene.render.filepath = str(ROOT/name)
    bpy.ops.render.render(write_still=True)


with bpy.data.libraries.load(str(ROOT/'Shacks.blend')) as (source, target):      # next to the real thing
    target.objects = [n for n in source.objects if n.startswith('S1_')]
shack = [o for o in target.objects if o]
for obj in shack:
    scene.collection.objects.link(obj)
    obj.location += Vector((34,7.5,0))
for obj, p, center in made:
    obj.location = center+Vector((-6.2 if p == 'ShackSign' else 6.6,-1.5,0))
shoot('Curbside.png', (-5,-24,6.5), (0,2,3.6), 43)
for obj in shack: bpy.data.objects.remove(obj)
for obj, p, center in made:
    mid = Vector((0,0,3.3 if p == 'ShackSign' else 3.7))
    away = center-mid
    obj.location = Vector((-4.2 if p == 'ShackSign' else 4.2,0,.5))+mid+Vector((away.x*1.75, away.y*2.6, away.z*1.45))
    if obj['Kind'] in ('Rocks','Grass'): obj.location.z = center.z
shoot('CurbsidePieces.png', (-3.5,-24,7), (-.2,0,3.2), 58)
for obj, p, center in made: obj.location = center+Vector((PLACE[p],0,0))
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'Curbside.blend'))
