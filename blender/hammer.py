"""Blender -b --factory-startup -P blender/hammer.py. One mesh, in studs."""
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector

root=Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
bm=bmesh.new()
palette={}

def face(vertices,color):
    f=bm.faces.new(vertices)
    f.material_index=palette.setdefault(color,len(palette))

def solid(rows, colors):
    """Join chamfered rectangles. Each row gives height, half-width, half-depth and corner cut."""
    rings=[]
    for z,w,d,r in rows:
        points=[(-w+r,-d),(w-r,-d),(w,-d+r),(w,d-r),
                (w-r,d),(-w+r,d),(-w,d-r),(-w,-d+r)]
        rings.append([bm.verts.new((x,y,z)) for x,y in points])
    for a,b,c in zip(rings,rings[1:],colors):
        for i in range(8):
            j=(i+1)%8
            face([a[i],a[j],b[j],b[i]],c)
    face(rings[0][::-1],colors[0])
    face(rings[-1],colors[-1])

# Plain oak grip, short collar and one solid steel head with a flat bottom.
solid([(0,.215,.162,.065),(.07,.27,.215,.09),(2,.25,.205,.085)],
      ['A35620','DC822D'])
solid([(1.86,.307,.25,.08),(2.06,.307,.25,.08)],['79401C'])
solid([(2.04,1.045,.331,.08),(2.14,1.145,.431,.14),
       (2.865,1.145,.431,.14),(2.98,1.03,.316,.075)],
      ['837E91','B1AABB','DAD5E1'])
mesh=bpy.data.meshes.new('Hammer')
bm.to_mesh(mesh)
bm.free()
for v in mesh.vertices: v.co.z-=1.49
ob=bpy.data.objects.new('Hammer',mesh)
bpy.context.collection.objects.link(ob)
uv=mesh.uv_layers.new()
for f in mesh.polygons:
    i=f.material_index
    for loop in f.loop_indices: uv.data[loop].uv=((i%4+.5)/4,(i//4+.5)/8)
    f.material_index=0
assert len(palette)<=32
img=bpy.data.images.new('Hammer colors',width=128,height=128,alpha=False)
colors=[[int(c[i:i+2],16)/255 for i in (0,2,4)]+[1] for c in palette]
colors+=[[1]*4]*(32-len(colors))
img.pixels[:]=[v for y in range(128) for x in range(128) for v in colors[y//16*4+x//32]]
img.pack()
mat=bpy.data.materials.new('Forged steel and honey oak')
mat.use_nodes=True
tree=mat.node_tree
tex=tree.nodes.new('ShaderNodeTexImage')
tex.image=img
tree.links.new(tex.outputs['Color'],tree.nodes.get('Principled BSDF').inputs['Base Color'])
mesh.materials.append(mat)
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            space=area.spaces.active
            space.shading.color_type='TEXTURE'
            space.overlay.show_overlays=False
            space.region_3d.view_distance=5
            space.region_3d.view_rotation=Vector((-4,12,-4)).to_track_quat('-Z','Y')
            space.region_3d.view_perspective='ORTHO'
bpy.ops.export_scene.gltf(filepath=str(root/'export/Hammer.glb'),export_format='GLB')
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(root/'Hammer.blend'))
