"""Build the two StarterPack meshes in studs. Run with Blender -b --factory-startup -P."""
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector, Matrix

root = Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
palette = {}
objects = []
steel = ('888296','B1AABB','DAD5E1','585565')
silver = ('D4CFDF','ECE8F1','F8F5FC','9995AA')
dark = ('645F73','858093','B1AABB','4D495C')


def face(verts, color):
    bm.faces.new(verts).material_index = palette.setdefault(color, len(palette))


def solid(rows, colors, horizontal=False):
    """Loft beveled sections along the handle or the blade."""
    rings = []
    for axis, center, w, depth, cut in rows:
        outline = [(-w+cut,-depth),(w-cut,-depth),(w,-depth+cut),(w,depth-cut),
                   (w-cut,depth),(-w+cut,depth),(-w,depth-cut),(-w,-depth+cut)]
        rings.append([bm.verts.new((axis,y,center+x) if horizontal else (center+x,y,axis))
                      for x,y in outline])
    for a,b,tones in zip(rings[:-1],rings[1:],colors,strict=True):
        base, light, top, shadow = tones
        shades = ([base,light,top,light,base,shadow,shadow,shadow] if horizontal else
                  [base,shadow,shadow,shadow,base,light,light,light])
        for i,color in enumerate(shades):
            j = (i+1)%8
            face([a[i],a[j],b[j],b[i]],color)
    face(rings[0],colors[0][3])
    face(rings[-1],colors[-1][2])


def handle():
    wood = ('DC822D','F2A140','DC822D','A35620')
    heel = ('AC5720','CA7227','DB8834','864019')
    collar = ('79401C','944D20','AC6428','663416')
    solid([(0,0,.204,.16,.06),(.065,0,.26,.208,.074),(.18,0,.26,.208,.074),
           (2.23,0,.231,.193,.068),(2.54,0,.232,.194,.07)],
          [heel,heel,wood,wood])
    solid([(2.16,0,.235,.20,.07),(2.21,0,.262,.22,.08),(2.5,0,.262,.22,.08)],
          [collar,collar])


def axe():
    # Flat poll, narrow neck and flared cheek tapering into a bright cutting edge.
    solid([(-.55,2.77,.283,.195,.055),(-.49,2.77,.339,.252,.09),
           (-.34,2.77,.339,.252,.09),(.28,2.77,.337,.254,.09),
           (.57,2.74,.398,.207,.07),(.92,2.69,.547,.142,.055),
           (1.095,2.69,.578,.064,.039),(1.19,2.69,.541,.025,.018)],
          [silver,steel,steel,steel,steel,silver,silver],True)


def pickaxe():
    # Shallow steel arc with gently rounded ends.
    half = [(0,2.81,.271,.204,.075),(.48,2.79,.26,.19,.072),
            (.77,2.74,.229,.172,.063),(1.02,2.65,.187,.144,.06),
            (1.22,2.54,.147,.119,.051),(1.32,2.475,.112,.095,.04),
            (1.365,2.45,.064,.055,.026)]
    tones = [steel,steel,steel,steel,silver,silver]
    solid([(-x,*rest) for x,*rest in half[:0:-1]]+half,tones[::-1]+tones,True)
    solid([(2.43,0,.295,.226,.066),(2.505,0,.362,.289,.087),
           (3.105,0,.362,.289,.087),(3.19,0,.286,.22,.065)], [dark,dark,steel])


for name,build,offset in [('Axe',axe,-1.92),('Pickaxe',pickaxe,1.68)]:
    bm = bmesh.new()
    handle()
    build()
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    assert all(e.is_manifold for e in bm.edges)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    lo,hi = [Vector([op(v.co[i] for v in mesh.vertices) for i in range(3)]) for op in (min,max)]
    center = (lo+hi)/2
    mesh.transform(Matrix.Translation(-center))
    obj = bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = center + Vector((offset,0,0))
    objects.append(obj)
    print(name, 'bounds', list(hi-lo), 'center', list(center))
    uv = mesh.uv_layers.new()
    for poly in mesh.polygons:
        row,col = divmod(poly.material_index, 8)
        for loop in poly.loop_indices:
            uv.data[loop].uv = ((col+.5)/8,(row+.5)/4)
        poly.material_index = 0

# One shared palette texture, with each UV centered well inside its swatch.
assert len(palette)<=32
img = bpy.data.images.new('Honey oak and forged steel',width=128,height=64,alpha=False)
colors = [[int(c[i:i+2],16)/255 for i in (0,2,4)]+[1] for c in palette]
colors += [[1]*4]*(32-len(colors))
img.pixels[:] = [v for y in range(64) for x in range(128) for v in colors[y//16*8+x//16]]
img.pack()
mat = bpy.data.materials.new('Gather tools')
mat.use_nodes = True
tree = mat.node_tree
tex = tree.nodes.new('ShaderNodeTexImage')
tex.image = img
tree.links.new(tex.outputs['Color'],tree.nodes.get('Principled BSDF').inputs['Base Color'])
for obj in objects:
    obj.data.materials.append(mat)
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            space = area.spaces.active
            space.shading.color_type='TEXTURE'
            space.overlay.show_overlays=False
            space.region_3d.view_distance=7
            space.region_3d.view_location=(0,0,1.6)
            space.region_3d.view_rotation=Vector((-2,12,-2)).to_track_quat('-Z','Y')
            space.region_3d.view_perspective='ORTHO'
bpy.ops.export_scene.gltf(filepath=str(root/'export/GatherTools.glb'),export_format='GLB')
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(root/'GatherTools.blend'))
