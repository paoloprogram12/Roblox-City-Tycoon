"""Run Blender in background with --factory-startup --python blender/paint_store.py."""
import sys, json, math
from pathlib import Path
from collections import Counter
import bpy
import numpy as np
from mathutils import Vector
root=Path(__file__).resolve().parent
sys.path.insert(0,str(root))
import small_shops as kit
out=root/'export'
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
kit.name='PaintStore'
kit.meshes={}; kit.volumes={}; kit.sizes={}; kit.regions={}
bpy.context.preferences.filepaths.save_version=0
colors=['FFE4AC','138E93','233C54','E6B882','FF6155','FFF6DD','77C886','386078',
        'FFBD32','57C5D8','9B78D5','F586B3']
pixels=np.ones((1024,1024,4),dtype=np.float32)
for i,color in enumerate(colors):
    x=i%4*256
    y=i//4*128
    pixels[y:y+128,x:x+256,:3]=np.array(list(bytes.fromhex(color)))/255
    kit.regions[i]=(x+10,y+10,236,108)
# Glazing with a broad diagonal reflection.
y,x=np.mgrid[:512,:1024]
light=((x-1.05*y>40)&(x-1.05*y<255))|((x-y>662)&(x-y<722))
pixels[512:,:,:3]=[.35,.445,.53]+(.09*light+.09*y/512)[:,:,None]
pixels[512:,:,3]=np.where(light,.89,.76)
kit.regions['glass']=(10,522,1004,492)
# Unwrap the large can around the last strip. Its seam faces the back.
def rgb(index):
    return np.array(list(bytes.fromhex(colors[index])))/255

y,x=np.mgrid[0:128,0:1024]
strip=pixels[384:512,:,:3]
strip[:]=rgb(5)
edge=np.full_like(x,102)
for center,radius,length in [(66,27,41),(191,17,25),(295,38,54),(380,21,22),
                             (478,34,63),(580,19,34),(717,30,55),(815,21,18),(939,19,40)]:
    dx=np.abs(x-center)
    round_end=np.sqrt(np.maximum(0,radius**2-dx**2))
    edge=np.where(dx<=radius,102-length+radius-round_end,edge)
strip[y>=edge]=rgb(4)
# A curved wire handle with two circular mounts on the front of the bucket.
distance=np.hypot((x-512)*.50,y-88)
strip[(distance>66)&(distance<72)&(y<=88)]=rgb(2)
for cx in (374,650):
    strip[np.hypot((x-cx)*.50,y-88)<10]=rgb(2)
    strip[np.hypot((x-cx)*.50,y-88)<5]=rgb(5)
kit.regions['paint']=(1,386,1022,124)
for x in (0,1018):
    for y in (0,1018):pixels[y:y+6,x:x+6]=(142/255,138/255,132/255,1)
image=bpy.data.images.new('PaintStore',width=1024,height=1024,alpha=True)
image.pixels.foreach_set(pixels.ravel())
image.filepath_raw=str(out/'PaintStore.png')
image.file_format='PNG'
image.save()
image.pack()
mat=kit.mat=bpy.data.materials.new('PaintStore')
mat.use_nodes=True
tex=mat.node_tree.nodes.new('ShaderNodeTexImage')
tex.image=image
shader=mat.node_tree.nodes.get('Principled BSDF')
mat.node_tree.links.new(tex.outputs[0],shader.inputs['Base Color'])
mat.node_tree.links.new(tex.outputs[1],shader.inputs['Alpha'])
mat.surface_render_method='BLENDED'
mat.use_backface_culling=True

for key,tile in [('Floor',3),('Trim',1),('Timber',5),('Roof',7),('Glass','glass')]:
    kit.box(key,tile)

# Teal fascia on the vertical roof-board ends.
roof=kit.meshes['Roof']
for face in roof.polygons:
    if abs(face.normal.z)<.5:
        for index in face.loop_indices:
            roof.uv_layers.active.data[index].uv=(.375,.0625)

def ring(key,w,h,bottom,handle=None):
    cells=[(0,w,0,.32,0,bottom,2),(0,w,0,.32,h-.35,h,2),
           (0,.35,0,.32,bottom,h-.35,2),(w-.35,w,0,.32,bottom,h-.35,2)]
    if handle is not None:
        a=w-.33 if handle else .09
        cells.append((a,a+.24,-.22,0,3.45,4.8,5))
    kit.solid(key,cells)

ring('Window',6,5,.35)
ring('DoorL',4,8,.7,True)
kit.solid('DeskTop',[(0,6,0,1.4,0,.45,1),(0,1,1.4,2,0,.45,1),(5,6,1.4,2,0,.45,1)])
def boards(key,opening=False):
    # Five courses with shallow recessed joints on both sides.
    cells=[]
    for i in range(5):
        z=i*2
        for a,b,inset in [(z,z+.065,.04),(z+.065,z+2,0)]:
            cuts=sorted({a,b}|{v for v in (1,7) if a<v<b})
            for low,high in zip(cuts,cuts[1:]):
                widths=[(0,1.4),(8.6,10)] if opening and low>=1 and high<=7 else [(0,10)]
                for l,r in widths:cells.append((l,r,inset,.4-inset,low,high,3 if inset else 0))
    kit.solid(key,cells)

boards('Boards')
boards('Surround',True)

kit.solid('Sign',[(0,8,0,.38,0,2.5,2),(.24,7.76,-.075,0,.24,2.26,5)])
kit.box('Shelf',3)
swatches=[4,8,6,9,10,11]
kit.solid('Counter',[(i,i+1,0,1,0,1,tile) for i,tile in enumerate(swatches)])


def can(key,paint,large=False):
    # Concentric lips around a recessed top, with a solid bottom.
    count=32 if large else 16
    rings=[(.94,0),(1,.025),(1,.085),(.96,.1),(.96,.9),(1,.915),
           (1,.98),(.97,1),(.86,1),(.86,.94)]
    vertices=[]
    for radius,z in rings:
        for i in range(count):
            angle=math.tau*i/count
            vertices.append((-radius*math.sin(angle),radius*math.cos(angle),z))
    faces=[tuple(reversed(range(count)))]
    tiles=[2]
    bands=[2,5,5,'paint' if large else paint,5,5,5,5,2]
    for level,tile in enumerate(bands):
        for i in range(count):
            a=level*count+i
            b=level*count+(i+1)%count
            faces.append((a,b,b+count,a+count))
            tiles.append(tile)
    faces.append(tuple(range(len(vertices)-count,len(vertices))))
    tiles.append(paint)
    kit.mesh(key,vertices,faces,tiles)
    if large:
        mesh=kit.meshes[key]
        for i in range(count):
            face=mesh.polygons[1+3*count+i]
            for loop,(u,v) in zip(face.loop_indices,[(i,0),(i+1,0),(i+1,1),(i,1)]):
                mesh.uv_layers.active.data[loop].uv=((1+1022*u/count)/1024,(386+124*v)/1024)


can('PaintCan',4,True)
for tile in swatches:
    can(f'Tin{tile}',tile)


def awning():
    # Alternating canvas panels share their edges, including the downturned lip.
    profile=[(0,1),(-1.16,.36),(-1.16,0),(-.98,0),(-.98,.24),(0,.76)]
    stripes=[4,5,8,5,6,5,9,5,10]
    n=len(profile)
    vertices=[(i,y,z) for i in range(len(stripes)+1) for y,z in profile]
    faces=[tuple(reversed(range(n)))]
    tiles=[stripes[0]]
    for i,tile in enumerate(stripes):
        for j in range(n):
            a=i*n+j
            b=i*n+(j+1)%n
            faces.append((a,b,b+n,a+n))
            tiles.append(tile)
    faces.append(tuple(range(len(vertices)-n,len(vertices))))
    tiles.append(stripes[-1])
    kit.mesh('Awning',vertices,faces,tiles)


def drip_band():
    # Shallow paint runs wrap the two sides and rear below the parapet.
    outline=[(0,0)]
    for center,radius,depth in [(1.1,.38,1.2),(3,.60,2.25),(4.3,.29,.9),
                                (7.6,.45,1.65),(10,.32,.72),(11.8,.6,2.4),(13.3,.29,1.28)]:
        outline.append((center-radius,0))
        for i in range(9):
            angle=math.pi*i/8
            outline.append((center-radius*math.cos(angle),-depth+radius-radius*math.sin(angle)))
        outline.append((center+radius,0))
    outline.extend([(14,0),(14,.48),(0,.48)])
    n=len(outline)
    vertices=[(x,y,z) for y in (-.16,0) for x,z in outline]
    faces=[tuple(range(n)),tuple(reversed(range(n,2*n)))]
    for i in range(n):
        j=(i+1)%n
        faces.append((i,i+n,j+n,j))
    kit.mesh('Drips',vertices,faces,[1]*len(faces))


awning()
drip_band()
# Start with the exact carry pieces and placements used by the small office.
template=json.loads((out/'HiringOfficeSmall.json').read_text())
rows=[]
for original in template:
    row=original.copy()
    row['name']=row['name'].replace('HiringOfficeSmall_', 'PaintStore_')
    if row['section']=='Desk' and row['role']=='Frame':
        row['mesh']='Counter'
    if row['mesh']=='Sign':
        row['center']=[-3.3,-7.6275,9.83]
        row['size']=[6.45,.455,2.52]
    rows.append(row)


def decorate(mesh,center,size,turn=0,wood=False):
    index=len(rows)-len(template)+2
    kind='Plank' if wood else 'Batten'
    rows.append(dict(name=f'PaintStore_Decor_{index:02}_{kind}',mesh=mesh,section='Decor',
                     stage=0,kind=kind,role='Decor',material='Wood' if wood else 'Metal',
                     center=list(center),size=list(size),turn=turn))


decorate('PaintCan',(2.35,-4.15,12.15),(4.85,4.85,3.6))
decorate('Awning',(3.72,-7.98,8.65),(7.36,1.16,1.48))
for side,turn in [(-1,3),(1,1)]:
    decorate('Drips',(7.58*side,0,9.23),(14,.16,2.88),turn)
decorate('Drips',(0,7.48,9.23),(15,.16,2.88),2)
for level,z in enumerate((3.45,6.25)):
    decorate('Shelf',(0,6.32,z),(11.6,1.36,.3),wood=True)
    for i,tile in enumerate(swatches):
        x=(i-2.5)*1.88
        decorate(f'Tin{tile}',(x,6.32,z+.88),(1.24,1.24,1.46))


def check():
    assert len(rows)<70 and len({r['name'] for r in rows})==len(rows)
    assert set(kit.meshes)=={r['mesh'] for r in rows}
    allowed={(r['kind'],r['material']) for r in template}
    kit.rows=[dict(row,parent=False) for row in rows]
    boxes,clear=kit.validate()
    for i,(r,b) in enumerate(zip(rows,boxes)):
        assert set(r)==set(template[0])
        assert (r['kind'],r['material']) in allowed
        if r['section']=='Decor':
            assert r['stage']==0 and r['role']=='Decor'
            assert np.all(b[:,:,0]>=[-7.80001,-8.60001,-.00001])
            assert np.all(b[:,:,1]<=[7.80001,7.70001,14])
        else:
            assert r['stage']==template[i]['stage'] and r['role']==template[i]['role']
            assert np.all(abs(b[:,:2,:])<=np.array([7.50001,7.58001])[:,None])
        if r['section'] in ('Doors','DoorGlass'):
            continue
        overlap=np.minimum(b[:,:,1],[-1.25,-6,8.4])-np.maximum(b[:,:,0],[-5.35,-9,.35])
        assert not (overlap.min(1)>1e-5).any(),r
    clear([-5.35,-6,.35],[-1.25,.6,8.4])
    clear([-2.85,2.65,.35],[2.85,5.64,8.4])
    print('CHECK',len(rows),'pieces',len(kit.meshes),'meshes',Counter(r['section'] for r in rows),flush=True)


check()
for i,(key,data) in enumerate(kit.meshes.items()):
    ob=bpy.data.objects.new(key,data)
    scene.collection.objects.link(ob)
    ob.location=((i%5)*20,(i//5)*20,0)
bpy.ops.export_scene.gltf(filepath=str(out/'PaintStoreKit.glb'),export_format='GLB',export_yup=True)
for ob in list(scene.objects):
    bpy.data.objects.remove(ob,do_unlink=True)
(out/'PaintStore.json').write_text(json.dumps(rows,indent=2)+'\n')
objects=[]
for row in rows:
    ob=bpy.data.objects.new(row['name'],kit.meshes[row['mesh']])
    scene.collection.objects.link(ob)
    ob.location=row['center']
    ob.scale=np.array(row['size'])/kit.sizes[row['mesh']]
    ob.rotation_euler.z=row['turn']*math.pi/2
    for field in ('stage','section','kind','role','material'):
        ob[field.title()]=row[field]
    objects.append(ob)
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        view=area.spaces.active
        view.shading.color_type='TEXTURE'
        view.region_3d.view_location=(0,0,6)
        view.region_3d.view_distance=30
        view.region_3d.view_rotation=Vector((-.44,1,-.37)).to_track_quat('-Z','Y')
bpy.context.preferences.filepaths.file_preview_type='NONE'
bpy.ops.wm.save_as_mainfile(filepath=str(root/'PaintStore.blend'))
scene.render.engine='CYCLES'
scene.cycles.samples=6
scene.cycles.use_denoising=True
scene.render.resolution_x=1600
scene.render.resolution_y=840
scene.render.resolution_percentage=100
scene.view_settings.view_transform='Standard'
scene.world=bpy.data.worlds.new('Sky')
scene.world.use_nodes=True
scene.world.node_tree.nodes.get('Background').inputs[0].default_value=(1,.94,.89,1)
scene.world.node_tree.nodes.get('Background').inputs[1].default_value=.86
bpy.ops.mesh.primitive_plane_add(size=800,location=(0,0,-.015))
paper=bpy.data.materials.new('Paper')
paper.use_nodes=True
paper.node_tree.nodes.get('Principled BSDF').inputs[0].default_value=(.85,.77,.72,1)
bpy.context.object.data.materials.append(paper)
bpy.ops.object.light_add(type='SUN')
sun=bpy.context.object
sun.data.energy=1.85
sun.data.angle=.32
sun.rotation_euler=Vector((-.38,.65,-1)).to_track_quat('-Z','Y').to_euler()
bpy.ops.object.camera_add()
cam=scene.camera=bpy.context.object
cam.data.type='ORTHO'
view=Vector((.44,-1,.36))
across=Vector((1,.44,0)).normalized()
cam.data.ortho_scale=45
cam.location=Vector((0,0,6.55))+view*90
cam.rotation_euler=(-view).to_track_quat('-Z','Y').to_euler()
copies=[]
for ob in objects:
    copy=ob.copy()
    scene.collection.objects.link(copy)
    copy.location=-ob.location+across*11
    copy.location.z=ob.location.z
    copy.rotation_euler.z+=math.pi
    copies.append(copy)
    ob.location-=across*11
scene.render.filepath=str(root/'PaintStore.png')
bpy.ops.render.render(write_still=True)
for copy in copies:
    bpy.data.objects.remove(copy,do_unlink=True)
for ob,row in zip(objects,rows):
    ob.location=row['center']
    ob.hide_render=row['section'] in ('Roof','RoofEdge') or row['mesh'] in ('PaintCan','Drips')
view=Vector((.33,-1,2.15))
cam.location=Vector((0,0,4.4))+view*70
cam.rotation_euler=(-view).to_track_quat('-Z','Y').to_euler()
cam.data.ortho_scale=25
scene.render.resolution_x=1200
scene.render.resolution_y=1200
scene.render.filepath=str(root/'PaintStoreOpen.png')
bpy.ops.render.render(write_still=True)
