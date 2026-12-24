"""Build the three city kits. Run in Blender background mode with --python city_blocks.py.
Coordinates are Blender XYZ. Roblox maps them to -X,Z,Y, as for office_towers.py.
"""
import sys, bpy, bmesh, json, math, struct
import numpy as np
from mathutils import Vector
from pathlib import Path
from itertools import product
from collections import Counter

ROOT=Path(__file__).resolve().parent
OUT=ROOT/'export'
PALETTES={
 'BrickTower':['9E4834','F2D3A5','783D2D','553D35','A96E45','593D30','D7B991','EEE1CC','FFC864','A49A90','B76143','67412A'],
 'SteppedTower':['DDC9A9','F8E7CA','BFA685','445655','DBA044','986632','CFB897','EEE1CC','FFD575','ACA094','F4C46E','97652D'],
 'ParkingGarage':['C2B4A5','E2D6C4','A09387','32343A','FFBF24','263B66','BDAE9F','F9F8F1','ECDDBF','57565B','706D70','313136']}
def rgb(s): return np.array(list(bytes.fromhex(s)))/255

def material():
    colors=PALETTES[name]
    a=np.ones((1024,1024,4),np.float32)
    rng=np.random.default_rng(64)
    regions.clear()
    def tile(key,x,y,w,h,code):
        regions[key]=(x+4,y+4,w-8,h-8)
        area=a[y:y+h,x:x+w,:3]
        area[:]=rgb(code)
        return area
    for i,c in enumerate(colors):
        tile(i,i%6*168,i//6*96,168,96,c)
    if garage:
        y,x=np.mgrid[0:512,0:512]
        hazard=tile('hazard',0,192,512,512,colors[0])
        hazard[y<178]=np.where((((x-y*1.45)//138)%2==0)[y<178,None],rgb(colors[4]),rgb('29272A'))
        sign=tile('P',512,192,512,512,colors[5])
        sign[((x>146)&(x<215)&(y>76)&(y<435))|
             ((x>=215)&(x<281)&(((y>222)&(y<283))|((y>374)&(y<435))))|
             ((x>=281)&(((x-281)**2+(y-328)**2)<107**2)&(((x-281)**2+(y-328)**2)>45**2))]=rgb('FFFDF6')
        lot=tile('lot0',0,704,512,320,colors[9])
        tile('lot1',512,704,512,320,colors[9])
        for row in (4,12,20):
            py=round(row*312/38)+4
            lot[py-1:py+2,280:]=rgb('F5F1E4')
    else:
        y,x=np.mgrid[0:768,0:1024]; x=x/1023; y=y/767
        light=np.clip(.16+.53*y+.21*x+.14*np.sin(3*x+y),0,1)
        glass=not brick
        shade=rgb('075056' if glass else '1F2A35')+light[:,:,None]*rgb('078689' if glass else '354357')
        glint=((x-.71*y>-.16)&(x-.71*y<.07))
        shade+=glint[:,:,None]*rgb('15938B' if glass else '485367')*.33
        shade*=np.clip(.52+np.minimum.reduce([x,1-x,y,1-y])[:,:,None]*9,.52,1)
        a[256:,:,:3]=.89*shade+.11*(shade@np.array([.2126,.7152,.0722]))[:,:,None]
        a[256:,:,3]=np.where(glint,.79,.58)
        regions['glass']=(6,262,1012,756)
        # Broad staggered brick accents on a quiet terracotta field.
        if brick:
            face=tile('brick',0,192,1024,64,colors[0])
            for j in range(5):
                for i in range(6):
                    l=i*198-90*(j%2)
                    face[j*12+2:j*12+12,max(0,l):l+177]*=rng.choice([.96,1.02,1.04,1.23,.98])
    a[:256 if not garage else 1024,:,:3]+=rng.normal(0,.009,(256 if not garage else 1024,1024,1))
    im=bpy.data.images.new(name,1024,1024,alpha=True)
    im.pixels.foreach_set(a.clip(0,1).ravel()); im.filepath_raw=str(OUT/(name+'.png'))
    im.file_format='PNG'; im.save(); im.pack()
    mat=bpy.data.materials.new(name); mat.use_nodes=True
    tree=mat.node_tree; tex=tree.nodes.new('ShaderNodeTexImage'); tex.image=im
    bs=tree.nodes.get('Principled BSDF')
    tree.links.new(tex.outputs[0],bs.inputs['Base Color'])
    bs.inputs['Roughness'].default_value=.68
    if not garage:
        tree.links.new(tex.outputs['Alpha'],bs.inputs['Alpha'])
        mat.surface_render_method='BLENDED'; mat.use_backface_culling=True
    return mat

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
        if t=='P' and normal[1]>-.9: t=5
        if t=='hazard' and axis==2: t=0
        if t=='brick' and normal[1]>-.9: t=0
        if str(t).startswith('lot') and normal[2]<.9: t=0
        a,b,w,h=regions[t]
        for li in p.loop_indices:
            co=coords[m.loops[li].vertex_index]
            s,r=co[u],co[v]
            if t=='glass' and normal[1]>0: s=1-s
            if str(t).startswith('lot') and key in ('EntryDeck','Slab'): r=1-r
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

def lathe(key,rings,n):
    vertices=[]; faces=[]; tiles=[]
    for k,(z,r,t) in enumerate(rings):
        for j in range(n):
            ang=2*math.pi*j/n
            vertices.append((r*math.cos(ang),r*math.sin(ang),z))
        if k:
            for j in range(n):
                a=(k-1)*n+j; b=(k-1)*n+(j+1)%n
                faces.append([a,b,b+n,a+n]); tiles.append(t)
    faces.extend([list(reversed(range(n))),list(range(len(vertices)-n,len(vertices)))])
    return mesh(key,vertices,faces,tiles+[rings[0][2],rings[-1][2]])

def put(key,kind,center,size=None,turn=0,material='Concrete',parent=None,slide=0,decor=False):
    size=size or sizes[key]
    label=kind if parent else f'{kind}_{len(rows):03}'
    role='Decor' if decor else {'Window':'Panel','Lobby':'Panel','DoorL':'Panel','DoorR':'Panel','Barrier':'Panel'}.get(kind,kind)
    if parent: role='Panel'
    row=dict(name=label,mesh=key,kind=role,floor=level,center=center,size=size,turn=turn,material=material,parent=parent,slide=slide)
    rows.append(row)
    o=bpy.data.objects.new(label if not parent else parent+'_'+label,meshes[key])
    (ornaments if decor else folder).objects.link(o)
    o.location=center; o.scale=np.array(size)/sizes[key]; o.rotation_euler.z=turn*math.pi/2
    o['Floor']=level; o['Kind']=role; o['Material']=material
    if parent: o['Helper']=True; o['Wall']=parent
    return label

def trim(key,kind,half,depth,z,height):
    for s in [-1,1]:
        put(key,kind,(0,s*(half+depth/2),z),(2*(half+depth),depth,height),decor=True)
        put(key,kind,(s*(half+depth/2),0,z),(half*2,depth,height),1,decor=True)

def window():
    # Aperture and raised lintels form one continuous manifold ring.
    t='brick' if brick else 0
    l,r,b,u=(.17,.83,2.35,9.35) if brick else (.135,.865,1.05,10.95)
    shape=[(0,1,.15,1,0,b,t),(0,1,.15,1,u,12,t),(0,l,.15,1,b,u,t),(r,1,.15,1,b,u,t)]
    a=.036; c=.55 if brick else .32
    shape.extend([(l-a,r+a,0,.15,b-c,b,1),(l-a,r+a,0,.15,u,u+c,1),
                  (l-a,l,0,.15,b,u,1),(r,r+a,0,.15,b,u,1)])
    if not brick:
        for x in [.055,.92]: shape.append((x,x+.025,.025,.15,0,12,4))
    solid('Surround',shape)
    return l,r,b,u

def tower_meshes():
    box('Column',6); box('Slab',9); box('Pane','glass'); box('Trim',1)
    aperture=window()
    width=17 if brick else 14
    for left in (True,False):
        t='brick' if brick else 0
        a,b=(0,width-7.5) if left else (7.5,width)
        wall=[(0,width,.13,1,9.25,12,t)]
        if brick:
            mid=(a+b)/2
            l,r=mid-2.85,mid+2.85
            wall.extend([(a,b,.13,1,0,2,t),(a,b,.13,1,8,9.25,t),
                         (a,l,.13,1,2,8,t),(r,b,.13,1,2,8,t),
                         (l-.4,r+.4,0,.13,1.6,2,1),(l-.4,r+.4,0,.13,8,8.4,1),
                         (l-.4,l,0,.13,2,8,1),(r,r+.4,0,.13,2,8,1)])
        else:
            wall.append((a,b,.13,1,0,9.25,t))
        edge=b-.55 if left else a
        wall.append((edge,edge+.55,0,.13,0,9.25,1))
        wall.append((0,width,0,.13,9.25,9.8,1))
        solid('DoorL' if left else 'DoorR',wall)
    solid('DoorFrame',[(0,7.5,0,.2,0,.25,1),(0,7.5,0,.2,9,9.25,1),
                       (0,.3,0,.2,.25,9,1),(7.2,7.5,0,.2,.25,9,1),
                       (7.2,7.5,-.19,0,3.3,5.8,4)])
    solid('RightFrame',[(0,7.5,0,.2,0,.25,1),(0,7.5,0,.2,9,9.25,1),
                       (0,.3,0,.2,.25,9,1),(7.2,7.5,0,.2,.25,9,1),
                       (0,.3,-.19,0,3.3,5.8,4)])
    if brick:
        box('Timber',5)
        lathe('Tank',[(0,5,5),(.65,5,5),(.65,4.75,5),(1,4.75,4),(1.28,4.75,5),
            (3.6,4.75,4),(3.88,4.75,5),(6.35,4.75,4),(6.65,4.75,5),(7,4.75,4),
            (7,5,5),(7.45,5,5),(9,1.15,11),(9.65,1.15,5)],16)
    else:
        box('Gold',4)
        lathe('Spire',[(0,2,5),(1.5,2,4),(1.5,1.45,10),(15,.12,4)],12)
    return aperture

def tower(side):
    h=side/2; narrow=side==34; base=12*(level-1)
    coords=[3-h,h-3] if narrow else [3-h,0,h-3]
    for x,y in product(coords,repeat=2):
        for px in ([-9.6,9.6] if not x and y<0 and level==1 else [x]):
            put('Column','Column',(px,y,base+5.5),(2.4,2.4,11))
    q=h-1
    for x,y in product([0] if narrow else [-q/2,q/2],[-q/2,q/2]):
        put('Slab','Slab',(x,y,base+11.5),(2*q if narrow else q,q,1))
    n=2 if narrow else 4
    for turn in range(4):
        w=(side-2*(turn%2))/n
        for j in range(n):
            u=(j-(n-1)/2)*w
            def pos(offset,z):
                d=h-.5+offset
                x,y=[(u,-d),(d,u),(-u,d),(-d,-u)][turn]
                return (x,y,base+z)
            if level==1 and turn==0 and abs(u)<w:
                left=u<0; key='DoorL' if left else 'DoorR'
                wall=put(key,key,pos(0,6))
                sign=-1 if left else 1
                if brick:
                    put('Pane','Pane',(sign*12.25,-h+.46,5),(5.7,.08,6),0,'Glass',wall)
                # Local +X in Studio points to the viewer's left.
                for k,m,z,sz in [('DoorFrame','Metal',4.625,None),('DoorGlass','Glass',4.625,(6.9,.08,8.75))]:
                    center=(sign*3.75,-h-(.195 if k=='DoorFrame' else .1),z)
                    put(('DoorFrame' if left else 'RightFrame') if k=='DoorFrame' else 'Pane',k,center,sz,0,m,wall,-sign*7.5)
                continue
            wall=put('Surround','Lobby' if level==1 else 'Window',pos(0,6),(w,1,12),turn)
            l,r,b,t=aperture
            put('Pane','Pane',pos(.04,(b+t)/2),(w*(r-l),.08,t-b),turn,'Glass',wall)
    if brick and level%2==0 and level<14:
        trim('Trim','Coping',h,.86,base+11.9,1.65)
    if not brick and level in (5,9):
        trim('Trim','Coping',h,1.1,base+11.2,1.6)
        trim('Gold','Band',h,.55,base+9.96,.88)
    if not brick and level==1:
        put('Gold','Canopy',(0,-29.935,10.45),(19,4.13,1.25),material='Metal',decor=True)

def rooftop():
    z=level*12
    trim('Trim','Coping',15.9,2.05,z+1,2)
    if brick:
        for x,y in product([-2.7,2.7],repeat=2):
            put('Timber','Stand',(x+5,y+4,z+2.5),(1.1,1.1,5),material='Metal',decor=True)
        put('Tank','Tank',(5,4,z+5+9.65/2),material='Metal',decor=True)
    else:
        for i,w in enumerate([24,19,14,9,5]):
            put('Gold','Crown',(0,0,z+i*2.6+1.3),(w,w,2.6),material='Metal',decor=True)
        put('Spire','Spire',(0,0,z+20.5),material='Metal',decor=True)

def garage_meshes():
    box('Column','hazard'); box('Barrier',0); box('Slab','lot0'); box('RearSlab','lot0')
    box('Line',7); box('Sign','P'); box('Rail',2)
    # Four deck pieces: two U-shaped east slabs and two uncut west slabs.
    for front in [True,False]:
        y1,y2=(0,16) if front else (22,38)
        solid('EntryDeck' if front else 'ExitDeck',[
            (0,13,0,38,0,1,'lot1'),(13,25,y1,y2,0,1,'lot1'),(25,27,0,38,0,1,'lot1')])
    # Clip the underside to the takeoff plane; 12 rise over 44 run.
    profile=[(-22,0),(-22+44/12,0),(22,11),(22,12)]
    vertices=[(x,y,z) for x in [-6,6] for y,z in profile]
    faces=[[3,2,1,0],[4,5,6,7]]
    for i in range(4):
        j=(i+1)%4
        faces.append([i,j,4+j,4+i])
    mesh('Ramp',vertices,faces,[2,2,2,2,2,9])

def parking():
    z=12*(level-1)
    if level<=3:
        for x,y in product([-25,0,25],[-36.75,0,36.75]):
            put('Column','Column',(x,y,z+5.5),(2.4,2.4,11))
        for x,y,key in [(13.5,-19,'Slab'),(13.5,19,'RearSlab'),(-13.5,-19,'EntryDeck'),(-13.5,19,'ExitDeck')]:
            put(key,'Slab',(x,y,z+11.5),(27,38,1))
        put('Ramp','Ramp',(-8,0,z+6))
        # Fascia fills the lip outside the slab, below the next barrier.
        for sign in (-1,1):
            put('Barrier','Fascia',(0,sign*38.5,z+11.5),(56,1,1),decor=True)
            put('Barrier','Fascia',(sign*27.5,0,z+11.5),(76,1,1),1,decor=True)
    for turn in range(4):
        w=19 if turn%2 else 14
        for j in range(4):
            if level==1 and not turn and j in [1,2]: continue
            u=(j-1.5)*w
            x,y=[(u,-38.5),(27.5,u),(-u,38.5),(-27.5,-u)][turn]
            put('Barrier','Barrier',(x,y,z+1.75),(w,1,3.5),turn)
    if level>1:
        for x in (-1.72,-14.28):
            put('Rail','Railing',(x,0,z+1.75),(.56,44,3.5),material='Metal')
        if level==4:
            put('Rail','Railing',(-8,-22.28,z+1.75),(13.12,.56,3.5),material='Metal')
            put('Sign','Sign',(0,-39.45,35),(10,.9,10),material='Metal',decor=True)
    else:
        # Ground paint is independent of the city pavement below.
        for y in (-20,-12,-4,4,12,20):
            put('Line','Marking',(21,y,.016),(12,.28,.032),decor=True)

def export(suffix,selection=False):
    path=OUT/(name+suffix+'.glb')
    bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=selection,export_yup=True)
    raw=path.read_bytes()
    doc=json.loads(raw[20:20+struct.unpack_from('<I',raw,12)[0]])
    assert len(doc['images'])==1 and len(doc['materials'])==1
    if selection: assert len(doc['meshes'])==len(meshes)<=16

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
    # A landing and the graded ramp meet along the lip; other solids use face contacts.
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
    for i,side in enumerate(levels,1):
        parts=Counter(r['kind'] for r in rows if r['floor']==i and not r['parent'])
        if garage and i==4:
            assert parts['Panel']==16
            continue
        assert parts['Column']==(4 if side==34 else 10 if not garage and i==1 else 9)
        assert parts['Slab']==(2 if side==34 else 4)
        assert parts['Panel']==(8 if side==34 else 14 if garage and i==1 else 16)
    if garage:
        assert sum(r["mesh"] in ("Slab","RearSlab") for r in rows)==6
        for i in range(3):
            # Swept overhead clearance: ceiling is the next identical grade, 11 studs above.
            for row,A in zip(rows,boxes):
                if row['kind']=='Ramp': continue
                d=np.minimum(A[:,:,1],[-2,22,(i+1)*12])-np.maximum(A[:,:,0],[-14,-22,i*12])
                assert not (d.min(1)>1e-5).any(),row
        assert not any(r['mesh']=='Pane' for r in rows)
    else:
        clear([-7.5,-levels[0]/2-1,0],[7.5,-levels[0]/2+9,9.25])
        for r in rows:
            if r['slide']:
                assert abs(r['slide'])==7.5
                assert r['center'][1]+r['size'][1]/2<=-levels[0]/2+1e-5

def save():
    bpy.context.view_layer.update()
    tris={k:sum(len(f.vertices)-2 for f in m.polygons) for k,m in meshes.items()}
    validate()
    print('CHECK',name,len(rows),tris,flush=True)
    (OUT/(name+'.json')).write_text(json.dumps(dict(colors=PALETTES[name],triangles=tris,items=rows),indent=2))
    export('')
    height=max(r['center'][2]+r['size'][2]/2 for r in rows)
    for area in bpy.context.screen.areas:
        if area.type=='VIEW_3D':
            space=area.spaces.active
            space.overlay.show_overlays=False; space.shading.color_type='TEXTURE'
            space.region_3d.view_location=(0,0,height/2)
            space.region_3d.view_distance=max(99,height*1.48)
            space.region_3d.view_rotation=Vector((-.43,1,-.27)).to_track_quat('-Z','Y')
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/(name+'.blend')))
    bpy.ops.object.select_all(action='DESELECT')
    for i,(key,m) in enumerate(meshes.items()):
        o=bpy.data.objects.new(key,m); scene.collection.objects.link(o)
        o.location=((i%4)*54,(i//4)*52,0); o.select_set(True)
    export('Kit',True)
    for o in list(bpy.context.selected_objects): bpy.data.objects.remove(o,do_unlink=True)
    scene.render.engine='CYCLES'; scene.cycles.samples=6; scene.cycles.use_denoising=True
    scene.render.resolution_percentage=100
    scene.render.resolution_x=1100 if garage else 780
    scene.render.resolution_y=900 if garage else 1400
    scene.view_settings.view_transform='Standard'
    scene.world=bpy.data.worlds.new('Warm daylight'); scene.world.use_nodes=True
    bg=scene.world.node_tree.nodes['Background']
    bg.inputs['Color'].default_value=(.99,.92,.84,1); bg.inputs['Strength'].default_value=.81
    bpy.ops.mesh.primitive_plane_add(size=12000,location=(0,0,-.01))
    paper=bpy.data.materials.new('Sand'); paper.diffuse_color=(.94,.84,.72,1)
    bpy.context.object.data.materials.append(paper)
    bpy.ops.object.light_add(type='SUN')
    sun=bpy.context.object; sun.data.energy=1.48; sun.data.angle=.32
    sun.rotation_euler=Vector((.58,.76,-1)).to_track_quat('-Z','Y').to_euler()
    bpy.ops.object.camera_add()
    cam=bpy.context.object; scene.camera=cam; cam.data.type='ORTHO'
    vec=Vector((.39,-1,.33 if garage else .21)).normalized()
    cam.location=Vector((0,0,height*.5))+vec*480
    cam.rotation_euler=(-vec).to_track_quat('-Z','Y').to_euler()
    cam.data.ortho_scale=99 if garage else height+34
    scene.render.filepath=str(ROOT/(name+'.png'))
    bpy.ops.render.render(write_still=True)
    if garage:
        cam.location=(0,-50,190)
        cam.rotation_euler=Vector((0,50,-166)).to_track_quat('-Z','Y').to_euler()
        cam.data.ortho_scale=106
        scene.render.filepath=str(ROOT/'ParkingGarageDeck.png')
        bpy.ops.render.render(write_still=True)

def group(label,parent):
    c=bpy.data.collections.new(label); parent.children.link(c); return c

for name,levels in [('BrickTower',[34]*14),('SteppedTower',[56]*5+[44]*4+[34]*3),('ParkingGarage',[56]*4)]:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene=bpy.context.scene
    brick=name=='BrickTower'; garage=name=='ParkingGarage'
    if "--garage" in sys.argv and not garage: continue
    regions={}; meshes={}; sizes={}; rows=[]; volumes={}
    mat=material()
    pieces=group('Pieces',scene.collection); ornaments=group('Decor',scene.collection)
    if garage: garage_meshes()
    else: aperture=tower_meshes()
    for level,side in enumerate(levels,1):
        folder=group(f'Floor{level:02}',pieces)
        if garage: parking()
        else: tower(side)
    if not garage: rooftop()
    save()
