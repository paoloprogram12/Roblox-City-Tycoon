"""Build the breakable house vacancy sign and mailbox. Run in background Blender with --python blender/house_props.py."""
import bpy,bmesh,math,json,struct
from mathutils import Vector,Matrix
from pathlib import Path
from collections import Counter
import numpy as np
root=Path(__file__).resolve().parent
out=root/'export'
out.mkdir(exist_ok=True)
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

from mathutils.bvhtree import BVHTree
def begin(label):
    global scene,name,objects,items
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version=0
    bpy.context.preferences.filepaths.file_preview_type='NONE'
    scene=bpy.context.scene
    name=label;objects=[];items=[]
def piece(k,m,c,bevel=.014,material='Wood',pivot=None):
    label=f'{name}_{len(items)+1:02}_{k}'
    bm=bmesh.new();bm.from_mesh(m)
    bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.00001)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bmesh.ops.dissolve_limit(bm,angle_limit=.00001,verts=list(bm.verts),edges=list(bm.edges))
    bm.normal_update()
    bmesh.ops.bevel(bm,geom=[e for e in bm.edges if e.calc_face_angle(0)>.48],offset=bevel,segments=1,affect='EDGES',clamp_overlap=True)
    bmesh.ops.triangulate(bm,faces=list(bm.faces));bm.normal_update()
    assert all(e.is_contiguous and e.is_manifold for e in bm.edges) and all(v.is_manifold for v in bm.verts),label
    assert bm.calc_volume(signed=True)>0 and all(f.calc_area()>1e-11 for f in bm.faces),label
    seen=set();todo=[next(iter(bm.verts))]
    while todo:
        v=todo.pop()
        if v in seen:continue
        seen.add(v);todo.extend(e.other_vert(v) for e in v.link_edges)
    assert len(seen)==len(bm.verts),label
    bm.to_mesh(m);bm.free();m.update();m.name=label
    mat=bpy.data.materials.get(c) or bpy.data.materials.new(c)
    mat.diffuse_color=(*[(int(c[i:i+2],16)/255)**2.2 for i in (0,2,4)],1)
    mat.use_nodes=True
    bs=mat.node_tree.nodes.get('Principled BSDF')
    bs.inputs[0].default_value=mat.diffuse_color;bs.inputs['Roughness'].default_value=.67
    m.materials.clear();m.materials.append(mat)
    pts=np.array([v.co[:] for v in m.vertices])
    lo,hi=pts.min(0),pts.max(0);mid=(lo+hi)/2
    origin=Vector(mid if pivot is None else pivot)
    m.transform(Matrix.Translation(-origin))
    o=bpy.data.objects.new(label,m);scene.collection.objects.link(o);o.location=origin
    o['Kind']=k;o['Resource']=material;o['Breakable']=True
    objects.append(o)
    items.append(dict(name=label,kind=k,material=material,color=c,center=axes(mid),
        size=list(map(abs,axes(hi-lo))),pivot=axes(origin),contacts=[]))
def rod(a,b,u,z,r,axis=0,n=20):
    # Facets at the cardinal points provide a genuine flat seat.
    return prism(a,b,[(u+r*math.cos(t)/math.cos(math.pi/n),z+r*math.sin(t)/math.cos(math.pi/n))
        for t in [(2*i+1)*math.pi/n for i in range(n)]],axis)
WHITE='F7F6F8'
RED='E82E27'
def sign():
    piece('Post',box(-.32,.32,-.32,.32,0,2.45),WHITE,.024)
    # Four removable rails around the recessed enamel panel.
    for z in (2.45,4.52):
        piece('Rail',box(-2.32,2.32,-.31,.31,z,z+.25),WHITE,.017)
    for x in (-2.32,2.07):
        piece('Stile',box(x,x+.25,-.31,.31,2.7,4.52),WHITE,.017)
    piece('Board',box(-2.07,2.07,-.225,.225,2.7,4.52),'D90B13',.012,'Metal')
    font=bpy.data.fonts.load('/System/Library/Fonts/Supplemental/Arial Black.ttf')
    widths=[.68,.68,.62,.68,.62,.56]
    widths=[v*.89 for v in widths]
    left=-(sum(widths)+.26)/2
    for letter,w in zip('VACANT',widths):
        f=bpy.data.curves.new('glyph','FONT');f.font=font;f.body=letter
        f.extrude=.04;f.resolution_u=4
        ob=bpy.data.objects.new('letter',f);scene.collection.objects.link(ob)
        dg=bpy.context.evaluated_depsgraph_get()
        m=bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        bpy.data.objects.remove(ob,do_unlink=True);bpy.data.curves.remove(f)
        pts=np.array([v.co[:] for v in m.vertices]);lo=pts.min(0);span=pts.max(0)-lo
        for v in m.vertices:
            x,y,z=(np.array(v.co)-lo)/span
            v.co=(left+w*x,-.225-.045*z,3.2+.82*y)
        piece('Letter'+letter,m,'FFFFFF',.008)
        left+=w+.052
def arc(r):
    return [(r*math.cos(i*math.pi/12),3.72+r*math.sin(i*math.pi/12)) for i in range(13)]
def arch(r,z):
    return [(-r,z),(r,z)]+arc(r)
def mail():
    piece('Post',box(-.30,.30,-.30,.30,0,2.48),WHITE,.026)
    def metal(k,m,c=WHITE,b=.012,p=None):
        piece(k,m,c,b,'Metal',pivot=p)
    metal('Floor',box(-1,1,-1.2,1.28,2.48,2.60))
    for x in (-1,.88):
        metal('Side',box(x,x+.12,-1.2,1.28,2.60,3.72))
    metal('Roof',prism(-1.2,1.28,arc(1)+arc(.88)[::-1],1))
    metal('Back',prism(1.28,1.4,arch(1,2.48),1))
    outer=prism(-1.4,-1.2,arch(1,2.48),1)
    hole=prism(-1.5,-1.1,arch(.77,2.70),1)
    metal('Frame',boolean(outer,hole),b=.021)
    metal('Door',prism(-1.326,-1.21,arch(.754,2.70),1),'FDFBFA',.012,(0,-1.326,2.70))
    metal('Handle',box(-.235,.235,-1.505,-1.326,3.69,3.92),'383638',.031)
    # The arm pivots between a short axle and the red retaining button.
    metal('Axle',rod(1,1.065,-.62,3.23,.155),RED)
    flag=[(-.705,3.13),(-.535,3.13),(-.535,4.015),(.24,4.015),(.24,4.45),(-.705,4.45)]
    metal('Flag',prism(1.065,1.17,flag),RED,.02,(1.1175,-.62,3.23))
    metal('Button',rod(1.17,1.285,-.62,3.23,.215),RED,.018)
def verify():
    bpy.context.view_layer.update()
    meshes=[];bounds=[];trees=[]
    for i,o in enumerate(objects):
        m=o.data.copy();m.transform(o.matrix_world)
        pts=np.array([v.co[:] for v in m.vertices])
        low,high=pts.min(0),pts.max(0)
        t=BVHTree.FromPolygons(pts.tolist(),[p.vertices[:] for p in m.polygons],epsilon=.00001)
        for j,(l,h) in enumerate(bounds):
            d=min(np.minimum(h,high)-np.maximum(l,low))
            if d<-.00001:continue
            if d>.00001:
                overlap=boolean(m,meshes[j],'INTERSECT')
                bm=bmesh.new();bm.from_mesh(overlap)
                assert abs(bm.calc_volume(signed=True))<1e-7,(o.name,objects[j].name)
                bm.free();bpy.data.meshes.remove(overlap)
            if t.overlap(trees[j]) or any(trees[j].find_nearest(v.co,.00002)[0] is not None for v in m.vertices) or any(t.find_nearest(v.co,.00002)[0] is not None for v in meshes[j].vertices):
                items[i]['contacts'].append(objects[j].name)
                items[j]['contacts'].append(o.name)
        meshes.append(m);trees.append(t);bounds.append((low,high))
    supported={objects[0].name}
    for _ in items:
        supported.update(r['name'] for r in items if supported.intersection(r['contacts']))
    assert len(supported)==len(items),[i['name'] for i in items if i['name'] not in supported]
    for m in meshes:bpy.data.meshes.remove(m)
    print('CHECK',name,len(items),sum(len(o.data.polygons) for o in objects),flush=True)

def save():
    verify()
    for area in bpy.context.screen.areas:
        if area.type=='VIEW_3D':
            v=area.spaces.active;v.shading.color_type='MATERIAL'
            v.region_3d.view_location=(0,0,2.3);v.region_3d.view_distance=7
            v.region_3d.view_rotation=Vector((-.44,1,-.22)).to_track_quat('-Z','Y')
    scene.render.engine='CYCLES';scene.cycles.samples=6;scene.cycles.use_denoising=True
    scene.view_settings.view_transform='Standard'
    scene.world=bpy.data.worlds.new('Day');scene.world.use_nodes=True
    bg=scene.world.node_tree.nodes.get('Background');bg.inputs[0].default_value=(1,.95,.89,1);bg.inputs[1].default_value=.79
    bpy.ops.wm.save_as_mainfile(filepath=str(root/(name+'.blend')))
    (out/(name+'.json')).write_text(json.dumps(items,indent=1)+'\n')
    path=out/(name+'.glb')
    bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',export_extras=True)
    raw=path.read_bytes();d=json.loads(raw[20:20+struct.unpack_from('<I',raw,12)[0]])
    nodes={n['name']:n for n in d['nodes'] if 'mesh' in n}
    assert len(nodes)==len(items)
    for r in items:
        n=nodes[r['name']]
        acc=d['accessors'][d['meshes'][n['mesh']]['primitives'][0]['attributes']['POSITION']]
        lo,hi=np.array(acc['min']),np.array(acc['max'])
        assert np.allclose(hi-lo,r['size'],atol=.00001)
        assert np.allclose((hi+lo)/2+n['translation'],r['center'],atol=.00001)
    bpy.ops.mesh.primitive_plane_add(size=500,location=(0,0,-.001))
    p=bpy.data.materials.new('Studio');p.use_nodes=True
    p.node_tree.nodes.get('Principled BSDF').inputs[0].default_value=(.56,.53,.54,1)
    bpy.context.object.data.materials.append(p)
    bpy.ops.object.light_add(type='SUN')
    sun=bpy.context.object;sun.data.energy=1.22;sun.data.angle=.42
    sun.rotation_euler=Vector((.78,.62,-1)).to_track_quat('-Z','Y').to_euler()
    bpy.ops.object.camera_add()
    cam=bpy.context.object;scene.camera=cam;cam.data.type='ORTHO'
    scene.render.resolution_x=scene.render.resolution_y=960
    def render(suffix,span,target,vec):
        cam.data.ortho_scale=span
        cam.location=Vector(target)+Vector(vec)*45
        cam.rotation_euler=(-Vector(vec)).to_track_quat('-Z','Y').to_euler()
        scene.render.filepath=str(root/(name+suffix+'.png'))
        bpy.ops.render.render(write_still=True)
    sign=name=='HouseSign'
    render('',5.86 if sign else 5.8,(0,0,2.42 if sign else 2.41),(.23,-1,.21) if sign else (.74,-1,.27))
    for o,r in zip(objects,items):
        k=r['kind'];x,h,z=r['center']
        if k=='Post':continue
        if sign:
            o.location.z+=1.08
            if k=='Rail':o.location.z+=.56 if h>4 else -.56
            if k=='Stile':o.location.x+=.68 if x>0 else -.68
            if k.startswith('Letter'):o.location+=Vector((x*.21,-2.27,-.83))
        else:
            o.location.z+=.48
            if k=='Side':o.location+=Vector((x*.68,0,.54))
            if k=='Roof':o.location.z+=1.5
            if k=='Back':o.location.y+=1.1
            if k=='Frame':o.location.y-=.86
            if k=='Door':o.location.y-=2.21
            if k=='Handle':o.location.y-=3.24
            if k in ('Axle','Button','Flag'):o.location+=Vector(({'Axle':1.05,'Flag':1.55,'Button':2.04}[k],0,.54))
    render('Exploded',8 if sign else 9.4,(0,-.66,2.95) if sign else (.22,-.68,3.5),(.48,-1,.58) if sign else (1,-1,.55))
for label,make in [('HouseSign',sign),('HouseMailbox',mail)]:
    begin(label);make();save()

