"""Regenerate the four fitted stone models with Blender in background mode."""
import json
import math
import random
from pathlib import Path

import bpy
import bmesh
from mathutils import Matrix, Vector

root = Path(__file__).resolve().parent
out = root / 'export'
bpy.ops.wm.read_factory_settings(use_empty=True)
rng = random.Random(835)
layout = {}
color = [149,153,172]
mat = bpy.data.materials.new('Cool granite')
mat.diffuse_color = [((v/255+.055)/1.055)**2.4 for v in color] + [1]
mat.use_nodes = True
mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = mat.diffuse_color

# Height, depth radius, sides, crown width, lean, top slope, fracture normals.
designs = {
    'StoneDome': (3.46, 2.64, 9, .54, .19, -.045, [(1,.28,.24)]),
    'StoneFin': (4.08, 2.43, 7, .62, -.46, -.075, [(1,.2,-.12),(-.35,1,.62)]),
    'StoneLedge': (2.51, 2.52, 8, .73, .23, .14, [(1,-.43,-.38)]),
    'StoneCrown': (3.84, 2.69, 8, .69, .29, .095, [(1,-.15,.33),(.25,1,-.34)]),
}


def hull(points):
    bm = bmesh.new()
    verts = [bm.verts.new(v) for v in points]
    result = bmesh.ops.convex_hull(bm, input=verts)
    bm.verts.ensure_lookup_table()
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context='VERTS')
    assert all(e.is_manifold for e in bm.edges)
    return bm


def split(bm, normal, origin):
    # Both halves share the exact same cut polygon.
    n = Vector(normal)
    distance = {v: (v.co-origin).dot(n) for v in bm.verts}
    cut = []
    for edge in bm.edges:
        a,b = edge.verts
        if distance[a]*distance[b] < 0:
            cut.append(a.co.lerp(b.co, distance[a]/(distance[a]-distance[b])))
    halves = [hull(cut+[v.co for v in bm.verts if sign*distance[v] >= 0]) for sign in (-1,1)]
    assert abs(sum(p.calc_volume() for p in halves)-bm.calc_volume()) < .001
    bm.free()
    return halves


for idx, (model, (height, depth, sides, crown, lean, slope, cuts)) in enumerate(designs.items()):
    group = bpy.data.collections.new(model)
    bpy.context.scene.collection.children.link(group)
    layout[model] = []
    points = []
    for t, radius in [(0,.88),(.29,1),(.76,.89),(1,crown)]:
        for j in range(sides):
            angle = (j+rng.uniform(-.13,.13))*math.tau/sides + idx*.4 + .35*t
            x,y = math.cos(angle), math.sin(angle)
            r = radius*rng.uniform(.92,1.08)
            z = t*height*(1+slope*x+.03*y+rng.uniform(-.035,.025))
            points.append(Vector((2.99*r*x+lean*t, depth*r*y, z)))
    pieces = [hull(points)]
    for normal in cuts:
        piece = max(pieces, key=lambda p:p.calc_volume())
        pieces.remove(piece)
        origin = sum((v.co for v in piece.verts),Vector()) / len(piece.verts)
        pieces.extend(split(piece,normal,origin))
    for i,bm in enumerate(pieces,1):
        name = f'{model}_{i}'
        mesh = bpy.data.meshes.new(name)
        bm.to_mesh(mesh)
        bm.free()
        lo,hi = [Vector([op(v.co[k] for v in mesh.vertices) for k in range(3)]) for op in (min,max)]
        center = (lo+hi)/2
        size = hi-lo
        mesh.transform(Matrix.Translation(-center))
        mesh.materials.append(mat)
        obj = bpy.data.objects.new(name,mesh)
        group.objects.link(obj)
        obj.location = center+Vector(((idx-1.5)*8,0,0))
        layout[model].append(dict(name=name, role='Stone', color=[v/255 for v in color],
                                  position=[-center.x,center.z,center.y],size=[size.x,size.z,size.y]))

for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            space=area.spaces.active
            space.shading.color_type="MATERIAL"
            space.overlay.show_overlays=False
            space.region_3d.view_distance=24
            space.region_3d.view_location=(0,0,2)
            space.region_3d.view_rotation=Vector((0,12,-5)).to_track_quat('-Z','Y')
            space.region_3d.view_perspective='ORTHO'
bpy.ops.export_scene.gltf(filepath=str(out/'Stone.glb'),export_format='GLB')
(out/'Stone.json').write_text(json.dumps(layout,indent=2)+'\n')
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(root/'Stone.blend'))
