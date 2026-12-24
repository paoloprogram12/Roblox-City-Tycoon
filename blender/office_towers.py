"""blender --background --factory-startup --python blender/office_towers.py"""
import bpy, json, math, sys, struct
from pathlib import Path
import numpy as np
from mathutils import Vector, Matrix
from itertools import combinations
root=Path(__file__).resolve().parent
out=root/'export'
pi=math.pi
bpy.context.preferences.filepaths.save_version=0

def build(glass):
    global scene, name, mat, palette, objects, meshes, rows, items
    name='OfficeTower'+('Glass' if glass else 'Concrete')
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene=bpy.context.scene
    objects=[]; meshes={}; rows=[]; items=[]
    palette=['E5D7C5','FCF1E1','AA9584','356064','6D747B','46494C','C0AE9B','EDF0E8',
             'FFCA62','352F2B','958A81','755443','B88763','543D34','D9A974','94705B']
    if not glass: palette[:4]=['DCAB70','F4C98E','AE7245','394553']
    pixels=np.ones((1024,1024,4),dtype=np.float32)
    def color(code): return np.array(list(bytes.fromhex(code)))/255
    rng=np.random.default_rng(61)
    for i,code in enumerate(palette):
        a,b=(i%8)*128,(i//8)*128
        pixels[b:b+128,a:a+128,:3]=color(code)+rng.normal(0,.009,(128,128,1))
    y,x=np.mgrid[0:768,0:1024]
    x=x/1023; y=y/767
    light=np.clip(.16+.53*y+.21*x+.14*np.sin(3*x+y),0,1)
    rgb=color('075056' if glass else '1F2A35')+light[:,:,None]*color('078689' if glass else '354357')
    band=x-.71*y
    rgb+=(((band>-.16)&(band<.07))[:,:,None])*color('15938B' if glass else '485367')*.33
    rgb*=np.clip(.52+np.minimum.reduce([x,1-x,y,1-y])[:,:,None]*9,.52,1)
    # Gently mute only the glazing, holding luminance and alpha constant.
    gray = rgb @ np.array([.2126, .7152, .0722])
    pixels[256:,:,:3] = .89 * rgb + .11 * gray[:,:,None]
    # Preserve the painted reflection and give the clear areas more transmission.
    pixels[256:,:,3]=np.where((band>-.16)&(band<.07),.79,.58)
    img=bpy.data.images.new(name,1024,1024,alpha=True)
    img.pixels.foreach_set(pixels.clip(0,1).ravel())
    img.filepath_raw=str(out/(name+'.png')); img.file_format='PNG'; img.save(); img.pack()
    mat=bpy.data.materials.new(name); mat.use_nodes=True
    nodes=mat.node_tree.nodes
    tex=nodes.new('ShaderNodeTexImage'); tex.image=img
    shader=nodes.get('Principled BSDF'); shader.inputs['Roughness'].default_value=.69
    mat.node_tree.links.new(tex.outputs[0],shader.inputs['Base Color'])
    mat.node_tree.links.new(tex.outputs['Alpha'],shader.inputs['Alpha'])
    mat.surface_render_method='BLENDED'
    mat.use_backface_culling=True
    floors=11 if glass else 8
    def collection(label,parent):
        c=bpy.data.collections.new(label); parent.children.link(c); return c
    pieces=collection('Pieces',scene.collection); decor=collection('Decor',scene.collection)
    def put(key,loc,kind='Decor',material='Metal',angle=0,scale=1):
        mesh=meshes[key]
        floor=0 if kind=='Decor' else level
        o=bpy.data.objects.new(f'{key}_{len(objects):03}',mesh)
        (decor if not floor else folder).objects.link(o)
        o.rotation_euler.z=angle*pi/2; o.scale=scale if isinstance(scale,tuple) else (scale,1,1)
        o.location=loc
        o['Floor']=floor; o['Kind']=kind; o['Material']=material
        objects.append(o)
        size=[round(float(v),5) for v in np.ptp(np.array([v.co[:] for v in mesh.vertices]),axis=0)*np.array(o.scale)]
        items.append(dict(name=o.name,mesh=key,center=loc,size=size,turn=angle,floor=floor,kind=kind,material=material))
    # Local front = -Y. Skin depth is entirely within the one-stud wall envelope.
    finish('Column',[(0,0,0,2.4,2.4,11,6)])
    finish('Slab',[(0,0,0,27,27,1,10)])
    for key in ['Window','Lobby','DoorL','DoorR']:
        lobby=key!='Window'; door=key.startswith('Door')
        sill=0 if door else (1.65 if lobby else (.54 if glass else 1.55))
        top=9.25 if lobby else (11.46 if glass else 10.45)
        jamb=.61 if glass else 1.05
        parts=[]
        def rect(l,r,b,t,front,back,c):
            if r>l and t>b: parts.append(((l+r)/2-7,(front+back)/2-.5,(b+t)/2-6,r-l,back-front,t-b,c))
        rect(0,14,0,sill,.09,.78,0)
        rect(0,14,top,12,.09,.78,0)
        rect(0,14,11.53,12,0,.09,1)
        if not door: rect(0,14,0,.43,0,.09,2)
        left,right=jamb,14-jamb
        if door:
            left,right=(6.2,13.76) if key=='DoorL' else (.24,7.8)
        # The interior finish stops at the reveal, leaving a through-opening.
        rect(0,14,0,sill,.78,1,7)
        rect(0,14,top,12,.78,1,7)
        rect(0,left,sill,top,.78,1,7)
        rect(right,14,sill,top,.78,1,7)
        rect(0,left,sill,top,.08,.78,0)
        rect(right,14,sill,top,.08,.78,0)
        rect(left,right,sill,top,.47,.52,16)
        for l,r in [(left,left+.19),(right-.19,right)]:
            rect(l,r,sill,top,.29,.47,3)
        for b,t in [(sill,sill+.2),(top-.2,top)]:
            rect(left+.19,right-.19,b,t,.29,.47,3)
        if door:
            x=13 if key=='DoorL' else 1
            rect(x-.23,x+.23,3.4,5.9,.02,.47,1)
            x=9.9 if key=='DoorL' else 4.1
            rect(x-1.55,x+1.55,9.63,10.24,.01,.09,8)
        finish(key,parts)
    for level in range(1,floors+1):
        folder=collection(f'Floor{level:02}',pieces)
        base=(level-1)*12
        for x in (-25,0,25):
            for y in (-25,0,25): put('Column',(x,y,base+5.5),'Column','Concrete')
        # Same inset as CityBuildings.standIn: the facade takes the outer stud on each edge.
        for x in (-13.5,13.5):
            for y in (-13.5,13.5): put('Slab',(x,y,base+11.5),'Slab','Concrete')
        for turn in range(4):
            width=13.5 if turn%2 else 14
            for j in range(4):
                u=(j-1.5)*width
                x,y=[(u,-27.5),(27.5,u),(-u,27.5),(-27.5,-u)][turn]
                key='Window' if level>1 else 'Lobby'
                if level==1 and turn==0 and j in (1,2): key=['DoorL','DoorR'][j-1]
                put(key,(x,y,base+6),'Panel','Glass' if glass else 'Concrete',turn,width/14)
    roof=floors*12
    finish('Coping',[(0,0,0,56,1.4,2.3,0)])
    # Project beyond the facade, but butt each return against the front/back run.
    # Keep the band center just below its floor boundary for CitySmash.
    def ledge(z, inside, outside, height):
        half=(inside+outside)/2
        depth=(outside-inside)/1.4
        for sign in (-1,1):
            put('Coping',(0,sign*half,z),scale=(outside/28,depth,height/2.3))
            put('Coping',(sign*half,0,z),angle=1,scale=(inside/28,depth,height/2.3))
    ledge(roof+1.65,26.6,29.35,3.3)
    for story in range(1,floors,2 if glass else 1):
        ledge(story*12-.15,28,29.15,2.4 if glass else 2.7)
    finish('Canopy',[(0,0,0,26,5,1.6,0),(0,-2.45,.9,26,.1,.2,1)])
    # Meet the projecting lobby band at its outer face.
    put('Canopy',(0,-31.65,11.1))
    finish('Steps',[(0,0,-.32,26,5,.64,2),(0,.83,.32,24,3.34,.64,0)])
    put('Steps',(0,-30.5,.64),material='Concrete')
    if glass:
        parts=[(0,0,4.65,11,10,7.3,6),(0,-5.1,4.65,7.8,.2,4.8,9)]
        for i in range(4): parts.append((0,-5.42,3+i*1.08,7.65,.44,.36,4))
        for x in [-4,4]:
            for y in [-3.7,3.7]: parts.append((x,y,.5,1.4,1.4,1,5))
        parts.extend([(0,0,8.6,8,8,.6,5,16),(0,0,9,6.8,6.8,.2,9,16)])
        for x in (-2,-1,0,1,2): parts.append((x,0,9.2,.24,math.sqrt(10-x*x)*2,.2,10))
        finish('AC',parts)
        for x in (-16,-2): put('AC',(x,-10,roof+4.65))
        parts=[(0,0,1,5,5,2,4,12),(0,0,8.5,1.62,1.62,13,4,12),
               (0,0,15.7,2.35,2.35,1.4,10,12)]
        for s in (-1,1):
            parts.extend([(s*2.05,0,10,2.48,1,1,5),(s*4.6,0,10,2.62,2.5,5.7,6)])
        finish('Mast',parts); put('Mast',(15,-7,roof+8.2))
    else:
        parts=[]
        for x in (-4,4):
            for y in (-4,4): parts.append((x,y,3.6,1.25,1.25,7.2,13))
        parts.extend([(0,0,7.7,14,14,1,13,16),(0,0,12,13,13,7.6,12,16),
                      (0,0,17,14,14,2.4,11,16,.23),(0,0,18.55,3,3,.7,13,16)])
        for y in (9,11.9,14.8): parts.append((0,0,y,13.24,13.24,.32,13,16))
        finish('Tank',parts); put('Tank',(13,-7,roof+9.45))
    save(roof)

def finish(key,parts):
    verts=[]; faces=[]; uv=[]
    def face(idx,c,coords=None):
        faces.append(idx)
        if coords is None: coords=[(0,0),(1,0),(1,1),(0,1)]
        if c==16: uv.extend([(.006+.988*u,.256+.738*v) for u,v in coords])
        else: uv.extend([((c%8+.06+.88*u)/8,(c//8+.06+.88*v)/8) for u,v in coords])
    for x,y,z,w,d,h,c,*options in parts:
        start=len(verts)
        n=options[0] if options else 4
        ring=[(.5*math.cos(i*2*pi/n),.5*math.sin(i*2*pi/n)) for i in range(n)] if options else [(-.5,-.5),(.5,-.5),(.5,.5),(-.5,.5)]
        for k in range(2):
            ratio=options[1] if k and len(options)>1 else 1
            verts.extend((x+a*w*ratio,y+b*d*ratio,z+(k-.5)*h) for a,b in ring)
        for i in range(n):
            a=start+i; b=start+(i+1)%n
            face([a,b,b+n,a+n],c if c!=16 or i in (0,2) else 3)
        for k in range(2):
            ids=list(range(n)) if k else list(reversed(range(n)))
            face([start+k*n+i for i in ids],3 if c==16 else c,[(ring[i][0]+.5,ring[i][1]+.5) for i in ids])
    xyz=np.array(verts)
    center=(xyz.max(0)+xyz.min(0))/2
    mesh=bpy.data.meshes.new(key)
    mesh.from_pydata((xyz-center).tolist(),[],faces)
    mesh.materials.append(mat)
    layer=mesh.uv_layers.new()
    for loop,pair in zip(layer.data,uv): loop.uv=pair
    mesh.update(); meshes[key]=mesh

def save(roof):
    bpy.context.view_layer.update()
    triangles={k:sum(len(p.vertices)-2 for p in m.polygons) for k,m in meshes.items()}
    assert len(meshes)<=12
    for row in items:
        if row['floor']: assert triangles[row['mesh']] <= (400 if row['kind']=='Panel' else 60)
    boxes=[]
    for o,row in zip(objects,items):
        size=np.array(row['size'])
        if row['turn']%2: size=size[[1,0,2]]
        mid=np.array(row['center'])
        boxes.append((mid-size/2,mid+size/2))
    # Tank bands are part of the same decorative mesh.
    lo,hi=map(np.array,zip(*boxes))
    for i,row in enumerate(items):
        overlap=np.minimum(hi,hi[i])-np.maximum(lo,lo[i])
        overlap[i]=-10
        assert not (overlap.min(1)>1e-4).any(),row
        assert lo[i,2]<.001 or (overlap.min(1)>-.001).any(),row
    print(name,triangles,len(items),sum(triangles[r['mesh']] for r in items),flush=True)
    (out/(name+'.json')).write_text(json.dumps(dict(triangles=triangles,items=items),indent=2))
    def export(suffix,selection):
        path=out/(name+suffix+'.glb')
        bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=selection,export_yup=True,export_extras=False)
        data=path.read_bytes()
        doc=json.loads(data[20:20+struct.unpack_from('<I',data,12)[0]])
        assert len(doc['images'])==1
        if selection:
            keys={o.data.name for o in bpy.context.selected_objects}
            assert len(doc['meshes'])==len(keys)
            if suffix=='Panels':
                assert keys=={'Window','Lobby','DoorL','DoorR'}
                assert doc['materials'][0]['alphaMode']=='BLEND'

            assert sum(doc['accessors'][p['indices']]['count']//3 for m in doc['meshes'] for p in m['primitives'])==sum(triangles[key] for key in keys)
    export('',False)
    for area in bpy.context.screen.areas:
        if area.type=='VIEW_3D':
            space=area.spaces.active
            space.overlay.show_overlays=False; space.shading.color_type='TEXTURE'
            space.region_3d.view_location=(0,0,hi[:,2].max()/2)
            space.region_3d.view_distance=215
            space.region_3d.view_rotation=Vector((-3,9,-2)).to_track_quat('-Z','Y')
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(root/(name+'.blend')))
    for i,(key,mesh) in enumerate(meshes.items()):
        obj=bpy.data.objects.new(key,mesh); scene.collection.objects.link(obj)
        obj.location=((i%3)*66,(i//3)*40,0); obj.select_set(True)
    export('Kit',True)
    selected=list(bpy.context.selected_objects)
    for obj in selected: obj.select_set(obj.data.name in ('Window','Lobby','DoorL','DoorR'))
    export('Panels',True)
    for obj in selected: bpy.data.objects.remove(obj,do_unlink=True)
    scene.render.engine='CYCLES'; scene.cycles.samples=5; scene.cycles.use_denoising=True
    scene.render.resolution_percentage=100
    scene.render.resolution_x=850; scene.render.resolution_y=1200
    scene.view_settings.view_transform='Standard'
    scene.world=bpy.data.worlds.new('Sky'); scene.world.use_nodes=True
    scene.world.node_tree.nodes['Background'].inputs['Color'].default_value=(.95,.85,.72,1)
    scene.world.node_tree.nodes['Background'].inputs['Strength'].default_value=.78
    bpy.ops.mesh.primitive_plane_add(size=6000)
    paper=bpy.data.materials.new('Sand'); paper.diffuse_color=(.91,.82,.69,1)
    bpy.context.object.data.materials.append(paper)
    bpy.ops.object.light_add(type='SUN')
    sun=bpy.context.object; sun.data.energy=1.35; sun.data.angle=.24
    sun.rotation_euler=Vector((.64,.72,-1)).to_track_quat('-Z','Y').to_euler()
    bpy.ops.object.camera_add()
    camera=bpy.context.object; camera.data.type='ORTHO'; scene.camera=camera
    def render(suffix,direction):
        vec=Vector(direction).normalized()
        camera.rotation_euler=(-vec).to_track_quat('-Z','Y').to_euler()
        bpy.context.view_layer.update()
        rot=camera.rotation_euler.to_matrix()
        points=np.array([rot.transposed()@(o.matrix_world@Vector(v)) for o in objects for v in o.bound_box])
        lengths=np.ptp(points,axis=0)
        camera.data.ortho_scale=max(lengths[0]*1200/850,lengths[1])*1.12
        camera.location=rot@Vector((points.max(0)+points.min(0))/2)+vec*500
        camera.data.clip_end=2000
        scene.render.filepath=str(root/(name+suffix+'.png'))
        bpy.ops.render.render(write_still=True)
    render('',(.29,-1,.205))
    render('Front',(0,-1,0))
    for row,o in zip(items,objects):
        x,y,z=o.location
        level=row['floor'] or (int(z/12)+1 if z>20 else 1)
        dz=12*(level-1)
        if row['kind']=='Panel':
            x*=1.82; y*=1.82
        elif row['kind']=='Slab':
            x*=1.36; y*=1.36; dz+=4
        elif row['kind']=='Column':
            x*=1.14; y*=1.14
        elif row['mesh']=='Coping':
            if z<roof: dz+=6
        elif z<20: y-=27
        elif row['mesh']!='Coping': dz+=8
        o.location=(x,y,z+dz)
    render('Exploded',(.36,-1,.51))

for variant in (True,False): build(variant)
