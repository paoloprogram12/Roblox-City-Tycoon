"""Blender material and box projection for the reusable shack lumber."""
import bpy
import numpy as np
from zlib import crc32

def timber_material():
    # Eight grain strips, with a separate end-grain band and iron swatch.
    # Keep the sheet neutral so repeated meshes can take different wood stains.
    rng = np.random.default_rng(73)
    y,x = np.mgrid[0:1024,0:128]
    u,v = x/127, (y-8)/886
    sheet = np.ones((1024,1024,4),dtype=np.float32)
    for tile in range(8):
        knot = rng.uniform(.22,.78)
        height = rng.uniform(.18,.82)
        dx,dy = u-knot,(v-height)*5
        r = np.hypot(dx,dy)
        flow = u + .035*np.sin(10*v+tile) + .013*np.sin(21*v+tile)
        flow -= .23*dx*np.exp(-r*r*9)
        value = .88 + .025*np.sin(flow*17) + .02*np.sin(flow*37+tile)
        # Pointed, broken streaks like the low-poly grain in the concept art.
        for i in range(23):
            start = rng.uniform(-.35,.92)
            t = (v-start)/rng.uniform(.18,.85)
            width = np.maximum(0,1-abs(2*t-1))
            path = rng.uniform(.04,.96) + rng.uniform(-.07,.07)*t
            mask = abs(flow-path) < width*rng.uniform(.004,.036)
            value += mask*rng.choice([-.14,-.065,.055,.09])
        if tile%3:
            value -= .19*(r<.066) + .11*(abs(r-.094)<.012)
            value += .07*(abs(r-.116)<.01)
        # Dark bevels and triangular splits along the sawn ends.
        value -= .18*np.clip((.085-np.minimum(u,1-u))/.055,0,1)
        value -= .14*np.clip((.04-np.minimum(v,1-v))/.03,0,1)
        for edge in (v,1-v):
            cut = rng.uniform(.25,.75)
            value -= .33*(abs(u-cut-.09*edge)<.023-.14*edge)
        rings = np.hypot(u-.35,(y-905)/121+.25)
        value = np.where(y>901,.74+.05*np.sin(44*rings),value)
        value = np.where(y>1007,.41,value)
        sheet[:,tile*128:(tile+1)*128,:3] = np.clip(value,.25,1)[:,:,None]
    image=bpy.data.images.new('Shack grain',width=1024,height=1024,alpha=False)
    image.pixels.foreach_set(sheet.ravel())
    image.pack()
    mat=bpy.data.materials.new('Sawn timber')
    mat.use_nodes=True
    tex=mat.node_tree.nodes.new('ShaderNodeTexImage')
    tex.image=image
    shader=mat.node_tree.nodes.get('Principled BSDF')
    mat.node_tree.links.new(tex.outputs['Color'],shader.inputs['Base Color'])
    shader.inputs['Roughness'].default_value=.86
    return mat

def unwrap(obj,block,center,source):
    label,pos,size,_,rotation,slope=block
    grain=max(range(3),key=lambda i:size[i])
    if label in ('Board','Siding','Jamb'): grain=2
    tile=crc32(source.encode())%8
    inverse=rotation.transposed()
    data=obj.data
    uv=data.uv_layers.new()
    for face in data.polygons:
        normal=inverse@face.normal
        axis=max(range(3),key=lambda i:abs(normal[i]))
        across,along=[i for i in range(3) if i!=axis]
        if grain==across: across,along=along,across
        for loop in face.loop_indices:
            local=inverse@(data.vertices[data.loops[loop].vertex_index].co+center-pos)
            if slope and local.z>0: local.z-=local.y*slope
            u=.5+local[across]/size[across]
            v=.5+local[along]/size[along]
            if face.material_index!=0:
                uv.data[loop].uv=(.5,.992)
            else:
                px=128*((tile+axis)%8)+6+116*u
                py=912+85*v if axis==grain else 8+886*v
                uv.data[loop].uv=(px/1024,py/1024)
        face.material_index=0
