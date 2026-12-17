"""Run in Blender background mode. One object per carry piece, one collection per section.
Coordinates are in studs. The same board transforms drive the Rojo templates.
"""
import bpy, bmesh, json, math
from mathutils import Matrix, Vector
from pathlib import Path

ROOT = Path(__file__).resolve().parent
import sys, struct
sys.dont_write_bytecode=True
sys.path.insert(0,str(ROOT))
import timber
WOOD = ['AE6239','CC7943','995130','DB874C','8A492D','BD6938']
TRIM, DARK = 'EB9D58','824529'
STEEL, RUST = '93909F','BD4929'
AXES = Matrix(((1,0,0),(0,0,1),(0,-1,0)))

def start_section(name,stage):
    global active
    active = (name,stage)

def block(name,pos,size,color,angle=0,axis="X",slope=0,material="Wood",detail=False):
    # Only bolts, corrugations and props can share geometry. Every timber gets a slot.
    global current
    if not detail:
        index = 1+sum(k[0]==active[0] for k in pieces)
        current = (*active, material, index)
        pieces[current]=[]
    pieces[current].append((name,Vector(pos),Vector(size),color,Matrix.Rotation(angle,3,axis),slope))

def design(level):
    global pieces
    pieces = {}
    w,d = [(11,11),(18,12),(22,14)][level-1]
    h = [9,10,10.3][level-1]
    pitch = [.18,.76,.75][level-1]
    peak = h + pitch*d/2
    door = w*.245
    # The planks are thick, without hidden bearers or a second solid floor.
    count = 6 if level==1 else 12
    for i in range(count):
        start_section('Floor' if level==1 else ('FloorLeft' if i<count/2 else 'FloorRight'),1)
        x=(i+.5)*w/count-w/2
        block('Plank',(x,0,.5),(w/count-.008,d,1),WOOD[i%6])

    # Split only at openings and section seams. Each short piece above or below
    # an opening is a separate board. Never bisect the opening at a section seam.
    windows=[-w*.25] if level==1 else [-w*.31,-w*.046]
    radius=1.25 if level==1 else w*.087
    cuts=[(x-radius,x+radius,4,7.4) for x in windows]+[(door-2,door+2,1,8.2)]
    for side in [-1,1]:
        front=side<0
        y=side*(d/2-.2)
        edge=h-side*pitch*d/2 if level==1 else h
        seam=1.8 if front else 0
        bounds=[-w/2,seam,w/2] if level==3 else [-w/2,w/2]
        for start,end in zip(bounds,bounds[1:]):
            name=('CornerA' if front else 'CornerB') if level==1 else ('Front' if front else 'Back')
            if level==3: name += 'Left' if start<seam else 'Right'
            start_section(name,2)
            openings=[c for c in cuts if start<c[0] and c[1]<end] if front else []
            points=[start]+[u for c in openings for u in c[:2]]+[end]
            for i,(a,b) in enumerate(zip(points,points[1:])):
                spans=[(1,edge)]
                for l,r,lo,hi in openings:
                    if a==l: spans=[(hi,edge)]+([(1,lo)] if lo>1 else [])
                n=max(1,round((b-a)/1.85))
                for j in range(n):
                    x=a+(j+.5)*(b-a)/n
                    for lo,hi in spans:
                        block('Board',(x,y,(lo+hi)/2),((b-a)/n-.008,.4,hi-lo),WOOD[(i*2+j+side)%6],slope=0)
            if level==1: continue
            block('Header',((start+end)/2,side*(d/2+.13),edge-.22),(end-start,.26,.44),DARK)
            for l,r,lo,hi in openings:
                c=(l+r)/2
                for z in ([hi+.22,lo-.22] if lo>1 else [hi+.22]):
                    block('Trim',(c,y-.43,z),(r-l+.8,.46,.44),TRIM)
                    for t in (-1,1):
                        block('Peg',(c+t*((r-l)/2+.1),y-.66,z),(.19,.1,.19),'64554F',detail=True)
                for t in (-1,1):
                    block('Jamb',(c+t*((r-l)/2+.18),y-.4,(lo+hi)/2),(.36,.4,hi-lo),'D67C40')
                if c==windows[0]:
                    block('Brace',(c,y-.3,5.7),(.43,.22,math.hypot(r-l,3.4 if level==3 else 1.1)),TRIM,-.84 if level==3 else -1.23,'Y')
                if lo==1:
                    for j in range(level-1):
                        block('Step',(door,-d/2-.59-j*1.18,.68-j*.42),(4.55,1.18,.45),TRIM)
    for s in (-1,1):
        name=('CornerA' if s<0 else 'CornerB') if level==1 else ('Left' if s<0 else 'Right')
        start_section(name,2)
        extent=(d-.8)/2
        n=[3,3,4][level-1]
        opening=.88 if level>1 else 0
        points=[-extent+(extent-opening)*j/n for j in range(n+1)]
        points=sorted(set([round(k,4) for k in points+[0]+[-v for v in points]]))
        for i,(a,b) in enumerate(zip(points,points[1:])):
            y=(a+b)/2
            # Cut the plank tops exactly to the underside of the two roof planes.
            grade=-pitch if level==1 or y>0 else pitch
            top=(h if level==1 else peak)+grade*y
            spans=[(1,top,grade)]
            if level>1 and abs(y)<opening:
                spans=[(1,h+.85,0),(h+2.55,top,grade)]
            for low,high,cut in spans:
                block('Siding',(s*(w/2-.2),y,(low+high)/2),(.4,b-a-.008,high-low),WOOD[(i+s)%6],slope=cut)
        if level>1:
            block('Beam',(s*(w/2+.15),0,h),(.3,d,.54),TRIM)
            for z in [h+.69,h+2.71]:
                block('Trim',(s*(w/2+.15),0,z),(.3,2.25,.32),TRIM)
        if level<3:
            block('Brace',(s*(w/2+.16),0,5),(.32,d*.97,.52),TRIM,.55)

    for side in ([-1] if level==1 else [-1,1]):
        angle=-math.atan(pitch) if level==1 else -side*math.atan(pitch)
        run=d+1 if level==1 else d/2+.94
        y=0 if level==1 else side*run/2
        z=h if level==1 else peak-pitch*run/2
        length=run/math.cos(angle)
        if level==1:
            start_section('Roof',3)
            for i in range(8):
                block('RoofBoard',((i-3.5)*1.54,y,z+.224),(1.53,length+.16*(i%2),.44),WOOD[(i+2)%6],angle)
            block('Batten',(0,-3,z+1.17),(11.7,.47,.36),TRIM,angle)
            continue
        halves=2 if level==3 else 1
        for half in range(halves):
            name='RoofFront' if side<0 else 'RoofBack'
            if level==3: name+='Left' if half==0 else 'Right'
            start_section(name,3)
            span=(w+1.6)/halves
            left=-(w+1.6)/2+half*span
            for i in range(3):
                x=left+.27+(span-.54)*i/2
                block('Rafter',(x,y,z+.06),(.5,length,.52),TRIM if i!=1 else DARK,angle)
                if level==2 and i!=1:
                    for j in range(2):
                        block('Scrap',(x+(1-i)*(.83+j*1.18),y,z+.48),(1.17,length-.24*j,.32),WOOD[i+j],angle)
            for f in ([.02,.3,.58,.86] if level==3 else [.02,.88]):
                block('Batten',(left+span/2,side*run*f,peak-pitch*run*f+.29),(span,.37,.32),DARK,angle)
            count=1 if level==2 or (side<0 and half==1) else 2
            for i in range(count):
                if level==2:
                    a=left+.04 if side<0 else left+span-2.69
                    width=2.65
                else:
                    width=span/2
                    a=left+width*(1 if count==1 else i)
                color=RUST if (side<0 and half==0 and i==count-1) or (side>0 and half==1 and i==0) else STEEL
                block('Sheet',(a+width/2,y,z+.68),(width-.014,length,.17),color,angle,material='Metal')
                ribs=round(width/.96)
                for j in range(ribs):
                    block('Rib',(a+(j+.5)*width/ribs,y,z+.8),(.28,length,.14),color,angle,detail=True)
    return pieces

def kit():
    def piece(name,stage,material="Wood"):
        global current
        current=(name,stage,material,1)
        pieces[current]=[]
    def block(label,pos,size,color,angle=0,axis="X"):
        pieces[current].append((label,Vector(pos),Vector(size),color,Matrix.Rotation(angle,3,axis),0))
    global pieces
    pieces={}
    orange,gold,iron='F47723','FFBE19','433B3C'
    piece('Post',0)
    for z,w,h,c in [(.16,1.1,.32,iron),(.43,.84,.25,'625D62'),(1.37,.44,1.7,orange),(2.3,.56,.24,gold)]:
        block('Post',(0,0,z),(w,w,h),c)
    piece('Crate',0)
    block('Base',(0,0,.19),(4,2.7,.38),DARK)
    for s in [-1,1]:
        for i in range(3):
            block('Rail',(0,s*1.22,.63+i*.52),(4,.23,.5),WOOD[i+1])
            block('Rail',(s*1.9,0,.63+i*.52),(.22,2.45,.5),WOOD[i+1])
        for t in [-1,1]:
            block('Corner',(s*1.86,t*1.19,1.04),(.46,.5,2.1),orange)
            for z in (.48,1.68): block('Bolt',(s*1.86,t*1.45,z),(.19,.12,.19),'99928E')
        block('Handle',(0,s*1.48,1.25),(1.12,.21,.18),iron)
        for t in [-1,1]: block('Grip',(.5*t,s*1.39,1.43),(.18,.34,.45),iron)
    for i in range(5):
        block('Stock',(-1.42+i*.47,0,1.8),(.35,1.56,2.8-i%3*.34),WOOD[i],.14,'Y')
    for i in range(3):
        block('Stock',(1.08+i*.19,0,1.62),(.12,1.64,2.5),STEEL,.14,'Y')
    piece('HardHat',0)
    block('Brim',(0,-.13,.08),(1.48,1.68,.16),gold)
    for i in range(7):
        z=(i+.5)/7
        width=1.36*math.sqrt(1-z*z)
        block('Shell',(0,0,.2+i*.103),(width,width,.12),gold)
    block('Ridge',(0,0,.78),(.18,.92,.21),'FFD03D')
    for material,c in [('Wood',WOOD[1]),('Metal',STEEL),('Stone','807C7C')]:
        piece(material,0,material)
        if material=='Wood':
            block('Plank',(0,0,0),(3.8,.85,.36),c)
            block('Grain',(-.31,-.13,.18),(2.5,.062,.022),TRIM)
        elif material=='Stone':
            block('Block',(0,0,0),(1.72,.96,.83),c)
        else:
            block('Sheet',(0,0,0),(2.78,1.35,.12),c)
            for j in range(-2,3): block('Rib',(j*.53,0,.09),(.21,1.35,.1),'B2AFB7')
    return pieces

bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
palette={}
def rgb(code): return [int(code[i:i+2],16)/255 for i in (0,2,4)]
def lin(code): return [((v+.055)/1.055)**2.4 for v in rgb(code)]+[1]
def make_mesh(name,parts,collection):
    bm=bmesh.new()
    for label,pos,size,c,rot,slope in parts:
        index=palette.setdefault(c,len(palette))
        verts=bmesh.ops.create_cube(bm,size=1)['verts']
        for v in verts:
            pt=v.co*size
            if pt.z>0: pt.z+=pt.y*slope
            v.co=pos+rot@pt
        for v in verts:
            for f in v.link_faces: f.material_index=index
    bmesh.ops.bevel(bm,geom=list(bm.edges),offset=.038,segments=1,affect='EDGES',clamp_overlap=True)
    bm.normal_update()
    data=bpy.data.meshes.new(name)
    bm.to_mesh(data)
    bm.free()
    obj=bpy.data.objects.new(name,data)
    collection.objects.link(obj)
    lo=Vector([min(v.co[i] for v in data.vertices) for i in range(3)])
    hi=Vector([max(v.co[i] for v in data.vertices) for i in range(3)])
    center=(lo+hi)/2
    data.transform(Matrix.Translation(-center))
    obj.location=center
    return obj,center,hi-lo

def triplet(v): return [round(x,5) for x in v]
def group(parent,name):
    col=bpy.data.collections.new(name)
    parent.children.link(col)
    return col

timber_objects={}
items=[]
unique={}
for level in [1,2,3,0]:
    parts=design(level) if level else kit()
    root=group(scene.collection,'Level '+str(level) if level else 'Reusable site kit')
    sections={}
    for (section,stage,material,index),blocks in parts.items():
        if section not in sections: sections[section]=group(root,f'L{level}_{section}')
        kind = blocks[0][0]
        key=f'L{level}_{section}_{index:02}' if level==0 else f'L{level}_{section}_{index:02}_{kind}'
        if level:
            assert all(b[0] in ('Peg','Rib') for b in blocks[1:])
            assert min(blocks[0][2])>.12
        ob,center,size=make_mesh(key,blocks,sections[section])
        ob['Material']=material
        ob['Stage']=stage
        ob['Section']=section
        if level: ob.location.x+=(level-2)*32
        else: ob.location=Vector((len(sections)*5-17,17,size.z/2))
        signature=tuple((tuple(triplet(v.co)) for v in ob.data.vertices))

        # Reuse uploaded site props and metal sheets. All individual wood shapes
        # are exported once in neutral white and tinted per plank by Roblox.
        if material=='Metal' and level:
            if level==2:
                source=f'L2_{section}_04'
            elif section.startswith('RoofFront'):
                source='L3_RoofFrontLeft_05' if blocks[0][3]==RUST else 'L3_RoofFrontLeft_04'
            else:
                source='L3_RoofBackRight_04' if blocks[0][3]==RUST else 'L3_RoofBackLeft_04'
        elif level==0: source=key
        else:
            source=unique.setdefault(signature,key)
            for face in ob.data.polygons:
                face.material_index=int(face.material_index==palette.get('64554F'))
            timber.unwrap(ob,blocks[0],center,source)
            timber_objects[key]=blocks[0][3]
        items.append(dict(name=key,source=source,level=level,section=section,stage=stage,
                          material=material,kind=kind,color=blocks[0][3],center=triplet(AXES@center),size=triplet([abs(n) for n in AXES@size])))
        print(key,len(ob.data.loop_triangles))
assert len(palette)<=64
img=bpy.data.images.new('SitePalette',width=128,height=128,alpha=False)
codes=list(palette)+['FFFFFF']*(64-len(palette))
img.pixels[:]=[v for y in range(128) for x in range(128) for v in rgb(codes[y//16*8+x//16])+[1]]
img.pack()
mat=bpy.data.materials.new('Construction')
mat.use_nodes=True
nodes=mat.node_tree.nodes
tex=nodes.new('ShaderNodeTexImage')
tex.image=img
mat.node_tree.links.new(tex.outputs['Color'],nodes.get('Principled BSDF').inputs['Base Color'])
grain=timber.timber_material()
stains={}
for obj in scene.objects:
    data=obj.data
    obj.select_set(obj.name in unique.values())
    if obj.name in timber_objects:
        code=timber_objects[obj.name]
        if code not in stains:
            stain=grain.copy()
            stain.name='Timber '+code
            tree=stain.node_tree
            mix=tree.nodes.new('ShaderNodeMixRGB')
            mix.blend_type='MULTIPLY'
            mix.inputs[0].default_value=1
            mix.inputs[2].default_value=lin(code)
            tree.links.new(tree.nodes.get('Image Texture').outputs['Color'],mix.inputs[1])
            tree.links.new(mix.outputs[0],tree.nodes.get('Principled BSDF').inputs['Base Color'])
            stains[code]=stain
        data.materials.append(stains[code])
        continue
    uv=data.uv_layers.new()
    for poly in data.polygons:
        idx=poly.material_index
        for i in poly.loop_indices:
            uv.data[i].uv=((idx%8+.5)/8,(idx//8+.5)/8)
        poly.material_index=0
    data.materials.append(mat)
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            space=area.spaces.active
            space.shading.color_type='TEXTURE'
            space.overlay.show_overlays=False
            space.region_3d.view_distance=74
            space.region_3d.view_location=(0,0,6)
            space.region_3d.view_rotation=Vector((-20,70,-38)).to_track_quat('-Z','Y')
            space.region_3d.view_perspective='ORTHO'
out=ROOT/'export'
out.mkdir(exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(out/'ConstructionKit.glb'),export_format='GLB')
# Blender exports the MixRGB texture but drops its constant multiplier.
# Store that stain in the standard glTF baseColorFactor as well.
path=out/'ConstructionKit.glb'
raw=path.read_bytes()
end=20+struct.unpack_from('<I',raw,12)[0]
doc=json.loads(raw[20:end])
for material in doc['materials']:
    if material['name'].startswith('Timber '):
        material['pbrMetallicRoughness']['baseColorFactor']=lin(material['name'].split()[1])
chunk=json.dumps(doc,separators=(',',':')).encode()
chunk+=b' '*(-len(chunk)%4)
path.write_bytes(raw[:8]+struct.pack('<II',20+len(chunk)+len(raw)-end,len(chunk))+b'JSON'+chunk+raw[end:])
for obj in bpy.context.selected_objects:
    obj.data.materials[0]=grain
bpy.ops.export_scene.gltf(filepath=str(out/'Planks.glb'),export_format='GLB',use_selection=True)
for obj in bpy.context.selected_objects:
    obj.data.materials[0]=stains[timber_objects[obj.name]]
(out/'ConstructionKit.json').write_text(json.dumps(items,indent=2))
bpy.ops.object.select_all(action='DESELECT')
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'ConstructionKit.blend'))
print('Meshes',len(items),'unique',len(unique))
