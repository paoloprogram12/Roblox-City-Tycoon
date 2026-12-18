"""Four modular iron deposits. Blender --background --factory-startup -P blender/ore.py"""
import bpy, bmesh, json, math, random
from pathlib import Path
from mathutils import Matrix, Vector
import numpy as np

root=Path(__file__).resolve().parent
out=root/'export'
bpy.ops.wm.read_factory_settings(use_empty=True)
rng=random.Random(28)
layout={}
# The first rock is always rooted at the origin. Every chunk rests on a flat
# cut plane. Embedded iron pieces have their own pivots for harvesting.
designs={
    'IronRidge':(
        [(0,0,1.93,1.68,3.51,.48),(-1.66,.41,1.38,1.22,2.76,.51),
         (1.85,.37,1.27,1.48,1.47,.17),(.58,-1.26,1.48,.96,1.03,.14)],
        [(-1.22,-.87,1.32,.84,.76,1.43,-.28),(.77,-.15,2.91,.97,.84,1.34,.42)]),
    'IronSpire':(
        [(0,0,1.64,1.55,4.78,.17),(-1.43,.34,1.19,1.41,3.04,-.28),
         (1.35,.22,1.25,1.3,2.16,.36),(-.51,-1.18,1.27,.92,1.4,-.27)],
        [(-.56,-.87,2.87,.81,.64,1.5,-.32),(1.24,-.74,1.26,.81,.76,1.62,.43),
         (-1.53,.44,1.99,.79,.78,1.62,-.51)]),
    'IronSplit':(
        [(0,0,2.11,1.83,1.76,0),(-1.36,.4,1.41,1.61,3.55,-.41),
         (1.28,.62,1.46,1.47,3.05,.38),(-1.61,-1.04,1.17,.95,1.31,-.37),
         (1.59,-1.13,1.12,.84,1.16,.35)],
        [(-.25,-.29,1.28,1.01,.85,1.61,-.14),(.87,-1.1,.76,.76,.72,1.29,.31),
         (1.07,.55,2.27,.81,.73,1.21,.4)]),
    'IronShelf':(
        [(0,0,2.33,1.83,1.88,-.35),(-1.27,.59,1.97,1.31,2.26,-.68),
         (1.91,-.3,1.24,1.54,1.48,.28),(-1.69,-1.03,1.36,1.12,.89,-.39),
         (.08,-1.68,1.26,.85,.74,-.21)],
        [(-1.12,-.76,1.02,1.07,.66,1.47,-.39),(1.33,.39,1.49,1.03,.92,1.2,.21)])
}

# Colour swatches with fine mineral mottling. Slate, oxidized seams, bright ore.
palette=['393943','484751','575663','656570','777784','898993',
         '694132','904524','AE592D','CD723B','EA9959','FFCE8C',
         '65473C','944E32','BF693C','DA8A52','E5B385','FBE0BC']
r=np.random.default_rng(912)
atlas=np.ones((384,1024,4),np.float32)
for n,code in enumerate(palette):
    c=np.array([int(code[i:i+2],16)/255 for i in (0,2,4)])
    patch=r.normal(1,.045,(128,128))
    for k in (2,4,8,16):
        patch+=r.normal(0,.024,(128//k,128//k)).repeat(k,0).repeat(k,1)
    y,x=divmod(n,8)
    tile=np.clip(patch[:,:,None]*c,0,1)
    atlas[128*y:128*y+128,128*x:128*x+128,:3]=tile
img=bpy.data.images.new('Iron and slate',width=1024,height=384,alpha=False)
img.pixels.foreach_set(atlas.ravel())
img.pack()
mat=bpy.data.materials.new('Ironstone')
mat.use_nodes=True
tree=mat.node_tree
tex=tree.nodes.new('ShaderNodeTexImage')
tex.image=img
tree.links.new(tex.outputs['Color'],tree.nodes.get('Principled BSDF').inputs['Base Color'])

def chunk(role,index,spec):
    x,y,z,w,d,h,lean=spec
    metal=role=='Metal'
    name=f'{deposit}_{role}{index}'
    bm=bmesh.new()
    def face(vertices,color):
        f=bm.faces.new(vertices)
        f.material_index=color
    def stone(base,width,depth,height,shift,iron,vein=False):
        # Skewed polygonal layers, with an uneven iron seam following the rock.
        n=6 if iron else 8
        phase=rng.uniform(0,1)
        outline=[(math.cos(phase+j*math.tau/n)*rng.uniform(.86,1.13),
                  math.sin(phase+j*math.tau/n)*rng.uniform(.87,1.12)) for j in range(n)]
        bias=rng.uniform(-.17,.17) if iron else rng.uniform(-.12,.12)
        seam=[rng.uniform(-.096,.096) for j in range(n)]
        rows=[(0,.89),(.23,1),(.78,.83),(1,.56)] if iron else [(0,.94),(.27,1),(.81,.78),(1,.53)]
        if vein: rows[2:2]=[(.47,.945),(.515,.938),(.58,.91),(.604,.89)]
        prev=None
        for level,rad in rows:
            ring=[]
            for j,(u,v) in enumerate(outline):
                if .46<level<.61:
                    thickness=.56+.48*math.sin(2.4*j+phase)
                    t=.51+(level-.51)*thickness+seam[j]+u*.07
                else:
                    t=level+(bias*u+v*.049)*level
                    if level==.81: t=max(.77,t)
                point=Vector(base)+Vector((u*width*rad+shift*t,v*depth*rad,t*height))
                ring.append(bm.verts.new(point))
            if prev:
                for j in range(n):
                    k=(j+1)%n
                    if iron:
                        tone=rng.choice([12,13,14]) if level<.3 else rng.choice([13,14,15,16]) if level<1 else rng.choice([15,16,17])
                    elif .5<level<.61:
                        tone=rng.choice([6,7]) if level==.515 else rng.choice([8,9,10]) if level==.58 else 7
                    else:
                        tone=rng.choice([0,1,2]) if level<.3 else rng.choice([1,2,3]) if level<1 else rng.choice([3,4,5])
                    face([prev[j],prev[k],ring[k],ring[j]],tone)
            else: face(ring[::-1],12 if iron else 0)
            prev=ring
        face(prev,16 if iron else 4)
    stone((x,y,z),w,d,h,lean,metal,not metal and index<=3)
    if metal:
        # A few smaller crystal faces form one manageable, collectible nugget.
        for side in (-1,1):
            stone((x+w*.52*side,y-d*.48,z+.08*h),w*.44,d*.51,h*rng.uniform(.51,.8),lean*.54+.11*side,True)
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    mesh=bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    lo,hi=[Vector([op(v.co[i] for v in mesh.vertices) for i in range(3)]) for op in (min,max)]
    center=(lo+hi)/2
    size=hi-lo
    mesh.transform(Matrix.Translation(-center))
    uv=mesh.uv_layers.new()
    for p in mesh.polygons:
        row,col=divmod(p.material_index,8)
        for loop,pt in zip(p.loop_indices,[(10,10),(118,10),(64,117)]):
            uv.data[loop].uv=((128*col+pt[0])/1024,(128*row+pt[1])/384)
        p.material_index=0
    mesh.materials.append(mat)
    obj=bpy.data.objects.new(name,mesh)
    group.objects.link(obj)
    obj.location=center+Vector((offset,0,0))
    layout[deposit].append(dict(name=name,role=role,position=[-center.x,center.z,center.y],size=[size.x,size.z,size.y]))

for idx,(deposit,(rocks,nuggets)) in enumerate(designs.items()):
    group=bpy.data.collections.new(deposit)
    bpy.context.scene.collection.children.link(group)
    layout[deposit]=[]
    offset=(idx-1.5)*8
    for role,specs in [('Host',rocks),('Metal',nuggets)]:
        for index,spec in enumerate(specs,1): chunk(role,index,spec if role=="Metal" else (*spec[:2],0,*spec[2:]))
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            space=area.spaces.active
            space.shading.color_type='TEXTURE'
            space.overlay.show_overlays=False
            space.region_3d.view_distance=24
            space.region_3d.view_location=(0,0,2)
            space.region_3d.view_rotation=Vector((0,12,-5)).to_track_quat('-Z','Y')
            space.region_3d.view_perspective='ORTHO'
bpy.ops.export_scene.gltf(filepath=str(out/'IronOre.glb'),export_format='GLB')
(out/'IronOre.json').write_text(json.dumps(layout,indent=2)+'\n')
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(root/'IronOre.blend'))
