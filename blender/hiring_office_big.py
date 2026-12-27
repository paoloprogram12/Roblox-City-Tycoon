"""Blender --background --factory-startup --python blender/hiring_office_big.py"""
import sys, json, math, struct
from collections import Counter
from pathlib import Path
import bpy
from mathutils import Vector
import numpy as np

ROOT=Path(__file__).resolve().parent
OUT=ROOT/'export'
sys.path.insert(0,str(ROOT))
import small_shops as kit

bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
name='HiringOfficeBig'
kit.name=name
kit.meshes={}
kit.volumes={}
kit.sizes={}
kit.regions={i:(256*(i%4)+10,128*(i//4)+10,236,108) for i in range(8)}
kit.regions['glass']=(10,266,1004,748)
image=bpy.data.images.load(str(OUT/'HiringOffices.png'))
assert tuple(image.size)==(1024,1024)
mat=kit.mat=bpy.data.materials.new('HiringOffices')
mat.use_nodes=True
node=mat.node_tree.nodes.new('ShaderNodeTexImage')
node.image=image
shader=mat.node_tree.nodes.get('Principled BSDF')
for output,target in [('Color','Base Color'),('Alpha','Alpha')]:
    mat.node_tree.links.new(node.outputs[output],shader.inputs[target])
mat.surface_render_method='BLENDED'
mat.use_backface_culling=True
for key,tile in [('Floor',3),('Timber',0),('Roof',7),('Glass','glass'),('Metal',2)]:
    kit.box(key,tile)

# Each floor quadrant next to the stair has two narrow bearing strips.
kit.solid('Landing',[(0,8,7,12.5,0,.5,3),(0,1,0,7,0,.5,3),(7,8,0,7,0,.5,3)])
kit.solid('Rim',[(0,1,.92,1,0,1,1),(.92,1,0,.92,0,1,1)])
kit.solid('DeskTop',[(0,8,0,1.6,0,.5,1),(0,1.4,1.6,2.2,0,.5,1),(6.6,8,1.6,2.2,0,.5,1)])
kit.solid('Sign',[(0,16,0,.7,0,5,4),(.46,15.54,-.12,0,.46,4.54,2)])
for key,a in [('DoorL',4.08),('DoorR',.08)]:
    kit.solid(key,[(0,4.5,0,.4,0,.75,2),(0,4.5,0,.4,8.6,9,2),
                   (0,.5,0,.4,.75,8.6,2),(4,4.5,0,.4,.75,8.6,2),
                   (a,round(a+.34,3),-.24,0,3.75,5.2,5)])
# Side and back panels use cream end returns on the outside corners.
def siding(low,high):
    cells=[]
    for i in range(5):
        z=round(low+(high-low)*i/5,5)
        top=round(low+(high-low)*(i+1)/5,5)
        cells.extend([(0,1,0,.5,z,z+.05,6),(0,1,0,.5,z+.05,top,0)])
    return cells

kit.solid('Wall',siding(0,10))
kit.solid('BaseWall',[(0,1,0,.5,0,1.4,1)]+siding(1.4,11.5))
# Front wall bays. The outside frame contains its mullions and a ledge
# at the back for one continuous, independently removable glass pane.
for upper in [False,True]:
    height=10.7 if upper else 11.5
    low=1.5 if upper else 2.1
    high=height-1.5
    cells=[(0,9,0,.5,0,low,1),(0,9,0,.5,high,height,1),
           (0,.6,0,.5,low,high,0),(7.9,9,0,.5,low,high,1)]
    kit.solid('UpperBay' if upper else 'LowerBay',cells)
    bars=[(0,7.3,0,.5,0,.4,2),(0,7.3,0,.5,5.6,6,2),
          (0,.35,0,.5,.4,5.6,2),(6.95,7.3,0,.5,.4,5.6,2)]
    for mid in ([2.45,4.85] if upper else [3.65]):
        bars.append((round(mid-.14,3),round(mid+.14,3),0,.25,.4,5.6,2))
    kit.solid('Triple' if upper else 'Double',bars)
kit.solid('Entry',[(-6,6,0,.5,-.65,0,1),(-6,-4.5,0,.5,0,9,0),(4.5,6,0,.5,0,9,0),(-6,6,0,.5,9,10.85,0)])
# One monolithic flight with no internal faces.
steps=16
rise=(12-.65)/steps
run=14/steps
kit.solid('Flight',[(0,6,i*run,(i+1)*run,0,(i+1)*rise,1) for i in range(steps)])
rail=[(0,10,0,.22,2.85,3.15,2),(0,10,0,.22,.4,.58,2)]
for a in [0,2.4,4.85,7.3,9.7]:
    for z,Z in [(0,.4),(.58,2.85)]:rail.append((a,round(a+.3,3),0,.22,z,Z,2))
kit.solid('Rail',rail)
assert len(kit.meshes)<=20
for i,(key,data) in enumerate(kit.meshes.items()):
    ob=bpy.data.objects.new(key,data)
    scene.collection.objects.link(ob)
    ob.location=(20*(i%5),20*(i//5),0)
bpy.ops.export_scene.gltf(filepath=str(OUT/(name+'Kit.glb')),export_format='GLB',export_yup=True)
for ob in list(scene.objects):bpy.data.objects.remove(ob,do_unlink=True)

rows=[]
objects=[]
counts=Counter()
def add(section,key,kind,center,size=None,turn=0,role='Frame'):
    counts[section]+=1
    label=f'{name}_{section}_{counts[section]:02}_{kind}'
    material='Wood'
    if key in ('Roof','Rim','Flight','DeskTop','UpperBay','LowerBay'):material='Stone'
    if key in ('Glass','Double','Triple','DoorL','DoorR','Metal','Rail','Sign'):material='Metal'
    size=size or kit.sizes[key]
    row=dict(name=label,mesh=key,section=section,stage=stage,kind=kind,role=role,
             material=material,center=center,size=size,turn=turn)
    rows.append(row)
    ob=bpy.data.objects.new(label,kit.meshes[key])
    scene.collection.objects.link(ob)
    ob.scale=np.array(size)/kit.sizes[key]
    ob.rotation_euler.z=turn*math.pi/2
    ob.location=center
    objects.append(ob)

stage=1
for x in (-7.25,7.25):
    for y in (-12,0,12):
        add('Foundation','Timber','Beam',(x,y,.15),(14.5,1,.3))
    for y in (-6.25,6.25):
        add('Floor','Floor','Plank',(x,y,.475),(14.5,12.5,.35))

def frame(prefix,bottom,ceiling):
    for x in (-14,-6.5,6.5,14):
        side='West' if x<0 else 'East'
        for y in (-12,0,12):
            jamb=abs(x)==6.5 and y==-12
            px=math.copysign(6.25,x) if jamb else x
            add(prefix+side,'Timber','Post',(px,y,(bottom+ceiling)/2),(1.5 if jamb else 1,1,ceiling-bottom))
        for y in (-6.25,6.25):
            add(prefix+'Beams','Timber','Beam',(x,y,ceiling+.45),(12.5,1,.9),1)

stage=2
frame('Lower',.65,10.6)
stage=3
add('Stairs','Flight','Stairs',(10.5,0,6.325))
for s in (-1,1):
    for a,b in [(-14.5,-6.5),(-6.5,6.5)]:
        add('SecondFloor','Floor','Plank',((a+b)/2,s*6.25,11.75),(b-a,12.5,.5))
    add('SecondFloor','Landing','Plank',(10.5,s*6.25,11.75),turn=0 if s>0 else 2)

def walls(upper):
    prefix='Upper' if upper else 'Lower'
    base,height=(12.8,10.7) if upper else (0,11.5)
    z=base+height/2
    for s in (-1,1):
        section=prefix+('Left' if s<0 else 'Right')
        key='Wall' if upper else 'BaseWall'
        for y in (-6.25,6.25):
            add(section,key,'Siding',(s*14.75,y,z),(12.5,.5,height),1 if s>0 else 3,'Skin')
        add(section,key,'Siding',(s*7.5,12.75,z),(15,.5,height),2,'Skin')
        section=prefix+'Front'
        # Reflect the asymmetric surround with its other finished face outward.
        add(section,'UpperBay' if upper else 'LowerBay','Siding',(s*10.5,-12.75,z),turn=0 if s>0 else 2,role='Skin')
        h=height-(3 if upper else 3.6)
        mid=base+(1.5 if upper else 2.1)+h/2
        add(section,'Triple' if upper else 'Double','Batten',(s*10.25,-12.75,mid),(7.3,.5,h),role='Skin')
        add(section,'Glass','Glass',(s*10.25,-12.56,mid),(6.6,.12,h*5.2/6),role='Skin')
    if upper:add(prefix+'Front','Wall','Siding',(0,-12.75,z),(12,.5,height),role='Skin')
    else:add(prefix+'Front','Entry','Siding',(0,-12.75,5.75),role='Skin')

stage=4
walls(False)
stage=5
frame('Upper',12,22.6)
def corners(x,y,z,h,section):
    x,y=x/.92,y/.92
    for turn,(sx,sy) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)]):
        size=(y,x,h) if turn%2 else (x,y,h)
        add(section,'Rim','Batten',(sx*x/2,sy*y/2,z),size,turn,'Skin')
stage=6
walls(True)
corners(14.5,12.5,12.15,1.3,'Band')
stage=7
corners(13.8,12,24.125,1.25,'RoofEdge')
stage=8
for y in (-6,6):
    for a,b in [(-13.8,-6.5),(-6.5,6.5),(6.5,13.8)]:
        add('Roof','Roof','RoofBoard',((a+b)/2,y,23.8),(b-a,12,.6))
stage=9
for s in (-1,1):
    add('Doors','DoorL' if s<0 else 'DoorR','Door',(s*2.25,-12.87,5.15),role='Skin')
    add('DoorGlass','Glass','Glass',(s*2.25,-12.75,5.325),(3.5,.12,7.85),role='Skin')
add('Desk','Timber','Plank',(0,2.5,2),(7.6,1.8,2.7))
add('Desk','DeskTop','Plank',(0,2.5,3.6),role='Skin')
for y in (-3.75,3.75):
    add('Railing','Rail','Railing',(13.64,y,13.575),(6.5,.22,3.15),1,'Skin')
add('Railing','Rail','Railing',(7.36,0,13.575),(14,.22,3.15),1,'Skin')
add('Railing','Rail','Railing',(10.5,-7.15,13.575),(6.5,.22,3.15),role='Skin')
stage=0
for x in (-5.5,5.5):
    add('Decor','Metal','Post',(x,-6,25.15),(1.2,.8,2.1),role='Decor')
add('Decor','Sign','Sign',(0,-6.06,28.7),role='Decor')

def validate():
    print(len(rows),counts,len(kit.meshes),flush=True)
    assert len(rows)<=110 and len(set(r['name'] for r in rows))==len(rows)
    assert all((1 if k in ('Stairs','Desk','Doors','DoorGlass') else 3)<=n<=8 for k,n in counts.items())
    assert set(r['stage'] for r in rows)==set(range(10))
    assert all(len({r['stage'] for r in rows if r['section']==k})==1 for k in counts)
    assert counts['Railing']<=4 and counts['Stairs'] in (1,2)
    assert counts['Doors']==counts['DoorGlass']==2 and counts['Decor']==3
    assert all((r['stage']==0)==(r['role']=='Decor') for r in rows)
    assert all(r['kind'] in ('Post','Sign') for r in rows if r['stage']==0)
    assert all(t['material']=='Metal' and t['size'][1]<.2 for t in rows if t['kind']=='Glass')
    assert all(r['size'][0]>=4.5 for r in rows if r['kind']=='Stairs')
    # Transform the exact box unions used by the welded mesh generator.
    boxes=[]
    for r in rows:
        key=r['mesh']
        cells=np.array(kit.volumes[key],dtype=float).reshape(-1,3,2)
        center=(cells[:,:,0].min(0)+cells[:,:,1].max(0))/2
        cells=(cells-center[:,None])*(np.array(r['size'])/kit.sizes[key])[:,None]
        for _ in range(r['turn']):
            cells=np.stack([-cells[:,1,::-1],cells[:,0],cells[:,2]],axis=1)
        boxes.append(cells+np.array(r['center'])[:,None])
    supports=[set() for r in rows]
    for i,A in enumerate(boxes):
        for j,B in enumerate(boxes[:i]):
            d=np.minimum(A[:,None,:,1],B[None,:,:,1])-np.maximum(A[:,None,:,0],B[None,:,:,0])
            assert not (d.min(2)>1e-6).any(),(rows[i],rows[j])
            if ((d.min(2)>-1e-6)&((d>1e-6).sum(2)>=2)).any():
                supports[i].add(j)
                supports[j].add(i)
    reached={i for i,b in enumerate(boxes) if abs(b[:,2,0].min())<1e-6}
    for current in [*range(1,10),0]:
        pending={i for i,r in enumerate(rows) if r['stage']==current}-reached
        while pending:
            attached={i for i in pending if supports[i]&reached}
            assert attached,[rows[i]['name'] for i in pending]
            pending-=attached
            reached.update(attached)
    def contacts(i,kind,stage):
        A=boxes[i]
        for j,r in enumerate(rows):
            if r['stage']!=stage or r['kind']!=kind:continue
            B=boxes[j]
            d=np.minimum(A[:,None,:,1],B[None,:,:,1])-np.maximum(A[:,None,:,0],B[None,:,:,0])
            if ((d.min(2)>-1e-5)&((d>.00001).sum(2)>=2)).any():yield r
    for i,(r,b) in enumerate(zip(rows,boxes)):
        assert max(r['size'])<=16 and (abs(b)<=np.array([16,14,32])[None,:,None]+1e-5).all(),r
        assert b[:,2,0].min()>=-1e-5
        st=r['stage']
        kind=r['kind']
        if st in (1,3,8) and kind in ('RoofBoard','Plank'):
            axis=1 if st==1 else 0
            ends=list(contacts(i,'Beam',{1:1,3:2,8:5}[st]))
            for edge in (b[:,axis,0].min(),b[:,axis,1].max()):
                assert any(abs(q['center'][axis]-edge)<=.51 for q in ends),r
        if st in (2,5) and kind=='Beam':assert len(list(contacts(i,'Post',st)))>=2,r
        if kind=='Post' and st:
            assert list(contacts(i,'Plank',st-1 if st==2 else 3)),r
            if st==5:assert any(t['center'][:2]==r['center'][:2] for t in rows if t['stage']==2 and t['kind']=='Post')
        if st in (4,6):
            frame=2 if st==4 else 5
            assert list(contacts(i,'Post',frame)) or list(contacts(i,'Beam',frame)),r
        if st==7:assert list(contacts(i,'Beam',5)),r
    def clear(lo,hi,ignore=()):
        for r,b in zip(rows,boxes):
            if r['section'] in ignore:continue
            assert not ((np.minimum(b[:,:,1],hi)-np.maximum(b[:,:,0],lo)).min(1)>1e-5).any(),r
    clear([-4.5,-14,.65],[4.5,-11,9.65],('Doors','DoorGlass'))
    clear([-4,-12.5,.65],[4,1.4,10.15])
    clear([-4,3.6,.65],[4,7.1,10.15])
    clear([-5,-11,12],[5,11,21.5])
    assert run>=rise and 10.6-.65>=9.5 and 22.6-12>=9.5
    for i in range(steps):
        z=.65+(i+1)*rise
        clear([7.5,-7+i*run,z],[13.5,-7+(i+1)*run,z+8])
    stair=next(i for i,r in enumerate(rows) if r['kind']=='Stairs')
    assert abs(boxes[stair][:,2,1].max()-12)<1e-6
    assert any(t['center'][1]>0 for t in contacts(stair,'Plank',3))
    clear([7.5,7,12],[13.5,11,20])
    assert all(abs(r['center'][2]+.25-12)<1e-6 for r in rows if r['stage']==3 and r['kind']=='Plank')
    print('Verified supports, envelope, floor levels, entry, desk and all treads',flush=True)

validate()
(OUT/(name+'.json')).write_text(json.dumps(rows,indent=2)+'\n')

scene.render.engine='CYCLES'
scene.cycles.samples=6
scene.cycles.use_denoising=True
scene.render.resolution_x=1200
scene.render.resolution_y=1080
scene.render.resolution_percentage=100
scene.view_settings.view_transform='Standard'
scene.world=bpy.data.worlds.new('Sky')
scene.world.use_nodes=True
bg=scene.world.node_tree.nodes.get('Background')
bg.inputs[0].default_value=(1,.95,.9,1)
bg.inputs[1].default_value=.73
bpy.ops.mesh.primitive_plane_add(size=800,location=(0,0,-.015))
paper=bpy.data.materials.new('Paper')
paper.use_nodes=True
paper.node_tree.nodes.get('Principled BSDF').inputs[0].default_value=(.81,.73,.69,1)
bpy.context.object.data.materials.append(paper)
bpy.ops.object.light_add(type='SUN')
sun=bpy.context.object
sun.data.energy=1.55
sun.data.angle=.36
sun.rotation_euler=Vector((-.38,.65,-1)).to_track_quat('-Z','Y').to_euler()
bpy.ops.object.camera_add()
cam=scene.camera=bpy.context.object
cam.data.type='ORTHO'

def render(suffix,view,scale,focus):
    cam.data.ortho_scale=scale
    cam.location=Vector(focus)+Vector(view)*140
    cam.rotation_euler=(-Vector(view)).to_track_quat('-Z','Y').to_euler()
    for r,obj in zip(rows,objects):
        st=r['stage']
        section=r['section']
        x,y,z=r['center']
        obj.location=r['center']
        obj.hide_render=False
        if suffix=='Ground':
            obj.hide_render=st in (0,5,6,7,8) or section in ('LowerBeams','SecondFloor','Railing')
        if suffix=='Upper':
            obj.hide_render=st in (0,7,8) or section=='UpperBeams'
        if suffix=='Exploded':
            lift={1:0,2:3,3:9,4:3,5:16,6:16,7:23,8:30,9:3,0:37}[st]
            if section=='Stairs':lift=3
            if section=='Railing':lift=12
            obj.location.z+=lift
            if section in ('Roof','SecondFloor','Floor','Foundation'):
                obj.location+=Vector((x*.24,y*.32,2 if section=='Floor' else 0))
            elif section in ('Band','RoofEdge'):
                obj.location+=Vector((x*.65,y*.65,-4 if section=='Band' else 0))
            elif section.endswith('Front') or section in ('Doors','DoorGlass'):
                dist={'Glass':15,'Door':12,'Batten':11,'Siding':7}[r['kind']]
                obj.location+=Vector((x*.34,-dist,0))
            elif st in (4,6):
                obj.location+=Vector((x*(.2 if y>12 else .68),y*(.72 if y>12 else .3),0))
            elif r['kind']=='Beam':obj.location+=Vector((x*.19,y*.22,1.4))
            elif section=='Decor' and r['kind']=='Sign':obj.location.z+=2
    scene.render.filepath=str(ROOT/(name+suffix+'.png'))
    bpy.ops.render.render(write_still=True)

render('',(.34,-1,.26),48,(0,0,14))
render('Ground',(-.19,-1,1.8),45,(0,0,5))
render('Upper',(-.32,-1,1.65),53,(0,0,12))
render('Exploded',(.52,-1,.57),110,(0,-3,31))
