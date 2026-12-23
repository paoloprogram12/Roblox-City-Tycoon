"""Build the tutorial shop. blender --background --factory-startup --python blender/vendor_stand.py"""
import bpy, bmesh, json, math, itertools
import numpy as np
from pathlib import Path
from mathutils import Vector, Matrix

root = Path(__file__).resolve().parent
out = root/'export'
out.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rng = np.random.default_rng(137)
atlas = np.zeros((1024,1024,4),np.float32)
atlas[:,:,3] = 1
tiles = {}


def rgb(code):
    return np.array(list(bytes.fromhex(code)))/255


def tile(name,x,y,w,h,code):
    global surface,U,V
    tiles[name]=(x+3,y+3,w-6,h-6)
    surface = atlas[y:y+h,x:x+w,:3]
    surface[:] = rgb(code)
    V,U = np.mgrid[0:h,0:w]
    U,V = (U-3)/(w-6),(V-3)/(h-6)


def paint(mask,code):
    surface[mask] = rgb(code)


def ellipse(x,y,w,h,code):
    paint(((U-x)/w)**2+((V-y)/h)**2<=1,code)


def grain(amount=1):
    phase = rng.random()*6
    wave = V + .035*np.sin(8*U+phase+3*V) + .025*np.sin(13*U-4*V)
    noise = np.sin(32*wave+phase)+.44*np.sin(103*wave+U*9)
    surface[:] *= 1+amount*(noise*.035+rng.normal(0,.012,U.shape))[:,:,None]
    for k in range(12):
        x,y = rng.uniform(-.1,1.1),rng.uniform(.04,.96)
        length = rng.uniform(.08,.39)
        d = ((U-x)/length)**2 + ((wave-y)/rng.uniform(.009,.039))**2
        surface[d<1] *= 1+amount*rng.choice([-.09,.078])
    if amount==1:
        x,y=rng.uniform(.21,.77),rng.uniform(.27,.72)
        d=((U-x)/.039)**2+((wave-y)/.069)**2
        surface[(d<2.1)&(d>1.5)] *= .88
        surface[d<.65] *= .78


# All painted details are baked into a single padded sRGB atlas.
for i,c in enumerate(['A76134','8D4D2C','B86C37','97502A','D88941','B66933','C7793C','9A5029',
                      'B46730','A5562C','C47138','E49540','CD5141','FFE1A4','BF4435','F3CE93']):
    tile(i,512*(i%2),64*(i//2),512,64,c)
    grain(.53 if i>=12 else 1)

tile('sign',0,512,512,256,'66331F')
paint((abs(U-.5)<.481)&(abs(V-.5)<.463),'854627')
grain()
# Hammer in local coordinates, angled like the toolbox icon.
X,Y = (U-.5)*2.1,V-.5
for off,outline in [(.027,True),(0,False)]:
    u,v = X*.819-(Y+off)*.574,X*.574+(Y+off)*.819
    def box(x,y,w,h,r,code):
        a,b=np.maximum(abs(u-x)-w/2+r,0),np.maximum(abs(v-y)-h/2+r,0)
        paint(a*a+b*b<=r*r,code)
    box(0,-.092,.172,.595,.04,'402215' if outline else 'F19A34')
    if not outline: box(-.042,-.10,.042,.491,.017,'FFC561')
    box(0,.20,.623,.234,.043,'39251F' if outline else '9E97A3')
    for side in (-1,1):
        box(.244*side,.156,.137,.258,.035,'39251F' if outline else 'BFB9C2')
    if not outline:
        box(0,.239,.618,.138,.032,'E4DFE2')
        box(0,.282,.535,.037,.015,'FFF9EC')

tile('crate',512,512,256,256,'854825')
for i,c in enumerate(['A25D2E','BB703B','93522C','B46735']):
    paint((U>i/4+.008)&(U<(i+1)/4-.008),c)
grain()
edge=np.minimum(.5-abs(U-.5),.5-abs(V-.5))
paint((abs(U-V)<.122)|(edge<.16),'62351F')
paint(abs(U-V)<.096,'D0813E')
paint(edge<.145,'CA7636')
paint((edge>.115)&(edge<.13),'F8AB56')
tile('light',768,512,256,256,'FFB02A')
surface[:]+=np.maximum(0,1-((U-.5)*1.9)**2-((V-.51)*1.82)**2)[:,:,None]*np.array([0,.28,.45])
paint((abs(U-.5)>.419)|(abs(V-.5)>.44),'70401F')
for i,c in enumerate(['99552E','804528','703B23','3C2A22','744633','AE6935','726979','A59BA3',
                      'DFD5CF','574E57','393038','C6B6AE','837976','AB5F32','BC753F','DB944C']):
    tile('c'+str(i),i*64,768,64,256,c)
    if i in [0,1,2,13,14,15]: grain(.67)
IRON='c12'  # the shacks' nail colour
image = bpy.data.images.new('VendorStand',width=1024,height=1024,alpha=False)
image.pixels.foreach_set(atlas.clip(0,1).ravel())
image.filepath_raw = str(out/'VendorStand.png')
image.file_format = 'PNG'
image.save()
image.pack()
mat = bpy.data.materials.new('VendorStand')
mat.use_nodes=True
nodes=mat.node_tree.nodes
tex=nodes.new('ShaderNodeTexImage')
tex.image=image
shader=nodes.get('Principled BSDF')
shader.inputs['Roughness'].default_value=.79
mat.node_tree.links.new(tex.outputs['Color'],shader.inputs['Base Color'])

items,objects=[],[]
groups={}
for group in ['Frame','Counter','Roof','Decor']:
    groups[group]=bpy.data.collections.new(group)
    scene.collection.children.link(groups[group])


def begin():
    global bm,faces,shells
    bm=bmesh.new()
    faces=[]
    shells=[]  # one corner of every nail


def face(v,t,axes=None,bounds=None):
    f=bm.faces.new(v)
    f.material_index=len(faces)
    faces.append((t,axes,bounds))


def ring(points):
    return [bm.verts.new(p) for p in points]


def rect(a,b,w,h,r):
    return [(a+x,b+y) for x,y in [(-w+r,-h),(w-r,-h),(w,-h+r),(w,h-r),
        (w-r,h),(-w+r,h),(-w,h-r),(-w,-h+r)]]


def bridge(a,b,t,axes=None,bounds=None):
    assert len(a)==len(b)
    for i in range(len(a)):
        face([a[i-1],a[i],b[i],b[i-1]],t[i] if isinstance(t,list) else t,axes,bounds)


def nail(pos,axis='Y',r=.143,deep=.065,slope=0):
    """The same iron nail as the shacks (shacks.py): an eight-sided head standing out of the
    wood. It is part of the board's mesh. slope tilts a head lying on the roof."""
    x,y,z=pos
    rows=[]
    for d in (-deep,deep):
        row=[]
        for k in range(8):
            u,v=r*math.cos(k*math.pi/4),r*math.sin(k*math.pi/4)
            row.append({'X':(x+d,y+u,z+v),'Y':(x+u,y+d,z+v),'Z':(x+u,y+v,z+d+v*slope)}[axis])
        rows.append(ring(row))
    shells.append(rows[0][0])
    face(rows[0],IRON)
    bridge(rows[0],rows[1],IRON)
    face(rows[1],IRON)


def finish(group,num,kind,role):
    name=f'V1_{group}_{num:02}_{kind}'
    stage={'Frame':1,'Counter':2,'Roof':3,'Decor':0}[group]
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    assert all(e.is_manifold and e.is_contiguous for e in bm.edges),name
    assert bm.calc_volume(signed=True)>0
    reached=set()
    stack=[next(iter(bm.verts))]+shells
    while stack:
        v=stack.pop()
        if v in reached: continue
        reached.add(v)
        stack.extend(e.other_vert(v) for e in v.link_edges)
    assert len(reached)==len(bm.verts)
    lo,hi=[Vector([op(v.co[k] for v in bm.verts) for k in range(3)]) for op in (min,max)]
    center=(lo+hi)/2
    uv=bm.loops.layers.uv.new()
    for f in bm.faces:
        t,axes,bounds=faces[f.material_index]
        x,y,w,h=tiles[t]
        if axes is None:
            axes=sorted(range(3),key=lambda i:abs(f.normal[i]))[:2]
            axes.sort(key=lambda i:-(hi[i]-lo[i]))
        i,j=axes
        a,b,c,d=bounds or (lo[i],hi[i],lo[j],hi[j])
        for loop in f.loops:
            co=loop.vert.co
            u,v=(co[i]-a)/(b-a),(co[j]-c)/(d-c)
            loop[uv].uv=((x+w*max(0,min(1,u)))/1024,(y+h*max(0,min(1,v)))/1024)
        f.material_index=0
    mesh=bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.transform(Matrix.Translation(-center))
    mesh.materials.append(mat)
    obj=bpy.data.objects.new(name,mesh)
    groups[group].objects.link(obj)
    obj.location=center
    props=dict(Section=group,Stage=stage,Material='Wood',Kind=kind,Role=role)
    for k,v in props.items(): obj[k]=v
    count=len(mesh.loop_triangles)
    limit=1000 if kind in ['Siding','RoofBoard','Crate'] or name=='V1_Frame_05_Beam' else 500
    assert count<limit,(name,count)
    objects.append(obj)
    items.append(dict(name=name,**{k.lower():v for k,v in props.items()},
                      center=[round(t,5) for t in center],size=[round(t,5) for t in hi-lo],triangles=count))


def box(center,size,t,bevel=.045):
    x,y,z=center
    w,d,h=[s/2 for s in size]
    prev=None
    for level,cut in [(-h,bevel),(-h+bevel,0),(h-bevel,0),(h,bevel)]:
        row=ring([(a,b,z+level) for a,b in rect(x,y,w-cut,d-cut,bevel)])
        if prev: bridge(prev,row,t)
        else: face(row,t)
        prev=row
    face(prev,t)


# Two identical bearing lines. The lower face of the roof is relieved between them.
for n,(x,y) in enumerate(itertools.product((-3.23,3.23),(-2.08,2.08)),1):
    begin()
    box((x,y,3.43),(.68,.68,6.86),[0,3,2,1][n-1],.042)
    finish('Frame',n,'Post','Frame')

for n,y in [(5,-2.08),(6,2.08)]:
    begin()
    prev=None
    rows=[(.37,3.64,.49,.06,'c1'),(.32,3.69,.54,.07,4),
          (-.32,3.69,.54,.07,4),(-.37,3.64,.49,.06,4)]
    if n==5:
        rows.extend([(-.37,1.13,.48,.065,5),(-.74,1.13,.48,.065,'c2'),
                     (-.782,1.09,.44,.045,'c0')])
    for dy,w,h,r,t in rows:
        row=ring([(a,y+dy,b) for a,b in rect(0,7.38,w,h,r)])
        if prev: bridge(prev,row,t)
        else: face(row,5,(0,2))
        prev=row
    face(row,'sign' if n==5 else 6,(0,2),(-1.09,1.09,6.94,7.82) if n==5 else None)
    for x in (-3.1,3.1):
        for s in (-1,1): nail((x,y+s*.37,7.38))
    if n==5:
        for x in (-.94,.94):
            for z in (7.07,7.69): nail((x,y-.782,z),r=.055,deep=.04)
    finish('Frame',n,'Beam','Frame')

begin()
box((0,-2.08,3.00),(5.86,1.70,.4),11,.048)
finish('Counter',1,'Plank','Frame')

# Three boards, each nailed between the front posts and breakable on its own.
for i in range(3):
    begin()
    z=.77+i*.82
    box((0,-2.225,z),(5.86,.372,.82),8+i,.038)
    for x in (-2.6,2.6): nail((x,-2.411,z))
    finish('Counter',2+i,'Siding','Skin')

# Sloping top, front and rear landing pads at z=7.90. One connected
# corrugated perimeter per half, with four painted strips and shallow seams.
SLOPE=(8.985-8.265)/(3.61+3.54)
for half in range(2):
    begin()
    prev=None
    for band in range(4):
        x=-3.92+half*3.92+band*.98
        t=[12,13,14,15][band]
        for dx,c in [(0,.047),(.054,0),(.926,0),(.98,.047)]:
            if band and dx==0: continue
            section=[(-3.68+c,8.13),(-3.635+c,8.22-c),(-3.54+c,8.265-c),
                     (3.61-c,8.985-c),(3.68-c,8.92-c),(3.68-c,8.635+c),
                     (3.60-c,8.57+c),(2.50,8.46+c),(2.44,7.96+c),
                     (2.39,7.90+c), (1.77,7.90+c),(1.70,7.96+c),
                     (1.62,8.37+c),(-1.68,8.04+c),(-1.77,7.90+c),
                     (-2.44,7.90+c),(-3.55+c,7.91+c),(-3.65+c,7.97+c)]
            row=ring([(x+dx,a,b) for a,b in section])
            if prev:
                shades=['c1']*len(row)
                for k in (0,1,2,3,4,5,6,17): shades[k]=t
                bridge(prev,row,shades,(1,0),(-3.68,3.68,x,x+.98))
            else: face(row,t,(1,2))
            prev=row
    face(row,t,(1,2))
    for band in range(4):
        for y in (-2.08,2.08):
            nail((-3.92+half*3.92+(band+.5)*.98,y,8.265+(y+3.54)*SLOPE),'Z',.1,.05,SLOPE)
    finish('Roof',half+1,'RoofBoard','Skin')

# Decor is independent of the building's support graph.
begin()
box((-2.24,-3.06,.59),(1.17,1.18,1.18),'crate',.05)
for a in (-.47,.47):
    for b in (-.47,.47):
        for s in (-1,1):
            nail((-2.24+a,-3.06+s*.59,.59+b),'Y',.045,.025)
            nail((-2.24+s*.585,-3.06+a,.59+b),'X',.045,.025)
finish('Decor',1,'Crate','Decor')


def circle(x,y,z,r,n):
    return ring([(x+r*math.cos(i*math.tau/n),y+r*math.sin(i*math.tau/n),z) for i in range(n)])


begin()
x,y=1.94,-2.10
prev=None
for z,r,t in [(0,.356,6),(.044,.405,7),(.106,.405,6),(.125,.38,7),
              (.64,.478,6),(.657,.512,8),(.742,.512,7),(.776,.475,8),
              (.776,.421,11),(.684,.405,9)]:
    row=circle(x,y,3.2+z,r,12)
    if prev: bridge(prev,row,'c'+str(t))
    else: face(row,'c9')
    prev=row
# Six holes in the bucket's dark top surface lead into the six nail shafts.
middle=bm.verts.new((x,y,3.884))
for i in range(6):
    angle=(2*i+1)*math.tau/12
    a,b=math.cos(angle),math.sin(angle)
    outer=[middle,row[2*i],row[2*i+1],row[(2*i+2)%12]]
    h=[.37,.29,.44,.31,.41,.34][i]
    for j,(height,r,t) in enumerate([(0,.052,10),(h-.072,.052,7),(h-.072,.108,6),
                                     (h-.01,.108,7),(h,.096,8)]):
        n=4
        pts=[]
        for k in range(n):
            theta=angle+math.pi+k*math.tau/n
            pts.append((x+(.25+height*.23)*a+r*math.cos(theta),y+(.25+height*.23)*b+r*math.sin(theta),3.884+height))
        inner=ring(pts)
        if j==0:
            bridge(outer,inner,'c10')
        else: bridge(last,inner,'c'+str(t))
        last=inner
    face(inner,'c8')
finish('Decor',2,'Bucket','Decor')

begin()
x,y=-1.95,-2.09
prev=None
for z,r,t in [(0,.37,3),(.048,.415,4),(.137,.415,3),(.17,.35,5),(.22,.35,4),
              (.86,.35,4),(.9,.409,5),(.98,.409,3),(1.17,.195,4),(1.21,.143,5)]:
    row=ring([(a,b,z+3.2) for a,b in rect(x,y,r,r,.06)])
    if prev:
        if z==.86:
            for i in range(8):
                axis=0 if i in (1,5) else 1
                mid=x if axis==0 else y
                face([prev[i-1],prev[i],row[i],row[i-1]],'light' if i%2 else 'c3',
                     (axis,2),(mid-.29,mid+.29,3.42,4.06))
        else: bridge(prev,row,'c'+str(t))
    else: face(row,'c3')
    prev=row
face(row,'c4')
# Fuse a low-poly hanging ring into the lantern cap.
bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
finish('Decor',3,'Lantern','Decor')
lantern=objects[-1]
bpy.ops.mesh.primitive_torus_add(major_segments=16,minor_segments=6,major_radius=.166,
                                minor_radius=.045,location=(x,y,4.543),rotation=(math.pi/2,0,0))
loop=bpy.context.object
loop.data.materials.append(mat)
for uv in loop.data.uv_layers.active.data: uv.uv=(.21875,.88)
loop.data.uv_layers.active.name=lantern.data.uv_layers.active.name  # one shared UV map; Roblox only reads one
mod=lantern.modifiers.new('Weld','BOOLEAN')
mod.object=loop
mod.operation='UNION'
mod.solver='EXACT'
bpy.context.view_layer.objects.active=lantern
bpy.ops.object.modifier_apply(modifier=mod.name)
bpy.data.objects.remove(loop,do_unlink=True)
mid=sum((Vector(c) for c in lantern.bound_box),Vector())/8
lantern.data.transform(Matrix.Translation(-mid))
lantern.location+=mid
lantern.location.z-=.002  # avoid a sub-micron gap from re-centering the union
bpy.context.view_layer.update()
items[-1].update(center=[round(v,5) for v in lantern.location],
                 size=[round(v,5) for v in lantern.dimensions],triangles=len(lantern.data.loop_triangles))

assert len(items)==15 and sum(i['role']!='Decor' for i in items)==12
for obj,item in zip(objects,items):
    test=bmesh.new()
    test.from_mesh(obj.data)
    assert all(e.is_manifold and e.is_contiguous for e in test.edges),obj.name
    assert test.calc_volume(signed=True)>0 and len(obj.material_slots)==1
    assert max(abs((obj.matrix_world@v.co)[i]) for v in test.verts for i in (0,1))<=4
    assert min((obj.matrix_world@v.co).z for v in test.verts)>=-.0001
    test.free()
    print('PIECE',obj.name,item['triangles'],item['center'],item['size'])
(out/'VendorStand.json').write_text(json.dumps(items,indent=2)+'\n')
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=str(out/'VendorStand.glb'),export_format='GLB',
    use_selection=True,export_extras=True,export_yup=True,export_image_format='AUTO')
bpy.ops.object.select_all(action='DESELECT')
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            space=area.spaces.active
            space.shading.color_type='TEXTURE'
            space.overlay.show_overlays=False
            space.region_3d.view_distance=16
            space.region_3d.view_location=(0,0,4.25)
            space.region_3d.view_rotation=Vector((-5,12,-4)).to_track_quat('-Z','Y')
            space.region_3d.view_perspective='ORTHO'
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(root/'VendorStand.blend'))

# Temporary studio lighting and backdrop never enter the asset files.
scene.render.engine='CYCLES'
scene.cycles.samples=8
scene.cycles.use_denoising=True
scene.render.resolution_percentage=100
scene.render.resolution_x=1280
scene.render.resolution_y=1152
scene.view_settings.view_transform='Standard'
scene.world=bpy.data.worlds.new('Studio')
scene.world.color=(1.03,.98,.91)
bpy.ops.mesh.primitive_plane_add(size=300)
floor=bpy.context.object
paper=bpy.data.materials.new('Backdrop')
paper.use_nodes=True
paper.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.94,.824,.662,1)
floor.data.materials.append(paper)
bpy.ops.object.light_add(type='SUN',location=(-3,-4,7))
sun=bpy.context.object
sun.rotation_euler=(-sun.location).to_track_quat('-Z','Y').to_euler()
sun.data.energy=1.65
sun.data.angle=.31
bpy.ops.object.light_add(type='AREA',location=(3,-9,7))
fill=bpy.context.object
fill.data.energy=650
fill.data.shape='DISK'
fill.data.size=8
fill.rotation_euler=(Vector((0,0,4))-fill.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.object.camera_add()
cam=bpy.context.object
scene.camera=cam
cam.data.type='ORTHO'


def render(name,aim,offset,width):
    cam.location=Vector(aim)+Vector(offset)
    cam.rotation_euler=(-Vector(offset)).to_track_quat('-Z','Y').to_euler()
    cam.data.ortho_scale=width
    scene.render.filepath=str(root/(name+'.png'))
    bpy.ops.render.render(write_still=True)


render('VendorStand',(0,0,4.48),(5,-15,3.35),13.85)
for o in objects:
    if o['Section']=='Decor': o.hide_render=True
    elif o['Kind']=='Post':
        o.location.x*=1.78
        o.location.y*=1.4
    elif o['Kind']=='Beam':
        o.location.z+=3.02
        o.location.y*=1.4
    elif o['Kind']=='Plank':
        o.location.y=-3.7
        o.location.z+=1.23
    elif o['Kind']=='Siding':
        o.location.y=-3.95
        o.location.z=.41+(o.location.z-.77)*1.35
    else:
        o.location.z+=6.8
        o.location.x*=1.45
scene.render.resolution_y=1570
fill.data.energy=320
render('VendorStandExploded',(0,-.3,7.94),(4,-18,6.3),21.4)
