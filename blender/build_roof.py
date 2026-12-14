"""Adds the corrugated roof sheets to the Starter Shack (run after build_shack.py)."""
import bpy, bmesh, json, math, os
from mathutils import Vector, Matrix
HERE = os.path.dirname(__file__) if '__file__' in globals() else SHACK_DIR
DATA = json.load(open(os.path.join(HERE, 'shack_data.json')))
col = bpy.data.collections["StarterShack"]
for o in list(col.objects):
    if o.name.startswith("Shack_Roof"): bpy.data.objects.remove(o, do_unlink=True)
for m in list(bpy.data.materials):
    if m.name.startswith("Metal_Roof") and m.users == 0: bpy.data.materials.remove(m)
P = Matrix(((1,0,0),(0,0,-1),(0,1,0)))
def to_b(v): return P @ Vector(v)

def lin(rgb):
    """Roblox colours are sRGB; Blender colour sockets expect linear values."""
    return [((c + 0.055) / 1.055) ** 2.4 if c > 0.04045 else c / 12.92 for c in rgb[:3]]

def metal_mat(name, rgb, rust):
    """Flat, chunky Roblox-style metal: solid colour, matte, no realistic mottling."""
    rgb = lin(rgb)
    m = bpy.data.materials.get(name)
    if m: bpy.data.materials.remove(m)
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (rgb[0], rgb[1], rgb[2], 1)
    b.inputs["Metallic"].default_value = 0.0
    b.inputs["Roughness"].default_value = 0.75
    return m

import random
random.seed(5)
groups = {}
rivets = [[], []]
def add_rivet(center, normal, axis_a, axis_b, r=0.1, h=0.07, seg=8):
    vs, fs = rivets; off = len(vs)
    for k in range(seg):
        a = 2*math.pi*k/seg; d = axis_a*math.cos(a) + axis_b*math.sin(a)
        vs.append(to_b(center + d*r)); vs.append(to_b(center + d*r*0.75 + normal*h))
    fs.append(tuple(off + 2*k + 1 for k in range(seg)))
    fs.extend([(off+2*k, off+2*((k+1)%seg), off+2*((k+1)%seg)+1, off+2*k+1) for k in range(seg)])

for sh in DATA["sheets"]:
    ln, th, pw = sh["size"]; R = Matrix(sh["rot"]); c = Vector(sh["pos"])
    col_i = int(sh["name"][-3]); piece = int(sh["name"][-1])
    # which end of the sheet points down the slope (toward the eave)?
    down = 1 if (R @ Vector((1, 0, 0))).y < 0 else -1
    x_up, x_dn = -down*ln/2, down*ln/2
    x_dn += down*random.uniform(0.0, 0.25)            # ragged eave line
    n_pieces = sum(1 for o in DATA["sheets"] if o["name"][:-1] == sh["name"][:-1])
    layer = 0.07*(col_i % 2) + 0.2*(n_pieces - piece)    # upper sheets lap over the lower ones, like shingles
    lift = 0.08 + 0.06*(n_pieces - piece)   # downslope edge lifts a little
    roll = random.uniform(-0.03, 0.03)                   # slight twist across the sheet
    n_waves = max(3, round(pw / 1.25)); lam = pw / n_waves; amp = 0.38; steps = n_waves * 14
    def wave(z):
        u = (1 - math.cos(2*math.pi*(z + pw/2)/lam)) / 2
        return amp * u ** 0.6          # broad, rounded ribs with narrow valleys
    def local(x, z):
        t = (x - x_up) / (x_dn - x_up)
        return Vector((x, -th/2 + layer + wave(z) + lift*t + roll*(z/pw), z))
    verts = []
    for i in range(steps + 1):
        z = -pw/2 + pw*i/steps
        for x in (x_up, x_dn):
            verts.append(to_b(c + R @ local(x, z)))
    faces = [(2*i, 2*i+1, 2*i+3, 2*i+2) for i in range(steps)]
    # brighter, more saturated colours, matching the asset sheet's palette
    bright = sum(sh["color"]) > (1.4 if sh["rust"] else 1.95)
    colr = ([0.95, 0.47, 0.19] if bright else [0.89, 0.40, 0.16]) if sh["rust"] else ([0.80, 0.80, 0.82] if bright else [0.71, 0.71, 0.74])
    key = ("rust" if sh["rust"] else "tin", tuple(colr))
    g = groups.setdefault(key, [[], []]); off = len(g[0])
    g[0].extend(verts); g[1].extend([tuple(v + off for v in f) for f in faces])
    # rivets on every other crest, near the top and bottom of each sheet
    nrm = R @ Vector((0, 1, 0)); ax_a = R @ Vector((1, 0, 0)); ax_b = R @ Vector((0, 0, 1))
    x = x_up + (x_dn - x_up)*0.1
    for k in (0, n_waves - 1):
        z = -pw/2 + lam*(k + 0.5)
        add_rivet(c + R @ local(x, z), nrm, ax_a, ax_b, r=0.16, h=0.1)

for (kind, rgb), (vs, fs) in groups.items():
    name = "Roof_%s_%02x%02x%02x" % (kind, int(rgb[0]*255), int(rgb[1]*255), int(rgb[2]*255))
    me = bpy.data.meshes.new("Shack_" + name); me.from_pydata([tuple(v) for v in vs], [], fs); me.update()
    bm = bmesh.new(); bm.from_mesh(me)
    for f in bm.faces:
        if f.normal.z < 0: f.normal_flip()
    bm.to_mesh(me); bm.free()
    for p in me.polygons: p.use_smooth = True
    ob = bpy.data.objects.new("Shack_" + name, me); col.objects.link(ob)
    me.materials.append(metal_mat("Metal_" + name, rgb, kind == "rust"))
    so = ob.modifiers.new("Thickness", "SOLIDIFY"); so.thickness = 0.16; so.offset = -1
me = bpy.data.meshes.new("Shack_RoofRivets"); me.from_pydata([tuple(v) for v in rivets[0]], [], rivets[1]); me.update()
bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
ob = bpy.data.objects.new("Shack_RoofRivets", me); col.objects.link(ob)
me.materials.append(bpy.data.materials.get("Bolt"))
print("roof objects:", len(groups), "sheets:", len(DATA["sheets"]), "rivets:", len(rivets[1]) // 9)
