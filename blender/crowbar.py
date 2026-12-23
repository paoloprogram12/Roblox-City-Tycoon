"""The starter demolition tool, in studs. Run with Blender -b --factory-startup -P."""
from pathlib import Path
import math
import bpy
import bmesh
from mathutils import Vector, Matrix

root = Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
palette = {}
# base, light, top, shadow: the same steel as the axe and pickaxe (gather_tools.py)
steel = ('888296','B1AABB','DAD5E1','585565')
silver = ('D4CFDF','ECE8F1','F8F5FC','9995AA')
dark = ('645F73','858093','B1AABB','4D495C')
paint = ('D8412A','FF7A56','FF8A66','8E2415')
worn = ('B93522','E0563C','E0563C','7A1E12')
bm = bmesh.new()


def face(verts, color):
    bm.faces.new(verts).material_index = palette.setdefault(color, len(palette))


def bar(path, colors, side=0):
    """Beveled bar along (x, z, half width, half depth, bevel) points, mitred at the bends."""
    rings = []
    points = [Vector((x,z)) for x,z,*_ in path]
    for i,(x,z,w,depth,cut) in enumerate(path):
        steps = [(points[b]-points[a]).normalized() for a,b in ((i-1,i),(i,i+1))
                 if a >= 0 and b < len(points) and (points[b]-points[a]).length > 1e-6]
        way = sum(steps, Vector((0,0))).normalized()
        w /= max(way.dot(steps[0]), .5)
        out = Vector((way.y,-way.x))    # right of the way it's going
        outline = [(-w+cut,-depth),(w-cut,-depth),(w,-depth+cut),(w,depth-cut),
                   (w-cut,depth),(-w+cut,depth),(-w,depth-cut),(-w,-depth+cut)]
        rings.append([bm.verts.new((x+out.x*u,side+y,z+out.y*u)) for u,y in outline])
    for a,b,(base,light,top,shadow) in zip(rings[:-1],rings[1:],colors,strict=True):
        for i,color in enumerate([base,shadow,shadow,shadow,base,light,top,light]):
            j = (i+1)%8
            face([a[i],a[j],b[j],b[i]],color)
    face(rings[0],colors[0][3])
    face(rings[-1],colors[-1][2])


# Chisel foot, painted grip, then one hard bend into a short neck.
bar([(0,0,.03,.27,.012),(0,.10,.075,.275,.03),(0,.34,.17,.2,.06),(0,.52,.17,.17,.06)],
    [silver,steel,steel])
bar([(0,.46,.17,.165,.055),(0,.51,.215,.205,.07),(0,2.33,.205,.195,.07),(0,2.38,.17,.165,.055)],
    [worn,paint,worn])
bar([(0,2.30,.17,.165,.055),(0,2.42,.18,.175,.055),(0,2.80,.18,.175,.055),(.13,2.94,.18,.175,.055),
     (.46,2.90,.165,.19,.055),(.72,2.81,.125,.265,.045),(.80,2.78,.115,.275,.04)],
    [dark,steel,steel,steel,steel,steel])
# Two prongs with the nail slot between them.
for s in (-1,1):
    bar([(.70,2.815,.10,.105,.03),(.80,2.78,.112,.115,.035),(.98,2.715,.07,.115,.025),
         (1.10,2.67,.02,.11,.008)], [steel,steel,silver], s*.162)

bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
assert all(e.is_manifold for e in bm.edges)
mesh = bpy.data.meshes.new('Crowbar')
bm.to_mesh(mesh)
bm.free()
lo,hi = [Vector([op(v.co[i] for v in mesh.vertices) for i in range(3)]) for op in (min,max)]
center = (lo+hi)/2
mesh.transform(Matrix.Translation(-center))
obj = bpy.data.objects.new('Crowbar',mesh)
bpy.context.collection.objects.link(obj)
obj.location = center
mesh.calc_loop_triangles()
print('BOUNDS',[round(v,4) for v in hi-lo],'CENTER',[round(v,4) for v in center],'TRIS',len(mesh.loop_triangles))
uv = mesh.uv_layers.new()
for poly in mesh.polygons:
    row,col = divmod(poly.material_index, 8)
    for loop in poly.loop_indices:
        uv.data[loop].uv = ((col+.5)/8,(row+.5)/4)
    poly.material_index = 0
assert len(palette)<=32
img = bpy.data.images.new('Red paint and steel',width=128,height=64,alpha=False)
colors = [[int(c[i:i+2],16)/255 for i in (0,2,4)]+[1] for c in palette]
colors += [[1]*4]*(32-len(colors))
img.pixels[:] = [v for y in range(64) for x in range(128) for v in colors[y//16*8+x//16]]
img.pack()
mat = bpy.data.materials.new('Crowbar')
mat.use_nodes = True
tree = mat.node_tree
tex = tree.nodes.new('ShaderNodeTexImage')
tex.image = img
tree.links.new(tex.outputs['Color'],tree.nodes.get('Principled BSDF').inputs['Base Color'])
mesh.materials.append(mat)
bpy.ops.export_scene.gltf(filepath=str(root/'export/Crowbar.glb'),export_format='GLB')
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(root/'Crowbar.blend'))
