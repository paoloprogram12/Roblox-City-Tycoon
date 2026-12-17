"""Build reusable, centered worksite meshes in studs. Run with Blender -b -P."""
import bpy, bmesh, json
from math import sin, cos, pi
from mathutils import Matrix, Vector
from pathlib import Path

root = Path(__file__).resolve().parent
out = root/'export'
bpy.ops.wm.read_factory_settings(use_empty=True)
palette, sizes = {}, {}
orange, gold, yellow = 'FC681D','FFB609','FFDF23'
iron, edge, steel, silver = '302A32','514950','8E8C99','CAC8CE'
wood, honey, dark, grain = 'BC6730','E99443','743A21','F5AE56'
black = '201E23'

def start():
    global bm
    bm = bmesh.new()

def paint(face, color):
    face.material_index = palette.setdefault(color,len(palette))

def box(p,s,c,angle=0,axis='X',bevel=.03):
    vs=bmesh.ops.create_cube(bm,size=1)['verts']
    rot=Matrix.Rotation(angle,3,axis)
    for v in vs:
        v.co=Vector(p)+rot@(v.co*Vector(s))
        for f in v.link_faces: paint(f,c)
    if bevel:
        edges=set(e for v in vs for e in v.link_edges)
        bmesh.ops.bevel(bm,geom=list(edges),offset=min(bevel,min(s)*.35),segments=1,affect='EDGES')

def bolt(p,r=.102,axis='Y',color=silver):
    rot=Matrix.Rotation(pi/2,3,'X' if axis=='Y' else 'Y')
    for v in bmesh.ops.create_cone(bm,cap_ends=True,segments=8,radius1=r,radius2=r,depth=.09)['verts']:
        v.co=Vector(p)+rot@v.co
        for f in v.link_faces: paint(f,color)

def loft(rows,c):
    # Join closed cross sections with shared edges, leaving no gaps in the tape.
    rings=[[bm.verts.new(x) for x in row] for row in rows]
    paint(bm.faces.new(rings[0][::-1]),c[0])
    for a,b,col in zip(rings,rings[1:],c):
        for j in range(len(a)):
            paint(bm.faces.new([a[j-1],a[j],b[j],b[j-1]]),col)
    paint(bm.faces.new(rings[-1]),c[-1])

def finish(name,location):
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    mesh=bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    low,high=[Vector([op(v.co[i] for v in mesh.vertices) for i in range(3)]) for op in (min,max)]
    mesh.transform(Matrix.Translation(-(low+high)/2))
    size=high-low
    sizes[name]=[round(size[i],5) for i in (0,2,1)]
    obj=bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(obj)
    obj.location=Vector(location)+Vector((0,0,size.z/2))
    uv=mesh.uv_layers.new()
    for f in mesh.polygons:
        n=f.material_index
        for i in f.loop_indices: uv.data[i].uv=((n%8+.5)/8,(n//8+.5)/8)
        f.material_index=0

start()
for z,w,h,c in [(.15,1.14,.3,iron),(.43,.88,.29,edge),(1.45,.48,1.86,orange),
                (1.85,.57,.48,iron),(2.33,.65,.22,gold),(2.49,.52,.13,yellow)]:
    box((0,0,z),(w,w,h),c,bevel=.065)
for s in (-1,1):
    bolt((0,s*.29,1.85),.139)
    bolt((s*.29,0,1.85),.139,'X')
finish('Post',(-10,3,0))

start()
rows=[]
for i in range(33):
    x=-10+20*i/32
    sag=.27*(x*x/100-1)
    tilt=0 if i in (0,32) else .20
    rows.append([(x+tilt*t,y,sag+t*.255) for y,t in [(-.035,-1),(.035,-1),(.035,1),(-.035,1)]])
loft(rows,[black,yellow]*16)
finish('Tape',(0,3,1.34))

start()
box((0,0,.16),(3.54,2.45,.32),dark)
for s in (-1,1):
    for i,c in enumerate([wood,'D27B36',honey]):
        z=.55+.48*i
        box((0,s*1.15,z),(3.5,.19,.465),c)
        box((s*1.665,0,z),(.19,2.18,.465),c)
        for j in (-1,1):
            box((j*.72,s*1.249,z+j*.08),(.95,.011,.042),grain if j==1 else 'AD592B',j*.045,'Y',0)
    for t in (-1,1):
        box((s*1.58,t*1.09,.94),(.49,.48,1.84),orange,bevel=.065)
        for z in (.39,1.51):
            bolt((s*1.59,t*1.34,z),.124)
            bolt((s*1.83,t*1.09,z),.124,'X')
        box((s*.53,t*1.31,1.21),(.28,.2,.44),edge)
        bolt((s*.53,t*1.418,1.28),.073)
        box((s*.53,t*1.456,1.04),(.15,.22,.48),iron)
    box((0,s*1.47,.86),(1.19,.23,.18),iron)
    box((0,s*1.15,1.79),(2.72,.22,.11),grain)
for i,c in enumerate([honey,'A35124',grain,wood]):
    x=-1.28+i*.39
    h=[2.7,2.96,2.86,2.56][i]
    box((x,.1,h/2+.22),(.36,1.65,h),c,.1,'Y')
    box((x+.055,-.731,h*.72+.22),(.045,.014,h*.52),dark,.1,'Y',0)
for i in range(4):
    x=.47+.24*i
    box((x,.55,1.65),(.15,.91,2.82),steel if i%2 else silver,.14,'Y')
    box((x+.07,.08,2.24),(.075,.11,1.61),'A6A6B6',.14,'Y')
for i in range(2):
    box((.39+.58*i,-.52,1.25-i*.16),(.56,.91,2.12-i*.32),'9994A1',bevel=.06)
finish('Crate',(-2,0,0))

start()
for s in (-1,1):
    for t in (-1,1):
        box((s*1.35,t*.83,1.18),(.32,.32,2.37),wood,t*.12)
        box((s*1.35,t*.957,.145),(.37,.39,.29),iron)
        bolt((s*1.35,t*.91,2.12))
    box((s*1.35,0,.84),(.26,2.07,.25),honey)
    box((0,s*.69,2.12),(3.35,.24,.37),dark)
box((0,0,.85),(2.7,.22,.25),dark)
for j in range(4):
    box((0,(j-1.5)*.627,2.45),(3.78,.62,.3),[honey,'ED9D4D','D77D36',honey][j])
    box((.18*(-1)**j,(j-1.5)*.627+.14,2.601),(2.75,.036,.01),grain,.024,'Z',0)
# Folded blue building plan, white floor plan lines and a carpenter's pencil.
box((.81,.1,2.626),(1.68,1.66,.035),'2377AC',bevel=.01)
for s in (-1,1):
    box((.81,.1+s*.62,2.65),(1.32,.03,.012),'D3F8FF',bevel=0)
    box((.81+s*.65,.1,2.65),(.03,1.25,.012),'D3F8FF',bevel=0)
    box((.82,.1+s*.43,2.65),(.036,.38,.012),'D3F8FF',bevel=0)
box((1.14,.18,2.65),(.65,.03,.012),'D3F8FF',bevel=0)
box((.87,-.926,2.66),(1.18,.105,.105),gold,.115,'Z')
box((.25,-.997,2.66),(.15,.11,.11),'EC5141',.115,'Z')
box((1.51,-.85,2.66),(.13,.068,.068),black,.115,'Z')
finish('Worktable',(2,0,0))

start()
def ring(z,w,d,shift=0):
    return [(w*cos(i*pi/10),shift+d*sin(i*pi/10),z) for i in range(20)]
loft([ring(0,.89,1.065,-.155),ring(.064,.96,1.13,-.155),
      ring(.16,.96,1.13,-.155),ring(.208,.89,1.05,-.155)],['D78708',gold,yellow])
loft([ring(z,w,w*1.07) for z,w in [(.14,.86),(.38,.84),(.63,.756),(.83,.605),
     (.98,.398),(1.045,.19)]],[gold,'FFBD0D','FFC914','FFD22A','FFDC39'])
for x in (-.43,0,.43):
    rows=[]
    for i in range(13):
        a=pi*i/12
        r=.884 if not x else .75
        w=.136 if not x else .054
        rows.append([(x+j*w,-(r+t)*1.067*cos(a),.205+(r+t)*sin(a))
                     for j,t in [(-1,-.085),(1,-.085),(1,.035),(-1,.035)]])
    loft(rows,[yellow]*12)
for s in (-1,1):
    box((s*.833,0,.307),(.094,.39,.206),gold)
    for y in (-.11,0,.11): box((s*.886,y,.31),(.021,.053,.104),'C07B11',bevel=.005)
finish('HardHat',(1.1,0,2.61))

assert len(palette)<=64
img=bpy.data.images.new('Worksite colors',width=256,height=256,alpha=False)
codes=list(palette)+['FFFFFF']*(64-len(palette))
colors=[[int(c[i:i+2],16)/255 for i in (0,2,4)]+[1] for c in codes]
img.pixels[:]=[v for y in range(256) for x in range(256) for v in colors[y//32*8+x//32]]
img.pack()
mat=bpy.data.materials.new('Worksite')
mat.use_nodes=True
tree=mat.node_tree
tex=tree.nodes.new('ShaderNodeTexImage')
tex.image=img
tree.links.new(tex.outputs['Color'],tree.nodes.get('Principled BSDF').inputs['Base Color'])
for ob in bpy.context.scene.objects: ob.data.materials.append(mat)
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            space=area.spaces.active
            space.shading.color_type='TEXTURE'
            space.overlay.show_overlays=False
            space.region_3d.view_distance=13
            space.region_3d.view_location=(0,0,1.5)
            space.region_3d.view_rotation=Vector((-4,12,-6)).to_track_quat('-Z','Y')
            space.region_3d.view_perspective='ORTHO'
bpy.ops.export_scene.gltf(filepath=str(out/'Worksite.glb'),export_format='GLB')
(out/'Worksite.json').write_text(json.dumps(sizes,indent=2)+'\n')
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(root/'Worksite.blend'))
