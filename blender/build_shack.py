"""Blender --background --factory-startup --python build_shack.py
Dimensions are in studs. Front faces -Y.
"""
import bpy, bmesh, math, random
from mathutils import Matrix, Vector
from pathlib import Path
from math import atan, sin, cos, pi

base = Path(__file__).resolve().parent
rng = random.Random(42)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
collection = bpy.data.collections.new("StarterShack")
scene.collection.children.link(collection)
groups, palette = {}, {}
def rgb(code):
    return tuple(((int(code[i:i+2],16)/255+.055)/1.055)**2.4 for i in (0,2,4))+(1,)

def mesh(name, points, faces, color):
    vs, fs, ids = groups.setdefault(name, ([],[],[]))
    start = len(vs)
    vs.extend(points)
    for i, f in enumerate(faces):
        fs.append([start+j for j in f])
        c = color if isinstance(color,str) else color[i]
        ids.append(palette.setdefault(c,len(palette)))

def box(name,pos,size,color,axis='Z',angle=0):
    m = Matrix.Rotation(angle,3,axis)
    vs = [Vector(pos)+m@Vector((x*size[0]/2,y*size[1]/2,z*size[2]/2))
          for z in (-1,1) for y in (-1,1) for x in (-1,1)]
    mesh(name,vs,[(0,2,3,1),(4,5,7,6),(0,1,5,4),(1,3,7,5),(3,2,6,7),(2,0,4,6)],color)

def nail(pos,side=False,r=.143):
    pts=[]
    for d in (-.065,.065):
        for k in range(8):
            u,v = r*cos(k*pi/4),r*sin(k*pi/4)
            pts.append(Vector(pos)+Vector((d,u,v) if side else (u,d,v)))
    mesh('Iron pegs',pts,[list(range(8)),list(range(8,16))]+
         [[k,(k+1)%8,(k+1)%8+8,k+8] for k in range(8)],'837976')

woods=[('915331','A7653B'),('713F29','824C31'),('AA6235','BD733F'),
       ('854829','975633'),('B06B3E','C47E47'),('794830','895337')]
trim='C17A40'
dark='613822'
# Split each run into broad boards with asymmetric, tapered grain inlays.
def wall(a,b,low,high,plane,side=False):
    n=max(1,round((b-a)/1.55))
    w=(b-a)/n
    sign=1 if plane>0 else -1
    def pt(u,d,z): return (d,u,z) if side else (u,d,z)
    for i in range(n):
        center=a+(i+.5)*w
        height=high-low
        wood,light=woods[(i*5+int(a*3)+round(plane))%len(woods)]
        box('Siding',pt(center,plane,(low+high)/2),
            pt(w-.018,.44,height),wood)
        if height<1.6: continue
        flip=rng.choice([-1,1])
        for j in range(2):
            origin=low+.09 if j==0 else high-.09
            length=height*rng.uniform(.48,.89)*(1 if j==0 else -1)
            x=flip*(1 if j==0 else -1)
            shape=[(-.36,0),(-.33,.36),(-.12,.68),(.08,1),(-.03,.59),(-.19,.31),(-.08,0)]
            pts=[pt(center+x*u*w,plane+sign*.224,origin+length*z) for u,z in shape]
            face=list(range(len(pts)))
            if (x*length>0) != (sign>0 if side else sign<0): face.reverse()
            mesh('Grain',pts,[face],light)

box('Base',(0,0,.44),(22.4,14.4,.88),'56453D')
for i in range(9):
    box('Floor',(0,(i-4)*1.54,1.03),(21.9,1.53,.34),woods[i%6][0])
for s in (-1,1):
    box('Timbers',(0,s*7,.92),(22.4,.55,.57),dark)
    box('Timbers',(s*10.87,0,.92),(.6,14,.57),dark)
    wall(-6.65,6.65,1.12,10.24,s*10.74,True)
    for t in (-1,1):
        box('Timbers',(s*10.77,t*6.84,5.64),(.83,.87,9.34),'A86032')
wall(-10.45,10.45,1.12,10.25,6.81)
for a,b in [(-10.45,-9),(-5,-3), (1,3),(7,10.45)]:
    wall(a,b,1.12,10.25,-6.81)
for x in (-7,-1):
    wall(x-2,x+2,1.12,4.56,-6.81)
    wall(x-2,x+2,8.22,10.25,-6.81)
    for t in (-1,1):
        box('Windows',(x+t*2.29,-7.13,6.39),(.6,.59,4.16),'AB6232')
    for z,angle in [(4.27,.013),(8.5,-.031 if x==-7 else -.012)]:
        box('Windows',(x,-7.32,z),(5.39,.66,.67),trim,'Y',angle)
        for t in (-1,1): nail((x+t*2.18,-7.67,z-t*2.18*angle))
box('Windows',(-7.33,-6.78,6.04),(.49,.34,4.98),'98552B','Y',-.76)
wall(3,7,8.85,10.25,-6.81)
for t in (-1,1):
    box('Entry',(5+t*2.34,-7.14,5.03),(.7,.68,7.91),'B26934')
    nail((5+t*2.31,-7.73,9.07))
box('Entry',(5,-7.32,9.07),(5.72,.76,.74),trim)
for i in (0,1):
    y=-7.61-i*1.23
    box('Entry',(5,y,1.01-i*.6),(5.1,1.32,.38),'CE8342')
    for t in (-1,1):
        box('Entry',(5+t*1.96,y,.41-i*.30),(.49,1.12,.82-i*.6),dark)
        nail((5+t*2.11,y-.69,1.01-i*.6),r=.103)

# Rake boards and open loft windows on both gables.
slope=.75
angle=atan(slope)
peak=15.65
for s in (-1,1):
    box('Timbers',(0,s*6.83,10.23),(22.36,.62,.6),'91502B')
    for x in [-10.78,-4,2,10.78]: nail((x,s*7.19,10.2))
    box('Timbers',(s*10.98,0,10.33),(.7,13.68,.72),trim)
    box("Fascia",(s*12.09,0,15.67),(.23,.94,.94),trim,"X",pi/4)
    nail((s*12.23,0,15.67),True)
    for y in [-5.95,5.95]: nail((s*11.36,y,10.24),True)
    for i in range(-5,6):
        y=i*1.27
        for lo,upper in ([(10.39,11.52),(13.37,16)] if i==0 else [(10.39,16)]):
            pts=[]
            for d in [-.21,.21]:
                for k in [-.63,.63]:
                    for z in [lo,min(upper,peak-abs(y+k)*slope)]:
                        pts.append((s*10.74+d,y+k,z))
            mesh('Gables',pts,[(0,1,3,2),(4,5,7,6),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3)],woods[i%6][0])
    for t in (-1,1):
        box('Gables',(s*11.02,t*.85,12.45),(.5,.44,2.43),'B46832')
        box('Gables',(s*11.05,0,12.45+t*1.1),(.57,2.17,.42),trim)
        for k in (-1,1): nail((s*11.36,t*.84,12.45+k*1.1),True,.10)
        box('Fascia',(s*11.72,t*4.02,peak-3.05),(.78,10.62,.81),trim,'X',-t*angle)
        for y in (1.1,7.47): nail((s*12.14,t*y,peak-y*slope-.035),True)

# Underside framing is visible through the missing patch.
for s in (-1,1):
    for x in [-10.65,-6.5,-2.4,2.1,6.6,10.65]:
        box('Rafters',(x,s*4,peak-3.54),(.49,10.1,.57),dark,'X',-s*angle)
    for y in (.36,2.23,4.19,6.18,7.87):
        box('Battens',(0,s*y,peak-y*slope-.055),(23.24,.46,.36),'AB6335','X',-s*angle)

def sheet(s,a,b,start,end,rust,lift):
    n=round((b-a)/.94)
    colors=['AD4325','C9522B','B64825','D46031'] if rust else ['837F89','A29DA7','908D99','AEAAB4']
    verts,faces,ids=[],[],[]
    for i in range(n*2+1):
        h=.31+lift+(i%2)*.145
        for j in (start,end):
            verts.append((a+i*(b-a)/(2*n),s*j,peak-j*slope+h))
        if i:
            k=i*2
            faces.append([k-2,k,k+1,k-1] if s>0 else [k-1,k+1,k,k-2])
            ids.append(colors[(i-1)%4])
    mesh('Roof sheets',verts,faces,ids)
for a,b,j,k,r,h in [(-11.31,-7,0,8.23,0,0),(-7.15,-3.58,0,8.11,1,.19),
                     (-3.73,.46,3,8.39,0,0),(-3.83,2.23,0,6.39,1,.43),
                     (6.52,11.32,0,8.29,0,0),(-11.32,-8.13,.36,5.4,0,.41)]:
    sheet(-1,a,b,j,k,r,h)
for a,b,r,h in [(-11.31,-7,1,0),(-7.16,-2,0,.2),(-2.17,4,0,0),(3.82,9,1,.24),(8.76,11.31,0,0)]:
    sheet(1,a,b,0,rng.uniform(8.09,8.39),r,h)
sheet(1,-3,3,0,3.6,1,.53)
for x,w,z,c in [(-8.6,6.78,16.1,trim),(-1.42,7.63,16.32,'AF4523'),(4.5,4.38,16.23,'95542C'),(9.28,5.42,16.06,trim)]:
    box('Ridge',(x,0,z),(w,1.12,.64),c)
    for t in (-1,1): nail((x+t*(w/2-.42),-.585,z),r=.115)

def material(name,color):
    m=bpy.data.materials.new(name)
    m.diffuse_color=rgb(color)
    m.use_nodes=True
    bs=m.node_tree.nodes.get('Principled BSDF')
    bs.inputs['Base Color'].default_value=rgb(color)
    bs.inputs['Roughness'].default_value=.83
    return m

mats=[material('Paint '+code,code) for code in palette]
objects=[]
for name,(vs,fs,ids) in groups.items():
    data=bpy.data.meshes.new(name)
    data.from_pydata(vs,[],fs)
    data.update()
    obj=bpy.data.objects.new(name,data)
    objects.append(obj)
    collection.objects.link(obj)
    used=sorted(set(ids))
    for i in used: data.materials.append(mats[i])
    for poly,i in zip(data.polygons,ids): poly.material_index=used.index(i)
    if name not in ('Grain','Roof sheets'):
        bm=bmesh.new()
        bm.from_mesh(data)
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        bm.to_mesh(data)
        bm.free()
    if name=='Roof sheets':
        solid=obj.modifiers.new('Folded tin','SOLIDIFY')
        solid.thickness=.105
        solid.offset=-1
    elif name not in ('Grain','Iron pegs'):
        bevel=obj.modifiers.new('Planed edges','BEVEL')
        bevel.width=.064
        bevel.segments=1
        bevel.harden_normals=True
        obj.modifiers.new('Face normals','WEIGHTED_NORMAL')
# Single embedded palette texture for the game export; keep parts editable in Blender.
side=8
assert len(mats)<=side**2
img=bpy.data.images.new('Shack palette',width=128,height=128,alpha=False)
codes=list(palette)+['FFFFFF']*(side**2-len(mats))
pixels=[]
for y in range(128):
    for x in range(128):
        code=codes[y//16*8+x//16]
        pixels.extend([int(code[k:k+2],16)/255 for k in (0,2,4)]+[1])
img.pixels[:]=pixels
img.pack()
atlas=material('Shack atlas','FFFFFF')
tree=atlas.node_tree
node=tree.nodes.new('ShaderNodeTexImage')
node.image=img
tree.links.new(node.outputs['Color'],tree.nodes['Principled BSDF'].inputs['Base Color'])
graph=bpy.context.evaluated_depsgraph_get()
copies=[]
for ob in objects:
    data=bpy.data.meshes.new_from_object(ob.evaluated_get(graph))
    uv=data.uv_layers.new()
    for poly in data.polygons:
        index=mats.index(data.materials[poly.material_index])
        for i in poly.loop_indices:
            uv.data[i].uv=((index%8+.5)/8,(index//8+.5)/8)
        poly.material_index=0
    data.materials.clear()
    data.materials.append(atlas)
    tmp=bpy.data.objects.new('Export '+ob.name,data)
    scene.collection.objects.link(tmp)
    tmp.select_set(True)
    copies.append(tmp)
bpy.context.view_layer.objects.active=copies[0]
bpy.ops.object.join()
combined=copies[0]
combined.name='StarterShack'
print('TRIANGLES',len(combined.data.loop_triangles),flush=True)
(base/'export').mkdir(exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(base/'export/StarterShack.glb'),export_format='GLB',use_selection=True)
bpy.data.objects.remove(combined,do_unlink=True)

studio=bpy.data.collections.new('Preview studio')
scene.collection.children.link(studio)
def add(obj,position,target=(0,0,7.5)):
    studio.objects.link(obj)
    obj.location=position
    obj.rotation_euler=(Vector(target)-Vector(position)).to_track_quat('-Z','Y').to_euler()
    return obj
cam=bpy.data.cameras.new('Three quarter')
scene.camera=add(bpy.data.objects.new('Camera',cam),(32,-53,20))
cam.type='ORTHO'
cam.ortho_scale=34.5
for i,(pos,power,size) in enumerate([((-16,-24,34),15600,16),((24,-10,22),7400,14),((5,20,29),15500,12)]):
    light=bpy.data.lights.new('Softbox','AREA')
    light.energy=power
    light.size=size
    add(bpy.data.objects.new('Softbox',light),pos)
ground=bpy.data.meshes.new('Studio floor')
ground.from_pydata([(-200,-200,0),(200,-200,0),(200,200,0),(-200,200,0)],[],[(0,1,2,3)])
ground.materials.append(material('Linen','DFD7CC'))
studio.objects.link(bpy.data.objects.new('Studio floor',ground))
studio.hide_viewport=True
scene.world=bpy.data.worlds.new('Skylight')
scene.world.color=(.34,.38,.46)
scene.render.engine='CYCLES'
scene.cycles.samples=20
scene.cycles.use_denoising=True
scene.render.resolution_x=1200
scene.render.resolution_y=900
scene.render.resolution_percentage=100
scene.view_settings.view_transform='AgX'
scene.view_settings.look='AgX - Medium High Contrast'
scene.render.filepath='//StarterShack.png'
scene.render.use_file_extension=True
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            space=area.spaces.active
            space.shading.color_type='MATERIAL'
            space.shading.show_cavity=True
            space.overlay.show_overlays=False
            region=space.region_3d
            region.view_location=(0,0,7.5)
            region.view_distance=34
            region.view_rotation=scene.camera.rotation_euler.to_quaternion()
            region.view_perspective='ORTHO'
scene.render.image_settings.file_format='PNG'
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(base/'StarterShack.blend'))
bpy.ops.render.render(write_still=True)
