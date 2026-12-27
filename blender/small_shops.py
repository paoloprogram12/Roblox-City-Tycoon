"""Small shops in studs. Run blender --background --factory-startup --python blender/small_shops.py.
Add a builder and palette set to SHOPS below. Front is -Y, Studio maps XYZ to -X,Z,Y.
"""
import bpy,bmesh,json,math,struct
import numpy as np
from mathutils import Vector
from itertools import product
from pathlib import Path
from collections import Counter
ROOT=Path(__file__).resolve().parent
OUT=ROOT/'export'
OUT.mkdir(exist_ok=True)

# Same welded boundary construction and manifest convention as city_blocks.py.
def mesh(key,vertices,faces,tiles):
    xyz=np.array(vertices,dtype=float)
    low=xyz.min(0); span=np.ptp(xyz,axis=0)
    coords=(xyz-low)/span
    m=bpy.data.meshes.new(key)
    m.from_pydata((xyz-low-span/2).tolist(),[],faces); m.update()
    m.materials.append(mat)
    uv=m.uv_layers.new()
    for p,t in zip(m.polygons,tiles):
        normal=np.array(p.normal)
        axis=np.argmax(abs(normal))
        u,v=[(1,2),(0,2),(0,1)][axis]
        if t=='glass' and axis!=1: t=3
        raised=t=='return'
        if raised:t='brick'
        a,b,w,h=regions[t]
        for li in p.loop_indices:
            co=coords[m.loops[li].vertex_index]
            s,r=co[u],co[v]
            if t=='glass' and normal[1]>0: s=1-s
            if t=='brick':
                # UV distance in studs, including the one-stud side returns at the corners.
                x,y,z=xyz[m.loops[li].vertex_index]
                offset=1 if key in ('SideA','BaseSideA') else 0
                u0=(x+offset) if axis!=0 else (y if normal[0]>0 else 1-y)
                if raised:
                    # Use the parent brick's flat color on every exposed reveal.
                    cx,_,cz=np.mean(xyz[list(p.vertices)],axis=0)
                    u0=cx+offset
                    z=cz
                    if axis==0:u0-=normal[0]*.20
                    if axis==2:z-=normal[2]*.20
                s,r=u0/16,z/12
            uv.data[li].uv=((a+s*w)/1024,(b+r*h)/1024)
    bm=bmesh.new(); bm.from_mesh(m)
    assert all(e.is_manifold and e.is_contiguous for e in bm.edges),key
    assert all(v.is_manifold for v in bm.verts) and bm.calc_volume(signed=True)>0,key
    seen=set(); stack=[bm.verts[:][0]]
    while stack:
        v=stack.pop()
        if v not in seen:
            seen.add(v); stack.extend(e.other_vert(v) for e in v.link_edges)
    assert len(seen)==len(bm.verts), key
    bm.free()
    meshes[key]=m; sizes[key]=span.tolist()
    return key

def solid(key,boxes):
    """Extract only the outside boundary of a rectilinear solid. Weld all grid corners."""
    volumes[key]=[b[:6] for b in boxes]
    axes=[sorted({b[i] for b in boxes for i in (2*k,2*k+1)}) for k in range(3)]
    cells={}; points={}; faces=[]; tiles=[]
    for b in boxes:
        ranges=[range(a.index(b[2*k]),a.index(b[2*k+1])) for k,a in enumerate(axes)]
        for cell in product(*ranges):
            assert cell not in cells,(key,cell)
            cells[cell]=b[6]
    for cell,t in cells.items():
        for axis,sign in product(range(3),(-1,1)):
            other=list(cell); other[axis]+=sign
            if tuple(other) in cells: continue
            face=[]
            for u,v in [(0,0),(1,0),(1,1),(0,1)]:
                p=list(cell); p[axis]+=int(sign>0)
                p[(axis+1)%3]+=u; p[(axis+2)%3]+=v
                point=tuple(a[i] for a,i in zip(axes,p))
                face.append(points.setdefault(point,len(points)))
            faces.append(face if sign==1 else face[::-1]); tiles.append(t)
    return mesh(key,list(points),faces,tiles)

def box(key,t):
    return solid(key,[(0,1,0,1,0,1,t)])

def put(key,kind,center,size=None,turn=0,material='Concrete',parent=None,slide=0,decor=False):
    size=size or sizes[key]
    label=kind if parent else f'{kind}_{len(rows):03}'
    role='Decor' if decor else {'Window':'Panel','Lobby':'Panel','DoorL':'Panel','DoorR':'Panel','Door':'Panel','Barrier':'Panel'}.get(kind,kind)
    if parent: role='Panel'
    row=dict(name=label,mesh=key,kind=role,floor=level,center=center,size=size,turn=turn,material=material,parent=parent,slide=slide)
    rows.append(row)
    o=bpy.data.objects.new(label if not parent else parent+'_'+label,meshes[key])
    (ornaments if decor else folder).objects.link(o)
    assembled.append(o);o.location=center; o.scale=np.array(size)/sizes[key]; o.rotation_euler.z=turn*math.pi/2
    o['Floor']=level; o['Kind']=role; o['Material']=material
    if parent: o['Helper']=True; o['Wall']=parent; o['Slide']=slide
    return label

def export(suffix,selection=False):
    path=OUT/(name+suffix+'.glb')
    bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=selection,export_yup=True)
    raw=path.read_bytes()
    doc=json.loads(raw[20:20+struct.unpack_from('<I',raw,12)[0]])
    assert len(doc['images'])==1 and len(doc['materials'])==1
    if selection:
        assert len(doc['meshes'])==len(bpy.context.selected_objects)<=16
        if suffix=='Walls':assert {n['name'] for n in doc['nodes']}==set(RELIEF)

def validate():
    """Test actual solid cells, including apertures, in assembled coordinates."""
    def bounds(row):
        key=row['mesh']
        box=np.array([[-.5,.5]*3]).reshape(-1,3,2)
        if key in volumes:
            box=np.array(volumes[key],dtype=float).reshape(-1,3,2)
            box=(box-box[:,:,0].min(0)[None,:,None])/np.array(sizes[key])[None,:,None]-.5
        box*=np.array(row['size'])[None,:,None]
        for _ in range(row['turn']):
            box=np.stack([-box[:,1,::-1],box[:,0,:],box[:,2,:]],axis=1)
        return box+np.array(row['center'])[None,:,None]
    boxes=[bounds(r) for r in rows]
    low=np.array([b[:,:,0].min(0) for b in boxes])
    high=np.array([b[:,:,1].max(0) for b in boxes])
    graph=[set() for _ in rows]
    for i,A in enumerate(boxes):
        for j in np.where((np.minimum(high,high[i])-np.maximum(low,low[i])).min(axis=1)>=-1e-5)[0]:
            if j<=i: continue
            B=boxes[j]
            overlap=np.minimum(A[:,None,:,1],B[None,:,:,1])-np.maximum(A[:,None,:,0],B[None,:,:,0])
            assert not np.any(overlap.min(axis=2)>1e-5),(rows[i],rows[j])
            if np.any((overlap.min(axis=2)>-1e-5)&((overlap>1e-5).sum(axis=2)>=2)):
                graph[i].add(j); graph[j].add(i)
    reached=set(np.where(low[:,2]<1e-5)[0])
    todo=list(reached)
    while todo:
        for j in graph[todo.pop()]-reached:
            todo.append(j); reached.add(j)
    assert len(reached)==len(rows),[rows[i]['name'] for i in range(len(rows)) if i not in reached][:10]
    def clear(lo,hi):
        for r,A in zip(rows,boxes):
            if r['parent']: continue
            d=np.minimum(A[:,:,1],hi)-np.maximum(A[:,:,0],lo)
            assert not (d.min(axis=1)>1e-5).any(),r

    if name=='BrickApartments':return boxes,clear
    assert np.all(low[:,:2]>=-18.00001) and np.all(high[:,:2]<=18.00001)
    assert abs(low[:,2].min())<1e-5 and high[:,2].max()<=14
    return boxes,clear

def check_store():
    boxes,clear=validate()
    assert Counter(r['kind'] for r in rows if not r['parent'])==dict(Column=4,Slab=4,Panel=9,Decor=11)
    clear([-3.75,-18,0],[3.75,14,9.25])
    assert len({tuple(r['center']) for r in rows if r['kind']=='Column'})==4
    for r,A in zip(rows,boxes):
        assert r['floor']==1
        if r['kind']=='Column':
            assert r['size']==(2.4,2.4,11) and list(map(abs,r['center']))==[12,12,5.5]
        if r['kind']=='Slab':
            assert r['size']==(14,14,1) and list(map(abs,r['center']))==[7,7,11.5]
        if r['kind']=='Panel' and not r['parent']:
            assert r['size'][1:]==(1,12) and np.max(abs(A[:,:2,:]))==15
        if r['slide']:
            # Studio +X is Blender -X. Check the full swept volume against stationary geometry.
            assert abs(r['slide'])==3.75 and r['slide']*r['center'][0]<0
            swept=A.copy()
            swept[:,0,0]-=max(0,r['slide']);swept[:,0,1]-=min(0,r['slide'])
            for q,B in zip(rows,boxes):
                if q['slide']:continue
                d=np.minimum(swept[:,None,:,1],B[None,:,:,1])-np.maximum(swept[:,None,:,0],B[None,:,:,0])
                assert not (d.min(2)>1e-5).any(),q
            assert abs(r['center'][0]-r['slide'])-r['size'][0]/2>=3.75
    print('Checked 30 x 30 shell, supported parts, 7.5 x 9.25 clear entry and door sweep',flush=True)

def atlas(variants):
    images=[];first=None
    for suffix,colors in variants:
        a=np.ones((1024,1024,4),np.float32)
        for i,c in enumerate(colors):
            x=i%4*256;y=i//4*128
            a[y:y+128,x:x+256,:3]=[int(c[j:j+2],16)/255 for j in (0,2,4)]
            regions[i]=(x+8,y+8,240,112)
        y,x=np.mgrid[0:768,0:1024]
        glow=(((x-y*1.13)>35)&((x-y*1.13)<220))|(((x-y*1.13)>530)&((x-y*1.13)<590))
        t=.12+.83*(1-y/768)+.06*np.cos(x/230)
        a[256:,:,:3]=np.array([.055,.31,.50])+t[:,:,None]*[.11,.38,.39]+glow[:,:,None]*[.12,.09,.06]
        a[256:,:,3]=np.where(glow,.84,.68)
        regions['glass']=(8,264,1008,752)
        if name=='BrickApartments':
            # One texel scale for every facade. Three complete running-bond pairs per floor.
            yy,xx=np.mgrid[:480,:672]
            u=(xx-16+.5)/36;v=(yy-16+.5)/36
            # The same deterministic bond is used for all three palettes. At
            # half-brick joins the cells at either side of a panel share a shade.
            course=np.floor(v/2).astype(int)
            along=u+2.5*(course%2)
            column=np.floor(along/5).astype(int)
            joint=(np.minimum(along%5,5-along%5)<.1)|(np.minimum(v%2,2-v%2)<.1)
            rng=np.random.default_rng(102)
            shades=rng.permutation(np.tile([.952,.984,1.016,1.048],6)).reshape(6,4)
            shades[1::2,2:]=shades[1::2,:1]
            brightness=shades[course%6,column%4]
            base=np.array([int(colors[0][i:i+2],16)/255 for i in (0,2,4)])
            mortar=base*.42+np.array([.96,.90,.81])*.58
            a[256:736,:672,:3]=np.where(joint[:,:,None],mortar,brightness[:,:,None]*base)
            a[256:736,:672,3]=1
            regions['brick']=(16,272,576,432)
            sy,sx=np.mgrid[:288,:1024]
            band=((sx-2.4*sy)%960<165)
            a[736:,:,:3]=np.array([.05,.43,.68])+(1-sy/288)[:,:,None]*[.11,.25,.22]+band[:,:,None]*[.115,.09,.07]
            a[736:,:,3]=np.where(band,.84,.71)
            regions['glass']=(8,752,1008,264)
        if first is None:first=a.copy()
        else:
            diff=(a!=first).any(2)
            if name=='BrickApartments':
                diff[256:736,:672]=False
                diff[:128,:256]=False
                assert not diff.any()
            assert not diff[256:].any() and not diff[:128,256:].any() and not diff[128:256,512:].any()
        im=bpy.data.images.new(name+suffix,width=1024,height=1024,alpha=True)
        # Fracture faces sample UV corners. Keep the final fill inside the 8 px gutter.
        for y,x in product((0,1018),repeat=2):
            a[y:y+6,x:x+6]=(142/255,138/255,132/255,1)
        im.pixels.foreach_set(a.ravel());im.update()
        im.filepath_raw=str(OUT/(name+suffix+'.png'));im.file_format='PNG';im.save();im.pack()
        images.append(im)
    m=bpy.data.materials.new(name);m.use_nodes=True
    tree=m.node_tree;tex=tree.nodes.new('ShaderNodeTexImage');tex.image=images[0]
    bs=tree.nodes.get('Principled BSDF');bs.inputs['Roughness'].default_value=.68
    tree.links.new(tex.outputs[0],bs.inputs['Base Color']);tree.links.new(tex.outputs[1],bs.inputs['Alpha'])
    m.surface_render_method='BLENDED';m.use_backface_culling=True
    return m

def stripe(key,tile):
    # The sloping cover and curved valance share a single boundary.
    verts=[];faces=[];n=12
    for i in range(n+1):
        x=-2+4*i/n
        bottom=10.28-.82*math.sin(math.pi*i/n)**.53
        verts.extend([(x,-15,11.82),(x,-18,10.84),(x,-18,bottom),(x,-15,bottom)])
    for i in range(n):
        for j in range(4):
            a=4*i+j;b=4*i+(j+1)%4
            faces.append([a,b,b+4,a+4])
    faces.extend([[3,2,1,0],[4*n+j for j in range(4)]])
    # Check winding for the end caps in the YZ plane.
    mesh(key,verts,faces,[tile]*len(faces))

def corner_store():
    box('Column',6);box('Slab',7);box('Rim',1);box('Pane','glass')
    solid('Plain',[(0,1,0,1,0,1,1),(0,1,0,1,1,12,0)])
    def cell(a,b,c,d,t):return (a,b,0,1,c,d,t)
    solid('Window',[cell(0,10,0,1,1),cell(0,10,1,2.15,0),cell(0,10,9.25,12,0),
        cell(0,.55,2.15,9.25,0),cell(9.45,10,2.15,9.25,0),
        cell(.55,9.45,2.15,2.6,2),cell(.55,9.45,8.8,9.25,2),
        cell(.55,1,2.6,8.8,2),cell(9,9.45,2.6,8.8,2)])
    door=[cell(0,10,9.75,12,0),cell(.75,9.25,9.25,9.75,2)]
    for a,b,c,d in [(0,.75,.75,1.25),(9.25,10,8.75,9.25)]:
        door.extend([cell(a,b,0,1,1),cell(a,b,1,9.75,0),cell(c,d,0,9.25,2)])
    solid('Door',door)
    for key,a in [('DoorFrame',3.45),('RightFrame',0)]:
        solid(key,[(0,3.75,0,.2,0,.34,2),(0,3.75,0,.2,8.91,9.25,2),
             (0,.3,0,.2,.34,8.91,2),(3.45,3.75,0,.2,.34,8.91,2),(a,a+.3,-.17,0,3.75,5,1)])
    stripe('Stripe',4);stripe('Cream',5)
    for x,y in product((-12,12),repeat=2):
        put('Column','Column',(x,y,5.5),(2.4,2.4,11))
    for x,y in product((-7,7),repeat=2):
        put('Slab','Slab',(x,y,11.5),(14,14,1))
    for s in (-1,1):
        w=put('Window','Window',(10*s,-14.5,6),(10,1,12))
        put('Pane','Pane',(10*s,-14.69,5.7),(8,.08,6.2),material='Glass',parent=w)
        put('Plain','Panel',(7.5*s,14.5,6),(15,1,12),2)
        for y in (-7,7):put('Plain','Panel',(14.5*s,y,6),(14,1,12),1 if s>0 else 3)
    w=put('Door','Door',(0,-14.5,6),(10,1,12))
    for s in (-1,1):
        put('DoorFrame' if s<0 else 'RightFrame','DoorFrame',(s*1.875,-15.185,4.625),material='Metal',parent=w,slide=-s*3.75)
        put('Pane','DoorGlass',(s*1.875,-15.10,4.625),(3.15,.08,8.57),material='Glass',parent=w,slide=-s*3.75)
        put('Rim','Rim',(0,s*14.5,12.68),(30.6,1.6,1.36),decor=True)
        put('Rim','Rim',(s*14.5,0,12.68),(27.4,1.6,1.36),1,decor=True)
    for j in range(7):
        put('Stripe' if j%2==0 else 'Cream','Awning',((j-3)*4,-16.5,10.64),decor=True)
    check_store()


def palette(wall,stripe):
    return [wall,'798291','485365','26445C',stripe,'FFF0D2','9D9D98','5C636F']

SHOPS={'CornerStore':(corner_store,[('',palette('FFB234','D83130')),
    ('Teal',palette('15A19B','F07D29')),('Brick',palette('B85039','298754'))])}

def render_views():
    scene.render.engine='CYCLES';scene.cycles.samples=8;scene.cycles.use_denoising=True
    scene.render.resolution_percentage=100
    scene.render.resolution_x=1200;scene.render.resolution_y=960
    scene.view_settings.view_transform='Standard'
    scene.world=bpy.data.worlds.new('Daylight');scene.world.use_nodes=True
    bg=scene.world.node_tree.nodes.get('Background')
    bg.inputs[0].default_value=(1,.97,.94,1);bg.inputs[1].default_value=.72
    bpy.ops.mesh.primitive_plane_add(size=1600,location=(0,0,-.01))
    paper=bpy.data.materials.new('Sand');paper.use_nodes=True
    paper.node_tree.nodes.get('Principled BSDF').inputs[0].default_value=(.85,.76,.69,1)
    bpy.context.object.data.materials.append(paper)
    bpy.ops.object.light_add(type='SUN')
    sun=bpy.context.object;sun.data.energy=1.55;sun.data.angle=.33
    sun.rotation_euler=Vector((-.42,.8,-1)).to_track_quat('-Z','Y').to_euler()
    bpy.ops.object.camera_add()
    cam=bpy.context.object;scene.camera=cam;cam.data.type='ORTHO'
    def render(suffix,scale,focus,vec):
        cam.data.ortho_scale=scale
        cam.location=Vector(focus)+Vector(vec)*160
        cam.rotation_euler=(-Vector(vec)).to_track_quat('-Z','Y').to_euler()
        scene.render.filepath=str(ROOT/(name+suffix+'.png'))
        bpy.ops.render.render(write_still=True)
    if name=='BrickApartments':
        tex=next(n for n in mat.node_tree.nodes if n.type=='TEX_IMAGE')
        original=tex.image
        sun.rotation_euler=Vector((-.84,.55,-1)).to_track_quat('-Z','Y').to_euler()
        for suffix in ('','Tan','Brown'):
            tex.image=bpy.data.images[name+suffix]
            render(suffix+'Front',54,(0,0,18),(.055,-1,.065))
            render(suffix+'Wall',18,(-7.5,-14.9,18),(.46,-1,.23))
        tex.image=original
        render('',69,(1,0,18),(.56,-1,.26))
        for o,r in zip(assembled,rows):
            k=r['kind'];x,y,z=r['center'];f=r['floor']
            o.location.z+=(f-1)*13
            if k=='Slab':o.location+=Vector((.28*x,.28*y,6))
            elif k=='Panel':
                if abs(y)>=14:
                    o.location+=Vector((x*.25,math.copysign(7 if not r['parent'] else 11 if r['name']!='DoorGlass' else 14,y),0))
                else:o.location+=Vector((math.copysign(7,x),y*.25,0))
            elif k=='Decor':
                if r['mesh']=='Rim':o.location+=Vector((x*.29,y*.29,11))
                else:o.location+=Vector((14 if r['mesh']=='Stairs' else 10,0,5 if r['mesh']=='Stairs' else 0))
        render('Exploded',119,(4,0,35),(.53,-1,.46))
        return
    render('',49,(0,-1,6.4),(.43,-1,.27))
    for o,r in zip(assembled,rows):
        x,y,z=r['center'];k=r['kind']
        if k=='Slab':o.location+=Vector((x*.25,y*.25,8))
        elif k=='Panel':
            if y< -14:
                distance=9 if not r['parent'] else {'Pane':13,'DoorFrame':15,'DoorGlass':18}[r['name']]
                o.location+=Vector((x*.28,-distance,0))
            elif y>14:o.location+=Vector((x*.28,9,0))
            else:o.location+=Vector((math.copysign(9,x),y*.28,0))
        elif r['mesh']=='Rim':o.location+=Vector((x*.35,y*.35,14))
        elif k=='Decor':o.location+=Vector((x*.45,-11,8))
    render('Exploded',88,(0,-4,12),(.51,-1,.63))

def build(label,builder,variants):
    global name,level,scene,folder,ornaments,regions,meshes,sizes,rows,volumes,mat,assembled
    name=label;level=1
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version=0
    bpy.context.preferences.filepaths.file_preview_type='NONE'
    scene=bpy.context.scene
    def group(label,parent):
        c=bpy.data.collections.new(label);parent.children.link(c);return c
    folder=group('Floor01',group('Pieces',scene.collection))
    ornaments=group('Decor',scene.collection)
    regions={};meshes={};sizes={};rows=[];volumes={};assembled=[]
    mat=atlas(variants)
    builder()
    tris={k:sum(len(p.vertices)-2 for p in m.polygons) for k,m in meshes.items()}
    print('CHECK',name,len(rows),tris,flush=True)
    (OUT/(name+'.json')).write_text(json.dumps(dict(colors=variants[0][1],triangles=tris,items=rows),indent=2))
    for area in bpy.context.screen.areas:
        if area.type=='VIEW_3D':
            v=area.spaces.active;v.shading.color_type='TEXTURE'
            v.region_3d.view_distance=55;v.region_3d.view_location=(0,0,18 if name=="BrickApartments" else 6)
            v.region_3d.view_rotation=Vector((-.43,1,-.27)).to_track_quat('-Z','Y')
    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/(name+'.blend')))
    export('')
    bpy.ops.object.select_all(action='DESELECT')
    for i,(key,m) in enumerate(meshes.items()):
        o=bpy.data.objects.new(key,m);scene.collection.objects.link(o)
        o.location=((i%4)*32,(i//4)*32,0);o.select_set(True)
    export('Kit',True)
    kit=list(bpy.context.selected_objects)
    if name=='BrickApartments':
        for ob in kit:ob.select_set(ob.name in RELIEF)
        export('Walls',True)
    for o in kit:bpy.data.objects.remove(o,do_unlink=True)
    render_views()


# (left edge of brick, course starting at zero), in the shared 5 x 2 bond.
# Each list is in facade coordinates including the 1-stud corner return.
RELIEF={
    'BaseBack':[(2.5,1),(5,2),(10,4),(7.5,5)],
    'BaseSideA':[(2.5,1),(5,2),(7.5,3),(10,4)],
    'SideA':[(5,2),(2.5,3),(5,4),(2.5,5)],
    'Window':[(0,0),(5,0),(2.5,5),(7.5,5)],
    'Door':[(2.5,5)], 'Lobby':[(2.5,5)],
}

def brick_wall(key,shape):
    # Opposite turns expose opposite faces of the very same side-wall asset.
    # The four brick positions there are through-bricks proud on both faces.
    side=key in ('SideA','BaseSideA')
    boxes=[]
    for x,X,y,Y,z,Z,t in shape:
        if t=='brick':
            y=.2
            if side:Y=.8
        boxes.append((x,X,y,Y,z,Z,t))
    for x,course in RELIEF[key]:
        assert (x+2.5*(course%2))%5==0
        l=x-int(side)+.10
        z=2*course+.10
        for a,b in ([(0,.2),(.8,1)] if side else [(0,.2)]):
            boxes.append((l,round(l+4.8,3),a,b,z,round(z+1.8,3),'return'))
    if key=='SideA':
        # Preserve flush contact on the bottom bed joint and the end mortar joint
        # where the two platforms and the stair stringer meet their supporting walls.
        for a,b in [(0,.2),(.8,1)]:
            boxes.extend([(0,14,a,b,0,.09,'brick'),(13.91,14,a,b,.09,12,'brick')])
    solid(key,boxes)

def apartment_windows(key,width,ground):
    mid=width/2
    # Keep the sill and header proud of the recessed glass, within the one-stud wall.
    l,r=mid-2.8,mid+2.8
    b,t=3.1,9.1
    shape=[]
    def rect(x,X,z,Z,c):shape.append((x,X,0,1,z,Z,c))
    if ground:rect(0,width,0,1.45,1)
    rect(0,width,1.45 if ground else 0,2.38,'brick')
    rect(0,width,9.82,12,'brick')
    for a,d in [(0,l-1),(r+1,width)]:rect(a,d,2.38,9.82,'brick')
    for a,d in [(l-1,l-.44),(r+.44,r+1)]:rect(a,d,b,t,'brick')
    for a,d in [(l-.44,l),(r,r+.44)]:rect(a,d,b,t,2)
    for z,Z in [(2.38,b),(t,9.82)]:rect(l-1,r+1,z,Z,1)
    # Mullions in front of the same continuous pane.
    shape.extend([(l,r,.06,.27,5.85,6.22,2),(mid-.14,mid+.14,.06,.27,6.22,t,2)])
    brick_wall(key,shape)

def apartment_entry():
    shape=[(0,10,0,1,9.78,12,'brick'),(.72,9.28,0,1,9.25,9.78,1)]
    for a,b,c,d in [(0,.72,.72,1.25),(9.28,10,8.75,9.28)]:
        shape.extend([(a,b,0,1,0,1.45,1),(a,b,0,1,1.45,9.78,'brick'),(c,d,0,1,0,9.25,1)])
    brick_wall('Door',shape)
    for k,x in [('DoorFrame',2.91),('RightFrame',.36)]:
        solid(k,[(0,3.75,0,.2,0,5.75,2),(0,3.75,0,.2,8.33,9.25,2),
            (0,.61,0,.2,5.75,8.33,2),(3.14,3.75,0,.2,5.75,8.33,2),
            (x,x+.48,-.17,0,3.4,4.78,1)])

def escape_meshes():
    # Railings close the outer edges and leave the end facing the flight open.
    for key,y in [('LowerLanding',0),('UpperLanding',7.66)]:
        platform=[(0,4,0,8,0,.52,4),(3.66,4,0,8,3.28,3.58,4)]
        for v in (0,1.92,3.83,5.74,7.66):
            platform.append((3.66,4,v,v+.34,.52,3.28,4))
        for u in (0,1.83):
            platform.append((u,u+.34,y,y+.34,.52,3.28,4))
        platform.append((0,3.66,y,y+.34,3.28,3.58,4))
        solid(key,platform)
    flight=[]
    for i in range(12):
        # Overlapping heights on successive runs join the two stair stringers.
        for a,b in [(0,.33),(3.17,3.5)]:
            flight.append((a,b,i,i+1,i,i+1.52,4))
        flight.append((.33,3.17,i,i+1,i+1.28,i+1.52,4))
    solid('Stairs',flight)

def brick_apartments():
    global level,folder
    box('Column',6);box('Slab',7);box('Pane','glass');box('Rim',3)
    for k,w in [('SideA',14),('Back',15)]:
        brick_wall('Base'+k,[(0,w,0,1,0,1.45,1),(0,w,0,1,1.45,12,'brick')])
        if k!='Back':brick_wall(k,[(0,w,0,1,0,12,'brick')])
    apartment_windows('Lobby',10,True)
    apartment_windows('Window',15,False)
    apartment_entry();escape_meshes()
    def glazed(x,y,width):
        k='Lobby' if level==1 else 'Window'
        turn=0 if y<0 else 2
        wall=put(k,k,(x,y,z+6),(width,1,12),turn)
        put('Pane','Pane',(x,y+(.19 if y<0 else -.19),z+6.1),(5.6,.08,6),turn,'Glass',wall)
    for level in range(1,4):
        if level>1:
            folder=bpy.data.collections.new(f'Floor{level:02}')
            bpy.data.collections['Pieces'].children.link(folder)
        z=12*(level-1)
        for x,y in product((-12,12),repeat=2):
            put('Column','Column',(x,y,z+5.5),(2.4,2.4,11))
        for x,y in product((-7,7),repeat=2):
            put('Slab','Slab',(x,y,z+11.5),(14,14,1))
        for s in (-1,1):
            # Mirror the second half around the 15-stud joint. The 5-stud
            # repeating bond is symmetric there, including its staggered courses.
            for j in range(2):
                put(('Base' if level==1 else '')+'SideA','Panel',(14.5*s,s*(14*j-7),z+6),(14,1,12),1 if s*(1-2*j)>0 else 3)
            if level==1:
                glazed(s*10,-14.5,10)
                put('BaseBack','Panel',(7.5*s,14.5,6),(15,1,12),2)
            else:
                for y in (-14.5,14.5):glazed(7.5*s,y,15)
        if level==1:
            wall=put('Door','Door',(0,-14.5,6),(10,1,12))
            for s in (-1,1):
                put('DoorFrame' if s<0 else 'RightFrame','DoorFrame',(s*1.875,-15.185,4.625),material='Metal',parent=wall,slide=-s*3.75)
                put('Pane','DoorGlass',(s*1.875,-15.10,7.04),(2.53,.08,2.58),material='Glass',parent=wall,slide=-s*3.75)
        else:
            put('LowerLanding' if level==2 else 'UpperLanding','Platform',(17,-10 if level==2 else 10,z+1.79),material='Metal',decor=True)
            if level==2:put('Stairs','Stairs',(16.75,0,18.26),material='Metal',decor=True)
    for s in (-1,1):
        put('Rim','Rim',(0,s*14.5,36.9),(30.8,1.8,1.8),decor=True)
        put('Rim','Rim',(s*14.5,0,36.9),(27.2,1.8,1.8),1,decor=True)
    verify_apartments()


def verify_apartments():
    boxes,clear=validate()
    # Test actual raised brick bounds, separate from attachment points on the mortar.
    for r,A in zip(rows,boxes):
        if r['mesh'] not in RELIEF:continue
        assert np.allclose(sizes[r['mesh']],r['size'])
        if r['center'][0]!=14.5:continue
        for cell in A:
            if not np.allclose(cell[:,1]-cell[:,0],[.2,4.8,1.8]):continue
            for q,B in zip(rows,boxes):
                if q['mesh'] not in ('LowerLanding','UpperLanding','Stairs'):continue
                d=np.minimum(cell[:,1],B[:,:,1])-np.maximum(cell[:,0],B[:,:,0])
                assert np.linalg.norm(np.minimum(d,0),axis=1).min()>=.1-1e-6,(r['name'],q['name'])
    clear([-3.75,-18,0],[3.75,14,9.25])
    assert set(r['floor'] for r in rows)=={1,2,3}
    for f in (1,2,3):
        z=(f-1)*12
        structural=[r for r in rows if r['floor']==f and not r['parent']]
        assert Counter(r['kind'] for r in structural)==+Counter(Column=4,Slab=4,Panel=9 if f==1 else 8,Decor=(0,2,5)[f-1])
        for r in structural:
            x,y,h=r['center'];w,d,t=r['size']
            if r['kind']=='Column':assert (abs(x),abs(y),h,w,d,t)==(12,12,z+5.5,2.4,2.4,11)
            if r['kind']=='Slab':assert (abs(x),abs(y),h,w,d,t)==(7,7,z+11.5,14,14,1)
            if r['kind']=='Panel':
                assert d==1 and t==12 and h==z+6
                assert (abs(x)==14.5 and w==14) or (abs(y)==14.5 and w==(10 if f==1 and y<0 else 15))
        assert sum(r['name']=='Pane' and r['floor']==f for r in rows)==(2 if f==1 else 4)
    parents={r['name']:r for r in rows if not r['parent']}
    for r,A in zip(rows,boxes):
        if r['parent']:assert parents[r['parent']]['floor']==r['floor']
        if r['slide']:
            assert r['floor']==1 and abs(r['slide'])==3.75 and r['slide']*r['center'][0]<0
            assert abs(r['center'][0]-r['slide'])-r['size'][0]/2>=3.75
            assert A[:,1,1].max()<=-15+1e-6
        if r['mesh']=='Rim':assert r['floor']==3 and A[:,2,0].min()==36 and A[:,2,1].max()<=38
        if r['mesh'] in ('Stairs','LowerLanding','UpperLanding'):
            assert A[:,0,1].max()<=19 and A[:,0,0].min()==15
            assert any(q['kind']=='Panel' and q['floor']==r['floor'] and q['center'][0]==14.5 and
                np.any(((np.minimum(A[:,None,1:,1],B[None,:,1:,1])-np.maximum(A[:,None,1:,0],B[None,:,1:,0]))>.001).all(2))
                for q,B in zip(rows,boxes))
    print('Verified floors 1-3, clear doorway, direct escape contacts, roof and support',flush=True)

SHOPS['BrickApartments']=(brick_apartments,[(suffix,[brick,'888993','434B59','3A404D','252A33','B5B2A8','979593','585D67'])
    for suffix,brick in [('', 'C55235'),('Tan','D4A26E'),('Brown','744330')]])

if __name__=='__main__':
    import sys
    targets=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['BrickApartments']
    if targets==['--sheets']:
        for name,(_,variants) in SHOPS.items():
            regions={}
            atlas(variants)
    else:
        for label in targets:build(label,*SHOPS[label])

