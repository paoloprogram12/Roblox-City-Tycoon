"""Blender -b --factory-startup -P blender/tools.py. Units are studs, strike along +X."""
from pathlib import Path
import sys
import bpy, bmesh, math, random
from mathutils import Vector, Matrix

root = Path(__file__).resolve().parent
out = root/'export'
out.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
colors = []
tools = []

def face(v,c):
    if c not in colors:
        colors.append(c)
    bm.faces.new(v).material_index = colors.index(c)

def ring(points):
    return [bm.verts.new(p) for p in points]

def bridge(a,b,c):
    for i in range(len(a)):
        face([a[i-1],a[i],b[i],b[i-1]], c if isinstance(c,str) else c[i])

def octagon(w,d,k):
    return [(-w+k,-d),(w-k,-d),(w,-d+k),(w,d-k),(w-k,d),(-w+k,d),(-w,d-k),(-w,-d+k)]

def head_section(x,z,h,d,k):
    """Start on the bottom flat so 7-0 is the socket, 1-2 and 5-6 are cheeks."""
    pts=octagon(h,d,k)
    return ring([(x,y,z+t) for t,y in pts[-1:]+pts[:-1]])

def rock():
    rng=random.Random(16)
    for j,(z,r,x) in enumerate([(0,.34,0),(.16,.53,0),(.47,.49,-.04),(.71,.31,-.09),(.79,.17,-.06)]):
        pts=[]
        for i in range(9):
            t=i*math.tau/9+j*.16
            radius=r*rng.uniform(.91,1.09)
            pts.append((x+radius*math.cos(t),.87*radius*math.sin(t),z+(rng.uniform(-.06,.06) if 0<j<4 else 0)))
        b=ring(pts)
        if not j: face(b,'696E7D')
        else: bridge(a,b,[rng.choice(['797F90','858A9A','8E93A3','979DAE','A8ADBC'][j-1:j+1]) for _ in b])
        a=b
    face(a,'B9BDC9')
    return Vector((0,0,.35))

def stone(pick):
    # A continuous shell. Leave the two cheeks open for the stone lofts.
    z=2.73
    for i,(h,x,w,d,k,c) in enumerate([
        (0,.04,.19,.15,.05,'84451C'),(.07,.04,.24,.19,.07,'A35824'),
        (.89,0,.216,.174,.06,'C9772B'),(1.02,0,.19,.16,.05,'A55824'),
        (2.04,0,.205,.17,.06,'84451C'),(2.08,0,.25,.21,.06,'A37446'),
        (2.21,0,.25,.21,.06,'DDBB86'),(2.24,0,.23,.19,.06,'B58A54'),
        (2.34,0,.23,.19,.06,'84451C')]):
        b=ring([(x+u,v,h) for u,v in octagon(w,d,k)])
        if not i: face(b,c)
        else: bridge(a,b,c)
        a=b
    # Central socket with chamfered corners
    w,d,H=.32,.29,.39
    def cross(x,h,r,k,mid=z):
        return head_section(x,mid,h,r,k)
    l,r=[cross(x,H,d,.08) for x in (-w,w)]
    for i in (1,3,4,5,7):
        face([l[i-1],l[i],r[i],r[i-1]],'8E93A3' if i!=3 else 'B9BDC9')
    # Connect the octagonal stick to the rectangular bottom of the socket.
    corners=[l[0],r[0],r[7],l[7]]
    for i,p in enumerate(corners):
        face([p,a[2*i-1],a[2*i]],'686D80')
        face([p,corners[(i+1)%4],a[2*i+1],a[2*i]],'686D80')
    # The raised crossed lashing is part of the skin, on both faces.
    for s,outer in [(-1,[l[1],r[1],r[2],l[2]]),(1,[l[6],r[6],r[5],l[5]])]:
        inner=ring([(x,s*.30,z+t) for x,t in [(-.31,-.30),(.31,-.30),(.31,.30),(-.31,.30)]])
        bridge(outer,inner,'757A8A')
        tips=ring([(x,s*.30,z+t) for x,t in [(0,-.135),(.135,0),(0,.135),(-.135,0)]])
        # Cut a V out of each edge and lift the remaining X.
        base=[]
        for i,p in enumerate(inner):
            q=inner[(i+1)%4]
            u,v=[bm.verts.new(p.co.lerp(q.co,f)) for f in (.27,.73)]
            base.extend([p,u,tips[i],v])
            face([u,v,tips[i]],'66697A')
            edge=bm.edges.get((p,q))
            f=next(iter(edge.link_faces))
            bm.faces.remove(f)
            bm.edges.remove(edge)
            face([p,u,outer[i]],"757A8A")
            face([u,v,outer[(i+1)%4],outer[i]],"757A8A")
            face([v,q,outer[(i+1)%4]],"757A8A")
        top=ring([(p.co.x*.97,s*.368,z+(p.co.z-z)*.97) for p in base])
        bridge(base,top,'A47542')
        for i in range(4):
            face([top[(4*i+j)%16] for j in (-2,-1,0,1,2)],'E9C68E' if i%2==0 else 'DDB37A')
        face(top[2::4],'E9C68E')
    for s,a in [(-1,l),(1,r)]:
        if pick:
            rows=[(.43,2.73,.31,.22,.08),(.86,2.68,.24,.18,.07),
                  (1.13,2.58,.17,.13,.05),(1.36,2.41,.045,.046,.022)]
        elif s<0:
            rows=[(.47,2.74,.285,.22,.075),(.58,2.75,.20,.157,.06)]
        else:
            rows=[(.53,2.71,.355,.234,.075),(.9,2.62,.526,.171,.075),
                  (1.09,2.60,.59,.085,.042),(1.21,2.60,.48,.026,.014)]
        for j,(x,h,w,d,k) in enumerate(rows):
            b=cross(s*x,w,d,k,h)
            tone='B9BDC9' if j==3 else '8E93A3'
            bridge(a,b,['757A89',tone,'AFB4C3','C5C9D4','ACB1BF',tone,'737888','676D7C'])
            a=b
        face(a,'B9BDC9')
    return Vector((.02,0,.79))


def worn_head(style):
    mallet=style=='mallet'
    pick=style=='pick'
    oak,light,heel='C9772B','E2A35A','84451C'
    rust,shine,shade='C96A34','E8A76A','904022'
    z,h,d,k=(2.56,.58,.58,.31) if mallet else (2.79,.36,.305,.09)
    w=.34
    for i,(height,width,depth,color) in enumerate([
        (0,.19,.15,heel),(.065,.25,.20,heel),(.18,.25,.20,'A35620'),
        (1.07,.223,.18,oak if mallet else 'A35620'),
        (1.13,.205,.17,heel),(z-h-.21,.217,.18,heel),
        (z-h-.16,.252,.205,'653619'),(z-h,.252,.205,'76401E')]):
        b=ring([(x,y,height) for x,y in octagon(width,depth,.058)])
        if i: bridge(a,b,color)
        else: face(b,heel)
        a=b
    def section(x,mid,height,depth,cut):
        return head_section(x,mid,height,depth,cut)
    l,r=[section(x,z,h,d,k) for x in (-w,w)]
    for i in range(1,8):
        face([l[i-1],r[i-1],r[i],l[i]], light if mallet else shade)
    corners=[l[0],r[0],r[7],l[7]]
    for i,p in enumerate(corners):
        face([p,a[2*i-1],a[2*i]],oak if mallet else shade)
        face([p,corners[(i+1)%4],a[2*i+1],a[2*i]],oak if mallet else shade)
    for s,a in [(-1,l),(1,r)]:
        if mallet:
            rows=[(.72,z,h,d,k,light),(.77,z,.64,.64,.35,heel),
                  (.98,z,.64,.64,.35,heel),(1.025,z,.58,.58,.31,'A35620'),
                  (1.06,z,.565,.565,.30,oak)]
        elif pick:
            rows=[(.39,z,.264,.205,.07,shade),(.66,2.77,.25,.19,.065,rust),
                  (1.02,2.67,.192,.15,.053,rust),(1.21,2.56,.142,.12,.04,'AC4D24'),
                  (1.345,2.46,.085,.077,.028,shine),(1.38,2.43,.048,.05,.017,shine)]
        elif s<0:
            rows=[(.50,z,h,d,k,rust),(.56,z,.30,.245,.07,shine)]
        else:
            rows=[(.56,2.745,.399,.23,.08,rust),(.91,2.67,.54,.158,.058,rust),
                  (.96,2.66,.576,.112,.045,'AC4D24'),(1.21,2.66,.542,.03,.019,shine)]
        for x,mid,height,depth,cut,c in rows:
            b=section(s*x,mid,height,depth,cut)
            if style=='axe' and s>0 and x==1.21:
                # Continue the bevel around a V-shaped chip in the cutting edge.
                sides=[]
                for side,start,end,u,v in [(-1,1,2,1,2),(1,6,5,6,5)]:
                    chip=ring([(X,side*Y,Z) for X,Y,Z in
                               [(1.21,.03,2.37),(1.01,.095,2.52),(1.21,.03,2.64)]])
                    sides.append([b[start],*chip,b[end]])
                    p,q,t=chip
                    face([a[u],b[start],p],shine)
                    face([a[u],p,q],shine)
                    face([a[u],q,a[v]],shine)
                    face([a[v],q,t],shine)
                    face([a[v],t,b[end]],shine)
                for j in range(4):
                    face([sides[0][j],sides[0][j+1],sides[1][j+1],sides[1][j]],shade if j in (1,2) else shine)
                for j in (0,1,3,4,5,7):
                    face([a[j-1],a[j],b[j],b[j-1]],shine)
                face([b[7],b[0],b[1],b[6]],shine)
                face(b[2:6],shine)
            else:
                bridge(a,b,c)
            a=b
        if style!='axe' or s<0: face(a,light if mallet else shine)
    return Vector((0,0,.79))

def steel_bar():
    steel,bright,blue='888296','B1AABB','3E7CB8'
    # Cross sections rotate through the elbow. Split the final ring into two claws.
    rows=[(0,0,0,.03,.27,.012,bright),(0,.10,0,.075,.275,.03,bright),
          (0,.34,0,.17,.2,.06,steel),(0,.46,0,.17,.17,.06,steel),
          (0,.51,0,.215,.205,.07,'265888'),(0,2.33,0,.205,.195,.07,blue),
          (0,2.38,0,.18,.175,.055,'265888'),(0,2.74,0,.18,.175,.055,steel),
          (.055,2.885,45,.18,.175,.055,steel),(.21,2.94,94,.17,.175,.055,steel),
          (.46,2.91,102,.165,.19,.055,steel),(.74,2.80,110,.125,.265,.045,steel)]
    for i,(x,z,angle,w,d,k,c) in enumerate(rows):
        t=math.radians(angle)
        b=ring([(x+math.cos(t)*u,y,z-math.sin(t)*u) for u,y in octagon(w,d,k)])
        if i: bridge(a,b,c)
        else: face(b,bright)
        a=b
    # Narrow central strip closes the base of the nail slot.
    pairs=[]
    for s,top,bot in [(-1,0,1),(1,5,4)]:
        p,q=ring([(a[j].co.x,s*.035,a[j].co.z) for j in (top,bot)])
        pairs.append((p,q))
        tip=ring([(1.10,s*y,h) for y,h in [(.055,2.69),(.255,2.69),(.255,2.65),(.055,2.65)]])
        u,v=(7,2) if s<0 else (6,3)
        face([p,a[u],a[top],tip[1],tip[0]],steel)
        face([q,a[v],a[bot],tip[2],tip[3]],steel)
        face([a[top],a[bot],tip[2],tip[1]],bright)
        face([p,q,tip[3],tip[0]],'585565')
        face(tip,bright)
    (p,q),(r,t)=pairs
    face([p,q,t,r],'585565')
    # Subdivide the two long edges of the previous loft to match the slot.
    for i,j,m,n in [(7,6,p,r),(2,3,q,t)]:
        edge=bm.edges.get((a[i],a[j]))
        f=next(iter(edge.link_faces))
        previous=[v for v in f.verts if v not in (a[i],a[j])]
        previous.sort(key=lambda v:v.co.y)
        bm.faces.remove(f)
        bm.edges.remove(edge)
        u,v=previous
        face([u,a[i],m],steel)
        face([u,m,n,v],steel)
        face([v,n,a[j]],steel)
    return Vector((0,0,1.18))

def sledgehammer():
    # The collar widens into the underside of the red head band.
    for i,(z,w,d,k,c) in enumerate([
        (0,.205,.165,.06,'79401C'),(.075,.27,.22,.08,'A35620'),
        (1.10,.245,.20,.075,'84451C'),(1.17,.225,.185,.065,'A35620'),
        (2.62,.235,.19,.065,'DC822D'),(2.68,.31,.265,.085,'79401C'),
        (2.88,.31,.265,.085,'79401C')]):
        b=ring([(x,y,z) for x,y in octagon(w,d,k)])
        if i: bridge(a,b,c)
        else: face(b,c)
        a=b
    def cross(x,h,d,k):
        return head_section(x,3.53,h,d,k)
    left,right=[cross(x,.65,.565,.155) for x in (-.37,.37)]
    for i in range(1,8):
        face([left[i-1],right[i-1],right[i],left[i]],'D8412F')
    corners=[left[0],right[0],right[7],left[7]]
    for i,p in enumerate(corners):
        face([p,a[2*i-1],a[2*i]],'982D22')
        face([p,corners[(i+1)%4],a[2*i+1],a[2*i]],'982D22')
    for s,a in [(-1,left),(1,right)]:
        for x,h,d,k,c in [(.42,.59,.505,.14,'AF3224'),
                          (1.29,.59,.505,.14,'888296'),
                          (1.405,.475,.39,.095,'B1AABB')]:
            b=cross(s*x,h,d,k)
            bridge(a,b,c)
            a=b
        face(a,'B1AABB')
    return Vector((0,0,.59))

def steel_tool(style):
    steel,shine,iron='A9A6B8','DCD9E4','686377'
    blue,black,gold='3E7CB8','292733','F7C531'
    heavy=style=='HeavySledgehammer'
    z,w,h,d,k=(3.46,.36,.71,.58,.16) if heavy else (2.78,.32,.37,.31,.085)
    grip=1.38 if heavy else 1.24
    scale=1.12 if heavy else 1
    if style in ('DoubleAxe','HeavyPickaxe'):
        blue='D8412F' if style=='DoubleAxe' else gold
        scale=1.12
        z,w,h,d,k=2.76,.36,.425,.345,.09
    for i,(height,r,color) in enumerate([
            (0,.192,black),(.065,.244,'3C3844'),(.155,.244,blue),
            (.19,.23,black),(grip,.23,black),(grip+.055,.196,'3C3844'),
            (z-h-.22,.196,blue),(z-h-.16,.255,'34445D'),(z-h,.255,black)]):
        b=ring([(x*scale,y*scale,height) for x,y in octagon(r,r*.81,.064)])
        if i: bridge(a,b,color)
        else: face(b,black)
        a=b
    def section(x,mid,r,depth,cut):
        return head_section(x,mid,r,depth,cut)
    left,right=[section(x,z,h,d,k) for x in (-w,w)]
    band=gold if heavy else ('777487' if style=='SteelPickaxe' else steel)
    if style in ('DoubleAxe','HeavyPickaxe'):
        band='494656'
    for i in range(1,8):
        face([left[i-1],right[i-1],right[i],left[i]],band)
    corners=[left[0],right[0],right[7],left[7]]
    for i,p in enumerate(corners):
        face([p,a[2*i-1],a[2*i]],band)
        face([p,corners[(i+1)%4],a[2*i+1],a[2*i]],band)
    for s,a in [(-1,left),(1,right)]:
        if heavy:
            rows=[(.415,z,.63,.52,.14,'D69A1C'),(1.13,z,.63,.52,.14,iron),
                  (1.19,z,.69,.575,.15,steel),(1.46,z,.69,.575,.15,shine),
                  (1.55,z,.60,.485,.125,steel)]
        elif style=='DoubleAxe':
            rows=[(.49,2.75,.325,.24,.06,iron),(.69,2.72,.35,.201,.06,iron),
                  (1.02,2.61,.52,.154,.05,iron),(1.20,2.59,.64,.089,.04,shine),
                  (1.29,2.59,.515,.028,.018,steel)]
        elif style=='HeavyPickaxe':
            rows=[(.43,z,.34,.26,.08,steel),(.81,2.73,.31,.225,.07,iron),
                  (1.13,2.64,.265,.19,.06,iron),(1.32,2.54,.214,.154,.06,steel),
                  (1.51,2.39,.136,.105,.04,shine),(1.60,2.29,.055,.05,.02,shine)]
        elif style=='SteelPickaxe':
            rows=[(.39,z,.265,.205,.075,iron),(.70,2.75,.24,.18,.064,steel),
                  (1.02,2.66,.185,.145,.052,steel),(1.22,2.55,.14,.11,.044,shine),
                  (1.34,2.47,.09,.075,.03,shine),(1.365,2.45,.052,.05,.02,steel)]
        elif style=='SteelAxe':
            rows=([(.49,z,.37,.31,.085,steel),(.56,z,.30,.24,.065,shine)] if s<0 else
                  [(.57,2.735,.395,.216,.074,steel),(.955,2.67,.535,.145,.052,steel),
                   (1.12,2.665,.565,.064,.034,shine),(1.20,2.665,.51,.024,.015,shine)])
        elif s<0:
            rows=[(.47,2.885,.245,.255,.065,steel),(.80,2.835,.18,.215,.055,steel),
                  (1.055,2.705,.108,.183,.037,steel),(1.18,2.59,.04,.16,.02,shine)]
        else:
            rows=[(.56,z,.25,.218,.067,steel),(.69,z,.25,.218,.067,iron),
                  (.80,z,.42,.35,.102,steel),(1.12,z,.42,.35,.102,shine),
                  (1.19,z,.35,.28,.082,steel)]
        for x,mid,r,depth,cut,color in rows:
            b=section(s*x,mid,r,depth,cut)
            bridge(a,b,color)
            a=b
        face(a,shine)
    return Vector((0,0,(.19+grip)/2))

def powered(breaker):
    """Loft the housing along X, replacing two underside faces with grip sockets."""
    orange,black,trim='F27730','292733','42404C'
    steel,silver='888296','DCD9E4'
    z=2.16
    body=[(-.55,.42,.36,.11,black),(-.46,.51,.45,.14,trim),
          (-.33,.51,.45,.14,black),(.33,.51,.45,.14,orange),
          (.44,.51,.45,.14,orange),(.99,.51,.45,.14,orange)]
    if breaker:
        body.extend([(1.59,.51,.45,.14,orange),(1.75,.435,.38,.11,orange),
                     (1.81,.44,.39,.11,black),(2.10,.44,.39,.11,trim),
                     (2.19,.31,.28,.08,black),(2.38,.31,.28,.08,black),
                     (2.42,.144,.14,.05,steel),(3.23,.144,.14,.05,silver),
                     (3.54,.028,.215,.014,steel)])
    else:
        body.extend([(1.27,.39,.35,.105,orange),(1.39,.35,.31,.10,trim),
                     (1.46,.35,.31,.10,black),(1.98,.35,.31,.10,steel),
                     (2.07,.24,.205,.07,black),(2.34,.24,.205,.07,trim),
                     (2.39,.144,.14,.045,steel),(2.61,.144,.14,.045,silver)])
    for i,(x,h,d,k,c) in enumerate(body):
        b=head_section(x,z,h,d,k)
        if i==0:
            face(b,black)
        elif i==3 or i==(6 if breaker else 9):
            for j in range(1,8):
                face([a[j-1],a[j],b[j],b[j-1]],c)
            cx=(body[i-1][0]+x)/2
            if i==3:
                rows=[(1.65,0,.28,.23,black),(1.50,0,.28,.23,trim),
                      (.23,-.14,.245,.202,black),(.18,-.14,.31,.25,orange),
                      (.06,-.14,.31,.25,black),(0,-.14,.255,.20,trim)]
            elif breaker:
                rows=[(1.65,cx,.245,.21,black),(1.46,cx,.245,.21,trim),
                      (1.39,cx,.185,.17,black),(.32,cx,.185,.17,black),
                      (.26,cx,.225,.21,trim),(.16,cx,.225,.21,black)]
            else:
                rows=[(1.81,cx,.23,.165,trim),(1.48,cx,.23,.165,steel),
                      (1.41,cx-.04,.23,.165,black),(.36,.99,.23,.165,steel),
                      (.31,.96,.26,.19,trim),(.16,.88,.26,.19,black)]
            corners=[a[0],b[0],b[7],a[7]]
            for m,(height,center,r,depth,color) in enumerate(rows):
                v=ring([(center+u,y,height) for u,y in octagon(r,depth,.05)])
                if m: bridge(prev,v,color)
                else:
                    for j,p in enumerate(corners):
                        face([p,v[2*j-1],v[2*j]],c)
                        face([p,corners[(j+1)%4],v[2*j+1],v[2*j]],c)
                prev=v
            face(prev,black)
        else:
            bridge(a,b,c)
        a=b
    face(a,silver)
    return Vector((-.07,0,.865))

YELLOW,ORANGE,BLACK,EDGE,STEEL,BRIGHT='F7C531','F27730','292733','494757','9997AB','DCD9E4'

def crossbar(rows, socket, top=False, open_end=False):
    """A chamfered horizontal housing with one open rectangular attachment."""
    for i,(x,z,h,d,k,c) in enumerate(rows):
        b=head_section(x,z,h,d,k)
        if not i:
            face(b,c)
        elif i==socket:
            skip=4 if top else 0
            for j in range(8):
                if j!=skip: face([a[j-1],a[j],b[j],b[j-1]],c)
            hole=[a[skip],b[skip],b[skip-1],a[skip-1]]
            if top: hole=hole[::-1]
        else:
            bridge(a,b,c)
        a=b
    if not open_end: face(a,c)
    return hole,a

def fit(rect,octave,c):
    for j,p in enumerate(rect):
        face([p,octave[2*j-1],octave[2*j]],c)
        face([p,rect[(j+1)%4],octave[2*j+1],octave[2*j]],c)

def stem(rect,rows,base):
    for i,(z,x,w,d,k,c) in enumerate(rows):
        b=ring([(x+u,y,z) for u,y in octagon(w,d,k)])
        if i: bridge(a,b,c)
        else: fit(rect,b,base)
        a=b
    return a

def power_drill():
    hole,_=crossbar([
        (-.69,2.21,.39,.35,.11,BLACK),(-.57,2.21,.51,.47,.145,EDGE),
        (-.38,2.21,.51,.47,.145,BLACK),(.38,2.21,.51,.47,.145,YELLOW),
        (1.05,2.21,.51,.47,.145,YELLOW),(1.21,2.21,.44,.41,.13,YELLOW),
        (1.24,2.21,.44,.41,.13,BLACK),(1.49,2.21,.44,.41,.13,EDGE),
        (1.54,2.21,.355,.355,.19,BLACK),(1.64,2.21,.355,.355,.19,STEEL),
        (1.69,2.21,.32,.32,.18,BLACK),(1.98,2.21,.215,.215,.125,BLACK),
        (2.02,2.21,.135,.135,.08,STEEL),(2.02,2.21,.082,.082,.046,EDGE),
        (2.73,2.21,.082,.082,.046,BRIGHT),(2.83,2.21,.015,.015,.008,STEEL)],3)
    a=stem(hole,[(1.70,0,.323,.255,.07,YELLOW),(1.56,0,.323,.255,.07,YELLOW),
        (1.49,-.04,.246,.207,.06,EDGE),(.46,-.16,.246,.207,.06,BLACK),
        (.42,-.16,.31,.26,.07,YELLOW),(.38,-.09,.60,.385,.095,YELLOW),
        (.29,-.09,.60,.385,.095,YELLOW),(.29,-.09,.65,.42,.11,EDGE),
        (.07,-.09,.65,.42,.11,BLACK),(0,-.09,.58,.35,.085,EDGE)],YELLOW)
    face(a,BLACK)
    return Vector((-.10,0,.975))

def jackhammer():
    half=[(.41,.255,.31,.085,EDGE),(.51,.19,.19,.055,EDGE),
          (1.55,.19,.19,.055,BLACK),(1.59,.217,.217,.06,YELLOW),
          (1.68,.217,.217,.06,BLACK),(1.73,.17,.17,.045,EDGE)]
    rows=[(s*x,3.91,h,d,k,c) for s in (-1,1) for x,h,d,k,c in (half[::-1] if s<0 else half)]
    for i in range(1,6): rows[i]=(*rows[i][:-1],half[6-i][-1])
    hole,_=crossbar(rows,6)
    a=stem(hole,[(3.655,0,.35,.2,.065,EDGE),(3.34,0,.35,.26,.08,EDGE),
        (3.25,0,.52,.395,.11,BLACK),(3.11,0,.66,.51,.15,YELLOW),
        (1.91,0,.66,.51,.15,YELLOW),(1.75,0,.48,.39,.105,YELLOW),
        (1.65,0,.48,.39,.105,BLACK),(1.58,0,.41,.345,.10,EDGE),
        (1.31,0,.41,.345,.10,BLACK),(1.24,0,.32,.27,.085,EDGE),
        (1.24,0,.15,.15,.08,BLACK),(.33,0,.15,.15,.08,BRIGHT),
        (.12,0,.09,.09,.045,STEEL),(0,0,.018,.018,.009,BRIGHT)],EDGE)
    face(a,STEEL)
    return Vector((1.03,0,3.91))

def saw(concrete):
    paint=YELLOW if concrete else ORANGE
    z=1.03 if concrete else .63
    hole,end=crossbar([(x,z,h,d,k,c) for x,h,d,k,c in [
        (-1.77,.46,.36,.105,EDGE),(-1.64,.59,.49,.14,BLACK),
        (-1.52,.59,.49,.14,BLACK),(-1.07,.59,.49,.14,paint),
        (-.36,.59,.49,.14,paint),(-.28,.635,.525,.15,BLACK),
        (-.14,.635,.525,.15,EDGE),(0,.54,.44,.13,paint)]],3,True,True)
    # Upright support turning into a horizontal grip above the motor.
    a=stem(hole,[(z+.59,-1.295,.19,.205,.05,BLACK),
                 (z+1.25,-1.295,.19,.205,.05,BLACK)],paint)
    for x,h,angle,c in [(-1.215,1.465,45,EDGE),(-1.0,1.54,90,BLACK),
                        (.10,1.54,90,BLACK),(.145,1.54,90,EDGE)]:
        t=math.radians(angle)
        b=ring([(x+math.cos(t)*u,y,z+h-math.sin(t)*u) for u,y in octagon(.17,.19,.055)])
        bridge(a,b,c)
        a=b
    face(a,EDGE)
    # The blade starts inside the outline of the motor end, with no internal cap.
    if concrete:
        radius=.995
        profile=[(.12+radius*(math.cos(math.radians(i))+math.cos(math.pi/6)),
                  z+radius*math.sin(math.radians(i))) for i in range(210,511,15)]
        hub=(.12+radius*math.cos(math.pi/6),z)
        depth=.098
    else:
        profile=[(.12,z-.36)]+[(1.97+.36*math.cos(math.radians(i)),z+.36*math.sin(math.radians(i))) for i in range(-90,91,30)]+[(.12,z+.36)]
        hub=(1.13,z)
        depth=.095
    sides=[]
    for s in (-1,1):
        a=ring([(x,s*depth,h) for x,h in profile])
        sides.append(a)
        if concrete:
            # Extra thickness over the upper arc forms the safety cover.
            inner=ring([(hub[0]+.69*(x-hub[0]),s*depth,hub[1]+.69*(h-z)) for x,h in profile])
            for i in range(11):
                face([a[i-1],a[i],inner[i],inner[i-1]],STEEL)
            upper=list(range(10,len(a)))
            outerlip=ring([(a[i].co.x,s*.215,a[i].co.z) for i in upper])
            innerlip=ring([(inner[i].co.x,s*.215,inner[i].co.z) for i in upper])
            for j,i in enumerate(upper[1:],1):
                face([a[i-1],a[i],outerlip[j],outerlip[j-1]],YELLOW)
                face([inner[i-1],inner[i],innerlip[j],innerlip[j-1]],'D69A1C')
                face([outerlip[j-1],outerlip[j],innerlip[j],innerlip[j-1]],YELLOW)
            for j in (0,-1):
                i=upper[j]
                face([a[i],inner[i],innerlip[j],outerlip[j]],'D69A1C')
            a=inner
            for r,d,c in [(.28,.098,BRIGHT),(.215,.21,BLACK),(.12,.21,EDGE)]:
                b=ring([(hub[0]+r*(x-hub[0]),s*d,z+r*(h-z)) for x,h in profile])
                bridge(a,b,c)
                a=b
            face(a,STEEL)
        else:
            b=ring([(.22 if i in (0,len(profile)-1) else 1.97+.69*(x-1.97),s*depth,z+.69*(h-z)) for i,(x,h) in enumerate(profile)])
            bridge(a,b,BLACK)
            face(b,BRIGHT)
    front,back=sides
    for j in range(1,len(profile)):
        face([front[j-1],front[j],back[j],back[j-1]],EDGE if not concrete else STEEL)
    rect=ring([(0,-depth,profile[0][1]),(0,-depth,profile[-1][1]),
               (0,depth,profile[-1][1]),(0,depth,profile[0][1])])
    end=end[1:]+end[:1]
    fit(rect,end,BLACK)
    bridge(rect,[front[0],front[-1],back[-1],back[0]],EDGE)
    return Vector((-.45,0,z+1.54))

RED='D8412F'

def big_chainsaw():
    # Retain the level-six grip clearance, move the motor nose back and extend the bar.
    hand=saw(False)
    for f in bm.faces:
        if colors[f.material_index]==ORANGE:
            if RED not in colors: colors.append(RED)
            f.material_index=colors.index(RED)
    for v in bm.verts:
        x,y,z=v.co
        if z<1.29:
            if x>=1: v.co.x+=.09
            elif x>=-.37: v.co.x-=.40
    return hand

def magazine(rect,cx,top):
    # The flat chord at the top of the circular magazine mates with the housing.
    radius=.785
    cz=top-radius*math.sin(math.pi/3)
    angles=[math.radians(i) for i in range(120,421,15)]
    sides=[]
    for s in (-1,1):
        def disc(r,d):
            return ring([(cx+r*math.cos(t),s*d,cz+r*math.sin(t)) for t in angles])
        a=disc(radius,.30)
        sides.append(a)
        for r,d,c in [(.715,.385,EDGE),(.36,.385,BLACK),(.30,.425,EDGE),(.23,.425,YELLOW)]:
            b=disc(r,d)
            bridge(a,b,c)
            a=b
        face(a,YELLOW)
    a,b=sides
    for j in range(1,len(a)):
        face([a[j-1],a[j],b[j],b[j-1]],BLACK)
    bridge(rect,[a[0],a[-1],b[-1],b[0]],RED)

def premium_gun(drill):
    z=2.18
    rows=[(-.57,.415,.385,EDGE),(-.47,.535,.495,BLACK),
          (-.35,.535,.495,BLACK),(.35,.535,.495,RED)]
    if drill:
        rows.extend([(.81,.535,.495,RED),(1.35,.535,.495,RED),
                     (1.46,.475,.45,BLACK),(1.62,.475,.45,EDGE),
                     (1.70,.385,.37,STEEL),(1.85,.385,.37,BLACK),
                     (1.93,.29,.29,EDGE)])
    else:
        rows.extend([(.96,.535,.495,RED),(1.90,.535,.495,RED),
                     (2.06,.425,.39,RED),(2.22,.425,.39,BLACK),
                     (2.32,.35,.32,STEEL),(2.63,.35,.32,STEEL),
                     (2.73,.18,.18,EDGE),(3.20,.18,.18,BRIGHT),
                     (3.25,.13,.13,STEEL)])
    for i,(x,h,d,c) in enumerate(rows):
        b=head_section(x,z,h,d,min(.135,d*.45))
        if not i: face(b,BLACK)
        else:
            for j in range(8):
                if j==0 and i in (3,5): continue
                face([a[j-1],a[j],b[j],b[j-1]],YELLOW if not drill and j==4 and 3<=i<=5 else c)
            if i in (3,5):
                socket=[a[0],b[0],b[7],a[7]]
                if i==3:
                    grip=stem(socket,[(1.645,0,.29,.235,.055,BLACK),
                        (1.46,0,.29,.235,.055,EDGE),(.24,-.14,.244,.20,.052,BLACK),
                        (.18,-.14,.31,.25,.065,RED),(.05,-.14,.31,.25,.065,BLACK),
                        (0,-.14,.255,.20,.05,EDGE)],RED)
                    face(grip,BLACK)
                elif drill:
                    grip=stem(socket,[(1.645,1.08,.237,.22,.05,EDGE),
                        (1.46,1.08,.237,.22,.05,EDGE),(1.41,1.08,.19,.18,.045,BLACK),
                        (.33,1.08,.19,.18,.045,BLACK),(.26,1.08,.24,.22,.055,EDGE),
                        (.16,1.08,.24,.22,.055,BLACK)],RED)
                    face(grip,BLACK)
                else: magazine(socket,1.43,1.645)
        a=b
    if drill:
        # Rotate two opposing flutes along the tapered steel bit.
        for j in range(23):
            t=j/22
            pts=[]
            for i in range(8):
                angle=math.pi*(i-3.5)/4+t*math.pi*3.5
                radius=(.345 if i%4 in (0,1) else .205)*(1-.93*t**3)
                pts.append((1.98+1.59*t,radius*math.sin(angle),z+radius*math.cos(angle)))
            b=ring(pts)
            bridge(a,b,[STEEL,BRIGHT,STEEL,EDGE]*2)
            a=b
    face(a,BRIGHT)
    return Vector((-.07,0,.85))

def dynamite():
    # Six socket faces on one shared strap keep the three sticks connected.
    layers=[]
    for z in (.50,.74):
        layers.append([ring([(x,y,z) for y in (-.205,.205)]) for x in (-.48,-.16,.16,.48)])
    low,high=layers
    for j in (0,3):
        face(low[j]+high[j][::-1],EDGE)
    for i in range(3):
        for j in (0,1):
            face([low[i][j],low[i+1][j],high[i+1][j],high[i][j]],BLACK)
        x=(i-1)*.32
        for top,layer in enumerate(layers):
            rect=[layer[i][0],layer[i+1][0],layer[i+1][1],layer[i][1]]
            c='EF5B45' if i==1 else RED
            start=.74 if top else .50
            end=(1.235 if i==1 else 1.19) if top else 0
            a=stem(rect,[(start,x,.15,.177,.085,c),
                (end+(-.035 if top else .035),x,.15,.177,.085,c),
                (end,x,.125,.147,.075,'B32A24')],BLACK)
            if top and i==1:
                for height,cx,r,color in [(end,0,.04,'EF5B45'),(1.34,0,.04,'DDBB86'),
                        (1.49,.065,.04,'DDBB86'),(1.52,.079,.072,'EF9620'),
                        (1.58,.085,.069,YELLOW),(1.61,.085,.035,YELLOW)]:
                    b=ring([(cx+u,v,height) for u,v in octagon(r,r,r*.56)])
                    bridge(a,b,color)
                    a=b
                face(a,YELLOW)
            else: face(a,c)
    return Vector((0,0,.57))

def build(name,fn):
    global bm
    bm=bmesh.new()
    hand=fn()
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    assert all(e.is_contiguous and len(e.link_faces)==2 for e in bm.edges)
    assert all(v.is_manifold for v in bm.verts)
    from mathutils.bvhtree import BVHTree
    bm.faces.index_update()
    bm.faces.ensure_lookup_table()
    tree=BVHTree.FromBMesh(bm)
    assert all(set(bm.faces[i].verts).intersection(bm.faces[j].verts)
               for i,j in tree.overlap(tree)), name
    assert len(bm.verts)-len(bm.edges)+len(bm.faces)==2
    assert bm.calc_volume(signed=True)>0 and min(f.calc_area() for f in bm.faces)>1e-8
    assert len(bm.faces)<(900 if level==6 or (level==7 and name!='Dynamite') else 500)
    lo,hi=[Vector([op(v.co[i] for v in bm.verts) for i in range(3)]) for op in (min,max)]
    center=(lo+hi)/2
    bm.transform(Matrix.Translation(-center))
    mesh=bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    uv=mesh.uv_layers.new()
    for p in mesh.polygons:
        y,x=divmod(p.material_index,8)
        for loop in p.loop_indices: uv.data[loop].uv=((x+.5)/8,(y+.5)/4)
        p.material_index=0
    obj=bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(obj)
    obj['hand']=list(hand-center)
    tools.append(obj)
    print(name,len(mesh.polygons),'triangles',hi-lo,'hand',hand-center)

level=int(sys.argv[sys.argv.index('--')+1]) if '--' in sys.argv else 1
label=f'ToolsLevel{level}'
if level==1:
    build('BuildRock',rock)
    build('StoneHatchet',lambda:stone(False))
    build('StonePick',lambda:stone(True))
    offsets=[-2.75,-.75,1.96]
elif level==2:
    build('Mallet',lambda:worn_head('mallet'))
    build('RustyAxe',lambda:worn_head('axe'))
    build('RustyPickaxe',lambda:worn_head('pick'))
    build('SteelCrowbar',steel_bar)
    offsets=[-3.39,-.92,1.79,4.32]
elif level==3:
    build('Sledgehammer',sledgehammer)
    offsets=[0]
elif level==4:
    for tool_name in ('SteelHammer','SteelAxe','SteelPickaxe','HeavySledgehammer'):
        build(tool_name,lambda:steel_tool(tool_name))
    offsets=[-4.59,-1.92,.96,4.23]
elif level==5:
    build('NailGun',lambda:powered(False))
    build('DoubleAxe',lambda:steel_tool('DoubleAxe'))
    build('HeavyPickaxe',lambda:steel_tool('HeavyPickaxe'))
    build('DemolitionHammer',lambda:powered(True))
    offsets=[-5.73,-2.34,1.07,5.23]
elif level==6:
    build('PowerDrill',power_drill)
    build('Chainsaw',lambda:saw(False))
    build('Jackhammer',jackhammer)
    build('ConcreteSaw',lambda:saw(True))
    offsets=[-6.41,-2.10,2.17,6.28]
elif level==7:
    build('AutoNailer',lambda:premium_gun(False))
    build('BigChainsaw',big_chainsaw)
    build('RockDrill',lambda:premium_gun(True))
    build('Dynamite',dynamite)
    offsets=[-5.43,-.93,3.72,6.78]
else:
    raise ValueError(level)
assert len(colors)<=32
img=bpy.data.images.new(label,128,64,alpha=False)
palette=[[int(c[i:i+2],16)/255 for i in (0,2,4)]+[1] for c in colors]+[[1]*4]*(32-len(colors))
img.pixels[:]=[v for y in range(64) for x in range(128) for v in palette[y//16*8+x//16]]
img.filepath_raw=str(out/f'{label}.png')
img.file_format='PNG'
img.save()
mat=bpy.data.materials.new({1:'Stone and oak',2:'Worn tools',3:'Oak and iron',4:'Blue and steel',5:'Heavy duty',6:'Power tools',7:'Premium tools'}[level])
mat.use_nodes=True
nodes=mat.node_tree
tex=nodes.nodes.new('ShaderNodeTexImage')
tex.image=img
nodes.links.new(tex.outputs[0],nodes.nodes.get('Principled BSDF').inputs['Base Color'])
for o in tools: o.data.materials.append(mat)
bpy.ops.export_scene.gltf(filepath=str(out/f'{label}.glb'),export_format='GLB',export_extras=True)

# Only the preview uses a spaced lineup.
scene=bpy.context.scene
scene.render.engine='CYCLES'
scene.cycles.samples=10
scene.render.resolution_x=1440 if level==1 else 1920
scene.render.resolution_y=850
scene.render.resolution_percentage=100
scene.world=bpy.data.worlds.new('Daylight')
scene.world.color=(.68,)*3
for o,x in zip(tools,offsets):
    o.location=(x,0,o.dimensions.z/2+.001)
bpy.ops.mesh.primitive_plane_add(size=100)
bpy.ops.object.light_add(type='AREA',location=(-4,-5,8))
light=bpy.context.object
light.data.energy=850
light.data.shape='DISK'
light.data.size=4
light.rotation_euler=(-light.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.object.camera_add(location=(3,-18,5.6))
scene.camera=cam=bpy.context.object
cam.rotation_euler=(Vector((0,0,1.57))-cam.location).to_track_quat('-Z','Y').to_euler()
cam.data.type='ORTHO'
cam.data.ortho_scale=7.68 if level==1 else 10.65
if level==3:
    scene.render.resolution_x=scene.render.resolution_y=1024
    cam.location=(6,-18,6)
    cam.rotation_euler=(Vector((0,0,2.14))-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.ortho_scale=5.25
if level==4:
    cam.data.ortho_scale=13.1
    cam.location=(2,-22,6)
    cam.rotation_euler=(Vector((0,0,2.09))-cam.location).to_track_quat('-Z','Y').to_euler()
if level==5:
    scene.render.resolution_y=640
    cam.data.ortho_scale=15.95
    cam.location=(2,-23,6)
    cam.rotation_euler=(Vector((0,0,1.58))-cam.location).to_track_quat('-Z','Y').to_euler()
if level==6:
    scene.render.resolution_y=640
    cam.data.ortho_scale=17.9
    cam.location=(2,-25,6)
    cam.rotation_euler=(Vector((0,0,2.05))-cam.location).to_track_quat('-Z','Y').to_euler()
if level==7:
    scene.render.resolution_y=570
    cam.data.ortho_scale=15.9
    cam.location=(2,-24,5.7)
    cam.rotation_euler=(Vector((0,0,1.4))-cam.location).to_track_quat('-Z','Y').to_euler()
scene.render.filepath=str(root/f'{label}.png')
bpy.ops.render.render(write_still=True)
