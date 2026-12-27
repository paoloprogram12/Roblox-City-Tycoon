"""Run with blender --background --factory-startup --python blender/cabin.py.
Z up, front -Y, studs. The GLB and manifest use glTF axes as in shacks.py.
"""
import bpy,bmesh,math,json,struct
from mathutils import Vector,Matrix
from pathlib import Path
from collections import Counter
import numpy as np
root=Path(__file__).resolve().parent
out=root/'export'
out.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
bpy.context.preferences.filepaths.file_preview_type='NONE'
scene=bpy.context.scene
sections=['Floor','WallsLow','WallsMid','WallsTop','Roof','Openings']
groups={}
for s in sections:
    groups[s]=bpy.data.collections.new(s);scene.collection.children.link(groups[s])
counts=Counter();rows=[];parts=[]
# One small palette of uniform swatches, shared across all the Roblox meshes.
wood=['D58F44','D9984D','DF9F52','D99648','E2A158']
palette=wood+['EAAF62','B77538','744129','6E3D27','7B462B','B16B32','60B5E7','CE8840','BE7C40']
img=bpy.data.images.new('Cabin swatches',width=256,height=256)
pixels=np.ones((256,256,4),np.float32)
for i,col in enumerate(palette):
    x=i%4*64;y=i//4*64
    pixels[y:y+64,x:x+64,:3]=[int(col[j:j+2],16)/255 for j in (0,2,4)]
img.pixels.foreach_set(pixels.ravel());img.update();img.pack()
mat=bpy.data.materials.new('Cabin');mat.use_nodes=True
tex=mat.node_tree.nodes.new('ShaderNodeTexImage');tex.image=img
bs=mat.node_tree.nodes.get('Principled BSDF')
mat.node_tree.links.new(tex.outputs[0],bs.inputs[0]);bs.inputs['Roughness'].default_value=.8

def prism(a,b,profile,axis=0):
    # Profile coordinates are transverse and vertical.
    verts=[(x,y,z) if axis==0 else (y,x,z) for x in [a,b] for y,z in profile]
    n=len(profile)
    faces=[list(range(n)),list(range(n,2*n))]+[[i,(i+1)%n,(i+1)%n+n,i+n] for i in range(n)]
    m=bpy.data.meshes.new('blank');m.from_pydata(verts,[],faces)
    bm=bmesh.new();bm.from_mesh(m);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(m);bm.free()
    return m
def box(x,X,y,Y,z,Z):
    return prism(x,X,[(y,z),(Y,z),(Y,Z),(y,Z)])
def boolean(m,t,op='DIFFERENCE'):
    a,b=[bpy.data.objects.new('temporary',mesh) for mesh in [m,t]]
    for ob in [a,b]:scene.collection.objects.link(ob)
    mod=a.modifiers.new('cut','BOOLEAN');mod.solver='EXACT';mod.operation=op;mod.object=b
    dg=bpy.context.evaluated_depsgraph_get()
    r=bpy.data.meshes.new_from_object(a.evaluated_get(dg))
    for ob in (a,b):bpy.data.objects.remove(ob,do_unlink=True)
    if op=='DIFFERENCE':
        for mesh in (m,t):bpy.data.meshes.remove(mesh)
    return r
def axes(p):return [round(float(c),5) for c in (p[0],p[2],-p[1])]
def add(stage,kind,m,color,row=0,axis=None,hinge=None,bevel=.022):
    sec=sections[stage-1];counts[sec]+=1
    name=f'Cabin_{sec}_{counts[sec]:02}_{kind}'
    bm=bmesh.new();bm.from_mesh(m)
    bmesh.ops.dissolve_limit(bm,angle_limit=.0001,verts=list(bm.verts),edges=list(bm.edges))
    bm.normal_update()
    if bevel:bmesh.ops.bevel(bm,geom=[e for e in bm.edges if e.is_convex and e.calc_face_angle(0)>.48],offset=bevel,segments=1,affect='EDGES',clamp_overlap=True)
    bmesh.ops.triangulate(bm,faces=list(bm.faces));bm.normal_update()
    assert all(e.is_manifold and e.is_contiguous for e in bm.edges) and all(v.is_manifold for v in bm.verts),name
    assert bm.calc_volume(signed=True)>0 and all(f.calc_area()>1e-10 for f in bm.faces),name
    seen=set();todo=[next(iter(bm.verts))]
    while todo:
        v=todo.pop()
        if v in seen:continue
        seen.add(v);todo.extend(e.other_vert(v) for e in v.link_edges)
    assert len(seen)==len(bm.verts),name
    bm.to_mesh(m);bm.free();m.update();m.name=name
    m.materials.clear();m.materials.append(mat)
    uv=m.uv_layers.new()
    for p in m.polygons:
        k=5 if axis is not None and abs(p.normal[axis])>.99 else color
        if kind=='RoofBoard' and p.normal.z<.65:k=8
        for j in p.loop_indices:uv.data[j].uv=((k%4+.5)/4,(k//4+.5)/4)
    pts=np.array([v.co[:] for v in m.vertices]);lo,hi=pts.min(0),pts.max(0)
    center=(lo+hi)/2
    pivot=Vector(center if hinge is None else hinge)
    m.transform(Matrix.Translation(-pivot))
    ob=bpy.data.objects.new(name,m);groups[sec].objects.link(ob);ob.location=pivot
    record=dict(name=name,level=1,kind=kind,section=sec,stage=stage,row=row,material='Glass' if kind=='Glass' else 'Wood',
                color=palette[color],center=axes(center),size=list(map(abs,axes(hi-lo))))
    for key in ('level','kind','section','stage','row','material','color'):ob[key]=record[key]
    rows.append(record);parts.append(ob)

for i in range(8):
    add(1,'Plank',box(-9.3,9.3,-7.4+1.85*i,-7.4+1.85*(i+1),0,1.2),[13,6,13,6][i%4],bevel=.04)

def roof_cut(m):
    return boolean(m,prism(-12,12,[(-12,9.6),(0,15.6),(12,9.6),(12,20),(-12,20)],1))
def log(axis,offset,a,b,z,Z,row,top=False):
    h=min(.27,(Z-z)*.3)
    shape=[(-.32,z),(.32,z),(.6,z+h),(.6,Z-h),(.32,Z),(-.32,Z),(-.6,Z-h),(-.6,z+h)]
    m=prism(a,b,[(offset+d,t) for d,t in shape],axis)
    # Each through log keeps a central tongue between the two crossing courses.
    for cross in ([-6.8,6.8] if axis else [-8.7,8.7]):
        if a<cross<b:
            for low,high in [(z-.1,z+.3),(Z-.3,Z+.1)]:
                if low<z and z==1.2:
                    if not axis:continue
                    high=2.1
                if low>Z-.31 and top:continue
                limits=(cross-.6,cross+.6,offset-1,offset+1)
                if axis:limits=limits[2:]+limits[:2]
                m=boolean(m,box(*limits,low,high))
    if top or row==8:m=roof_cut(m)
    add(min(4,2+(row-1)//3),'Log',m,(row*3+int(offset>0)+axis)%5,row,axis,bevel=.014)
for i in range(8):
    z=round(1.2+i*1.2,3);Z=round(z+1.2,3)
    front=[(-10,-5),(-.4,10)] if i<7 else [(-10,10)]
    if 3<=i<=5:front=[(-10,-5),(-.4,2.2),(6,10)]
    for a,b in front:log(0,-6.8,a,b,z,Z,i+1)
    log(0,6.8,-10,10,z,Z,i+1)
for x in (-8.7,8.7):
    for i in range(8):
        z=round(1.8+i*1.2,3)
        ranges=[(-8,-2.5),(1.3,8)] if x>0 and 2<=i<=4 else [(-8,8)]
        for a,b in ranges:log(1,x,a,b,z if i else 1.2,11.9 if i==7 else round(z+1.2,3),i+1,i==7)
# Taper each course to the roof planes.
for y in [-6.8,6.8]:
    for i in range(3):
        z=round(10.8+i*1.4,3);Z=min(15,round(z+1.4,3))
        w=8.1
        m=prism(-w,w,[(y-.46,z),(y+.46,z),(y+.6,z+.14),(y+.6,Z-.14),(y+.46,Z),(y-.46,Z),(y-.6,Z-.14),(y-.6,z+.14)])
        add(4,'Log',roof_cut(m),[2,1,4,2][i],9+i,0,bevel=0)
add(5,'Ridge',prism(-8.45,8.45,[(-1.2,15),(1.2,15),(0,15.6)],1),7)
for s in [-1,1]:
    for i in range(4):
        y=-8.6+i*4.3
        add(5,'RoofBoard',prism(y,y+4.3,[(0,15.6),(s*10.6,10.3),(s*10.6,10.95),(0,16.25)],1),[7,8,7,9,7][i],bevel=.066)
add(6,'DoorFrame',boolean(box(-5,-.4,-7.58,-6.18,1.2,9.6),box(-4.7,-.7,-8,-6,0,9.2)),12)
add(6,'Door',box(-4.7,-.72,-7.3,-6.94,1.2,9.2),10,hinge=(-4.7,-7.3,1.2))
for side in (False,True):
    a,z=(-2.5,4.2) if side else (2.2,4.8)
    def opening(u,v,d,e,l,h):
        return box(8.7+d,8.7+e,a+u,a+v,z+l,z+h) if side else box(a+u,a+v,-6.8-e,-6.8-d,z+l,z+h)
    add(6,'WindowFrame',boolean(opening(0,3.8,-.62,.78,0,3.6),opening(.3,3.5,-1,1,.3,3.3)),12)
    add(6,'Glass',opening(.3,3.5,.28,.44,.3,3.3),11,bevel=.01)
print('BUILT',len(parts),sum(len(o.data.polygons) for o in parts),flush=True)

def verify():
    from mathutils.bvhtree import BVHTree
    bpy.context.view_layer.update()
    assert len(parts)==len(set(o.name for o in parts))<=75
    meshes=[];limits=[];trees=[];links=[set() for o in parts]
    opening=box(-4.7,-.7,-8.1,-5.9,1.2,9.2)
    def collision(a,b):
        c=boolean(a,b,'INTERSECT')
        bm=bmesh.new();bm.from_mesh(c)
        v=abs(bm.calc_volume(signed=True))
        bm.free();bpy.data.meshes.remove(c)
        return v
    for i,o in enumerate(parts):
        m=o.data.copy();m.transform(o.matrix_world);meshes.append(m)
        pts=np.array([v.co[:] for v in m.vertices])
        trees.append(BVHTree.FromPolygons(pts.tolist(),[p.vertices[:] for p in m.polygons],epsilon=.00002))
        a,b=pts.min(0),pts.max(0);limits.append((a,b))
        if o['kind']!='Door' and b[2]>1.20001 and a[2]<9.2 and a[1]<-5.9 and b[0]>-4.7 and a[0]<-.7:
            assert collision(m,opening)<.00001,o.name
        for j,(l,h) in enumerate(limits[:-1]):
            extent=np.minimum(b,h)-np.maximum(a,l)
            if extent.min()<-.00002:continue
            if extent.min()>.00001:
                vol=collision(m,meshes[j])
                assert vol<.00002,(o.name,parts[j].name,vol)
            if trees[i].overlap(trees[j]) or any(trees[j].find_nearest(p.center,.00002)[0] is not None for p in m.polygons) or any(trees[j].find_nearest(v.co,.00002)[0] is not None for v in m.vertices) or any(trees[i].find_nearest(v.co,.00002)[0] is not None for v in meshes[j].vertices):
                links[i].add(j);links[j].add(i)
    base={i for i,(l,h) in enumerate(limits) if l[2]<1e-5}
    assert len(base)==8
    supported=set(base)
    for _ in parts:
        supported.update(j for i in list(supported) for j in links[i])
    assert len(supported)==len(parts),[o.name for i,o in enumerate(parts) if i not in supported]
    for i,o in enumerate(parts):
        if o['kind']=='Log':
            assert any(parts[j]['row']==o['row']-1 and parts[j]['kind'] in ('Plank','Log') for j in links[i]),(o.name,limits[i],[(parts[j].name,limits[j]) for j in links[i]],limits[i-1])
    print('VERIFIED',counts,'Grounded',len(supported),'Door clear',flush=True)
    for m in meshes+[opening]:bpy.data.meshes.remove(m)
verify()


for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        v=area.spaces.active
        v.shading.color_type='TEXTURE'
        v.region_3d.view_location=(0,0,8)
        v.region_3d.view_distance=34
        v.region_3d.view_rotation=Vector((-.63,1,-.23)).to_track_quat('-Z','Y')
scene.render.engine='CYCLES';scene.cycles.samples=6;scene.cycles.use_denoising=True
scene.view_settings.view_transform='Standard'
scene.render.resolution_percentage=100
scene.world=bpy.data.worlds.new('Daylight');scene.world.use_nodes=True
bg=scene.world.node_tree.nodes.get('Background')
bg.inputs[0].default_value=(1,.94,.89,1);bg.inputs[1].default_value=.76
bpy.ops.wm.save_as_mainfile(filepath=str(root/'Cabin.blend'))
(out/'Cabin.json').write_text(json.dumps(rows,indent=1)+'\n')
bpy.ops.export_scene.gltf(filepath=str(out/'Cabin.glb'),export_format='GLB',export_extras=True)
raw=(out/'Cabin.glb').read_bytes()
doc=json.loads(raw[20:20+struct.unpack_from('<I',raw,12)[0]])
assert len(doc['meshes'])==len(rows) and len(doc['images'])==1
nodes={n['name']:n for n in doc['nodes'] if 'mesh' in n}
for r in rows:
    n=nodes[r['name']]
    p=doc['meshes'][n['mesh']]['primitives'][0]
    acc=doc['accessors'][p['attributes']['POSITION']]
    lo,hi=np.array(acc['min']),np.array(acc['max'])
    assert np.allclose(hi-lo,r['size'],atol=1e-5)
    assert np.allclose((hi+lo)/2+n['translation'],r['center'],atol=1e-5)
    assert doc['accessors'][p['indices']]['count']<30000
print('GLB verified',flush=True)
bpy.ops.mesh.primitive_plane_add(size=1500,location=(0,0,-.004))
paper=bpy.data.materials.new('Sand');paper.use_nodes=True
paper.node_tree.nodes.get('Principled BSDF').inputs[0].default_value=(.82,.73,.64,1)
bpy.context.object.data.materials.append(paper)
bpy.ops.object.light_add(type='SUN')
sun=bpy.context.object;sun.data.energy=1.65;sun.data.angle=.35
sun.rotation_euler=Vector((-.38,.7,-1)).to_track_quat('-Z','Y').to_euler()
bpy.ops.object.camera_add()
cam=bpy.context.object;scene.camera=cam;cam.data.type='ORTHO'
def render(label,w,h,vec,span,target):
    scene.render.resolution_x=w;scene.render.resolution_y=h
    cam.data.ortho_scale=span
    cam.location=Vector(target)+Vector(vec).normalized()*160
    cam.rotation_euler=(-Vector(vec)).to_track_quat('-Z','Y').to_euler()
    scene.render.filepath=str(root/(label+'.png'))
    bpy.ops.render.render(write_still=True)
render('Cabin',1240,1000,(.67,-1,.245),31,(0,0,7.35))
for o,r in zip(parts,rows):
    x,z,ny=r['center'];y=-ny;k=r['kind']
    if k=='Plank':o.location.y+=y*.27
    elif k=='Log':
        side=r['size'][0]<1.3
        if side:o.location.x+=math.copysign(6.4,x)
        else:o.location.y+=math.copysign(6.4,y)
        o.location.z+=2.2+.68*(r['row']-1)
    elif k=='Ridge':o.location.z+=13
    elif k=='RoofBoard':
        o.location.x+=math.copysign(6,x)
        o.location.y+=y*.36
        o.location.z+=10.8
    else:
        side=x>8
        shift=12 if k in ('Glass','Door') else 8.6
        if side:o.location.x+=shift
        else:o.location.y-=shift
        o.location.z+=4
render('CabinExploded',1500,1500,(.72,-1,.61),58,(1,-1,13))

