"""Run Blender in background with --factory-startup --python blender/hiring_offices.py."""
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
kit.name='HiringOffice'
kit.meshes={}; kit.volumes={}; kit.sizes={}; kit.regions={}
colors=['F3A82B','FFE7C7','48283E','B8A59C','F9AE23','DDD3C9','916549','746775']
pixels=np.ones((1024,1024,4),dtype=np.float32)
for i,color in enumerate(colors):
    x=i%4*256
    y=i//4*128
    pixels[y:y+128,x:x+256,:3]=np.array(list(bytes.fromhex(color)))/255
    kit.regions[i]=(x+10,y+10,236,108)
# Glazing with a broad diagonal reflection.
y,x=np.mgrid[:768,:1024]
light=((x-1.05*y>40)&(x-1.05*y<255))|((x-y>662)&(x-y<722))
pixels[256:,:,:3]=[.35,.445,.53]+(.09*light+.09*y/768)[:,:,None]
pixels[256:,:,3]=np.where(light,.89,.76)
kit.regions['glass']=(10,266,1004,748)
for x in (0,1018):
    for y in (0,1018):pixels[y:y+6,x:x+6]=(142/255,138/255,132/255,1)
image=bpy.data.images.new('HiringOffices',width=1024,height=1024,alpha=True)
image.pixels.foreach_set(pixels.ravel())
image.filepath_raw=str(out/'HiringOffices.png')
image.file_format='PNG'
image.save()
image.pack()
mat=kit.mat=bpy.data.materials.new('HiringOffices')
mat.use_nodes=True
tex=mat.node_tree.nodes.new('ShaderNodeTexImage')
tex.image=image
shader=mat.node_tree.nodes.get('Principled BSDF')
mat.node_tree.links.new(tex.outputs[0],shader.inputs['Base Color'])
mat.node_tree.links.new(tex.outputs[1],shader.inputs['Alpha'])
mat.surface_render_method='BLENDED'
mat.use_backface_culling=True

for key,tile in [('Floor',3),('Trim',1),('Timber',0),('Roof',7),('Glass','glass')]:
    kit.box(key,tile)

# Cream fascia on the vertical roof-board ends.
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
ring('DoorR',4,8,.7,False)
kit.solid('DeskTop',[(0,6,0,1.4,0,.45,1),(0,1,1.4,2,0,.45,1),(5,6,1.4,2,0,.45,1)])
kit.solid('Sign',[(0,8,0,.38,0,2.5,4),(.38,7.62,-.075,0,.38,2.12,2)])

def boards(key,opening=False):
    # Five courses with shallow recessed joints on both sides.
    cells=[]
    for i in range(5):
        z=i*2
        for a,b,inset in [(z,z+.065,.04),(z+.065,z+2,0)]:
            cuts=sorted({a,b}|{v for v in (1,7) if a<v<b})
            for low,high in zip(cuts,cuts[1:]):
                widths=[(0,1.4),(8.6,10)] if opening and low>=1 and high<=7 else [(0,10)]
                for l,r in widths:cells.append((l,r,inset,.4-inset,low,high,6 if inset else 0))
    kit.solid(key,cells)

boards('Boards')
boards('Surround',True)
# Atlas colors and UVs stay shared across both sizes.
assert set(kit.meshes)=={'Trim','Timber','Surround','Sign','DeskTop','Window',
                         'Floor','DoorR','Boards','Glass','DoorL','Roof'}
for i,(key,data) in enumerate(kit.meshes.items()):
    ob=bpy.data.objects.new(key,data)
    scene.collection.objects.link(ob)
    ob.location=((i%4)*20,(i//4)*20,0)
bpy.ops.export_scene.gltf(filepath=str(out/'HiringOfficeKit.glb'),export_format='GLB',export_yup=True)
for ob in list(scene.objects):bpy.data.objects.remove(ob,do_unlink=True)

stages={'Floor':1,'Frame':2,'Beams':2,'Front':3,'Windows':3,'Back':3,'Left':3,'Right':3,
        'Roof':4,'RoofEdge':4,'Doors':5,'DoorGlass':5,'Desk':5,'Decor':0}
models=[]
def office(medium):
    label='HiringOfficeMedium' if medium else 'HiringOfficeSmall'
    width,depth,height,door_w,door_h,dx=(23,16,11.55,7.4,8.6,0) if medium else (15,14.8,9.95,4.1,8.05,-3.3)
    X,Y=width/2,depth/2
    x,y=X-.4,Y-.4
    floor=.35
    base=1.35
    post_top=height-.75
    left,right=dx-door_w/2,dx+door_w/2
    rows=[]; objects=[]; counts=Counter()
    def add(section,key,kind,center,size,material='Wood',turn=0,role='Skin'):
        counts[section]+=1
        name=f'{label}_{section}_{counts[section]:02}_{kind}'
        row=dict(name=name,mesh=key,section=section,stage=stages[section],kind=kind,
                 role=role,material=material,center=center,size=size,turn=turn)
        rows.append(row)
        obj=bpy.data.objects.new(name,kit.meshes[key])
        scene.collection.objects.link(obj)
        obj.location=center
        obj.scale=np.array(size)/kit.sizes[key]
        obj.rotation_euler.z=turn*math.pi/2
        for k in ['stage','section','kind','role','material']:obj[k.title()]=row[k]
        objects.append(obj)
    masonry='Stone' if medium else 'Wood'
    for i in range(4):
        add('Floor','Floor','Plank',((i-1.5)*x/2,0,floor/2),(x/2,2*y,floor),'Wood',role='Frame')
    posts=[(a,b) for a in (-x+.35,x-.35) for b in (-y+.35,y-.35)]
    posts.extend([(left-.35,-y+.35),(right+.35,-y+.35)])
    if medium:posts.append((0,y-.35))
    for a,b in posts:
        add('Frame','Timber','Post',(a,b,(post_top+floor)/2),(.7,.7,post_top-floor),role='Frame')
    for s in (-1,1):
        cuts=[-x,x] if not medium else [-x,0,x] if s>0 else [-x,left-.35,right+.35,x]
        for l,r in zip(cuts,cuts[1:]):
            add('Beams','Timber','Beam',((l+r)/2,s*(y-.175),height-.375),(r-l,.35,.75),role='Frame')
        add('Beams','Timber','Beam',(s*(x-.35),0,height-.375),(2*y-.7,.7,.75),turn=1,role='Frame')
    wall_h=height-base
    for section,cx,cy,w,turn in [('Back',0,Y-.2,width,2),('Left',-X+.2,0,2*y,3),('Right',X-.2,0,2*y,1)]:
        def along(u,z):return (cx if turn!=2 else u,cy if turn==2 else u,z)
        for i in range(2 if w>16 else 1):
            span=w/2 if w>16 else w
            add(section,'Trim','Batten',along(-w/2+(i+.5)*span,base/2),(span,.4,base),'Stone',turn)
        for s in (-1,1):
            add(section,'Boards','Siding',along(s*w/4,base+wall_h/2),(w/2,.4,wall_h),masonry,turn)
    for l,r in [(-X,left),(right,X)]:
        mid=(l+r)/2
        w=r-l
        add('Front','Trim','Batten',(mid,-Y+.2,base/2),(w,.4,base),'Stone')
        glazed=w>5
        add('Front','Surround' if glazed else 'Boards','Siding',(mid,-Y+.2,base+wall_h/2),(w,.4,wall_h))
        if glazed:
            ww,wh=w*.72,wall_h*.6
            z=base+wall_h*.4
            add('Windows' if medium else 'Front','Window','Batten',(mid,-Y+.2,z),(ww,.4,wh),'Metal')
            add('Windows' if medium else 'Front','Glass','Glass',(mid,-Y+.21,z),(ww*5.3/6,.08,wh*4.3/5),'Metal')
    top=floor+door_h
    add('Front','Timber','Siding',(dx,-Y+.2,(height+top)/2),(door_w,.4,height-top))
    for i in range(4):
        add('Roof','Roof','RoofBoard',((i-1.5)*width/4,0,height+.2),(width/4,depth,.4),masonry,role='Frame')
    for s in (-1,1):
        for i in range(2):
            add('RoofEdge','Trim','Batten',((i-.5)*X,s*(Y-.25),height+.85),(X,.5,.9),'Stone')
        add('RoofEdge','Trim','Batten',(s*(X-.25),0,height+.85),(depth-1,.5,.9),'Stone',1)
    leaves=2 if medium else 1
    for i in range(leaves):
        w=door_w/leaves
        a=left+(i+.5)*w
        add('Doors','DoorR' if i else 'DoorL','Door',(a,-Y+.09,floor+door_h/2),(w,.54,door_h),'Metal')
        add('DoorGlass','Glass','Glass',(a,-Y+.2,floor+door_h*4.175/8),(w*3.3/4,.08,door_h*6.95/8),'Metal')
    desk_y=y-5.35
    desk_w=7.2 if medium else 5.7
    add('Desk','Timber','Plank',(0,desk_y,floor+1.3),(desk_w-.36,1.55,2.6),role='Frame')
    add('Desk','DeskTop','Plank',(0,desk_y,floor+2.825),(desk_w,2,.45),masonry)
    add('Decor','Sign','Sign',(dx,-Y-.2275,height-.34),(13 if medium else 6.35,.455,2.65 if medium else 2.15),'Metal',role='Decor')
    check(rows,medium,counts,left,right,y,desk_y,post_top)
    (out/(label+'.json')).write_text(json.dumps(rows,indent=2)+'\n')
    models.append((rows,objects))

def check(rows,medium,counts,left,right,y,desk_y,post_top):
    assert len(rows)<=(70 if medium else 45)
    assert len(set(r['name'] for r in rows))==len(rows)
    assert all((1 if k in ('Doors','DoorGlass','Desk','Decor') else 3)<=n<=8 for k,n in counts.items())
    kit.rows=[dict(r,parent=False) for r in rows]
    boxes,_=kit.validate()
    limit=np.array([12,10,13] if medium else [8,8,11.3])
    assert post_top-.35>=8.5 and y-desk_y-1-.7>=3.5 and desk_y-1+y-.7>=6
    assert right-left>=(7 if medium else 4)
    def contacts(i,section):
        a=boxes[i]
        for j,b in enumerate(boxes):
            if rows[j]['section']!=section:continue
            d=np.minimum(a[:,None,:,1],b[None,:,:,1])-np.maximum(a[:,None,:,0],b[None,:,:,0])
            if np.any((d.min(2)>-1e-5)&((d>1e-5).sum(2)>=2)):yield rows[j]
    for i,(r,b) in enumerate(zip(rows,boxes)):
        assert max(r['size'])<=16 and np.all(abs(b)<=limit[None,:,None]+1e-5),r
        section=r['section']
        if section=='Frame':assert list(contacts(i,'Floor'))
        if section=='Beams':assert list(contacts(i,'Frame'))
        if section=='Roof':
            ends={np.sign(t['center'][1]) for t in contacts(i,'Beams') if abs(t['center'][1])>6}
            assert ends=={-1,1}
        if r['kind']=='Siding':assert list(contacts(i,'Beams')) or list(contacts(i,'Frame'))
        if section not in ('Doors','DoorGlass'):
            d=np.minimum(b[:,:,1],[right,-y+1,.35+(8.5 if medium else 8)])-np.maximum(b[:,:,0],[left,-10,.35])
            assert not (d.min(1)>1e-5).any(),r
    materials=Counter(r['material'] for r in rows)
    assert abs(materials['Wood']-materials['Stone'])<=1 if medium else materials['Wood']>len(rows)/2
    assert all(r['role'] in ('Frame','Skin','Decor') for r in rows)
    assert len([r for r in rows if r['kind']=='Door'])==(2 if medium else 1)
    assert counts['Decor']==1 and stages['Decor']==0
    print('CHECK',len(rows),counts,Counter(r['material'] for r in rows),flush=True)

office(False)
office(True)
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
for suffix,angle,scale,focus in [('',.24,55,5.6),('Open',1.15,56,5)]:
    cam.data.ortho_scale=scale
    view=Vector((.32,-1,angle))
    cam.location=Vector((0,0,focus))+view*90
    cam.rotation_euler=(-view).to_track_quat('-Z','Y').to_euler()
    across=Vector((1,.32,0)).normalized()
    for idx,(rows,objs) in enumerate(models):
        for r,obj in zip(rows,objs):
            section=r['section']
            obj.hide_render=suffix=='Open' and section=='Roof'
            x,y,z=r['center']
            obj.location=Vector((x,y,z))+across*((-14.5 if idx==0 else 10.9))
            if suffix=='Open' and section=='RoofEdge':obj.location.z-=.4
    scene.render.filepath=str(root/('HiringOffices'+suffix+'.png'))
    bpy.ops.render.render(write_still=True)
