"""Blender 5.3 background build. Units are studs. Local front is -Y. Pass -- --export to create the approved exports."""
import bpy, bmesh, math, json, struct, sys
from pathlib import Path
from collections import Counter
from mathutils import Vector, Matrix
import numpy as np
root=Path(__file__).resolve().parent
out=root/'export'
export_requested='--' in sys.argv and '--export' in sys.argv[sys.argv.index('--')+1:]
half_width,half_depth=16,12
ridge=10.6+half_depth*2/3
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
scene=bpy.context.scene
colors=dict(Slab='ACA69F',Stud='E3B177',Truss='E1AC70',Board='A7BB9A',Corner='FFF9F0',
 RoofDeck='635349',Shingle='373841',RoofTrim='FFFAF2',Window='FFFCF5',DoorFrame='FFFDF6',
 Door='B65540',Glass='537DA2',Knob='F7E9CD',Drywall='EFE3D6',FloorPlank='D69C61',
 PorchSlab='ADA398',PorchStep='BFB2A4',PorchPost='FFF9F0',PorchBeam='FFF9F0',
 PorchRail='FFF9F0',PorchRafter='E1AC70',PorchDeck='635349',PorchShingle='373841',PorchTrim='FFFAF2')
stages=['Slab','Stud','Board Corner','Truss','RoofDeck Shingle RoofTrim','Window DoorFrame Door','Drywall','FloorPlank',
        'PorchSlab PorchStep','PorchPost','PorchBeam','PorchRafter','PorchDeck',
        'PorchShingle PorchTrim','PorchRail']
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
    name=f'House2_{sec}_{k}_{counts[sec,k]:02}'
    stage=next(i for i,s in enumerate(stages,1) if k in s.split())
    mat=dict(Slab='Concrete',PorchSlab='Concrete',PorchStep='Concrete',
             Drywall='Drywall',Shingle='Asphalt',PorchShingle='Asphalt').get(k,'Wood')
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
            d=(half_width-abs(c.x)) if sec in ('Left','Right') else (half_depth-abs(c.y))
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


put('Inside','Slab',box(-half_width,half_width,-half_depth,half_depth,0,.6),bev=.055)
def grooves(a,b,h):
    shape=[(.3,0),(0,0)]
    for i in range(1,math.ceil(h)):
        shape.extend([(0,i-.055),(.055,i),(0,i+.055)])
    return prism(a,b,shape+[(0,h),(.3,h)])
for sec,sign,side in [('Front',-1,False),('Back',1,False),('Left',-1,True),('Right',1,True)]:
    def wall(u,d,h):
        return (sign*(half_width-d),u,.6+h) if side else (u,sign*(half_depth-d),.6+h)
    def stud(a,b,h,t):
        put(sec,'Stud',box(a,b,.3,1.1,h,t),wall)
    front=sec=='Front'
    windows=[-12,-6,6,12] if front else [0] if side else [-7.5,7.5]
    openings=[(x-2,x+2,3,7) for x in windows]
    if front:openings.append((-2,2,0,8))
    edge=(half_depth-1.1) if side else (half_width-.3)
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
        if any(a<start and end<b for start,end,_,_ in openings):
            assert math.isclose(b-a,4.4)
            continue
        n=math.ceil((b-a)/3)
        for j in range(1,n):
            x=a+j*(b-a)/n;stud(x-.2,x+.2,.4,9.6)
    for x in posts:stud(x-.2,x+.2,.4,9.6)
    for k in ['Board','Drywall']:
        outer=k=='Board'
        if side:
            w=half_depth-(.7 if outer else 1.35)
            edges=[-w,-3.2,3.2,w]
        else:
            w=half_width-(.7 if outer else 1.1)
            edges=[-w,-9,-3,3,9,w] if front else [-w,-10.2,-4.75,4.75,10.2,w]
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
            put(sec,'Corner',box(half_depth-.7,half_depth,0,.3,0,10),corner,
                join=[box(half_depth-.3,half_depth,.2,.7,0,10)])
        rise=half_depth*2/3
        cutter=swap(prism(-1,1,[(-half_depth,0),(0,rise),(half_depth,0),
                                 (half_depth+1,rise+1),(-half_depth-1,rise+1)]))
        edges=np.linspace(-half_depth,half_depth,5)
        for l,r in zip(edges,edges[1:]):
            height=rise-min(abs(l),abs(r))*2/3
            put(sec,'Board',grooves(l,r,height),lambda u,d,h:wall(u,d,h+10),
                cuts=[cutter],bev=.009)


for x in np.linspace(-15.35,15.35,5):
    rise=half_depth*2/3
    voids=[prism(x-1,x+1,[(s*.21,.46),(s*(half_depth-1.52),.46),(s*.21,rise-.6933333)])
           for s in (-1,1)]
    put('Roof','Truss',prism(x-.28,x+.28,[(-half_depth,0),(half_depth,0),(0,rise)]),
        lambda x,y,h:(x,y,h+10.6),cuts=voids)

deck_edge=half_width+.55
trim_edge=half_width+.75
shingle_edge=half_width+.8
eave=half_depth+1
for s in (-1,1):
    def roof(x,d,t):return x,s*d,ridge-d*2/3+t
    for a,b in ((-deck_edge,0),(0,deck_edge)):
        put('Roof','RoofDeck',box(a,b,0,eave,0,.22),roof)
    for a,b in ((-trim_edge,-deck_edge),(deck_edge,trim_edge)):
        put('Roof','RoofTrim',box(a,b,0,eave,-.19,.22),roof)
    for a,b in ((-trim_edge,0),(0,trim_edge)):
        put('Roof','RoofTrim',box(a,b,eave,eave+.19,-.19,.22),roof)
    course_edges=np.linspace(0,eave,8)
    for j,(u,v) in enumerate(zip(course_edges,course_edges[1:])):
        seams=np.linspace(-shingle_edge,shingle_edge,9)
        if j%2:
            seams=np.r_[-shingle_edge,seams[:-1]+shingle_edge/8,shingle_edge]
        line=[(u,.22),(v,.22),(v,.36),(v+.16,.36),(v+.16,.49),(u+.16,.36),(u,.36)]
        if j==6:
            line=[(u,.22),(eave+.25,.22),(eave+.25,.49),(u+.16,.36),(u,.36)]
        for a,b in zip(seams,seams[1:]):
            put('Roof','Shingle',prism(a,b,line),roof,bev=.018)
for a,b in zip(np.linspace(-shingle_edge,shingle_edge,9)[:-1],np.linspace(-shingle_edge,shingle_edge,9)[1:]):
    put('Roof','Shingle',prism(a,b,[(-.15,ridge+.26),(0,ridge+.36),(.15,ridge+.26),
                                   (.15,ridge+.40),(0,ridge+.50),(-.15,ridge+.40)]),bev=.012)

inner_x=half_width-1.35
inner_y=half_depth-1.35
ceiling_x=np.linspace(-inner_x,inner_x,5)
ceiling_y=np.linspace(-inner_y,inner_y,4)
for a,b in zip(ceiling_x,ceiling_x[1:]):
    for c,d in zip(ceiling_y,ceiling_y[1:]):
        put('Inside','Drywall',box(a,b,c,d,10.35,10.6))
put('Inside','FloorPlank',box(-2,2,-half_depth,-inner_y,.6,.7),bev=.013)
floor_y=np.linspace(-inner_y,inner_y,15)
for j,(c,d) in enumerate(zip(floor_y,floor_y[1:])):
    seams=[-inner_x,-9.75,-4.875,0,4.875,9.75,inner_x]
    if j%2:
        seams=[-inner_x,-12.2,-7.32,-2.44,2.44,7.32,12.2,inner_x]
    for a,b in zip(seams,seams[1:]):
        put('Inside','FloorPlank',box(a,b,c,d,.6,.7),bev=.013)


def porch(x,d,z):return x,-half_depth-d,z
def porch_roof(x,d,z):return porch(x,d,10.055-(d-1.25)/40+z)

# Recess the step into the porch footprint. The slab remains one continuous piece.
put('Porch','PorchSlab',box(-16,16,0,8,0,.6),porch,
    cuts=[box(-3.7,3.7,6.9,9,-1,1)],bev=.035)
put('Porch','PorchStep',box(-3.7,3.7,6.9,8,0,.3),porch,bev=.035)

front_posts=(-14.9,-4.45,4.45,14.9)
back_posts=(front_posts[0],front_posts[-1])
for p,q,positions in ((1.25,1.9,back_posts),(7,7.55,front_posts)):
    for x in positions:
        top=[(p,porch_roof(x,p,-.28)[2]),(q,porch_roof(x,q,-.28)[2])]
        put('Porch','PorchPost',prism(x-.40,x+.40,[(p,.6),(q,.6),*top[::-1]]),porch)
    ends=(-15.45,-8,0,8,15.45) if positions==front_posts else (-15.45,0,15.45)
    for a,b in zip(ends,ends[1:]):
        put('Porch','PorchBeam',box(a,b,p,q,-.28,0),porch_roof)
for x in (-14.9,-10.5,-6.25,-2.1,2.1,6.25,10.5,14.9):
    put('Porch','PorchRafter',box(x-.20,x+.20,1.9,7,-.28,0),porch_roof,bev=0)
deck_y=(1.25,3.55,5.90,8.25)
for a,b in ((-16.15,0),(0,16.15)):
    for c,d in zip(deck_y,deck_y[1:]):
        put('Porch','PorchDeck',box(a,b,c,d,0,.18),porch_roof,bev=0)
for a,b in ((-16.35,-16.15),(16.15,16.35)):
    put('Porch','PorchTrim',box(a,b,1.25,8.25,-.22,.18),porch_roof)
for a,b in ((-16.35,0),(0,16.35)):
    put('Porch','PorchTrim',box(a,b,8.25,8.43,-.22,.18),porch_roof)
for j,(u,v) in enumerate(zip(deck_y,deck_y[1:])):
    seams=np.linspace(-16.4,16.4,9)
    if j%2:
        seams=np.r_[-16.4,seams[:-1]+16.4/8,16.4]
    line=[(u,.18),(v,.18),(v,.285),(v+.12,.285),(v+.12,.37),(u+.12,.285),(u,.285)]
    if j==2:
        line=[(u,.18),(8.47,.18),(8.47,.37),(u+.12,.285),(u,.285)]
    for a,b in zip(seams,seams[1:]):
        put('Porch','PorchShingle',prism(a,b,line),porch_roof,bev=.012)

# Rail panels touch the square posts and rest on their own short balusters.
for a,b in ((-14.5,-4.85),(4.85,14.5)):
    feet=np.linspace(a+.50,b-.50,4)
    posts=[box(x-.14,x+.14,7.13,7.42,.6,3.14) for x in feet]
    put('Porch','PorchRail',box(a,b,7.025,7.525,3.07,3.45),porch,
        join=[*posts,box(a,b,7.09,7.46,1.03,1.29)],bev=0)

bpy.context.view_layer.update()
tri=[len(o.data.polygons) for o in objects]
print('TOTAL',len(items),sum(tri),max(tri),flush=True)
print('KINDS',json.dumps(Counter(r['kind'] for r in items)),flush=True)
print('COLORS',json.dumps(colors),flush=True)


def check():
    assert len(set(r['name'] for r in items))==len(items)<=450
    assert max(tri)<=1000 and sum(tri)<=60000
    world=[]; low=[]; high=[]
    for ob,r in zip(objects,items):
        assert ob.name==r['name']
        m=ob.data.copy();m.transform(ob.matrix_world)
        bm=bmesh.new();bm.from_mesh(m)
        assert all(v.is_manifold for v in bm.verts) and all(e.is_contiguous and e.is_manifold for e in bm.edges),ob.name
        assert all(f.calc_area()>1e-10 for f in bm.faces),ob.name
        assert bm.calc_volume(signed=True)>0,ob.name
        assert len(m.materials)==(2 if r['kind'] in ('Window','Door') else 1),ob.name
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
    assert np.allclose(low[0],[-half_width,-half_depth,0]) and np.allclose(high[0],[half_width,half_depth,.6])
    for k in ['Stud','Corner']:
        ids=[i for i,r in enumerate(items) if r['kind']==k]
        assert np.isclose(max(high[i][2] for i in ids)-min(low[i][2] for i in ids),10)
    porch_floor=[i for i,r in enumerate(items) if r['kind'] in ('PorchSlab','PorchStep')]
    assert np.allclose(np.min([low[i] for i in porch_floor],0),[-16,-20,0])
    assert np.allclose(np.max([high[i] for i in porch_floor],0),[16,-12,.6])
    overhead=[i for i,r in enumerate(items)
              if r['section']=='Porch' and r['kind'] in
              ('PorchBeam','PorchRafter','PorchDeck','PorchShingle','PorchTrim')]
    main_eave=[i for i,r in enumerate(items)
               if r['section']=='Roof' and r['kind']=='RoofTrim' and low[i][1]<-half_depth]
    clearance=min(low[i][2] for i in overhead+main_eave)-.6
    assert clearance>=9,clearance
    porch_obstacles=[i for i,r in enumerate(items) if r['section']=='Porch' and i not in porch_floor]
    entry_low=np.array([-2,-half_depth-5,.6])
    entry_high=np.array([2,-half_depth,9.6])
    for i in porch_obstacles:
        assert min(np.minimum(high[i],entry_high)-np.maximum(low[i],entry_low))<.00001,items[i]
    # Hinge on the outer left edge. Sweep the slab and knob out through 90 degrees.
    door=next(o for o in objects if o['Kind']=='Door')
    for degree in range(91):
        rot=Matrix.Rotation(-math.radians(degree),3,'Z')
        swept=[rot@v.co+door.location for v in door.data.vertices]
        for p in swept:
            assert p.x<2 and (p.y<-half_depth-.19 or p.x>=-2.00001),degree
        a,b=bounds(swept)
        for i in porch_obstacles:
            assert min(np.minimum(b,high[i])-np.maximum(a,low[i]))<.00001,(degree,items[i])
    print(f'Porch headroom {clearance:.3f}; 5-stud approach and 90-degree door swing clear',flush=True)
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


if export_requested:
    (out/'House2.json').write_text(json.dumps(items,indent=1)+'\n')
    bpy.ops.export_scene.gltf(filepath=str(out/'House2.glb'),export_format='GLB',export_extras=True)
    data=(out/'House2.glb').read_bytes()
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
    sys.exit(0)
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        v=area.spaces.active
        v.shading.color_type='MATERIAL'
        v.region_3d.view_location=(0,0,8)
        v.region_3d.view_distance=55
        v.region_3d.view_rotation=Vector((-.52,1,-.29)).to_track_quat('-Z','Y')
bpy.context.preferences.filepaths.file_preview_type="NONE"
bpy.ops.wm.save_as_mainfile(filepath=str(root/'House2.blend'))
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
        for i,direction in enumerate(((.30,-1,.22),(-.51,1,.34))):
            path=str(Path(td)/f'{i}.png')
            render(1000,880,51,direction,(0,-2.7,8.5),path)
            img=bpy.data.images.load(path)
            pixels=np.empty(880*1000*4,dtype=np.float32)
            img.pixels.foreach_get(pixels);views.append(pixels.reshape(880,1000,4))
        sheet=bpy.data.images.new('Corners',width=2004,height=880)
        sheet.pixels.foreach_set(np.concatenate([views[0],np.ones((880,4,4),dtype=np.float32),views[1]],axis=1).ravel())
        sheet.filepath_raw=str(root/'House2.png');sheet.file_format='PNG';sheet.save()
pair()


# Lay the carry pieces flat in rows by section and kind.
def rx(a):return Matrix.Rotation(a,3,'X')
def rz(a):return Matrix.Rotation(a,3,'Z')
half=math.pi/2
flat=rx(-half)
layout={}
for ob,r in zip(objects,items):
    sec,k=r['section'],r['kind']
    rotation=Matrix.Identity(3)
    if sec in ('Front','Back','Left','Right'):
        angle={'Front':0,'Back':math.pi,'Left':half,'Right':-half}[sec]
        rotation=flat@rz(angle)
    elif sec=='Roof' and k=='Truss':
        rotation=flat@rz(-half)
    elif sec=='Roof' and abs(r['center'][2])>.1:
        angle=math.pi if r['center'][2]<0 else 0
        rotation=rx(-math.atan(2/3))@rz(angle)
    elif k in ('PorchPost','PorchRail'):
        rotation=flat
    lo,hi=bounds([(rotation@v.co)[:] for v in ob.data.vertices])
    layout.setdefault((sec,k),[]).append((ob,rotation,lo,hi))

sections=('Roof','Porch','Front','Back','Left','Right','Inside')
width=250
x=y=row_depth=0
last_section=None
for (section,kind),entries in sorted(layout.items(),key=lambda entry:sections.index(entry[0][0])):
    if last_section is not None and last_section!=section:
        x,y,row_depth=0,y+row_depth+3,0
    last_section=section
    for ob,rotation,lo,hi in entries:
        w,d=hi[:2]-lo[:2]
        if x+w>width:
            x,y,row_depth=0,y+row_depth+1.05,0
        ob.rotation_euler=rotation.to_euler()
        ob.location=(x-lo[0],-y-hi[1],.1-lo[2])
        x+=w+1.05
        row_depth=max(row_depth,d)
    x+=1.6
height=y+row_depth
scene.cycles.samples=4
scene.cycles.use_denoising=False
mat.use_nodes=True
mat.node_tree.nodes.get('Principled BSDF').inputs[0].default_value=(.26,.31,.36,1)
pixels_x=2200
pixels_y=max(1000,round(pixels_x*(height+8)/(width+8)))
render(pixels_x,pixels_y,max(width,height)+8,
       (0,-.05,1),(width/2,-height/2,0),'House2Exploded.png')
