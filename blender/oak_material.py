"""One packed material for all the oaks, generated in Blender at export time."""
import bpy
import numpy as np

def create():
    rng = np.random.default_rng(307)
    atlas = np.ones((1024,1024,4),np.float32)

    def noise(x,y,n,m):
        # Periodic value noise for the trunk and crown seams.
        g = rng.uniform(-1,1,(m,n))
        x,y = x*n,y*m
        i,j = np.floor(x).astype(int),np.floor(y).astype(int)
        u,v = x-i,y-j
        u,v = u*u*(3-2*u),v*v*(3-2*v)
        def row(k):
            return g[k%m,i%n]*(1-u)+g[k%m,(i+1)%n]*u
        return row(j)*(1-v)+row(j+1)*v

    y,x = np.mgrid[0:384,0:1024]
    u,v = (x-10)/1003,(y-10)/363
    flow = u+.012*noise(u,v,7,3)+.005*noise(u,v,23,9)+.0018*noise(u,v,57,37)
    ridge = noise(flow,v,47,6)
    cracks = np.maximum(0,1-np.abs(ridge)/.16)
    light = .98+.16*noise(flow,v,15,3)+.13*noise(flow,v,65,8)
    light += .10*noise(flow,v,122,21)+.065*noise(flow,v,235,71)
    light -= .32*cracks+.12*np.maximum(0,1-np.abs(noise(flow,v,97,17))/.11)
    light += rng.normal(0,.035,u.shape)
    atlas[:384,:,:3] = light[:,:,None]*[.455,.335,.233]

    # End grain, with a dark bark rim and fine, slightly eccentric rings.
    y,x = np.mgrid[0:256,0:256]
    u,v = (x-128)/117,(y-128)/117
    r = np.hypot(u+.06,v-.04)+.017*noise(u,v,3,4)
    band = (r*9+.12*np.sin(24*r))%1
    light = 1-.18*np.exp(-((band-.5)/.095)**2)+.04*noise(u,v,25,20)
    cut = light[:,:,None]*[.845,.637,.395]
    cut[np.hypot(u,v)>.866] = [.37,.256,.175]
    atlas[384:640,768:,:3]=cut

    # Layered patches of leaf litter and small, angled leaf pairs, lit at the tips.
    y,x = np.mgrid[0:640,0:768]
    u,v = (x-12)/743,(y-12)/615
    shade = .22+.54*v+.22*noise(u,v,6,4)+.17*noise(u,v,16,12)+.12*noise(u,v,39,32)
    mottling = np.zeros(x.shape)
    for _ in range(3500):
        cx,cy = rng.integers(0,768),rng.integers(0,640)
        a = rng.uniform(0,6.283)
        w = rng.uniform(4,13)
        region = np.s_[max(0,cy-14):cy+15,max(0,cx-14):cx+15]
        dx,dy = x[region]-cx,y[region]-cy
        p,q = dx*np.cos(a)+dy*np.sin(a),dy*np.cos(a)-dx*np.sin(a)
        mask = (p/w)**2+np.abs(q/(.58*w)) < 1
        mottling[region][mask] = rng.uniform(-.19,.22)
    t = np.clip(shade+mottling+.045*noise(u,v,90,78),0,1)[:,:,None]
    atlas[384:,:768,:3] = (1-t)*[.114,.218,.135]+t*[.527,.641,.268]
    image=bpy.data.images.new('Oak bark, leaves and cut grain',width=1024,height=1024,alpha=False)
    image.pixels.foreach_set(atlas.ravel())
    image.pack()
    mat=bpy.data.materials.new('Oak')
    mat.use_nodes=True
    tree=mat.node_tree
    tex=tree.nodes.new('ShaderNodeTexImage')
    tex.image=image
    shader=tree.nodes.get('Principled BSDF')
    tree.links.new(tex.outputs['Color'],shader.inputs['Base Color'])
    shader.inputs['Roughness'].default_value=.91
    return mat
