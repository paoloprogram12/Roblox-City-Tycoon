"""Builds the Starter Shack in Blender from shack_data.json (generated from the Roblox model)."""
import bpy, bmesh, json, math
from mathutils import Vector, Matrix
import os
HERE = os.path.dirname(__file__) if '__file__' in globals() else SHACK_DIR
DATA = json.load(open(os.path.join(HERE, 'shack_data.json')))
# --- clean scene: remove the default cube and any earlier attempt ---
for name in ("Cube",):
    o = bpy.data.objects.get(name)
    if o: bpy.data.objects.remove(o, do_unlink=True)
old = bpy.data.collections.get("StarterShack")
if old:
    for o in list(old.all_objects): bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.collections.remove(old)
col = bpy.data.collections.new("StarterShack"); bpy.context.scene.collection.children.link(col)

P = Matrix(((1,0,0),(0,0,-1),(0,1,0)))   # Roblox (x,y,z, Y up) -> Blender (x,-z,y, Z up)
def to_b(v): return P @ Vector(v)

def lin(rgb):
    """Roblox colours are sRGB; Blender colour sockets expect linear values."""
    return [((c + 0.055) / 1.055) ** 2.4 if c > 0.04045 else c / 12.92 for c in rgb[:3]]

def wood_mat(rgb, axis):
    key = "Wood_%02x%02x%02x_%s" % (int(rgb[0]*255), int(rgb[1]*255), int(rgb[2]*255), axis)
    m = bpy.data.materials.get(key)
    if m and m.get("v") == 2: return m
    if m: bpy.data.materials.remove(m)
    rgb = lin(rgb)
    m = bpy.data.materials.new(key); m.use_nodes = True; m["v"] = 2
    nt = m.node_tree; n = nt.nodes; l = nt.links
    bsdf = n["Principled BSDF"]; bsdf.inputs["Roughness"].default_value = 0.8
    tc = n.new("ShaderNodeTexCoord"); mp = n.new("ShaderNodeMapping")
    sc = {"Z": (2.6, 2.6, 0.32), "X": (0.32, 2.6, 2.6), "Y": (2.6, 0.32, 2.6)}[axis]
    mp.inputs["Scale"].default_value = sc
    l.new(tc.outputs["Object"], mp.inputs["Vector"])
    # soft lighter "flame" streaks, like the painted grain on the asset sheet
    nz = n.new("ShaderNodeTexNoise"); nz.inputs["Scale"].default_value = 1.1
    nz.inputs["Detail"].default_value = 1.5; nz.inputs["Distortion"].default_value = 0.6
    l.new(mp.outputs["Vector"], nz.inputs["Vector"])
    ramp = n.new("ShaderNodeValToRGB"); ramp.color_ramp.interpolation = "EASE"
    e = ramp.color_ramp.elements; e[0].position = 0.56; e[1].position = 0.66
    base = (rgb[0], rgb[1], rgb[2], 1); light = (min(1, rgb[0]*1.22), min(1, rgb[1]*1.25), min(1, rgb[2]*1.3), 1)
    e[0].color = base; e[1].color = light
    l.new(nz.outputs["Fac"], ramp.inputs["Fac"])
    # fine darker grain lines
    wv = n.new("ShaderNodeTexWave"); wv.wave_type = "BANDS"
    wv.bands_direction = {"Z": "X", "X": "Z", "Y": "Z"}[axis]
    wv.inputs["Scale"].default_value = 2.2; wv.inputs["Distortion"].default_value = 6; wv.inputs["Detail"].default_value = 1
    l.new(tc.outputs["Object"], wv.inputs["Vector"])
    gr = n.new("ShaderNodeValToRGB"); g = gr.color_ramp.elements
    g[0].position = 0.0; g[0].color = (0.82, 0.82, 0.82, 1); g[1].position = 0.25; g[1].color = (1, 1, 1, 1)
    l.new(wv.outputs["Fac"], gr.inputs["Fac"])
    mul = n.new("ShaderNodeMix"); mul.data_type = "RGBA"; mul.blend_type = "MULTIPLY"; mul.inputs["Factor"].default_value = 1.0
    l.new(ramp.outputs["Color"], mul.inputs[6]); l.new(gr.outputs["Color"], mul.inputs[7])
    l.new(mul.outputs[2], bsdf.inputs["Base Color"])
    return m

def flat_mat(name, rgb, metallic=0.0, rough=0.6):
    m = bpy.data.materials.get(name)
    if m and m.get("v") == 2: return m
    if m: bpy.data.materials.remove(m)
    m = bpy.data.materials.new(name); m.use_nodes = True; m["v"] = 2
    b = m.node_tree.nodes["Principled BSDF"]
    rgb = lin(rgb); b.inputs["Base Color"].default_value = (rgb[0], rgb[1], rgb[2], 1)
    b.inputs["Metallic"].default_value = metallic; b.inputs["Roughness"].default_value = rough
    return m

def box_verts(size, pos, rot, cls):
    R = Matrix(rot) if rot else Matrix.Identity(3)
    sx, sy, sz = [v/2 for v in size]
    if cls == "WedgePart":
        loc = [(-sx,-sy,-sz),(sx,-sy,-sz),(sx,-sy,sz),(-sx,-sy,sz),(-sx,sy,sz),(sx,sy,sz)]
        faces = [(0,1,2,3),(3,2,5,4),(0,4,5,1),(0,3,4),(1,5,2)]
    else:
        loc = [(x,y,z) for x in (-sx,sx) for y in (-sy,sy) for z in (-sz,sz)]
        faces = [(0,1,3,2),(4,6,7,5),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3)]
    vs = [to_b(Vector(pos) + R @ Vector(v)) for v in loc]
    return vs, faces

groups = {}   # material -> (verts, faces)
def add_geo(mat, vs, faces):
    g = groups.setdefault(mat.name, [mat, [], []])
    off = len(g[1]); g[1].extend(vs); g[2].extend([tuple(i+off for i in f) for f in faces])

for p in DATA["parts"]:
    if p["sh"] == "Cylinder":
        # bolt heads: short cylinders, axis = Roblox local X
        R = Matrix(p["r"]) if p["r"] else Matrix.Identity(3)
        L, rad = p["s"][0], p["s"][1]/2
        vs = []; seg = 10
        for end in (-L/2, L/2):
            for k in range(seg):
                a = 2*math.pi*k/seg
                vs.append(to_b(Vector(p["p"]) + R @ Vector((end, rad*math.cos(a), rad*math.sin(a)))))
        faces = [tuple(range(seg))[::-1], tuple(range(seg, 2*seg))] + [(k, (k+1)%seg, seg+(k+1)%seg, seg+k) for k in range(seg)]
        add_geo(flat_mat("Bolt", (0.17, 0.16, 0.17), 0.6, 0.45), vs, faces); continue
    vs, faces = box_verts(p["s"], p["p"], p["r"], p["c"])
    if p["m"] == "Slate":
        add_geo(flat_mat("Foundation", (0.3, 0.28, 0.26), 0, 0.9), vs, faces); continue
    # grain follows the part's longest world axis (vertical boards -> Z)
    ext = [max(v[i] for v in vs) - min(v[i] for v in vs) for i in range(3)]
    axis = "XYZ"[ext.index(max(ext))] if p["c"] != "WedgePart" else "Z"
    add_geo(wood_mat(p["col"], axis), vs, faces)

made = 0
for key, (mat, vs, fs) in groups.items():
    me = bpy.data.meshes.new("Shack_" + key); me.from_pydata([tuple(v) for v in vs], [], fs); me.update()
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new("Shack_" + key, me); col.objects.link(ob); me.materials.append(mat)
    if mat.name.startswith("Wood"):
        bv = ob.modifiers.new("Bevel", "BEVEL"); bv.width = 0.05; bv.segments = 2; bv.harden_normals = False
    made += 1
print("objects", made, "parts", len(DATA["parts"]))
