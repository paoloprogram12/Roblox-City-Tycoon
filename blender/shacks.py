"""The three framed shacks, in the style of the first one-piece shack (build_shack.py).

Run: blender --background --factory-startup --python shacks.py
Studs, z up, front faces -Y. Every carry piece is its own closed mesh: planed boards with cut-in
grain on both faces, folded tin and iron nails, all coloured from one small palette image.
Writes export/Shacks.glb (meshes), export/Shacks.json (what each piece is) and Shacks.blend.
"""
import bpy, bmesh, json, math, random, sys
from mathutils import Matrix, Vector
from pathlib import Path

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parent
WOODS = [('915331','A7653B'),('713F29','824C31'),('AA6235','BD733F'),
         ('854829','975633'),('B06B3E','C47E47'),('794830','895337')]
TRIM, DARK, POST, BASE = 'C17A40', '613822', 'A86032', '56453D'
BEAM, BATTEN, IRON = '91502B', 'AB6335', '837976'
RUST = ['AD4325','C9522B','B64825','D46031']
TIN = ['837F89','A29DA7','908D99','AEAAB4']
SLOPE = .75

pieces, palette = [], {}
where = None
rng = random.Random(42)

def section(level, name, stage):
    global where
    where = (level, name, stage)

class piece:
    """`with piece('Board'):` collects everything drawn inside into one carry piece."""
    def __init__(self, kind, material='Wood', color=None):
        self.kind, self.material, self.color = kind, material, color
        self.solid, self.flat = ([],[],[]), ([],[],[])
    def __enter__(self):
        global current
        current = self
        self.where = where
        pieces.append(self)
        return self
    def __exit__(self, *_): pass

def add(group, points, faces, colors):
    vs, fs, ids = group
    start = len(vs)
    vs.extend(Vector(p) for p in points)
    for i, face in enumerate(faces):
        fs.append([start+j for j in face])
        color = colors if isinstance(colors, str) else colors[i]
        if current.color is None: current.color = color
        ids.append(palette.setdefault(color, len(palette)))

def box(pos, size, color, axis='Z', angle=0):
    m = Matrix.Rotation(angle, 3, axis)
    vs = [Vector(pos)+m@Vector((x*size[0]/2,y*size[1]/2,z*size[2]/2))
          for z in (-1,1) for y in (-1,1) for x in (-1,1)]
    add(current.solid, vs, [(0,2,3,1),(4,5,7,6),(0,1,5,4),(1,3,7,5),(3,2,6,7),(2,0,4,6)], color)

def nail(pos, axis='Y', r=.143, deep=.065):
    pts = []
    for d in (-deep, deep):
        for k in range(8):
            u, v = r*math.cos(k*math.pi/4), r*math.sin(k*math.pi/4)
            pts.append(Vector(pos)+Vector((d,u,v) if axis=='X' else (u,d,v)))
    faces = [list(range(8)), list(range(8,16))]+[[k,(k+1)%8,(k+1)%8+8,k+8] for k in range(8)]
    add(current.flat, pts, faces, IRON)

def grain(place, width, length, out, color):
    """Two tapered inlays. place(u, t) is a point on the face, out is the way it faces."""
    if length < 1.4: return
    flip = rng.choice([-1,1])
    for end in (1,-1):
        run = length*rng.uniform(.48,.89)
        shape = [(-.36,0),(-.33,.36),(-.12,.68),(.08,1),(-.03,.59),(-.19,.31),(-.08,0)]
        pts = [place(flip*end*u*width, end*(-length/2+.09+t*run)) for u,t in shape]
        normal = Vector()
        for a, b in zip(pts, pts[1:]+pts[:1]): normal += a.cross(b)
        face = list(range(len(pts)))
        if normal.dot(out) < 0: face.reverse()
        add(current.flat, pts, [face], color)

def lumber(kind, pos, size, wood, axis='Z', angle=0, faces=('Z',)):
    """A board lying in a floor or roof: long side along Y, grain on top and underneath."""
    with piece(kind):
        box(pos, size, wood[0], axis, angle)
        m = Matrix.Rotation(angle, 3, axis)
        for s in (1,-1):
            grain(lambda u,t: Vector(pos)+m@Vector((u,t,s*(size[2]/2+.004))),
                  size[0], size[1], m@Vector((0,0,s)), wood[1])

def board(a, b, low, tops, plane, side, wood, kind='Siding'):
    """Upright wall board from a to b. tops: outline of the top edge as (u, z), from a to b."""
    pt = (lambda u,d,z: Vector((d,u,z))) if side else (lambda u,d,z: Vector((u,d,z)))
    a, b = a+.009, b-.009
    line = [(a,low)]+[(min(max(u,a),b),z) for u,z in tops]+[(b,low)]
    n = len(line)
    vs = [pt(u,plane+d,z) for d in (-.22,.22) for u,z in line]
    faces = [list(range(n)), list(range(2*n-1,n-1,-1))]+[[i,(i+1)%n,(i+1)%n+n,i+n] for i in range(n)]
    with piece(kind):
        add(current.solid, vs, faces, wood[0])
        high = min(z for _,z in tops)
        for s in (1,-1):
            grain(lambda u,t: pt((a+b)/2+u, plane+s*.224, (low+high)/2+t), b-a, high-low, pt(0,s,0), wood[1])

def wall(a, b, low, top, plane, side=False, width=1.55):
    """top(u) gives the height of the wall at u. Splits a..b into broad boards."""
    n = max(1, round((b-a)/width))
    for i in range(n):
        u, v = a+(b-a)*i/n, a+(b-a)*(i+1)/n
        wood = WOODS[(i*5+int(a*3)+round(plane))%len(WOODS)]
        yield u, v, wood
        tops = [(u,top(u+.009)),(v,top(v-.009))]
        if u < -.01 and v > .01: tops.insert(1, (0,top(0)))
        board(u, v, low, tops, plane, side, wood)

def build(gen):
    for _ in gen: pass

def sheet(s, a, b, start, end, colors, lift, height, kind='Sheet'):
    """Folded tin on one side of the roof. height(y) is the roof line."""
    n = max(2, round((b-a)/.94))
    with piece(kind, 'Metal', colors[1]):
        tops, faces, ids = [], [], []
        for i in range(n*2+1):
            for j in (start, end):
                tops.append(Vector((a+i*(b-a)/(2*n), s*j, height(j)+.31+lift+(i%2)*.145)))
        count = len(tops)
        vs = tops+[p-Vector((0,0,.105)) for p in tops]
        def quad(q, c):
            faces.append(q); ids.append(c)
        for i in range(1, n*2+1):
            k, c = i*2, colors[(i-1)%4]
            quad([k-2,k,k+1,k-1], c)
            quad([count+j for j in (k-1,k+1,k,k-2)], c)
            quad([k,k-2,count+k-2,count+k], c)
            quad([k-1,k+1,count+k+1,count+k-1], c)
        quad([0,1,count+1,count], colors[0])
        e = count-2
        quad([e+1,e,count+e,count+e+1], colors[0])
        if s < 0: faces = [f[::-1] for f in faces]
        add(current.flat, vs, faces, ids)

def floor(level, w, d, count):
    """Planks on a dark footing, with the sill timber showing round the outside."""
    each = w/count
    for i in range(count):
        section(level, 'Floor' if level==1 else 'FloorLeft' if i<count/2 else 'FloorRight', 1)
        x, wood = (i+.5)*each-w/2, WOODS[i%6]
        with piece('Plank', color=wood[0]):
            box((x,0,.32), (each,d,.64), BASE)
            box((x,0,1.03), (each-.01,d-.9,.34), wood[0])
            box((x,0,.72), (each-.01,d-.9,.3), DARK)
            for t in (-1,1): box((x,t*(d/2-.3),.92), (each,.55,.57), DARK)
            if i in (0,count-1):
                box(((w/2-.33)*(-1 if i==0 else 1),0,.93), (.6,d-.5,.58), DARK)
            grain(lambda u,t: Vector((x+u,t,1.204)), each, d-1.2, Vector((0,0,1)), wood[1])

def opening(x, half, low, high, front, tilt=0, slat=False):
    """Window trim: two jambs, a sill and a lintel."""
    y = front-.32
    for t in (-1,1):
        with piece('Jamb'): box((x+t*(half+.29),y,(low+high)/2), (.6,.59,high-low+.5), 'AB6232')
    for z, angle in ((low-.29,.013),(high+.28,tilt)):
        with piece('Trim'):
            box((x,y-.19,z), (2*half+1.39,.66,.67), TRIM, 'Y', angle)
            for t in (-1,1): nail((x+t*(half+.18),y-.54,z-t*(half+.18)*angle))
    if slat:
        with piece('Brace'): box((x-.1,front+.03,(low+high)/2-.35), (.49,.34,2*half+.98), '98552B', 'Y', -.76)

def door(x, half, high, front, steps):
    for t in (-1,1):
        with piece('Jamb'):
            box((x+t*(half+.34),front-.33,(high+1.2)/2), (.7,.68,high-1.0), 'B26934')
    with piece('Header'):
        box((x,front-.51,high+.22), (2*half+1.72,.76,.74), TRIM)
        for t in (-1,1): nail((x+t*(half+.31),front-.92,high+.22))
    for i in range(steps):
        y = front-.80-i*1.23
        with piece('Step', color='CE8342'):
            box((x,y,1.01-i*.6), (2*half+1.1,1.32,.38), 'CE8342')
            for t in (-1,1):
                box((x+t*(half-.04),y,.41-i*.30), (.49,1.12,.82-i*.6), DARK)
                nail((x+t*(half+.11),y-.69,1.01-i*.6), r=.103)

def shack1():
    """Makeshift: all wood, one roof sloping to the back."""
    w = d = 11
    X, Y = 5.24, 5.24            # corner posts
    PX, PY = 5.2, 5.2            # middle of the walls
    pitch, h = .18, 9
    top = lambda y: h-pitch*y    # roof line
    floor(1, w, d, 6)
    front = -PY
    section(1, 'Frame', 2)
    for s in (-1,1):
        for t in (-1,1):
            with piece('Post'): box((s*X,t*Y,(1.1+top(t*Y)-.5)/2), (.83,.83,top(t*Y)-.5-1.1), POST)
        with piece('Post'): box((-.35,s*(PY-.53),(1.1+top(s*PY)-.5)/2), (.6,.6,top(s*PY)-1.6), BATTEN)
        with piece('Plate', color=BEAM):
            box((0,s*(PY+.02),top(s*PY)-.29), (w-.1,.62,.58), BEAM)
            for x in (-4.9,4.9): nail((x,s*(PY+.36),top(s*PY)-.29))
    for s in (-1,1):
        with piece('Beam', color=TRIM):
            box((s*(PX+.2),0,h-.32), (.62,d-1.1,.6), TRIM, 'X', -math.atan(pitch))
        with piece('Rail'): box((s*(PX-.22-.18),0,4.6), (.35,2*Y-.7,.5), BATTEN)
    with piece('Rail'): box((-2.75,front+.4,3.2), (4.2,.35,.5), BATTEN)

    section(1, 'CornerA', 3)
    build(wall(-4.83,-3.85,1.12,lambda u: top(front)-.02,front))
    build(wall(-1.45,.65,1.12,lambda u: top(front)-.02,front,width=2.2))
    build(wall(-3.85,-1.45,1.12,lambda u: 4.35,front))
    build(wall(-3.85,-1.45,7.05,lambda u: top(front)-.02,front))
    build(wall(.65,4.15,8.05,lambda u: top(front)-.02,front))
    opening(-2.65,1.2,4.35,7.05,front,-.02)
    door(2.4,1.75,8.05,front,0)
    build(wall(-4.83,4.83,1.12,lambda u: top(u)-.05,-PX,True))
    section(1, 'CornerB', 3)
    build(wall(4.15,4.83,1.12,lambda u: top(front)-.02,front))
    build(wall(-4.83,4.83,1.12,lambda u: top(PY)-.02,PY))
    build(wall(-4.83,4.83,1.12,lambda u: top(u)-.05,PX,True))
    for s in (-1,1):
        section(1, 'CornerA' if s<0 else 'CornerB', 3)
        with piece('Brace'):
            box((s*(PX+.4),0,4.9), (.34,11.0,.62), TRIM, 'X', .52)
            for t in (-1,1): nail((s*(PX+.6),t*4.45,4.9+t*2.55), 'X')
    section(1, 'Roof', 4)
    angle = -math.atan(pitch)
    for i in range(8):
        ragged = [.1,.42,0,.3,.16,.5,.05,.34][i]
        lumber('RoofBoard', ((i-3.5)*1.5,-.1-ragged/2,h+.15+.018+ragged*.09+(i%2)*.05), (1.49,11.35+ragged,.4), WOODS[(i*5+2)%6], 'X', angle)
    with piece('Batten', color=TRIM):
        box((0,-3.4,top(-3.4)+.6), (11.85,.6,.42), TRIM, 'X', angle)
        for x in (-5.2,-2.2,2.3,5.2): nail((x,-3.75,top(-3.7)+.61))

def gabled(level):
    """Levels 2 and 3. Level 3 is the first shack, taken apart."""
    w, d = ((18,12),(22,14))[level-2]
    X, Y, PX, PY = w/2-.23, d/2-.16, w/2-.26, d/2-.19
    front = -PY
    windows, half = (((-5.95,-1.35),1.5),((-7,-1),2))[level-2]
    dx, dhalf = ((4.15,1.85),(5,2))[level-2]
    seam = 0 if level==2 else 1.6
    peak = 10.53+SLOPE*(Y-.01)
    reach = Y+1.2                       # how far the eaves come out
    mid = reach/2
    line = lambda y: peak-abs(y)*SLOPE  # roof line
    pitch = math.atan(SLOPE)
    end = w/2+.34                       # middle of the gable trim, tight against the wall
    inner_end = w/2+.15                 # battens run into the trim
    floor(level, w+.4, d+.4, 12)

    section(level, 'Frame', 2)
    inner = [(windows[0]+windows[1])/2, dx-dhalf-.55]
    for s in (-1,1):
        for t in (-1,1):
            with piece('Post'): box((s*X,t*Y,5.64), (.83,.87,9.1), POST)
        for x in inner:
            with piece('Post'): box((x,s*(PY-.525),5.53), (.6,.6,8.9), BATTEN)
        with piece('Plate', color=BEAM):
            box((0,s*(PY+.02),10.23), (w+.36,.62,.6), BEAM)
            for x in (-X,-w*.18,w*.13,X): nail((x,s*(PY+.38),10.2))
    kings = (-1,1) if level==2 else (-1,0,1)
    for s in kings:
        with piece('Post'): box((s*(PX-2.6),0,(1.1+peak-1.22)/2), (.6,.6,peak-2.32), BATTEN)
    with piece('Ridge'): box((0,0,peak-.96), (2*PX-.46,.5,.55), DARK)
    for s in (-1,1):
        with piece('Beam', color=TRIM):
            box((s*(PX+.24),0,10.33), (.7,d-.32,.72), TRIM)
            for y in (-(Y-.89),Y-.89): nail((s*(PX+.62),y,10.24), 'X')
        with piece('Rail'): box((s*(PX-.4),0,4.6), (.35,2*Y-.8,.5), BATTEN)
    for a, b in ((-X+.4,inner[0]-.3),(inner[0]+.3,inner[1]-.3)):
        with piece('Rail'): box(((a+b)/2,front+.4,3.2), (b-a,.35,.5), BATTEN)

    edge = X-.32
    flat = lambda u: 10.25
    def side(x): return ('Front' if level==2 else 'FrontLeft' if x<seam else 'FrontRight')
    solid, last = [], -edge
    for x in windows:
        solid.append((last,x-half)); last = x+half
    solid += [(last,dx-dhalf),(dx+dhalf,edge)]
    for a, b in solid:
        section(level, side((a+b)/2), 3)
        build(wall(a,b,1.12,flat,front))
    for i, x in enumerate(windows):
        section(level, side(x), 3)
        build(wall(x-half,x+half,1.12,lambda u: 4.56,front))
        build(wall(x-half,x+half,8.22,flat,front))
        opening(x,half,4.56,8.22,front,(-.031,-.012)[i],i==0)
    section(level, side(dx), 3)
    build(wall(dx-dhalf,dx+dhalf,8.85,flat,front))
    door(dx,dhalf,8.85,front,1 if level==2 else 2)
    if level==2:
        section(2, 'Back', 3)
        build(wall(-edge,edge,1.12,flat,PY))
    else:
        for a, b, name in ((-edge,0,'BackLeft'),(0,edge,'BackRight')):
            section(3, name, 3)
            build(wall(a,b,1.12,flat,PY))
    # Gable ends: boards run from the floor to the roof line, with a small loft window.
    for s in (-1,1):
        section(level, 'Left' if s<0 else 'Right', 3)
        a, n = Y-.4, 9 if level==3 else 7
        for i in range(n):
            u, v = -a+2*a*i/n, -a+2*a*(i+1)/n
            wood = WOODS[(i*5+(3 if s>0 else 1))%6]
            top = lambda q: line(q)-.02
            if i == n//2:
                low, high = peak-4.13, peak-2.28
                board(u,v,1.12,[(u,low),(v,low)],s*PX,True,wood)
                board(u,v,high,[(u,top(u)),(0,top(0)),(v,top(v))],s*PX,True,wood)
            else:
                board(u,v,1.12,[(u,top(u)),(v,top(v))],s*PX,True,wood)
        with piece('Trim', color=TRIM):
            z = peak-3.2
            for t in (-1,1):
                box((s*(PX+.28),t*.95,z), (.5,.44,2.43), 'B46832')
                box((s*(PX+.31),0,z+t*1.1), (.57,2.37,.42), TRIM)
                for k in (-1,1): nail((s*(PX+.62),t*.94,z+k*1.1), 'X', .10)
        if level==2:
            with piece('Brace', color=TRIM):
                box((s*(PX+.4),0,5.5), (.34,12.1,.62), TRIM, 'X', .66)
                for t in (-1,1): nail((s*(PX+.6),t*4.4,5.5+t*3.42), 'X')

    def roof(s, x): return ('RoofFront' if s<0 else 'RoofBack')+('' if level==2 else 'Left' if x<0 else 'Right')
    long = reach*1.25
    spots = [-w/2+.45,0,w/2-.45] if level==2 else [-10.65,-6.5,-2.4,2.1,6.6,10.65]
    rows = [.36,mid+.1,reach-.17] if level==2 else [.36,2.9,5.5,7.87]
    spans = [(-inner_end,inner_end)] if level==2 else [(-inner_end,0),(0,inner_end)]
    for s in (-1,1):
        for x in spots:
            section(level, roof(s,x), 4)
            with piece('Rafter'): box((x,s*mid,line(mid)-.54), (.49,long,.57), DARK, 'X', -s*pitch)
        for y in rows:
            for a, b in spans:
                section(level, roof(s,(a+b)/2), 4)
                drop = .155 if y==rows[0] else .055     # the top one rests on the ridge beam
                with piece('Batten'): box(((a+b)/2,s*y,line(y)-drop), (b-a,.46,.36), BATTEN, 'X', -s*pitch)
        for t in (-1,1):
            section(level, roof(s,t), 4)
            with piece('Fascia', color=TRIM):
                m = mid+.03
                box((t*end,s*m,line(m)), (.78,long+.45,.81), TRIM, 'X', -s*pitch)
                for y in (1.1,reach-.6): nail((t*(end+.4),s*y,line(y)-.035), 'X', deep=.05)
                if s<0:
                    box((t*(end+.33),0,peak+.02), (.23,.94,.94), TRIM, 'X', math.pi/4)
    k = end/11.5
    if level==3:
        # The last number lifts a sheet. -.1 presses it onto the battens; overlaps sit just above.
        tin = [(-1,-11.12,-7,0,8.23,TIN,-.1),(-1,-7.15,-3.58,0,8.11,RUST,.01),(-1,-3.73,.46,3,8.39,TIN,-.1),
               (-1,-3.83,2.23,0,6.39,RUST,.05),(-1,6.52,11.12,0,8.29,TIN,-.1),(-1,-11.12,-8.13,.36,5.4,TIN,.05),
               (1,-11.12,-7,0,8.3,RUST,-.1),(1,-7.16,-2,0,8.2,TIN,.01),(1,-2.17,4,0,8.35,TIN,-.1),
               (1,3.82,9,0,8.15,RUST,-.01),(1,8.76,11.12,0,8.3,TIN,-.1),(1,-3,3,0,3.6,RUST,.16)]
        # The caps sit down over the top battens and the ends of the tin.
        caps = [(-8.5,6.4,.16,TRIM),(-1.5,7.63,.3,'AF4523'),(4.5,4.38,.15,'95542C'),(9.05,4.9,.13,TRIM)]
    else:
        tin = [(-1,-9.1,-6.35,0,4.1,RUST,-.1),(-1,6.7,9.1,3.3,7.2,TIN,-.1),
               (1,-9.1,-5.6,2.6,7.3,TIN,-.1),(1,5.4,9.1,0,4.3,RUST,-.1)]
        caps = [(-6.0,6.6,.165,TRIM),(1.0,7.6,.12,'95542C'),(7.0,4.8,.165,TRIM)]
        for s, x, y, long2, i in ((-1,-8.45,5.5,3.2,0),(-1,-7.05,5.3,3.7,2),(-1,8.4,1.6,3.1,1),
                                  (1,-8.4,1.25,2.6,3),(1,8.35,5.75,3.0,4),(1,6.95,5.6,3.4,5)):
            section(2, roof(s,x), 4)
            lumber('Scrap', (x,s*y,line(y)+.33), (1.32,long2,.3), WOODS[i], 'X', -s*pitch)
    for s, a, b, i, j, colors, lift in tin:
        section(level, roof(s,(a+b)/2), 4)
        sheet(s, a, b, i, j, colors, lift, line)
    for x, wide, z, color in caps:
        section(level, roof(-1,x), 4)
        with piece('Cap', color=color):
            box((x,0,peak+z), (wide,1.12,.64), color)
            for t in (-1,1): nail((x+t*(wide/2-.42),-.585,peak+z), r=.115)

shack1()
gabled(2)
gabled(3)

# ---------------------------------------------------------------- meshes
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
assert len(palette) <= 64
image = bpy.data.images.new('Shack paint', width=128, height=128, alpha=False)
codes = list(palette)+['FFFFFF']*(64-len(palette))
image.pixels[:] = [v for y in range(128) for x in range(128)
                   for v in [int(codes[y//16*8+x//16][k:k+2],16)/255 for k in (0,2,4)]+[1]]
image.pack()
paint = bpy.data.materials.new('Shack paint')
paint.use_nodes = True
tree = paint.node_tree
node = tree.nodes.new('ShaderNodeTexImage')
node.image = image
shader = tree.nodes['Principled BSDF']
tree.links.new(node.outputs['Color'], shader.inputs['Base Color'])
shader.inputs['Roughness'].default_value = .83

def to_object(name, group, bevel):
    vs, fs, ids = group
    data = bpy.data.meshes.new(name)
    data.from_pydata(vs, [], fs)
    uv = data.uv_layers.new(name='UVMap')
    for face, i in zip(data.polygons, ids):
        for loop in face.loop_indices: uv.data[loop].uv = ((i%8+.5)/8, (i//8+.5)/8)
    data.materials.append(paint)
    obj = bpy.data.objects.new(name, data)
    scene.collection.objects.link(obj)
    if bevel:
        bm = bmesh.new(); bm.from_mesh(data)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(data); bm.free()
        mod = obj.modifiers.new('Planed edges', 'BEVEL')
        mod.width, mod.segments, mod.harden_normals = .064, 1, True
        obj.modifiers.new('Face normals', 'WEIGHTED_NORMAL')
        fresh = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        obj.modifiers.clear()
        obj.data = fresh
    return obj

items, counts, triangles = [], {}, 0
axes = Matrix(((1,0,0),(0,0,1),(0,-1,0)))   # Blender to glTF
for part in pieces:
    level, sect, stage = part.where
    counts[level,sect] = index = counts.get((level,sect),0)+1
    name = f'S{level}_{sect}_{index:02}_{part.kind}'
    objects = []
    if part.solid[0]: objects.append(to_object(name, part.solid, True))
    if part.flat[0]: objects.append(to_object(name+'_detail', part.flat, False))
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects: obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    if len(objects) > 1: bpy.ops.object.join()
    obj = objects[0]
    obj.name = obj.data.name = name
    pts = [v.co for v in obj.data.vertices]
    lo, hi = (Vector([f(p[i] for p in pts) for i in range(3)]) for f in (min,max))
    center = (lo+hi)/2
    obj.data.transform(Matrix.Translation(-center))
    obj.location = center+Vector(((level-2)*34,0,0))
    obj['Kind'], obj['Section'], obj['Level'], obj['Stage'] = part.kind, sect, level, stage
    obj.data.calc_loop_triangles()
    triangles += len(obj.data.loop_triangles)
    items.append(dict(name=name, level=level, section=sect, stage=stage, material=part.material, kind=part.kind,
                      color=part.color, center=[round(v,5) for v in axes@center],
                      size=[round(abs(v),5) for v in axes@(hi-lo)]))
(ROOT/'export/Shacks.json').write_text(json.dumps(items, indent=1)+'\n')
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=str(ROOT/'export/Shacks.glb'), export_format='GLB', use_selection=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'Shacks.blend'))
for level in (1,2,3):
    mine = [i for i in items if i['level']==level]
    lo = [min(i['center'][k]-i['size'][k]/2 for i in mine) for k in range(3)]
    hi = [max(i['center'][k]+i['size'][k]/2 for i in mine) for k in range(3)]
    print('LEVEL', level, len(mine), 'pieces', [round(b-a,2) for a,b in zip(lo,hi)], {s:n for (l,s),n in counts.items() if l==level})
print('TRIANGLES', triangles, 'COLORS', len(palette))
