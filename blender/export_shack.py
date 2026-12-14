"""Exports the Starter Shack as one GLB for Roblox: wood baked into one colour texture, other parts flat colours.
Works on temporary copies, so the StarterShack collection itself is not changed."""
import bpy, os, time
HERE = os.path.dirname(__file__) if '__file__' in globals() else SHACK_DIR
OUT_DIR = os.path.join(HERE, "export"); os.makedirs(OUT_DIR, exist_ok=True)
OUT = os.path.join(OUT_DIR, "StarterShack.glb")
t0 = time.time()
src = bpy.data.collections["StarterShack"]
tmp = bpy.data.collections.get("_ShackExport")
if tmp:
    for o in list(tmp.objects): bpy.data.objects.remove(o, do_unlink=True)
else:
    tmp = bpy.data.collections.new("_ShackExport"); bpy.context.scene.collection.children.link(tmp)

dg = bpy.context.evaluated_depsgraph_get()
def baked_copy(o, name):
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg))   # modifiers applied
    ob = bpy.data.objects.new(name, me); tmp.objects.link(ob); return ob

wood = [baked_copy(o, o.name + "_x") for o in src.objects if o.name.startswith("Shack_Wood")]
others = {o.name: baked_copy(o, o.name.replace("Shack_", "Shack")) for o in src.objects if not o.name.startswith("Shack_Wood")}

# join all wood into one mesh
bpy.ops.object.select_all(action="DESELECT")
for o in wood: o.select_set(True)
bpy.context.view_layer.objects.active = wood[0]
bpy.ops.object.join()
w = bpy.context.view_layer.objects.active; w.name = "ShackWood"; w.data.name = "ShackWood"

# UVs for the bake
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.004)
bpy.ops.object.mode_set(mode="OBJECT")

# bake the procedural wood colours into one texture
img = bpy.data.images.get("ShackWood_Color")
if img: bpy.data.images.remove(img)
img = bpy.data.images.new("ShackWood_Color", 2048, 2048)
for m in w.data.materials:
    n = m.node_tree.nodes; t = n.new("ShaderNodeTexImage"); t.image = img; t.name = "_bake"
    for x in n: x.select = False
    t.select = True; n.active = t
scene = bpy.context.scene; old_engine = scene.render.engine
scene.render.engine = "CYCLES"; scene.cycles.samples = 1
bpy.ops.object.select_all(action="DESELECT"); w.select_set(True); bpy.context.view_layer.objects.active = w
bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, margin=8)
scene.render.engine = old_engine
img.pack()
for m in w.data.materials:
    t = m.node_tree.nodes.get("_bake")
    if t: m.node_tree.nodes.remove(t)

# one simple material that uses the baked texture
mat = bpy.data.materials.get("ShackWoodBaked") or bpy.data.materials.new("ShackWoodBaked")
mat.use_nodes = True; nt = mat.node_tree
for x in list(nt.nodes):
    if x.type != "OUTPUT_MATERIAL": nt.nodes.remove(x)
b = nt.nodes.new("ShaderNodeBsdfPrincipled"); b.inputs["Roughness"].default_value = 0.8
t = nt.nodes.new("ShaderNodeTexImage"); t.image = img
nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
nt.links.new(b.outputs["BSDF"], nt.nodes["Material Output"].inputs["Surface"])
w.data.materials.clear(); w.data.materials.append(mat)

# export only the temporary copies
bpy.ops.object.select_all(action="DESELECT")
for o in tmp.objects: o.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_apply=True,
                          export_cameras=False, export_lights=False, export_yup=True)
# report what the file should contain, then clean up
info = []
for o in tmp.objects:
    o.data.calc_loop_triangles(); info.append((o.name, len(o.data.loop_triangles), [m.name for m in o.data.materials]))
xs = [ (o.matrix_world @ v.co) for o in tmp.objects for v in o.data.vertices ]
size = [max(v[i] for v in xs) - min(v[i] for v in xs) for i in range(3)]
for o in list(tmp.objects): bpy.data.objects.remove(o, do_unlink=True)
bpy.data.collections.remove(tmp)
print("exported", OUT, os.path.getsize(OUT)//1024, "KB in", round(time.time()-t0, 1), "s")
print("size (BU = studs)", [round(v, 2) for v in size])
for i in info: print(i)
