"""Blender 5.3 background build. Units are studs. Local front is -Y."""
import bpy, bmesh, math, json, struct, sys
from pathlib import Path
from collections import Counter
from mathutils import Vector, Matrix
import numpy as np
root=Path(__file__).resolve().parent
out=root/'export'
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
scene=bpy.context.scene
colors=dict(Slab='ACA69F',Stud='E3B177',Truss='E1AC70',Board='FFDE86',Corner='FFF9F0',
 RoofDeck='635349',Shingle='373841',RoofTrim='FFFAF2',Window='FFFCF5',DoorFrame='FFFDF6',
 Door='D41D21',Glass='537DA2',Knob='F7E9CD',Drywall='EFE3D6',FloorPlank='D69C61')
stages=['Slab','Stud','Board Corner','Truss','RoofDeck Shingle RoofTrim','Window DoorFrame Door','Drywall','FloorPlank']
mats={}
def paint(k):
    if k in mats:return mats[k]
    m=bpy.data.materials.new(k)
    rgb=[(int(colors[k][i:i+2],16)/255)**2.2 for i in (0,2,4)]
    alpha=.58 if k=='Glass' else 1
    m.diffuse_color=(*rgb,alpha)
    m.use_nodes=True
    p=m.node_tree.nodes.get('Principled BSDF')
    p.inputs['Base Color'].default_value=(*rgb,1)
    p.inputs['Alpha'].default_value=alpha
    p.inputs['Roughness'].default_value=.24 if k=='Glass' else .74
    mats[k]=m
    return m
objects=[]; items=[]; counts=Counter(); groups={}
identity=lambda x,y,z:(x,y,z)

def prism(a,b,profile):
    n=len(profile)
    return ([(x,y,z) for x in (a,b) for y,z in profile],
            [list(range(n)),list(range(n,2*n))]+[[i,(i+1)%n,n+(i+1)%n,n+i] for i in range(n)])
def box(a,b,c,d,e,f):
    assert a<b and c<d and e<f
    return prism(a,b,[(c,e),(d,e),(d,f),(c,f)])
def swap(g):
    v,f=g
    return [(y,x,z) for x,y,z in v],f
def raw(g,fn=identity):
    v,f=g
    m=bpy.data.meshes.new('solid')
    m.from_pydata([fn(*p) for p in v],[],f)
    bm=bmesh.new();bm.from_mesh(m)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(m);bm.free()
    return m
def boolean(mesh,tool,op):
    a,b=[bpy.data.objects.new('temp',m) for m in (mesh,tool)]
    for ob in (a,b):scene.collection.objects.link(ob)
    mod=a.modifiers.new('cut','BOOLEAN');mod.solver='EXACT';mod.operation=op;mod.object=b
    dg=bpy.context.evaluated_depsgraph_get()
    result=bpy.data.meshes.new_from_object(a.evaluated_get(dg))
    for ob in (a,b):bpy.data.objects.remove(ob,do_unlink=True)
    return result
def bounds(pts):
    a=np.array(pts)
    return a.min(0),a.max(0)
axes=lambda v:[round(float(x),5) for x in (v[0],v[2],-v[1])]
def put(sec,k,g,fn=identity,cuts=(),bev=.024,hinge=None,join=()):
    counts[sec,k]+=1
    name=f'House_{sec}_{k}_{counts[sec,k]:02}'
    stage=next(i for i,s in enumerate(stages,1) if k in s.split())
    mat=dict(Slab='Concrete',Drywall='Drywall',Shingle='Asphalt').get(k,'Wood')
    mesh=raw(g,fn)
    for op,tools in [('UNION',join),('DIFFERENCE',cuts)]:
        for shape in tools:
            tool=raw(shape,fn)
            new=boolean(mesh,tool,op)
            for m in (mesh,tool):bpy.data.meshes.remove(m)
            mesh=new
    bm=bmesh.new();bm.from_mesh(mesh)
    if cuts or join:
        bmesh.ops.dissolve_limit(bm,angle_limit=.0001,verts=list(bm.verts),edges=list(bm.edges))
    mesh.materials.clear()
    mesh.materials.append(paint(k))
    if k in ('Window','Door'):
        mesh.materials.append(paint('Glass' if k=='Window' else 'Knob'))
        for f in bm.faces:
            c=f.calc_center_median()
            d=(12-abs(c.x)) if sec in ('Left','Right') else (9-abs(c.y))
            if (k=='Window' and min(abs(d-.48),abs(d-.57))<1e-5) or (k=='Door' and d<-.061):
                f.material_index=1
        assert any(f.material_index==1 for f in bm.faces)
    bm.normal_update()
    if bev:
        bmesh.ops.bevel(bm,geom=[e for e in bm.edges if e.calc_face_angle(0)>.45],offset=bev,
                         segments=1,affect='EDGES',clamp_overlap=True)
    bm.normal_update()
    assert all(e.is_manifold and e.is_contiguous for e in bm.edges) and all(v.is_manifold for v in bm.verts),name
    assert bm.calc_volume(signed=True)>0,name
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(mesh);bm.free();mesh.update()
    mesh.name=name
    lo,hi=bounds([v.co[:] for v in mesh.vertices])
    center=(lo+hi)/2
    origin=Vector(hinge if hinge else center)
    mesh.transform(Matrix.Translation(-origin))
    ob=bpy.data.objects.new(name,mesh);ob.location=origin
    if stage not in groups:
        groups[stage]=bpy.data.collections.new(f'{stage:02} '+stages[stage-1])
        scene.collection.children.link(groups[stage])
    groups[stage].objects.link(ob)
    row=dict(name=name,kind=k,section=sec,stage=stage,material=mat,center=axes(center),
             size=list(map(abs,axes(hi-lo))),color=colors[k])
    for key in ['kind','section','stage','material','color']:ob[key.title()]=row[key]
    objects.append(ob);items.append(row)


put('Inside','Slab',box(-12,12,-9,9,0,.6),bev=.055)
def grooves(a,b,h):
    shape=[(.3,0),(0,0)]
    for i in range(1,math.ceil(h)):
        shape.extend([(0,i-.055),(.055,i),(0,i+.055)])
    return prism(a,b,shape+[(0,h),(.3,h)])
for sec,sign,side in [('Front',-1,False),('Back',1,False),('Left',-1,True),('Right',1,True)]:
    def wall(u,d,h):
        return (sign*(12-d),u,.6+h) if side else (u,sign*(9-d),.6+h)
    def stud(a,b,h,t):
        put(sec,'Stud',box(a,b,.3,1.1,h,t),wall)
    front=sec=='Front'
    windows=[-7,7] if front else [0]
    openings=[(x-2,x+2,3,7) for x in windows]
    if front:openings.append((-2,2,0,8))
    edge=7.9 if side else 11.7
    stud(-edge,edge,9.6,10)
    if front:
        stud(-edge,-2,0,.4);stud(2,edge,0,.4)
    else:stud(-edge,edge,0,.4)
    posts=[-edge+.2,edge-.2]
    for a,b,h,t in openings:
        posts.extend([a-.2,b+.2])
        stud(a,b,t,t+.45)
        stud((a+b)/2-.2,(a+b)/2+.2,t+.45,9.6)
        if h:
            stud(a,b,h-.4,h)
            stud((a+b)/2-.2,(a+b)/2+.2,.4,h-.4)
    posts.sort()
    for a,b in zip(posts,posts[1:]):
        if b-a>4.5:
            n=round((b-a)/3)
            for j in range(1,n):
                x=a+j*(b-a)/n;stud(x-.2,x+.2,.4,9.6)
    for x in posts:stud(x-.2,x+.2,.4,9.6)
    for k in ['Board','Drywall']:
        outer=k=='Board'
        w=(8.3 if side else 11.3) if outer else (7.65 if side else 10.9)
        edges=[-w,0,w] if side else [-w,-3.65,3.65,w]
        for l,r in zip(edges,edges[1:]):
            cuts=[box(a,b,-1,2,h if h else -1,t) for a,b,h,t in openings if a<r and b>l]
            put(sec,k,grooves(l,r,10) if outer else box(l,r,1.1,1.35,0,10),wall,cuts=cuts,bev=.012 if outer else .024)
    for x in windows:
        # Continuous surround and muntins with four independently glazed lights.
        holes=[]
        for a,b in [(x-2,x-.09),(x+.09,x+2)]:
            for h,t in [(3,4.91),(5.09,7)]:
                holes.extend([box(a,b,-1,.48,h,t),box(a,b,.57,2,h,t)])

        # Recessed sash through the opening, projecting exterior casing.
        put(sec,'Window',box(x-2.32,x+2.32,-.17,0,2.68,7.32),wall,
            cuts=holes,join=[box(x-2,x+2,-.04,1.37,3,7),box(x-2.18,x+2.18,1.35,1.47,2.82,7.18)],bev=.016)
    if front:
        put(sec,'DoorFrame',box(-2.39,2.39,-.19,0,0,8.4),wall,cuts=[box(-2,2,-1,1,-1,8)])
        knob=prism(-.48,-.03,[(1.35+.31*math.cos(i*math.pi/8),3.85+.31*math.sin(i*math.pi/8)) for i in range(16)])
        put(sec,'Door',box(-2,1.984,-.06,.23,.1,8),wall,join=[swap(knob)],hinge=wall(-2,-.06,.1),bev=.038)
    if side:
        for s in [-1,1]:
            def corner(u,d,h):return wall(s*u,d,h)
            put(sec,'Corner',box(8.3,9,0,.3,0,10),corner,join=[box(8.7,9,.2,.7,0,10)])
        for l,r in [(-9,0),(0,9)]:
            cutter=swap(prism(-1,1,[(-9,0),(0,6),(9,0),(10,8),(-10,8)]))
            put(sec,'Board',grooves(l,r,6),lambda u,d,h:wall(u,d,h+10),cuts=[cutter],bev=.009)


for i in range(4):
    x=-11.35+i*22.7/3
    voids=[prism(x-1,x+1,[(s*.21,.46),(s*7.48,.46),(s*.21,5.3066667)]) for s in [-1,1]]
    put('Roof','Truss',prism(x-.28,x+.28,[(-9,0),(9,0),(0,6)]),
        lambda x,y,h:(x,y,h+10.6),cuts=voids)
for s in [-1,1]:
    def roof(x,d,t):return (x,s*d,16.6-d*2/3+t)
    put('Roof','RoofDeck',box(-12.55,12.55,0,10,0,.22),roof)
    for end in [-1,1]:
        a,b=sorted([12.55*end,12.75*end])
        put('Roof','RoofTrim',box(a,b,0,10,-.19,.22),roof)
    put('Roof','RoofTrim',box(-12.75,12.75,10,10.19,-.19,.22),roof)
    for j in range(5):
        seams=np.linspace(-12.8,12.8,7)
        if j%2:seams=np.r_[-12.8,seams[:-1]+12.8/6,12.8]
        u=2*j;v=u+2
        # Stepped underside seats on the following course.
        line=[(u,.22),(v,.22),(v,.36),(v+.16,.36),(v+.16,.49),(u+.16,.36),(u,.36)]
        if j==4:line=[(u,.22),(10.25,.22),(10.25,.49),(u+.16,.36),(u,.36)]
        for a,b in zip(seams,seams[1:]):
            put('Roof','Shingle',prism(a,b,line),roof,bev=.018)
for a in np.linspace(-12.8,12.8,7)[:-1]:
    put('Roof','Shingle',prism(a,a+25.6/6,[(-.15,16.86),(0,16.96),(.15,16.86),(.15,17),(0,17.1),(-.15,17)]),bev=.012)
for i,j in [(i,j) for i in range(3) for j in range(2)]:
    x=-10.65+i*7.1;y=-7.65+j*7.65
    put('Inside','Drywall',box(x,x+7.1,y,y+7.65,10.35,10.6))
put('Inside','FloorPlank',box(-2,2,-9,-7.65,.6,.7),bev=.013)
for j in range(10):
    y=-7.65+j*1.53
    seams=[-10.65,-5.325,0,5.325,10.65] if j%2 else [-10.65,-7,-1,5,10.65]
    for a,b in zip(seams,seams[1:]):
        put('Inside','FloorPlank',box(a,b,y,y+1.53,.6,.7),bev=.013)
bpy.context.view_layer.update()
tri=[len(o.data.polygons) for o in objects]
print('TOTAL',len(items),sum(tri),max(tri),flush=True)


def check():
    assert len(set(r['name'] for r in items))==len(items)<300
    assert max(tri)<1000 and sum(tri)<40000
    world=[]; low=[]; high=[]
    for ob,r in zip(objects,items):
        assert ob.name==r['name']
        m=ob.data.copy();m.transform(ob.matrix_world)
        bm=bmesh.new();bm.from_mesh(m)
        assert all(v.is_manifold for v in bm.verts) and all(e.is_contiguous and e.is_manifold for e in bm.edges),ob.name
        assert all(f.calc_area()>1e-10 for f in bm.faces),ob.name
        seen=set();todo=[next(iter(bm.verts))]
        while todo:
            v=todo.pop()
            if v in seen:continue
            seen.add(v);todo.extend(e.other_vert(v) for e in v.link_edges)
        assert len(seen)==len(bm.verts),ob.name
        bm.free()
        lo,hi=bounds([v.co[:] for v in m.vertices])
        assert np.allclose(r['size'],np.abs(axes(hi-lo)),atol=.00002)
        assert np.allclose(r['center'],axes((hi+lo)/2),atol=.00002)
        world.append(m);low.append(lo);high.append(hi)
    assert np.allclose(low[0],[-12,-9,0]) and np.allclose(high[0],[12,9,.6])
    for k in ['Stud','Corner']:
        ids=[i for i,r in enumerate(items) if r['kind']==k]
        assert np.isclose(max(high[i][2] for i in ids)-min(low[i][2] for i in ids),10)
    # Hinge on the outer left edge. Sweep the slab and knob out through 90 degrees.
    door=next(o for o in objects if o['Kind']=='Door')
    for degree in range(91):
        rot=Matrix.Rotation(-math.radians(degree),3,'Z')
        for v in door.data.vertices:
            p=rot@v.co+door.location
            assert p.x<2 and (p.y<-9.19 or p.x>=-2.00001),degree
    errors=[];tests=0
    for i,a in enumerate(world):
        for j in range(i):
            if min(np.minimum(high[i],high[j])-np.maximum(low[i],low[j]))<=.00001:continue
            tests+=1
            intersection=boolean(a,world[j],'INTERSECT')
            bm=bmesh.new();bm.from_mesh(intersection)
            volume=abs(bm.calc_volume(signed=True));bm.free()
            bpy.data.meshes.remove(intersection)
            if volume>1e-5:errors.append((objects[i].name,objects[j].name,volume))
    print('Boolean pairs',tests,'errors',errors[:15],flush=True)
    assert not errors
    for m in world:bpy.data.meshes.remove(m)
check()


(out/'House.json').write_text(json.dumps(items,indent=1)+'\n')
bpy.ops.export_scene.gltf(filepath=str(out/'House.glb'),export_format='GLB',export_extras=True)
data=(out/'House.glb').read_bytes()
doc=json.loads(data[20:20+struct.unpack_from('<I',data,12)[0]])
assert len(doc['meshes'])==len(items) and not doc.get('images')
nodes={n['name']:n for n in doc['nodes'] if 'mesh' in n}
for r in items:
    node=nodes[r['name']]
    primitives=doc['meshes'][node['mesh']]['primitives']
    pos=[doc['accessors'][p['attributes']['POSITION']] for p in primitives]
    a=np.min([p['min'] for p in pos],0); b=np.max([p['max'] for p in pos],0)
    assert np.allclose(b-a,r['size'],atol=.00002),r
    assert np.allclose((a+b)/2+node.get('translation',[0,0,0]),r['center'],atol=.00002),r
assert sum(doc['accessors'][p['indices']]['count'] for m in doc['meshes'] for p in m['primitives'])==3*sum(tri)
print('GLB verified',flush=True)
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        v=area.spaces.active
        v.shading.color_type='MATERIAL'
        v.region_3d.view_location=(0,0,8)
        v.region_3d.view_distance=41
        v.region_3d.view_rotation=Vector((-.52,1,-.29)).to_track_quat('-Z','Y')
bpy.context.preferences.filepaths.file_preview_type="NONE"
bpy.ops.wm.save_as_mainfile(filepath=str(root/'House.blend'))
scene.render.engine='CYCLES'
scene.cycles.samples=6;scene.cycles.use_denoising=True
scene.render.resolution_percentage=100
scene.view_settings.view_transform='Standard'
scene.world=bpy.data.worlds.new('Studio');scene.world.use_nodes=True
bg=scene.world.node_tree.nodes.get('Background')
bg.inputs[0].default_value=(1,.97,.94,1);bg.inputs[1].default_value=.86
bpy.ops.object.camera_add()
cam=bpy.context.object;scene.camera=cam;cam.data.type='ORTHO'
bpy.ops.object.light_add(type='SUN')
sun=bpy.context.object;sun.data.energy=1.65;sun.data.angle=.28
bpy.ops.mesh.primitive_plane_add(size=2000,location=(0,0,-.005))
paper=bpy.context.object
mat=bpy.data.materials.new('Paper');mat.diffuse_color=(.94,.88,.82,1)
paper.data.materials.append(mat)
def render(w,h,span,direction,center,file=None):
    scene.render.resolution_x=w;scene.render.resolution_y=h
    cam.data.ortho_scale=span
    cam.location=Vector(center)+Vector(direction).normalized()*230
    cam.rotation_euler=(-Vector(direction)).to_track_quat('-Z','Y').to_euler()
    sun.rotation_euler=Vector((.42,-direction[1]*.65,-1)).to_track_quat('-Z','Y').to_euler()
    if file:scene.render.filepath=str(root/file)
    bpy.ops.render.render(write_still=bool(file))
# Render both cameras to a single contact sheet in memory.
def pair():
    import tempfile
    with tempfile.TemporaryDirectory() as td:
        views=[]
        for i,s in enumerate([1,-1]):
            path=str(Path(td)/f'{i}.png')
            render(1000,880,35,(.53*s,-s,.28),(0,0,7.6),path)
            img=bpy.data.images.load(path)
            pixels=np.empty(880*1000*4,dtype=np.float32)
            img.pixels.foreach_get(pixels);views.append(pixels.reshape(880,1000,4))
        sheet=bpy.data.images.new('Corners',width=2004,height=880)
        sheet.pixels.foreach_set(np.concatenate([views[0],np.ones((880,4,4),dtype=np.float32),views[1]],axis=1).ravel())
        sheet.filepath_raw=str(root/'House.png');sheet.file_format='PNG';sheet.save()
pair()


# Lay out the actual carry objects in aligned courses for inspection.
def rx(a):return Matrix.Rotation(a,3,'X')
def rz(a):return Matrix.Rotation(a,3,'Z')
half=math.pi/2
flat=rx(-half)
def place(ob,x,y,R=Matrix.Identity(3)):
    ob.rotation_euler=R.to_euler()
    lo,hi=bounds([(R@v.co)[:] for v in ob.data.vertices])
    ob.location=(x-(lo[0]+hi[0])/2,y-(lo[1]+hi[1])/2,.1-lo[2])
for ob,r in zip(objects,items):
    sec,k=r['section'],r['kind']
    x,z,ny=r['center'];y=-ny
    if sec=='Roof':
        s=1 if y>0 else -1
        col=-38 if s==-1 else -5
        rot=rx(-math.atan(2/3))@rz(math.pi if s==1 else 0)
        if k=='Truss':
            place(ob,31,25+8*int(ob.name[-2:])-8,flat@rz(-half))
        elif k=='Shingle' and abs(y)<.1:place(ob,-21+x*1.13,56)
        elif k=='Shingle':place(ob,col-s*x*1.11,46+(5-abs(y))*1.56,rot)
        else:
            place(ob,col-s*x*1.14,29-(1 if abs(y)>10 else 0)+(5-abs(y))*1.21,rot)
    elif sec=='Inside':
        if k=='Slab':place(ob,-33,-50)
        elif k=='FloorPlank':place(ob,x*1.13,-50+y*1.25)
        else:place(ob,33+x*1.15,-50+y*1.2)
    else:
        base,az={'Front':(-39,0),'Back':(-10,math.pi),'Left':(16,half),'Right':(39,-half)}[sec]
        local=rz(az)@Vector((x,y,z))
        u=local.x
        R=flat@rz(az)
        if k=='Corner':place(ob,base+math.copysign(10.4,u),10,R)
        elif k=='Board':place(ob,base+u*1.12,10+z-5.6+(.65 if z>10.6 else 0),R)
        elif k=='Stud':place(ob,base+u*1.095,-16+(z-5.6)*1.13,R)
        elif k=='Drywall':place(ob,base+u*1.12,-30,R)
        elif k=='Window':place(ob,base+u*1.52,-4,R)
        else:place(ob,base+(3 if k=='Door' else -3),-4,R)
mat.use_nodes=True;mat.node_tree.nodes.get("Principled BSDF").inputs[0].default_value=(.26,.31,.36,1)
render(1900,2100,125,(0,-.34,1),(0,-1,0),'HouseExploded.png')

