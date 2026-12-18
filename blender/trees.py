"""Blender -b --factory-startup -P blender/trees.py. Units are Roblox studs."""
import bpy, json, random
from math import cos, sin, tau
from mathutils import Vector
from pathlib import Path

root = Path(__file__).resolve().parent
out = root/'export'
bpy.ops.wm.read_factory_settings(use_empty=True)
import sys
sys.dont_write_bytecode=True
sys.path.insert(0,str(root))
import oak_material

rng=random.Random(710)
sprays=random.Random(814)
verts, faces, coords = [], [], []
def face(ids,uv):
    faces.append(ids)
    coords.append(uv)

def ring(pos,rx,ry,n,phase=0,axis=None,irregular=0):
    ids=[]
    for i in range(n):
        a=tau*i/n+phase
        v=Vector((rx*cos(a),ry*sin(a),0))*rng.uniform(1-irregular,1+irregular)
        ids.append(len(verts))
        verts.append(Vector(pos)+(axis@v if axis else v))
    return ids

def bridge(a,b,y0,y1,x=10,width=1003):
    for i in range(len(a)):
        j=(i+1)%len(a)
        u=x+width*i/len(a)
        v=x+width*(i+1)/len(a)
        face([a[i],a[j],b[j],b[i]],[(u,y0),(v,y0),(v,y1),(u,y1)])

def finish(role,index):
    name=f'Oak_{role}{index}'
    low,high=[Vector([op(v[i] for v in verts) for i in range(3)]) for op in (min,max)]
    mid=(low+high)/2
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata([v-mid for v in verts],[],faces)
    mesh.update()
    uv=mesh.uv_layers.new()
    for p,points in zip(mesh.polygons,coords):
        for loop,(u,v) in zip(p.loop_indices,points):
            uv.data[loop].uv=(u/1024,v/1024)
        p.use_smooth=len(p.vertices)==4
    obj=bpy.data.objects.new(name,mesh)
    group.objects.link(obj)
    obj.location=mid
    verts.clear()
    faces.clear()
    coords.clear()

def log(i,bottom,top,radius,upper):
    # Continuous bark across the cut planes. Root flutes stay inside the base log.
    n=16
    first=ring((0,0,bottom),radius,radius,n)
    last=ring((0,0,top),upper,upper,n)
    y=10+(i-1)*121
    if i==1:
        for j,k in enumerate(first):
            verts[k]*=[1,.78,.85,.8,.98,.83,.81,.84][j%8]
        shoulder=ring((0,0,.91),upper*1.085,upper*1.085,n)
        bridge(first,shoulder,y,y+34)
        bridge(shoulder,last,y+34,y+121)
    else:
        bridge(first,last,y,y+121)
    for edge in (first[::-1],last):
        face(edge,[(896+117*cos(tau*(k-edge[0])/n),512+117*sin(tau*(k-edge[0])/n)) for k in edge])
    finish('Log',i)

def limb(path,radii):
    prev=None
    for j,(pos,r) in enumerate(zip(path,radii)):
        tangent=Vector(path[min(j+1,len(path)-1)])-Vector(path[max(0,j-1)])
        q=tangent.to_track_quat('Z','Y')
        loop=ring(pos,r,r,7,axis=q)
        if prev: bridge(prev,loop,16+84*(j-1),16+84*j,125,280)
        prev=loop

def tuft(pos,w,d,h,light):
    # Separate lobes with uneven rims give the crown an irregular outline.
    x,y,z=pos
    phase=rng.random()*tau
    prev=None
    for j,(dz,r) in enumerate([(-.86,.44),(-.39,.92),(.22,1),(.76,.71),(.96,.32)]):
        loop=ring((x+.14*w*dz,y,z+h*dz),r*w,r*d,8,phase+j*.12,irregular=.19)
        for k in loop: verts[k].z+=rng.uniform(-.14,.14)*h
        # Small overlapping sprays interrupt the smooth outline without alpha
        # sorting or a separate instance for every leaf.
        if j in (1,2,3):
            for k in sprays.sample(loop,3):
                tip=verts[k]
                outward=(tip-Vector(pos)).normalized()
                along=outward.cross(Vector((0,0,1))).normalized()
                up=along.cross(outward)
                for side in (-1,1):
                    stem=tip-outward*.24
                    end=tip+outward*sprays.uniform(.14,.41)+along*side*.20+up*sprays.uniform(-.18,.24)
                    mid=stem.lerp(end,.6)
                    across=(along+up*sprays.uniform(-1,1))*.17
                    start=len(verts)
                    verts.extend([stem,mid-across,end,mid+across])
                    u=sprays.uniform(60,710)
                    t=450+light+116*j
                    face([start,start+1,start+2,start+3],[(u,t-47),(u-23,t),(u,t+47),(u+23,t)])
        v=419+light+114*j
        if prev: bridge(prev,loop,v-114,v,12,743)
        else: face(loop[::-1],[(380+108*cos(tau*k/8),v+24*sin(tau*k/8)) for k in loop[::-1]])
        prev=loop
    face(prev,[(380+108*cos(tau*k/8),v+30*sin(tau*k/8)) for k in prev])

def broadleaf():
    for i,(x,y,z,w,h) in enumerate(clusters):
        # The fork belongs to the crown, leaving all pickup logs cleanly cut.
        rootZ=height-.42 if not i else min(height-.65,z-h*1.14)
        bend=Vector((x*.51,y*.51,rootZ+.9))
        fork=Vector((x*.81+.14,y*.83,z-h*.58))
        limb([(0,0,rootZ),bend,fork,(x,y,z+.6)],[.54 if not i else .38,.34,.23,.12])
        tuft((x,y,z+.12*h),w*.78,w*.72,h*.78,67)
        for j in range(5):
            a=tau*j/5+.66*i+rng.uniform(-.22,.22)
            tip=Vector((x+w*.61*cos(a),y+w*.54*sin(a),z+h*rng.uniform(-.28,.34)))
            if j%2==0:
                limb([bend,bend.lerp(tip,.6)-Vector((0,0,.33)),tip],[.22,.14,.055])
            tuft(tip,w*rng.uniform(.38,.53),w*.42,h*rng.uniform(.38,.54),rng.randint(0,64))
        finish('Crown',i+1)

height=9.6
group=bpy.data.collections.new('Source')
bpy.context.scene.collection.children.link(group)
r=1.18*1.25
for i in range(1,4):
    upper=1.18*(1-.37*i/3)
    log(i,(i-1)*height/3,i*height/3,r,upper)
    r=upper
clusters=[(0,0,12.1,4.35,3.92),(-3,.1,9.65,3.25,2.85),
          (2.9,.5,10.1,3.2,3.0),(.8,-2.55,10.2,2.55,2.65)]
broadleaf()
mat=oak_material.create()
for obj in bpy.context.scene.objects: obj.data.materials.append(mat)
# Trunk length and girth, then (crown mesh, width, height, vertical offset, yaw).
# Each offset is relative to the tip of the trunk, never the gallery position.
styles=[
    ('RoundOak',3,3.2,1,[(1,1,1,0,0),(2,1,1,0,0),(3,1,1,0,0),(4,1,1,0,0)]),
    ('YoungOak',3,2.62,.72,[(1,.84,1.04,-.35,24),(4,.74,.74,-.76,25)]),
    # Fill the middle without compressing the outer branches into a flat shelf.
    ('SpreadingOak',3,2.82,1.17,[(1,1.15,1.04,.12,36),(2,1.18,1.04,.45,8),
                                (3,1.13,1.09,1.18,-8),(4,1.10,1,-.26,3),(4,1.12,1.05,.64,171)]),
    # Stagger the lower limbs around the trunk so the crown reads from both sides.
    ('TallOak',4,3.52,.86,[(1,.94,1.08,-.24,12),(2,.88,1.13,-1.03,16),
                           (3,.87,1.12,.29,13),(4,.95,1.08,-.43,-18),(4,.84,1,.55,163)]),
    # A central cluster bridges the two forks without hiding their uneven tips.
    ('ForkedOak',4,2.86,1.07,[(2,1.07,1.26,2.25,8),(3,1.02,1.13,1.32,-9),
                              (1,.81,.82,.14,106),(4,.94,1,.14,-12),(4,.91,1.07,.57,180)])]
# Upload only the seven distinct parts, in their unscaled rest pose.
bpy.ops.export_scene.gltf(filepath=str(out/'OakParts.glb'),export_format='GLB')
source={o.name:o for o in group.objects}
layout={}
for idx,(name,count,length,girth,crowns) in enumerate(styles):
    col=bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    entries=[]
    def place(key,scale,lift,yaw,role):
        original=source['Oak_'+key]
        obj=original.copy()
        col.objects.link(obj)
        obj.name=name+'_'+str(len(entries)+1)
        obj.scale=Vector(scale)
        obj.rotation_euler.z=tau*yaw/360
        pt=obj.rotation_euler.to_matrix()@(original.location*obj.scale)+Vector((0,0,lift))
        obj.location=pt+Vector((14.5*(idx-2),0,0))
        dims=original.dimensions
        entries.append(dict(source=original.name,role=role,position=[-pt.x,pt.z,pt.y],
            scale=[scale[0],scale[2],scale[1]],initial=[dims.x,dims.z,dims.y],yaw=obj.rotation_euler.z))
    for i in range(count):
        k=min(i,2)
        # Continue the taper for a fourth log with matching cut diameters.
        radius=girth*(.63/(1-.37*2/3) if i==3 else 1)
        place('Log'+str(k+1),(radius,radius,length/3.2),(i-k)*length,0,'Log')
    for k,w,h,z,yaw in crowns:
        place('Crown'+str(k),(w,w,h),count*length-9.6*h+z,yaw,'Crown')
    layout[name]=entries
for obj in source.values(): bpy.data.objects.remove(obj,do_unlink=True)
bpy.data.collections.remove(group)
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            space=area.spaces.active
            space.shading.color_type='TEXTURE'
            space.overlay.show_overlays=False
            space.region_3d.view_distance=57
            space.region_3d.view_location=(0,0,10)
            space.region_3d.view_rotation=Vector((0,12,-3)).to_track_quat('-Z','Y')
            space.region_3d.view_perspective='ORTHO'
bpy.ops.export_scene.gltf(filepath=str(out/'Trees.glb'),export_format='GLB')
(out/'Trees.json').write_text(json.dumps(layout,indent=2)+'\n')
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(root/'Trees.blend'))
