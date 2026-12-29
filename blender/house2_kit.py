"""Run in Blender background on House2.blend. Only the in-memory copy is modified."""
import bpy,json,math
from pathlib import Path
from mathutils import Vector,Matrix
if bpy.context.blend_data.filepath == '' or Path(bpy.context.blend_data.filepath).name != 'House2.blend':
    raise RuntimeError('Open House2.blend before exporting the kit.')
root=Path(__file__).resolve().parent/'export'
rows=json.loads((root/'House2.json').read_text())
keys={};kit={}
bpy.ops.object.select_all(action='DESELECT')
white=bpy.data.materials.new('Plain')
white.diffuse_color=(1,1,1,1)
for row in rows:
    name=row['name'];o=bpy.data.objects[name];m=o.data
    center=Vector((row['center'][0],-row['center'][2],row['center'][1]))
    m.transform(Matrix.Translation(o.location-center))
    # Bake flat face colours into the two mixed pieces. All others use editable Roblox Color.
    mixed=row['kind'] in ['Window','Door']
    key=(row['kind'],tuple(sorted(tuple(round(c,4) for c in v.co) for v in m.vertices)))
    if key not in keys:
        k='House2Part%03d'%len(keys)
        keys[key]=k
        if mixed:
            c=m.color_attributes.new(name='Color',type='BYTE_COLOR',domain='CORNER')
            for p in m.polygons:
                color=m.materials[p.material_index].diffuse_color
                for i in p.loop_indices:c.data[i].color=color
        m.materials.clear();m.materials.append(white)
        o.name=m.name=k
        o.location=(32*(len(keys)%9),32*(len(keys)//9),10)
        o.select_set(True)
    kit[name]=keys[key]
bpy.ops.export_scene.gltf(filepath=str(root/'House2Kit.glb'),export_format='GLB',use_selection=True,
    export_vertex_color='ACTIVE',export_all_vertex_colors=True,export_active_vertex_color_when_no_material=True)
data=(root/'House2Kit.glb').read_bytes()
d=json.loads(data[20:20+int.from_bytes(data[12:16],'little')])
assert len(d['meshes'])==len(keys)
print(len(keys),[p['name'] for p in d['meshes'] if 'COLOR_0' in p['primitives'][0]['attributes']])
(root/'House2Kit.json').write_text(json.dumps(kit,indent=2))
