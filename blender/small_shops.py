"""Small shops in studs. Run blender --background --factory-startup --python blender/small_shops.py.
Add a builder and palette set to SHOPS below. Front is -Y, Studio maps XYZ to -X,Z,Y.
"""
import bpy,bmesh,json,math,struct
import numpy as np
from mathutils import Vector
from itertools import product
from pathlib import Path
from collections import Counter
ROOT=Path(__file__).resolve().parent
OUT=ROOT/'export'
OUT.mkdir(exist_ok=True)
APARTMENT_DERIVATIVES=('Hotel','Hospital','School','Library','TownHouses','BrickApartments2','Hotel2')
TOY_FACE_SWATCHES={'toy_circle':3,'toy_square':6,'toy_star':1}

# Same welded boundary construction and manifest convention as city_blocks.py.
def mesh(key,vertices,faces,tiles):
    xyz=np.array(vertices,dtype=float)
    low=xyz.min(0); span=np.ptp(xyz,axis=0)
    coords=(xyz-low)/span
    m=bpy.data.meshes.new(key)
    m.from_pydata((xyz-low-span/2).tolist(),[],faces); m.update()
    m.materials.append(mat)
    uv=m.uv_layers.new()
    for p,t in zip(m.polygons,tiles):
        normal=np.array(p.normal)
        axis=np.argmax(abs(normal))
        u,v=[(1,2),(0,2),(0,1)][axis]
        if t in ('icing','pizza','bowling_ball','waffle'):u,v=0,2
        if t=='glass' and axis!=1: t=3
        if t in TOY_FACE_SWATCHES and normal[1]>-.5:t=TOY_FACE_SWATCHES[t]
        raised=t=='return'
        if raised:t='brick'
        if name=='TownHouses' and t==0:
            if key=='Door' and xyz[list(p.vertices),0].mean()>5:
                t=4
            elif key in ('Window','Lobby','SideA','BaseSideA','BaseBack') and normal[1]>.5:
                t=4
        a,b,w,h=regions[t]
        for li in p.loop_indices:
            co=coords[m.loops[li].vertex_index]
            s,r=co[u],co[v]
            if t in TOY_FACE_SWATCHES:
                x,_,z=xyz[m.loops[li].vertex_index]
                if t=='toy_star':s,r=.5+x/4.64,(z-4.35)/4.15
                else:s,r=(x-low[0])/5.20,z/4.15
            if t in ('washer_panel','washer_glass'):
                x,_,z=xyz[m.loops[li].vertex_index]
                s,r=.5+x/8.60,z/7.80
            if key in ('DonutLeft','SliceLeft') and t in ('icing','pizza'):s=1-s
            if key=='ConeLeft' and t=='waffle':s=1-s
            if t=='glass' and normal[1]>0: s=1-s
            if name in ('Warehouse','FireStation') and t==0:
                x,y,z=xyz[m.loops[li].vertex_index]
                if axis==0:
                    along=y if normal[0]>0 else 1-y
                    if key=='Gable':along=y+1
                else:
                    along=x+int(key=='Side')
                if key in ('Side','Back') and axis!=1:
                    # Sample the brick interior on the raised edges.
                    cx,cy,cz=xyz[list(p.vertices)].mean(0)
                    if cy<.2 or cy>.8:
                        along=cx+int(key=='Side')-.2*normal[0]
                        z=cz-.2*normal[2]
                s=along/16
                r=(z+12*int(key=='Gable'))/18
            if t=='brick':
                # UV distance in studs, including the one-stud side returns at the corners.
                x,y,z=xyz[m.loops[li].vertex_index]
                offset=1 if key in ('SideA','BaseSideA') else 0
                u0=(x+offset) if axis!=0 else (y if normal[0]>0 else 1-y)
                if raised:
                    # Use the parent brick's flat color on every exposed reveal.
                    cx,_,cz=np.mean(xyz[list(p.vertices)],axis=0)
                    u0=cx+offset
                    z=cz
                    if axis==0:u0-=normal[0]*.20
                    if axis==2:z-=normal[2]*.20
                s,r=u0/16,z/12
            uv.data[li].uv=((a+s*w)/1024,(b+r*h)/1024)
    bm=bmesh.new(); bm.from_mesh(m)
    if name in ('Warehouse','BrickApartments2','Hotel2','Library','Hospital','School','TownHouses') or name in NEW_VENUES:
        assert all(len(e.link_faces)==2 and e.calc_length()>1e-6 for e in bm.edges),key
        assert all(f.calc_area()>1e-9 for f in bm.faces),key
    assert all(e.is_manifold and e.is_contiguous for e in bm.edges),key
    assert all(v.is_manifold for v in bm.verts) and bm.calc_volume(signed=True)>0,key
    seen=set(); stack=[bm.verts[:][0]]
    while stack:
        v=stack.pop()
        if v not in seen:
            seen.add(v); stack.extend(e.other_vert(v) for e in v.link_edges)
    assert len(seen)==len(bm.verts), key
    bm.free()
    meshes[key]=m; sizes[key]=span.tolist()
    return key

def solid(key,boxes):
    """Extract only the outside boundary of a rectilinear solid. Weld all grid corners."""
    volumes[key]=[b[:6] for b in boxes]
    axes=[sorted({b[i] for b in boxes for i in (2*k,2*k+1)}) for k in range(3)]
    cells={}; points={}; faces=[]; tiles=[]
    for b in boxes:
        ranges=[range(a.index(b[2*k]),a.index(b[2*k+1])) for k,a in enumerate(axes)]
        for cell in product(*ranges):
            assert cell not in cells,(key,cell)
            cells[cell]=b[6]
    for cell,t in cells.items():
        for axis,sign in product(range(3),(-1,1)):
            other=list(cell); other[axis]+=sign
            if tuple(other) in cells: continue
            face=[]
            for u,v in [(0,0),(1,0),(1,1),(0,1)]:
                p=list(cell); p[axis]+=int(sign>0)
                p[(axis+1)%3]+=u; p[(axis+2)%3]+=v
                point=tuple(a[i] for a,i in zip(axes,p))
                face.append(points.setdefault(point,len(points)))
            faces.append(face if sign==1 else face[::-1]); tiles.append(t)
    return mesh(key,list(points),faces,tiles)

def box(key,t):
    return solid(key,[(0,1,0,1,0,1,t)])

def put(key,kind,center,size=None,turn=0,material='Concrete',parent=None,slide=0,decor=False):
    size=size or sizes[key]
    label=kind if parent else f'{kind}_{len(rows):03}'
    role='Decor' if decor else {'Window':'Panel','Lobby':'Panel','DoorL':'Panel','DoorR':'Panel','Door':'Panel','Barrier':'Panel'}.get(kind,kind)
    if parent: role='Panel'
    row=dict(name=label,mesh=key,kind=role,floor=level,center=center,size=size,turn=turn,material=material,parent=parent,slide=slide)
    rows.append(row)
    o=bpy.data.objects.new(label if not parent else parent+'_'+label,meshes[key])
    (ornaments if decor else folder).objects.link(o)
    assembled.append(o);o.location=center; o.scale=np.array(size)/sizes[key]; o.rotation_euler.z=turn*math.pi/2
    o['Floor']=level; o['Kind']=role; o['Material']=material
    if parent: o['Helper']=True; o['Wall']=parent; o['Slide']=slide
    return label

def export(suffix,selection=False):
    path=OUT/(name+suffix+'.glb')
    bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=selection,export_yup=True)
    raw=path.read_bytes()
    doc=json.loads(raw[20:20+struct.unpack_from('<I',raw,12)[0]])
    assert len(doc['images'])==1 and len(doc['materials'])==1
    if selection:
        assert len(doc['meshes'])==len(bpy.context.selected_objects)<=(17 if name in APARTMENT_DERIVATIVES else 16)
        if suffix=='Walls':assert {n['name'] for n in doc['nodes']}==set(RELIEF)

def validate():
    """Test actual solid cells, including apertures, in assembled coordinates."""
    def bounds(row):
        key=row['mesh']
        box=np.array([[-.5,.5]*3]).reshape(-1,3,2)
        if key in volumes:
            box=np.array(volumes[key],dtype=float).reshape(-1,3,2)
            box=(box-box[:,:,0].min(0)[None,:,None])/np.array(sizes[key])[None,:,None]-.5
        box*=np.array(row['size'])[None,:,None]
        for _ in range(row['turn']):
            box=np.stack([-box[:,1,::-1],box[:,0,:],box[:,2,:]],axis=1)
        return box+np.array(row['center'])[None,:,None]
    boxes=[bounds(r) for r in rows]
    # The two sloped surfaces coincide over the whole quadrant. Use their
    # shared pitch to check the interface before flattening it for box tests.
    if name=='Warehouse':
        for i,r in enumerate(rows):
            if r['mesh'] not in ('Gable','RoofSheet'):continue
            verts=np.array([v.co[:] for v in meshes[r['mesh']].vertices])
            x=verts[:,0]+abs(r['center'][0])
            z=verts[:,2]+r['center'][2]
            gap=z-(17.05-.305*x)
            if r['mesh']=='RoofSheet':
                assert min(gap)>-1e-5 and np.isclose(gap,0,atol=1e-5).sum()==len(z)//2
                boxes[i][:,2,0]=13
            else:
                assert max(gap)<1e-5 and np.isclose(gap,0,atol=1e-5).sum()==4
                boxes[i][:,2,1]=13
    low=np.array([b[:,:,0].min(0) for b in boxes])
    high=np.array([b[:,:,1].max(0) for b in boxes])
    graph=[set() for _ in rows]
    for i,A in enumerate(boxes):
        for j in np.where((np.minimum(high,high[i])-np.maximum(low,low[i])).min(axis=1)>=-1e-5)[0]:
            if j<=i: continue
            B=boxes[j]
            overlap=np.minimum(A[:,None,:,1],B[None,:,:,1])-np.maximum(A[:,None,:,0],B[None,:,:,0])
            assert not np.any(overlap.min(axis=2)>1e-5),(rows[i],rows[j])
            if np.any((overlap.min(axis=2)>-1e-5)&((overlap>1e-5).sum(axis=2)>=2)):
                graph[i].add(j); graph[j].add(i)
    if name=='Diner':
        for prefix in ('Canopy','BaseTrim'):
            corners=[i for i,r in enumerate(rows) if r['mesh'].startswith(prefix)]
            assert len(corners)==4
            for i in corners:
                walls=[j for j in graph[i] if rows[j]['kind']=='Panel' and not rows[j]['parent']]
                assert len(walls)>=2,rows[i]
    reached=set(np.where(low[:,2]<1e-5)[0])
    todo=list(reached)
    while todo:
        for j in graph[todo.pop()]-reached:
            todo.append(j); reached.add(j)
    assert len(reached)==len(rows),[rows[i]['name'] for i in range(len(rows)) if i not in reached][:10]
    if name in NEW_VENUES or name in APARTMENT_DERIVATIVES:
        for i,r in enumerate(rows):
            if r['kind']!='Decor':continue
            if r['mesh'] in ('Stairs','LowerLanding','UpperLanding'):continue
            supports=[rows[j] for j in graph[i]
                      if rows[j]['kind'] in ('Panel','Slab') and not rows[j]['parent']]
            assert len(supports)==1,(r['name'],[s['name'] for s in supports])
    def clear(lo,hi):
        for r,A in zip(rows,boxes):
            if r['parent']: continue
            d=np.minimum(A[:,:,1],hi)-np.maximum(A[:,:,0],lo)
            assert not (d.min(axis=1)>1e-5).any(),r

    if name=='BrickApartments' or name in APARTMENT_DERIVATIVES:return boxes,clear
    assert np.all(low[:,:2]>=-18.00001) and np.all(high[:,:2]<=18.00001)
    assert abs(low[:,2].min())<1e-5 and high[:,2].max()<=(21 if name in VENUES else 20 if name=='FireStation' else 18 if name in ('Diner','Warehouse') else 14)
    return boxes,clear

def check_store(decor_count=11):
    boxes,clear=validate()
    assert Counter(r['kind'] for r in rows if not r['parent'])==dict(Column=4,Slab=4,Panel=9,Decor=decor_count)
    clear([-3.75,-18,0],[3.75,14,9.25])
    assert len({tuple(r['center']) for r in rows if r['kind']=='Column'})==4
    for r,A in zip(rows,boxes):
        assert r['floor']==1
        if r['kind']=='Column':
            assert r['size']==(2.4,2.4,11) and list(map(abs,r['center']))==[12,12,5.5]
        if r['kind']=='Slab':
            assert r['size']==(14,14,1) and list(map(abs,r['center']))==[7,7,11.5]
        if r['kind']=='Panel' and not r['parent']:
            assert r['size'][1:]==(1,12) and np.max(abs(A[:,:2,:]))==15
        if r['slide']:
            assert abs(r['slide'])==3.75 and r['slide']*r['center'][0]<0
            check_slide_sweep(r,A,boxes)
            assert abs(r['center'][0]-r['slide'])-r['size'][0]/2>=3.75
    print('Checked 30 x 30 shell, supported parts, 7.5 x 9.25 clear entry and door sweep',flush=True)


def check_slide_sweep(row,bounds,boxes):
    # Studio +X is Blender -X. Check the full swept volume against stationary geometry.
    swept=bounds.copy()
    swept[:,0,0]-=max(0,row['slide'])
    swept[:,0,1]-=min(0,row['slide'])
    for other,stationary in zip(rows,boxes):
        if other['slide']:continue
        overlap=np.minimum(swept[:,None,:,1],stationary[None,:,:,1])-np.maximum(swept[:,None,:,0],stationary[None,:,:,0])
        assert not (overlap.min(2)>1e-5).any(),other


def atlas(variants):
    images=[];first=None
    for suffix,colors in variants:
        a=np.ones((1024,1024,4),np.float32)
        for i,c in enumerate(colors):
            x=i%4*256;y=i//4*128
            a[y:y+128,x:x+256,:3]=[int(c[j:j+2],16)/255 for j in (0,2,4)]
            regions[i]=(x+8,y+8,240,112)
        y,x=np.mgrid[0:768,0:1024]
        glow=(((x-y*1.13)>35)&((x-y*1.13)<220))|(((x-y*1.13)>530)&((x-y*1.13)<590))
        t=.12+.83*(1-y/768)+.06*np.cos(x/230)
        a[256:,:,:3]=np.array([.055,.31,.50])+t[:,:,None]*[.11,.38,.39]+glow[:,:,None]*[.12,.09,.06]
        a[256:,:,3]=np.where(glow,.84,.68)
        regions['glass']=(8,264,1008,752)
        if name in ('BrickApartments','Warehouse','FireStation') or name in APARTMENT_DERIVATIVES:
            # One texel scale for every facade. Three complete running-bond pairs per floor.
            warehouse_sheet=name in ('Warehouse','FireStation')
            height,width,scale=(576,640,30) if warehouse_sheet else (480,672,36)
            yy,xx=np.mgrid[:height,:width]
            u=(xx-16+.5)/scale;v=(yy-16+.5)/scale
            # The same deterministic bond is used for all three palettes. At
            # half-brick joins the cells at either side of a panel share a shade.
            course=np.floor(v/2).astype(int)
            along=u+2.5*(course%2)
            column=np.floor(along/5).astype(int)
            joint=(np.minimum(along%5,5-along%5)<.1)|(np.minimum(v%2,2-v%2)<.1)
            rng=np.random.default_rng(102)
            shades=rng.permutation(np.tile([.952,.984,1.016,1.048],6)).reshape(6,4)
            shades[1::2,2:]=shades[1::2,:1]
            brightness=shades[course%6,column%4]
            base=np.array([int(colors[0][i:i+2],16)/255 for i in (0,2,4)])
            mortar=base*.42+np.array([.96,.90,.81])*.58
            if name in ('Hotel','Hospital','Library'):
                # Light dressed masonry on the apartment shell's original UV layout.
                mortar=base*{'Hotel':.83,'Hospital':.93,'Library':.88}[name]
                brightness=.8+.2*brightness
            a[256:256+height,:width,:3]=np.where(joint[:,:,None],mortar,brightness[:,:,None]*base)
            a[256:256+height,:width,3]=1
        if name=='BrickApartments' or name in APARTMENT_DERIVATIVES:
            regions['brick']=(16,272,576,432)
            sy,sx=np.mgrid[:288,:1024]
            band=((sx-2.4*sy)%960<165)
            a[736:,:,:3]=np.array([.05,.43,.68])+(1-sy/288)[:,:,None]*[.11,.25,.22]+band[:,:,None]*[.115,.09,.07]
            a[736:,:,3]=np.where(band,.84,.71)
            regions['glass']=(8,752,1008,264)
        if name in ('Warehouse','FireStation'):
            regions[0]=(16,272,480,540)
            regions['glass']=(656,272,352,736)
        if name=='Bank':
            # Fine courses of dressed stone in the wall swatch.
            for v in (34,62,90):
                a[v:v+2,:256,:3]*=.84
                a[v+2,:256,:3]=np.minimum(1,a[v+2,:256,:3]*1.09)
        if name=='CornerStore2':
            # Broad horizontal siding courses, with the same swatch on each wall.
            for v in (28,48,68,88,108):
                a[v:v+2,:256,:3]*=.85
        if name=='School':
            # The dial is baked onto the front of the clock tower.
            regions['clock']=(520,136,222,112)
            regions[6]=(750,136,10,112)
            sy,sx=np.mgrid[0:112,0:222]
            x=((sx+.5)/222-.5)*5.4/1.38
            height=(sy+.5)/112*6.4
            z=(height-2.95)/1.38
            radius=np.hypot(x,z)
            face=a[136:248,520:742,:3]
            face[:]=a[32,380,:3]
            dark=a[164,33,:3]
            face[(height>=4.56)|(height<=.55)|(radius<=1)]=dark
            face[radius<=.89]=[1,.97,.87]
            marks=(radius>.67)&(radius<.79)&((abs(x)<.064)|(abs(z)<.064))
            for end_x,end_z in [(-.43,.30),(.37,.52)]:
                fraction=np.clip((x*end_x+z*end_z)/(end_x**2+end_z**2),0,1)
                marks|=np.hypot(x-end_x*fraction,z-end_z*fraction)<.062
            face[marks]=dark
        if name=='Library':
            # Reserve the plain swatch for the sign face and paint the reverse as a book spine.
            regions['book_spine']=(264,136,222,112)
            regions[5]=(494,136,10,112)
            spine=a[136:248,264:486,:3]
            spine[:, :13]*=.82
            spine[:, -13:]*=.82
            for start,width in ((14,5),(24,2),(88,2),(95,5)):
                spine[start:start+width,15:-15]=[.88,.73,.43]
        if name=='DonutShop':
            # Bake the sprinkles into the front icing so neither half sheds tiny loose parts.
            regions['icing']=(8,136,222,112)
            regions[4]=(238,136,10,112)
            sy,sx=np.mgrid[0:112,0:222]
            for x,y,angle,color in [(.17,.85,.65,'FFF3CB'),(.44,.82,-.6,'80D5CD'),
                                    (.76,.68,.85,'FFF3CB'),(.82,.47,-.6,'F8BE68'),
                                    (.72,.29,.55,'9D568B'),(.45,.15,-.7,'80D5CD'),
                                    (.18,.13,.35,'FFF3CB')]:
                dx=(sx-x*222)/222
                dy=(sy-y*112)/112
                along=dx*math.cos(angle)+dy*math.sin(angle)
                across=-dx*math.sin(angle)+dy*math.cos(angle)
                sprinkle=np.hypot(along-np.clip(along,-.045,.045),across)<.019
                a[136:248,8:230,:3][sprinkle]=[int(color[j:j+2],16)/255 for j in (0,2,4)]
        if name=='BurgerPlace':
            regions['burger_check']=(8,136,222,112)
            regions[4]=(238,136,10,112)
            y,x=np.mgrid[0:112,0:222]
            light=((x*8//222+y*2//112)%2)==0
            a[136:248,8:230,:3][light]=[1,.93,.77]
        if name=='IceCreamShop':
            regions['waffle']=(776,8,222,112)
            regions[3]=(1006,8,10,112)
            y,x=np.mgrid[0:112,0:222]
            sx=(x+.5)/222*4
            sy=(y+.5)/112*10
            rising=np.minimum((sx+sy)%1,1-(sx+sy)%1)
            falling=np.minimum((sx-sy)%1,1-(sx-sy)%1)
            groove=(rising<.064)|(falling<.064)
            a[8:120,776:998,:3][groove]*=.77
        if name=='ToyStore':
            y,x=np.mgrid[0:112,0:222]
            x=(x+.5)/222*2-1
            y=(y+.5)/112*2-1
            star=np.zeros(x.shape,dtype=bool)
            points=[(r*math.cos(angle),r*math.sin(angle))
                    for i in range(10)
                    for angle,r in [(math.pi/2+i*math.pi/5,.66 if i%2==0 else .30)]]
            for (ax,ay),(bx,by) in zip(points,points[1:]+points[:1]):
                if abs(by-ay)>1e-7:
                    star^=((ay>y)!=(by>y))&(x<(bx-ax)*(y-ay)/(by-ay)+ax)
            silhouettes={'toy_circle':np.hypot(x,y)<.52,
                         'toy_square':(abs(x)<.47)&(abs(y)<.47),'toy_star':star}
            for key,tile in TOY_FACE_SWATCHES.items():
                u=tile%4*256
                v=tile//4*128
                regions[key]=(u+8,v+8,222,112)
                regions[tile]=(u+238,v+8,10,112)
                face=a[v+8:v+120,u+8:u+230,:3]
                border=(abs(x)>.84)|(abs(y)>.84)
                face[border]*=.78
                face[silhouettes[key]]=[1,.96,.85]
        if name=='Laundromat':
            # Large ceramic courses on the storefront, plus the washer's two face swatches.
            a[8:43,:256,:3]=.68*a[8:43,:256,:3]+.32*np.array([.97,.98,.95])
            for start in (8,25):
                a[start:start+2,:256,:3]*=.82
                for column in range(32 if start==25 else 56,256,56):
                    a[start+2:start+17,column:column+2,:3]*=.82
            a[42:44,:256,:3]*=.78
            regions['washer_panel']=(264,8,222,112)
            regions[1]=(494,8,10,112)
            regions['washer_glass']=(776,8,222,112)
            regions[3]=(1006,8,10,112)
            y,x=np.mgrid[0:112,0:222]
            x=((x+.5)/222-.5)*8.60
            z=(y+.5)/112*7.80
            controls=a[8:120,264:486,:3]
            controls[(abs(x+1.9)<.77)&(abs(z-6.93)<.22)]=[.27,.48,.56]
            for center in (1.50,2.37):
                controls[np.hypot(x-center,z-6.93)<.19]=[.43,.56,.63]
            glass_face=a[8:120,776:998,:3]
            glass_face[:]=[.12,.38,.57]
            glass_face[abs(x-.82*(z-3.5)-.45)<.35]=[.37,.67,.81]
        if name=='PizzaPlace':
            regions['pizza']=(520,136,222,112)
            regions[6]=(750,136,10,112)
            sy,sx=np.mgrid[0:112,0:222]
            px=(sx+.5)/222
            pz=(sy+.5)/112
            face=a[136:248,520:742,:3]
            face[:]=[1,.77,.29]
            crust=(pz>.91-.12*px)|(px>1.055*pz+.075)|(pz<.045)
            face[crust]=[.79,.39,.14]
            for x,z in [(.24,.30),(.37,.55),(.68,.74),(.15,.79)]:
                topping=((px-x)*4.6)**2+((pz-z)*8.8)**2<.51**2
                face[topping & ~crust]=[.76,.15,.12]
        if name=='BowlingAlley':
            regions['bowling_ball']=(520,8,222,112)
            regions[2]=(750,8,10,112)
            sy,sx=np.mgrid[0:112,0:222]
            for x,z in [(.40,.68),(.61,.68),(.51,.51)]:
                hole=((sx/222-x)*5.9)**2+((sy/112-z)*5.77)**2<.29**2
                a[8:120,520:742,:3][hole]=[.045,.034,.11]
        if first is None:first=a.copy()
        else:
            diff=(a!=first).any(2)
            if name in ('Warehouse','FireStation'):diff[256:832,:640]=False
            if name=='BrickApartments' or name in APARTMENT_DERIVATIVES:
                diff[256:736,:672]=False
                diff[:128,:256]=False
                if name=='BrickApartments':assert not diff.any()
            if name=='CarWash':diff[128:256,512:768]=False  # Roof car paint swatch.
            assert not diff[256:].any() and not diff[:128,256:].any() and not diff[128:256,512:].any()
        im=bpy.data.images.new(name+suffix,width=1024,height=1024,alpha=True)
        # Fracture faces sample UV corners. Keep the final fill inside the 8 px gutter.
        for y,x in product((0,1018),repeat=2):
            a[y:y+6,x:x+6]=(142/255,138/255,132/255,1)
        im.pixels.foreach_set(a.ravel());im.update()
        im.filepath_raw=str(OUT/(name+suffix+'.png'));im.file_format='PNG';im.save();im.pack()
        if name in VENUES or name in ('Diner','Warehouse','FireStation') or name in APARTMENT_DERIVATIVES:im.use_fake_user=True
        images.append(im)
    m=bpy.data.materials.new(name);m.use_nodes=True
    tree=m.node_tree;tex=tree.nodes.new('ShaderNodeTexImage');tex.image=images[0]
    bs=tree.nodes.get('Principled BSDF');bs.inputs['Roughness'].default_value=.68
    tree.links.new(tex.outputs[0],bs.inputs['Base Color']);tree.links.new(tex.outputs[1],bs.inputs['Alpha'])
    m.surface_render_method='BLENDED';m.use_backface_culling=True
    return m

def stripe(key,tile):
    # The sloping cover and curved valance share a single boundary.
    verts=[];faces=[];n=12
    for i in range(n+1):
        x=-2+4*i/n
        bottom=10.28-.82*math.sin(math.pi*i/n)**.53
        verts.extend([(x,-15,11.82),(x,-18,10.84),(x,-18,bottom),(x,-15,bottom)])
    for i in range(n):
        for j in range(4):
            a=4*i+j;b=4*i+(j+1)%4
            faces.append([a,b,b+4,a+4])
    faces.extend([[3,2,1,0],[4*n+j for j in range(4)]])
    # Check winding for the end caps in the YZ plane.
    mesh(key,verts,faces,[tile]*len(faces))

def store_door_meshes(warehouse_entry=False):
    def cell(a,b,c,d,t):return (a,b,0,1,c,d,t)
    door=[cell(0,10,9.75,12,0),cell(.75,9.25,9.25,9.75,2)]
    for a,b,c,d in [(0,.75,.75,1.25),(9.25,10,8.75,9.25)]:
        door.extend([cell(a,b,0,1,1),cell(a,b,1,9.75,0),cell(c,d,0,9.25,2)])
    if warehouse_entry:
        door[0]=cell(0,10,9.75,9.8,0)
        door.extend(warehouse_windows([2.45,7.55]))
        # Snap 2.45 - 1.7 to the jamb at .75 before grid subdivision.
        # Otherwise the tiny intervening faces collapse in float32 GLB data.
        door=[tuple(round(v,6) for v in cell) for cell in door]
    solid('Door',door)
    for key,a in [('DoorFrame',3.45),('RightFrame',0)]:
        solid(key,[(0,3.75,0,.2,0,.34,2),(0,3.75,0,.2,8.91,9.25,2),
             (0,.3,0,.2,.34,8.91,2),(3.45,3.75,0,.2,.34,8.91,2),(a,a+.3,-.17,0,3.75,5,1)])


def corner_store():
    box('Column',6);box('Slab',7);box('Rim',1);box('Pane','glass')
    solid('Plain',[(0,1,0,1,0,1,1),(0,1,0,1,1,12,0)])
    def cell(a,b,c,d,t):return (a,b,0,1,c,d,t)
    solid('Window',[cell(0,10,0,1,1),cell(0,10,1,2.15,0),cell(0,10,9.25,12,0),
        cell(0,.55,2.15,9.25,0),cell(9.45,10,2.15,9.25,0),
        cell(.55,9.45,2.15,2.6,2),cell(.55,9.45,8.8,9.25,2),
        cell(.55,1,2.6,8.8,2),cell(9,9.45,2.6,8.8,2)])
    store_door_meshes()
    stripe('Stripe',4);stripe('Cream',5)
    for x,y in product((-12,12),repeat=2):
        put('Column','Column',(x,y,5.5),(2.4,2.4,11))
    for x,y in product((-7,7),repeat=2):
        put('Slab','Slab',(x,y,11.5),(14,14,1))
    for s in (-1,1):
        w=put('Window','Window',(10*s,-14.5,6),(10,1,12))
        put('Pane','Pane',(10*s,-14.69,5.7),(8,.08,6.2),material='Glass',parent=w)
        put('Plain','Panel',(7.5*s,14.5,6),(15,1,12),2)
        for y in (-7,7):put('Plain','Panel',(14.5*s,y,6),(14,1,12),1 if s>0 else 3)
    w=put('Door','Door',(0,-14.5,6),(10,1,12))
    for s in (-1,1):
        put('DoorFrame' if s<0 else 'RightFrame','DoorFrame',(s*1.875,-15.185,4.625),material='Metal',parent=w,slide=-s*3.75)
        put('Pane','DoorGlass',(s*1.875,-15.10,4.625),(3.15,.08,8.57),material='Glass',parent=w,slide=-s*3.75)
        put('Rim','Rim',(0,s*14.5,12.68),(30.6,1.6,1.36),decor=True)
        put('Rim','Rim',(s*14.5,0,12.68),(27.4,1.6,1.36),1,decor=True)
    for j in range(7):
        put('Stripe' if j%2==0 else 'Cream','Awning',((j-3)*4,-16.5,10.64),decor=True)
    check_store()


def palette(wall,stripe):
    return [wall,'798291','485365','26445C',stripe,'FFF0D2','9D9D98','5C636F']

SHOPS={'CornerStore':(corner_store,[('',palette('FFB234','D83130')),
    ('Teal',palette('15A19B','F07D29')),('Brick',palette('B85039','298754'))])}

def diner_rim(key, inner, radius, profile, quadrant=0):
    """Sweep one corner. Front trim ends at the original sliding-door clearance."""
    cut=math.atan2(15,7.5)
    start=quadrant*math.pi/2
    angles=[start+i*math.pi/24 for i in range(13)]
    if quadrant==2:
        angles=[a for a in angles if a<math.pi+cut]+[math.pi+cut]
    elif quadrant==3:
        angles=[2*math.pi-cut]+[a for a in angles if a>2*math.pi-cut]
    verts=[]
    for a in angles:
        x,y=math.cos(a),math.sin(a)
        for half,z,tile in profile:
            if half==inner:
                scale=inner/max(abs(x),abs(y))
            else:
                # Intersect the radial line with a rounded square.
                lo,hi=0,half*math.sqrt(2)
                for _ in range(40):
                    mid=(lo+hi)/2
                    dx=max(0,abs(x)*mid-(half-radius))
                    dy=max(0,abs(y)*mid-(half-radius))
                    if dx*dx+dy*dy>radius*radius:hi=mid
                    else:lo=mid
                scale=lo
            verts.append((x*scale,y*scale,z))
    n=len(profile)
    faces=[];tiles=[]
    for i in range(len(angles)-1):
        nxt=i+1
        for k,(_,_,tile) in enumerate(profile):
            j=(k+1)%n
            faces.append((i*n+k,nxt*n+k,nxt*n+j,i*n+j))
            tiles.append(tile)
    faces.extend([tuple(range(n)),tuple(range(len(verts)-n,len(verts)))[::-1]])
    tiles.extend([profile[1][2]]*2)
    mesh(key,verts,faces,tiles)
    # Bound each leg separately for the support and clearance checks.
    low=np.min(verts,axis=0)
    high=np.max(verts,axis=0)
    x0,y0,z0=low
    x1,y1,z1=high
    side=(-abs(x0),-inner) if quadrant==2 else (inner,x1)
    end=(y0,-inner) if quadrant in (2,3) else (inner,y1)
    volumes[key]=[(*side,y0,y1,z0,z1),(x0,x1,*end,z0,z1)]
    return tuple((low+high)/2)


def diner_sign():
    # The blank plaque in the reference has rounded corners and a small bevel.
    verts=[]
    for y,inset in [(-.46,.12),(-.34,0),(.34,0),(.46,.12)]:
        for k in range(4):
            a=k*math.pi/2
            cx=math.copysign(7.2,math.cos(a+math.pi/4))
            cz=math.copysign(1.28,math.sin(a+math.pi/4))
            for i in range(5):
                theta=a+i*math.pi/8
                r=.52-inset
                verts.append((cx+r*math.cos(theta),y,cz+r*math.sin(theta)))
    faces=[tuple(range(20)),tuple(range(60,80))[::-1]]
    for row in range(3):
        for i in range(20):
            j=(i+1)%20
            faces.append((20*row+j,20*row+i,20*(row+1)+i,20*(row+1)+j))
    mesh('Sign',verts,faces,[5]*len(faces))


def diner():
    box('Column',6);box('Slab',7);box('Pane','glass');box('SignPost',2)
    store_door_meshes()
    solid('Plain',[(0,1,0,1,0,1,1),(0,1,0,1,1,12,0)])
    def cell(a,b,c,d,t):return (a,b,0,1,c,d,t)
    solid('Window',[cell(0,10,0,1,1),cell(0,10,1,2.55,0),
        cell(0,10,2.55,2.84,2),cell(0,10,9.05,9.25,2),cell(0,10,9.25,12,0),
        cell(0,.32,2.84,9.05,2),cell(9.68,10,2.84,9.05,2)])
    diner_rim('Canopy',13.55,3.05,[(13.55,0,0),(16.12,0,0),(16.38,.2,0),
        (16.38,.48,4),(16.38,1.39,0),(16.38,1.79,0),(16.1,2,0),(13.55,2,0)])
    trim_profile=[(15,0,0),(15.54,0,1),(15.68,.13,1),
        (15.68,.74,1),(15.53,.91,1),(15,.91,1)]
    diner_rim('BaseTrim',15,1.28,trim_profile)
    left=diner_rim('BaseTrimLeft',15,1.28,trim_profile,2)
    right=diner_rim('BaseTrimRight',15,1.28,trim_profile,3)
    diner_sign()
    for x,y in product((-12,12),repeat=2):
        put('Column','Column',(x,y,5.5),(2.4,2.4,11))
    for x,y in product((-7,7),repeat=2):
        put('Slab','Slab',(x,y,11.5),(14,14,1))
    for s in (-1,1):
        x=10*s
        w=put('Window','Window',(x,-14.5,6),(10,1,12))
        put('Pane','Pane',(x,-14.85,5.945),(9.36,.12,6.21),material='Glass',parent=w)
        put('Plain','Panel',(7.5*s,14.5,6),(15,1,12),2)
        turn=1 if s>0 else 3
        w=put('Window','Window',(14.5*s,-7,6),(14,1,12),turn)
        put('Pane','Pane',(14.85*s,-7,5.945),(13.104,.12,6.21),turn,material='Glass',parent=w)
        put('Plain','Panel',(14.5*s,7,6),(14,1,12),turn)
    w=put('Door','Door',(0,-14.5,6),(10,1,12))
    for s in (-1,1):
        put('DoorFrame' if s<0 else 'RightFrame','DoorFrame',(s*1.875,-15.185,4.625),material='Metal',parent=w,slide=-s*3.75)
        put('Pane','DoorGlass',(s*1.875,-15.10,4.625),(3.15,.08,8.57),material='Glass',parent=w,slide=-s*3.75)
        put('SignPost','SignPost',(s*5.05,-5.2,13.1),(1.12,.72,2.2),material='Metal',decor=True)
    for turn,(sx,sy) in enumerate(((1,1),(-1,1),(-1,-1),(1,-1))):
        put('Canopy','Canopy',(sx*8.19,sy*8.19,13),turn=turn,decor=True)
        if sy>0:
            put('BaseTrim','BaseTrim',(sx*7.84,7.84,.455),turn=turn,decor=True)
    put('BaseTrimLeft','BaseTrim',left,decor=True)
    put('BaseTrimRight','BaseTrim',right,decor=True)
    put('Sign','Sign',(0,-5.2,16),material='Metal',decor=True)
    check_store(decor_count=11)
    panels=[r for r in rows if r['kind']=='Panel' and not r['parent']]
    assert {(r['center'],r['size'][0]) for r in panels}==(
        {((x,-14.5,6),10) for x in (-10,0,10)} |
        {((x,14.5,6),15) for x in (-7.5,7.5)} |
        {((x,y,6),14) for x,y in product((-14.5,14.5),(-7,7))})
    assert sum(r['name']=='Pane' for r in rows)==4
    assert sum(r['name']=='DoorGlass' for r in rows)==2


def diner_palette(wall,accent,sign):
    return [wall,'626975','3F4C5C','26445C',accent,sign,'9D9D98','686F78']


SHOPS['Diner']=(diner,[('',diner_palette('FFE5BC','00999F','00A2A7')),
    ('Teal',diner_palette('8FD1C6','246F78','287D82')),
    ('Yellow',diner_palette('FFD879','C65436','D4683E'))])


def warehouse_roof():
    # Half-gable and standing-seam sheet share the same pitch.
    def pitch(x):
        return 5.05-.305*x

    def sweep(key,width,stations):
        verts=[];faces=[];tiles=[]
        for y,rise in stations:
            for x in (0,width):
                z=pitch(x)
                bottom=0 if key=='Gable' else z
                top=z if key=='Gable' else z+.68+rise
                verts.extend([(x,y,bottom),(x,y,top)])
        ring=[0,1,3,2]
        for i in range(len(stations)-1):
            for j,a in enumerate(ring):
                b=ring[(j+1)%4]
                faces.append([4*i+a,4*i+b,4*i+b+4,4*i+a+4])
                tiles.append(0 if key=='Gable' else 7 if j==1 and stations[i][1]==0 else 1)
        end=len(verts)-4
        faces.extend([ring[::-1],[end+a for a in ring]])
        tiles.extend([0 if key=='Gable' else 2]*2)
        mesh(key,verts,faces,tiles)
    sweep('Gable',15,[(0,0),(15,0)])
    stations=[(0,0)]
    for y in range(1,16,2):
        stations.extend([(y-.18,0),(y-.09,.17),(y+.09,.17),(y+.18,0)])
    sweep('RoofSheet',16,stations+[(16,0)])


def warehouse():
    box('Column',6); box('Slab',7); box('Pane','glass')
    store_door_meshes(warehouse_entry=True)
    warehouse_roof()
    solid('Belt',[(0,15,15,15.36,0,.5,1),(15,15.36,0,15.36,0,.5,1)])
    for key,width in [('Back',15),('Side',14)]:
        side=key=='Side'
        depth=.8 if side else 1
        # Keep the belt bearing flush. Side panels use opposite faces in
        # successive bays, so the 14-stud span continues the running bond.
        cells=[(0,width,0,1,0,.9,1),(0,width,.2,depth,.9,9.3,0),
               (0,width,0,1,9.3,9.8,0),(0,width,.2,depth,9.8,12,0)]
        for x,course in [(2.5,1),(5,2),(7.5,3),(5,5)]:
            left=x+.1-int(side)
            bottom=2*course+.1
            for low,high in ([(0,.2),(.8,1)] if side else [(0,.2)]):
                cells.append((left,left+4.8,low,high,bottom,bottom+1.8,0))
        solid(key,cells)

    bay=[(0,10,0,1,8.95,9.8,0),(0,10,0,1,8.45,8.95,2)]
    for a,b in [(0,.55),(9.45,10)]:
        bay.extend([(a,b,0,1,0,.9,1),(a,b,0,1,.9,8.45,0)])
    for a,b in [(.55,1.02),(8.98,9.45)]:
        bay.append((a,b,0,1,0,8.45,2))
    # Recess each shutter seam into the panel, keeping the inside face flat.
    for i in range(9):
        z=8.45*i/9
        bay.extend([(1.02,8.98,.24,1,z,z+.075,3),
                    (1.02,8.98,.14,1,z+.075,8.45*(i+1)/9,4)])
    solid('Loading',bay+warehouse_windows([5]))
    for x,y in product((-12,12),repeat=2):
        put('Column','Column',(x,y,5.5),(2.4,2.4,11))
    for x,y in product((-7,7),repeat=2):
        put('Slab','Slab',(x,y,11.5),(14,14,1))
    for s in (-1,1):
        put('Back','Panel',(7.5*s,14.5,6),(15,1,12),2)
        for y in (-7,7):
            put('Side','Panel',(14.5*s,y,6),(14,1,12),1 if y<0 else 3)
    for x in (-10,0,10):
        key='Loading' if x else 'Door'
        wall=put(key,'Panel' if x else 'Door',(x,-14.5,6),(10,1,12))
        for center in ([x] if x else [-2.55,2.55]):
            put('Pane','Pane',(center,-14.8,10.88),(2.8,.1,1.38),material='Glass',parent=wall)
        if x==0:
            for s in (-1,1):
                put('DoorFrame' if s<0 else 'RightFrame','DoorFrame',(s*1.875,-15.185,4.625),material='Metal',parent=wall,slide=-s*3.75)
                put('Pane','DoorGlass',(s*1.875,-15.1,4.625),(3.15,.08,8.57),material='Glass',parent=wall,slide=-s*3.75)
    for turn,(sx,sy) in enumerate(((1,1),(-1,1),(-1,-1),(1,-1))):
        put('Belt','Trim',(sx*7.68,sy*7.68,9.55),turn=turn,decor=True)
        rot=0 if sx>0 else 2
        put('Gable','Gable',(sx*7.5,sy*7.5,14.525),turn=rot,decor=True)
        put('RoofSheet','RoofSheet',(sx*8,sy*8,15.035),turn=rot,material='Metal',decor=True)
    check_store(decor_count=12)
    assert Counter(r['mesh'] for r in rows if r['kind']=='Decor')==dict(Belt=4,Gable=4,RoofSheet=4)
    assert sum(r['name']=='Pane' for r in rows)==4


def warehouse_windows(centers):
    cells=[]
    left=0
    for c in centers:
        cells.extend([(left,c-1.7,0,1,9.8,12,0),
                      (c-1.7,c+1.7,0,1,9.8,10.19,1),
                      (c-1.7,c+1.7,0,1,11.57,11.88,1),
                      (c-1.7,c+1.7,0,1,11.88,12,0),
                      (c-1.7,c-1.4,0,1,10.19,11.57,2),
                      (c+1.4,c+1.7,0,1,10.19,11.57,2)])
        left=c+1.7
    return cells+[(left,10,0,1,9.8,12,0)]


SHOPS['Warehouse']=(warehouse,[(suffix,[wall,'777B84','505562','282D37','434955','BCC1C7','999A99','646E80'])
    for suffix,wall in [('', 'C56944'),('Green','59816A'),('Red','AB4338')]])


def station_bell():
    """Turn a flared brass bell and its hanging lug as one sealed piece."""
    profile=[(.23,0),(.34,.14),(.34,.42),(1.48,.42),(1.48,.66),
             (1.28,.78),(1.02,1.38),(.94,2.12),(.75,2.48),(.3,2.7),(.3,3)]
    count=20
    verts=[(radius*math.cos(i*math.tau/count),radius*math.sin(i*math.tau/count),z)
           for radius,z in profile for i in range(count)]
    faces=[list(reversed(range(count)))]
    for row in range(len(profile)-1):
        for i in range(count):
            a=row*count+i
            b=row*count+(i+1)%count
            faces.append([a,b,b+count,a+count])
    faces.append(list(range(len(verts)-count,len(verts))))
    mesh('Bell',verts,faces,[5]*len(faces))


def fire_station():
    box('Column',6)
    box('Slab',7)
    box('Pane','glass')
    store_door_meshes()
    # Recess the masonry within each panel. Keep both bearing strips flush.
    for key,width in [('Side',14),('Back',15)]:
        side=key=='Side'
        cells=[(0,width,0,1,0,1.25,0),(0,width,.2,.8 if side else 1,1.25,12,0)]
        # Opposite side-wall turns expose both faces of the shared panel.
        for x,course in [(2.5,1),(5,2),(7.5,3),(5,4)]:
            left=x+.1-int(side)
            bottom=2*course+.1
            for low,high in ([(0,.2),(.8,1)] if side else [(0,.2)]):
                cells.append((left,round(left+4.8,3),low,high,bottom,bottom+1.8,0))
        solid(key,cells)
    # Nine solid steel slats with inset dark joints.
    bay=[(0,1,0,1,0,9,0),(9,10,0,1,0,9,0),(0,10,0,1,9,12,0)]
    for i in range(9):
        bay.extend([(1,9,.24,1,i,i+.075,2),(1,9,.14,1,i+.075,i+1,7)])
    solid('Bay',bay)
    # The lintel seats against the facade above the sliding door tracks.
    solid('BayTrim',[(0,.48,0,.26,0,9,1),(8.52,9,0,.26,0,9,1),
                     (0,9,0,.26,9,9.68,1),(0,9,.26,.7,9.26,9.68,1)])
    solid('Rim',[(0,15.4,14,15.4,0,1.25,1),(14,15.4,0,14,0,1.25,1)])
    box('Sign',1)
    box('BellFrame',4)
    solid('Base',[(0,1,0,.32,0,.68,7),(0,1,0,.32,.68,1.1,1)])
    station_bell()
    for x,y in product((-12,12),repeat=2):
        put('Column','Column',(x,y,5.5),(2.4,2.4,11))
    for x,y in product((-7,7),repeat=2):
        put('Slab','Slab',(x,y,11.5),(14,14,1))
    for s in (-1,1):
        put('Back','Panel',(7.5*s,14.5,6),(15,1,12),2)
        put('Base','Trim',(7.5*s,15.16,.55),(15,.32,1.1),decor=True)
        for y in (-7,7):
            put('Side','Panel',(14.5*s,y,6),(14,1,12),1 if y<0 else 3)
            put('Base','Trim',(15.16*s,y,.55),(14,.32,1.1),1,decor=True)
        put('Bay','Panel',(10*s,-14.5,6),(10,1,12))
        put('BayTrim','Trim',(10*s,-15.35,4.84),decor=True)
    door=put('Door','Door',(0,-14.5,6),(10,1,12))
    for s in (-1,1):
        put('DoorFrame' if s<0 else 'RightFrame','DoorFrame',(s*1.875,-15.185,4.625),material='Metal',parent=door,slide=-s*3.75)
        put('Pane','DoorGlass',(s*1.875,-15.10,4.625),(3.15,.08,8.57),material='Glass',parent=door,slide=-s*3.75)
    for turn,(sx,sy) in enumerate(((1,1),(-1,1),(-1,-1),(1,-1))):
        put('Rim','Rim',(sx*7.7,sy*7.7,12.625),turn=turn,decor=True)
    put('Sign','Sign',(0,-15.24,10.82),(10.8,.48,2.04),decor=True)
    for s in (-1,1):
        put('BellFrame','BellPost',(4.1*s,0,14.95),(1.55,1.9,5.9),decor=True)
    put('BellFrame','Cap',(0,0,18.55),(10.8,2.4,1.3),decor=True)
    put('Bell','Bell',(0,0,15.45),(4.8,4.8,4.9),material='Metal',decor=True)
    check_store(decor_count=17)


SHOPS['FireStation']=(fire_station,[
    (suffix,[brick,'F5F1EC','393A43','23303B',paint,'FFC033','969497','686871'])
    for suffix,brick,paint in [('', 'BE3638','AE242E'),('Tan','CE8752','982434'),('Slate','687788','DE3425')]])


# Single-storey shops use the Diner's wall grid and sliding helpers.
NEW_VENUES=('PoliceStation','DonutShop','PizzaPlace','BowlingAlley','CornerStore2','GasStation','BurgerPlace','IceCreamShop','PetStore','ToyStore','Gym','Laundromat','CarWash')
VENUES=('Bank','MovieTheater','Arcade')+NEW_VENUES

def half_rim(side,half,top):
    put('Rim','Rim',(half*7,side*13.35,top+.7),(14,1.3,1.4),decor=True)
    put('Rim','Rim',(side*13.35,half*6.35,top+.7),(12.7,1.3,1.4),1,decor=True)


def venue_shell(rim_tile,base_tile,glazed=False,split_trim=False,window_base=1.6,side_glazed=False):
    box('Column',1)
    box('Slab',7)
    box('Pane','glass')
    box('Plain',0)
    box('Base',base_tile)
    box('Rim',rim_tile)
    store_door_meshes()
    if glazed:
        sill=round(window_base+.45,3)
        pane_center=round((sill+7.95)/2,3)
        pane_height=round(7.95-sill,3)
        solid('Window',[(0,10,0,1,0,window_base,0),(0,10,0,1,8.4,12,0),
                        (0,.55,0,1,window_base,8.4,0),(9.45,10,0,1,window_base,8.4,0),
                        (.55,9.45,0,1,window_base,sill,2),(.55,9.45,0,1,7.95,8.4,2),
                        (.55,1,0,1,sill,7.95,2),(9,9.45,0,1,sill,7.95,2)])
    for x,y in product((-12,12),repeat=2):
        put('Column','Column',(x,y,5.5),(2.4,2.4,11))
    for x,y in product((-7,7),repeat=2):
        put('Slab','Slab',(x,y,11.5),(14,14,1))
    for s in (-1,1):
        if glazed:
            wall=put('Window','Window',(10*s,-14.5,6),(10,1,12))
            put('Pane','Pane',(10*s,-14.8,pane_center),(8,.1,pane_height),material='Glass',parent=wall)
        else:
            put('Plain','Panel',(10*s,-14.5,6),(10,1,12))
        put('Plain','Panel',(7.5*s,14.5,6),(15,1,12),2)
        turn=1 if s>0 else 3
        for y in (-7,7):
            if side_glazed and y<0:
                wall=put('Window','Window',(14.5*s,y,6),(14,1,12),turn)
                put('Pane','Pane',(14.8*s,y,pane_center),(11.2,.1,pane_height),turn,'Glass',wall)
            else:
                put('Plain','Panel',(14.5*s,y,6),(14,1,12),turn)
        if split_trim:
            for half in (-1,1):
                half_rim(s,half,12)
                put('Base','Base',(s*15.14,half*7,.55),(14,.28,1.1),1,decor=True)
        else:
            put('Rim','Rim',(0,s*14.3,12.7),(30,1.4,1.4),decor=True)
            put('Rim','Rim',(s*14.3,0,12.7),(27.2,1.4,1.4),1,decor=True)
            put('Base','Base',(s*15.14,0,.55),(30,.28,1.1),1,decor=True)
        put('Base','Base',(s*7.5,15.14,.55),(15,.28,1.1),decor=True)
        put('Base','Base',(s*11.25,-15.14,.55),(7.5,.28,1.1),decor=True)
    door=put('Door','Door',(0,-14.5,6),(10,1,12))
    for s in (-1,1):
        put('DoorFrame' if s<0 else 'RightFrame','DoorFrame',(s*1.875,-15.185,4.625),material='Metal',parent=door,slide=-s*3.75)
        put('Pane','DoorGlass',(s*1.875,-15.10,4.625),(3.15,.08,8.57),material='Glass',parent=door,slide=-s*3.75)


def framed_panel(key,w,h,border,face):
    # Recess the blank face inside a raised surround, welded at the corners.
    solid(key,[(0,w,0,.6,0,border,4),(0,w,0,.6,h-border,h,4),
               (0,border,0,.6,border,h-border,4),(w-border,w,0,.6,border,h-border,4),
               (border,w-border,.14,.6,border,h-border,face)])


def bank():
    venue_shell(4,1)
    box('Sign',4)
    # A projecting capital and plinth, all one breakable pilaster.
    solid('Pilaster',[(0,3.45,0,1.7,0,.62,1),(0,3.45,0,1.7,.62,1.7,6),
                      (.46,2.99,.18,1.7,1.7,11.72,5),(0,3.45,0,2.1,11.72,12.95,6)])
    for x in (-13,-6.35,6.35,13):
        put('Pilaster','Pilaster',(x,-16.05,6.475),decor=True)
    put('Sign','Sign',(0,-15.22,10.78),(8.5,.44,1.84),decor=True)
    # Outer gable, green lip and inset triangular stone face.
    verts=[]
    for y,w,b,t in [(0,9,0,4.35),(-2.3,9,0,4.35),(-2.3,6.85,.64,3.52),(-2.1,6.85,.64,3.52)]:
        verts.extend([(-w,y,b),(w,y,b),(0,y,t)])
    faces=[(2,1,0)]
    for row in range(3):
        for i in range(3):
            a=3*row+i
            b=3*row+(i+1)%3
            faces.append((a,b,b+3,a+3))
    faces.append((9,10,11))
    mesh('Pediment',verts,faces,[4]*10+[6])
    put('Pediment','Pediment',(0,-16.15,15.125),decor=True)
    check_store(decor_count=16)


def turned_detail(key,profile,tile,front=False,front_tile=None):
    verts=[]
    n=16
    for radius,z in profile:
        for i in range(n):
            x=radius*math.cos(math.tau*i/n)
            y=radius*math.sin(math.tau*i/n)
            verts.append((x,-z,y) if front else (x,y,z))
    faces=[tuple(reversed(range(n)))]
    tiles=[tile]
    for j in range(len(profile)-1):
        for i in range(n):
            a=j*n+i
            b=j*n+(i+1)%n
            faces.append((a,b,b+n,a+n))
            tiles.append(front_tile if front_tile and math.sin(math.tau*(i+.5)/n)<-.35 else tile)
    faces.append(tuple(range(len(verts)-n,len(verts))))
    tiles.append(tile)
    mesh(key,verts,faces,tiles)


def movie_theater():
    venue_shell(4,4)
    framed_panel('Poster',6.45,7.65,.49,6)
    framed_panel('Marquee',21.4,5.25,.52,5)
    turned_detail('Bulb',[(.42,0),(.52,.16),(.51,.36),(.39,.57),(.17,.7)],6,True)
    for s in (-1,1):
        put('Poster','Poster',(s*10.85,-15.3,5.42),decor=True)
    put('Marquee','Sign',(0,-15.69,12.05),(21.4,1.38,5.25),decor=True)
    for i in range(6):
        put('Bulb','Bulb',((i-2.5)*3.25,-16.408,13.22),material='Metal',decor=True)
    check_store(decor_count=19)


def arcade():
    venue_shell(0,1,True)
    framed_panel('Sign',15,3.95,.45,0)
    put('Sign','Sign',(0,-15.3,11.28),decor=True)
    for key,tile,z in [('Pink',4,10.97),('Aqua',5,9.12)]:
        box(key,tile)
        for s in (-1,1):
            put(key,'Stripe',(s*11.25,-15.2,z),(7.5,.4,1.09),decor=True)
            put(key,'Stripe',(s*15.2,0,z),(30.8,.4,1.09),1,decor=True)
            put(key,'Stripe',(s*7.5,15.2,z),(15,.4,1.09),decor=True)
    box('Console',2)
    turned_detail('Button',[(1.72,0),(1.72,.55),(1.58,.7)],5)
    turned_detail('Ball',[(.72,0),(1.39,.36),(1.92,1.08),(2.12,1.94),
                          (1.96,2.78),(1.51,3.45),(.83,3.9),(.32,4.02)],4)
    put('Console','Console',(0,0,12.78),(12,6.8,1.56),decor=True)
    put('Base','Stick',(-2.95,0,14.98),(1,1,2.84),material='Metal',decor=True)
    put('Ball','Joystick',(-2.95,0,18.41),decor=True)
    put('Button','Button',(2.85,0,13.91),decor=True)
    check_store(decor_count=27)


def venue_palettes(options):
    return [(suffix,[wall,'747680','3B4050','26445C',accent,secondary,'FFF1CE','686875'])
            for suffix,wall,accent,secondary in options]


def police_station():
    venue_shell(4,4,glazed=True,split_trim=True)
    box('Sign',5)
    put('Sign','Sign',(0,-15.28,10.8),(9.6,.56,1.8),decor=True)
    for key,tile in [('SirenRed',6),('SirenBlue',3)]:
        solid(key,[(0,4.7,0,3.25,0,.62,2),(.27,4.43,.22,3.03,.62,2.32,tile),
                   (.43,4.27,.38,2.87,2.32,2.48,tile)])
    for index,x in enumerate((-8.4,-2.8,2.8,8.4)):
        key='SirenRed' if index%2==0 else 'SirenBlue'
        put(key,'Siren',(x,-4.8,13.24),decor=True)
    check_store(decor_count=21)


def police_palettes():
    return [(suffix,[wall,'CBCCD2','313B4C','3486E3',accent,'FAF9F0','F24743','414A58'])
            for suffix,wall,accent in [('', '233B63','F4F0E6'),
                                       ('Slate','45546D','E3EBF4'),
                                       ('Midnight','17263E','B7CBDF')]]


def donut_half(key,side):
    # Each capped piece has a flat foot on its own half of the roof.
    arcs,sides=16,12
    vertices=[]
    for i in range(arcs+1):
        angle=math.pi*i/arcs
        for j in range(sides):
            turn=math.tau*j/sides
            radius=3.24+1.18*math.cos(turn)
            vertices.append((side*radius*math.sin(angle),1.14*math.sin(turn),
                             max(-4,radius*math.cos(angle))))
    faces=[tuple(range(sides))]
    tiles=[5]
    for i,j in product(range(arcs),range(sides)):
        a=i*sides+j
        b=i*sides+(j+1)%sides
        faces.append((a,a+sides,b+sides,b))
        tiles.append('icing' if j>=sides//2 else 5)
    faces.append(tuple(range(len(vertices)-1,len(vertices)-sides-1,-1)))
    tiles.append(5)
    if side<0:faces=[face[::-1] for face in faces]
    mesh(key,vertices,faces,tiles)


def donut_shop():
    venue_shell(4,4,glazed=True,split_trim=True)
    box('Sign',4)
    put('Sign','Sign',(0,-15.29,10.87),(9.6,.58,1.9),decor=True)
    for side,key in [(-1,'DonutLeft'),(1,'DonutRight')]:
        donut_half(key,side)
        put(key,'Donut',(side*sizes[key][0]/2,-4.7,12+sizes[key][2]/2),decor=True)
    check_store(decor_count=19)


def canvas_awning(key,width,tiles):
    # A sloping canopy and short straight valance form a single closed solid.
    profile=[(0,0),(-1.8,-.2),(-1.8,.36),(0,.79)]
    vertices=[(width*i/len(tiles),y,z)
              for i in range(len(tiles)+1) for y,z in profile]
    faces=[(0,1,2,3)]
    colors=[tiles[0]]
    for i,tile in enumerate(tiles):
        for j in range(4):
            a=4*i+j
            b=4*i+(j+1)%4
            faces.append((b,a,a+4,b+4))
            colors.append(tile)
    faces.append(tuple(range(len(vertices)-1,len(vertices)-5,-1)))
    colors.append(tiles[-1])
    mesh(key,vertices,faces,colors)


def pizza_slice_half(key,side):
    # Both solids have a small flat tip against the roof. The toppings are baked.
    outline=[(0,0),(.62,0),(4.6,7.76),(3.18,8.36),(1.65,8.68),(0,8.8)]
    vertices=[(side*x,y,z) for y in (-.75,.75) for x,z in outline]
    n=len(outline)
    faces=[tuple(range(n)),tuple(reversed(range(n,2*n)))]
    for i in range(n):
        j=(i+1)%n
        faces.append((i,i+n,j+n,j))
    if side<0:faces=[face[::-1] for face in faces]
    mesh(key,vertices,faces,['pizza']+[6]*(len(faces)-1))


def pizza_place():
    venue_shell(5,5,glazed=True,split_trim=True)
    box('Sign',1)
    put('Sign','Sign',(0,-15.28,11.15),(9.4,.56,1.3),decor=True)
    canvas_awning('Awning',9.96,(4,1,5,1))
    for x in (-10,0,10):
        put('Awning','Awning',(x,-15.9,9.855),decor=True)
    for side,key in [(-1,'SliceLeft'),(1,'SliceRight')]:
        pizza_slice_half(key,side)
        put(key,'Slice',(side*2.3,-4.8,16.4),decor=True)
    check_store(decor_count=22)


def pizza_palettes():
    return [(suffix,[wall,'FFF4DD','3B4050','26445C',red,green,'DF8F3E','555A58'])
            for suffix,wall,red,green in [('', 'D64E42','E53E36','39834E'),
                ('Cream','F4E5C7','C63C32','42794F'),('Green','A9C19A','DB5145','306944')]]


def rounded_half(key,side,profile,bands,cap_tile):
    count=9
    vertices=[]
    for radius,z in profile:
        for i in range(count):
            angle=math.pi*i/(count-1)
            vertices.append((side*radius*math.sin(angle),radius*math.cos(angle),z))
    faces=[tuple(range(count))]
    tiles=[cap_tile]
    for i,j in product(range(len(profile)-1),range(count-1)):
        a=i*count+j
        faces.append((a,a+count,a+count+1,a+1))
        tiles.append(bands[i])
    faces.append(tuple(range(len(vertices)-1,len(vertices)-count-1,-1)))
    faces.append(tuple(range(len(vertices)-count,-1,-count))+
                 tuple(range(count-1,len(vertices),count)))
    tiles.extend([cap_tile,cap_tile])
    if side<0:faces=[face[::-1] for face in faces]
    mesh(key,vertices,faces,tiles)


def bowling_pin_half(key,side):
    profile=[(1.25,0),(1.78,.4),(2.14,1.4),(2.19,2.45),(1.91,3.48),
             (1.33,4.62),(.79,5.65),(.73,6.23),(.83,6.82),
             (1.16,7.48),(1.14,8.15),(.85,8.56),(.37,8.72)]
    rounded_half(key,side,profile,[4 if i in (6,8) else 6 for i in range(len(profile)-1)],6)


def bowling_alley():
    venue_shell(4,4,glazed=True,split_trim=True)
    box('Sign',4)
    put('Sign','Sign',(0,-15.29,10.85),(9.6,.58,1.9),decor=True)
    for side,key in [(-1,'PinLeft'),(1,'PinRight')]:
        bowling_pin_half(key,side)
        put(key,'Pin',(-4.8+side*sizes[key][0]/2,-5.3,12+sizes[key][2]/2),decor=True)
    turned_detail('Ball',[(1.50,0),(2.25,.44),(2.75,1.4),(2.94,2.6),
                          (2.78,3.93),(2.17,4.95),(1.23,5.59),(.45,5.77)],2,
                  front_tile='bowling_ball')
    put('Ball','Ball',(4.3,-5.4,12+sizes['Ball'][2]/2),decor=True)
    check_store(decor_count=20)


def bowling_palettes():
    return [(suffix,[wall,'E7E6E6','453E73','26445C',accent,'FFF0CC','FFF3DF','555968'])
            for suffix,wall,accent in [('', '32BCB9','FF8544'),
                ('Mint','64CEC4','EC713A'),('Lagoon','278D9E','FAB362')]]


def corner_store2():
    venue_shell(4,4,glazed=True,split_trim=True,window_base=3.35)
    solid('Awning',[(0,1,0,2.55,0,.24,4),(0,1,0,2.55,.24,.72,5),
                    (0,1,0,2.55,.72,.91,4)])
    box('Sign',4)
    put('Sign','Sign',(0,-15.28,11.18),(9.2,.56,1.36),decor=True)
    for x in (-10,0,10):
        put('Awning','Awning',(x,-16.275,9.91),(9.96,2.55,.91),decor=True)
    # The fruit and the crate are one welded piece with a broad back against the wall.
    display=[(0,7.6,0,2.65,0,.30,4),(0,7.6,0,2.65,.30,.86,5),
             (0,7.6,2.26,2.65,.86,1.23,4)]
    for i,tile in enumerate((6,3,6,3,6)):
        x=.32+1.48*i
        display.extend([(round(x,3),round(x+1.30,3),.30,2.10,.86,1.51,tile),
                        (round(x+.15,3),round(x+1.15,3),.52,1.88,1.51,1.82,tile)])
    solid('FruitCrate',display)
    for x in (-11.25,11.25):
        put('FruitCrate','FruitCrate',(x,-16.325,2.16),(7.4,2.65,1.82),decor=True)
    check_store(decor_count=22)


def corner_store2_palettes():
    return [(suffix,[wall,'B59B76','594435','D94539',wood,'E1B47D','F3A33C','61645D'])
            for suffix,wall,wood in [('', '91AC70','89583B'),
                ('Buttermilk','EDCD8A','745038'),('SeaGlass','85AEA5','A16945')]]


def gas_station():
    venue_shell(2,2,glazed=True,split_trim=True,window_base=2.45)
    solid('Awning',[(0,1,0,2.9,0,.19,2),(0,1,0,2.9,.19,.38,5),
                    (0,1,0,2.9,.38,1.19,4),(0,1,0,2.9,1.19,1.36,5)])
    for x in (-10,0,10):
        put('Awning','Awning',(x,-16.45,10.04),(9.96,2.9,1.36),decor=True)
    box('Sign',2)
    put('Sign','Sign',(0,-15.28,11.35),(9.3,.56,1.1),decor=True)
    # The wide feet of the pump and hose are separate fixtures on the same slab.
    solid('Pump',[(0,4.95,0,3.95,0,.60,2),(.28,4.67,.28,3.67,.60,6.95,4),
                  (.08,4.87,.15,3.80,6.95,7.55,5),
                  (.76,4.19,.11,.28,3.60,6.35,2),
                  (1.15,3.80,.02,.11,4.14,5.92,6)])
    put('Pump','Pump',(4.6,-5.35,15.775),decor=True)
    solid('Hose',[(0,1.95,0,1.70,0,.55,2),(1.26,1.88,.48,1.22,.55,4.95,2),
                  (.30,1.88,.48,1.22,4.95,5.59,2),
                  (.30,.99,.40,1.30,5.59,6.57,4),
                  (0,.99,.46,1.24,6.57,7.02,2)])
    put('Hose','Hose',(8.05,-6.15,15.51),decor=True)
    check_store(decor_count=22)


def gas_station_palettes():
    return [(suffix,[wall,'C4C5BE','30445F','244562',accent,'FFF3DA','C8DCD5','626A74'])
            for suffix,wall,accent in [('', 'E7E6DA','E86D37'),
                ('Sand','F0DBB6','338968'),('Harbor','D9E5EA','287A9B')]]


def burger_place():
    venue_shell(4,4,glazed=True,split_trim=True,window_base=3.35)
    canvas_awning('Awning',9.8,(4,))
    for x in (-10,10):
        put('Awning','Awning',(x,-15.9,9.855),decor=True)
    box('Sign',4)
    put('Sign','Sign',(0,-15.28,10.88),(9.3,.56,1.85),decor=True)
    box('CheckerBand','burger_check')
    for side in (-1,1):
        put('CheckerBand','Stripe',(side*11.25,-15.17,2.30),(7.4,.34,1.55),decor=True)
        for y in (-7,7):
            put('CheckerBand','Stripe',(side*15.17,y,2.30),(14,.34,1.55),1,decor=True)
    profile=[(3.35,0),(4.2,.38),(4.43,.94),(4.48,1.27),(4.36,1.45),
             (4.67,1.66),(4.68,2.25),(4.39,2.52),(4.82,2.64),(4.78,2.94),
             (4.79,3.14),(4.47,3.39),(4.74,3.60),(4.64,4.19),(4.32,4.81),
             (3.55,5.52),(2.45,6.04),(1.16,6.28),(.30,6.34)]
    bands=[6,6,6,6,3,3,3,2,2,5,4,4,6,6,6,6,6,6]
    for side,key in [(-1,'BurgerLeft'),(1,'BurgerRight')]:
        rounded_half(key,side,profile,bands,6)
        put(key,'Burger',(side*sizes[key][0]/2,-6.15,12+sizes[key][2]/2),decor=True)
    check_store(decor_count=27)


def burger_palettes():
    return [(suffix,[wall,'F3DDAE','42663E','663B2B',accent,'FFD16B','EBA347','666064'])
            for suffix,wall,accent in [('', 'F5C66B','B94745'),
                ('Vanilla','F8E5BB','A64D35'),('Sunset','E6A879','902E45')]]


def ice_cream_shop():
    venue_shell(4,4,glazed=True,split_trim=True)
    stripe('Awning',4)
    for x in (-10,0,10):
        put('Awning','Awning',(x,-15.75,10.11),(9.92,1.5,1.34),decor=True)
    box('Sign',4)
    put('Sign','Sign',(0,-15.27,11.38),(9.25,.54,1.10),decor=True)
    # The two cone halves share a silhouette, but each has its own flat roof contact.
    profile=[(.47,0),(.81,.35),(1.12,.95),(1.54,1.72),(2,2.55),(2.55,3.70),(2.62,3.93),
             (2.97,4.12),(3.22,4.45),(3.32,4.92),(3.13,5.42),(2.65,5.85),
             (2.67,6.05),(2.88,6.36),(2.91,6.85),(2.64,7.48),(2.10,8.06),(1.29,8.46),(.36,8.68)]
    bands=['waffle']*6+[1]*5+[6]*7
    for side,key in [(-1,'ConeLeft'),(1,'ConeRight')]:
        rounded_half(key,side,profile,bands,6)
        put(key,'Cone',(side*sizes[key][0]/2,-5.30,12+sizes[key][2]/2),decor=True)
    check_store(decor_count=22)


def ice_cream_palettes():
    return [(suffix,[wall,'FCE8BF','4A4966','D9A05C',accent,'FFF4DD','F38EB1','66657D'])
            for suffix,wall,accent in [('', 'C5DDF4','7053AA'),
                ('Mint','CEECD9','A75281'),('Creamsicle','F4DEC8','D27353')]]


def pet_store():
    venue_shell(4,4,glazed=True,split_trim=True,side_glazed=True)
    box('Sign',2)
    put('Sign','Sign',(0,-15.27,10.36),(8.7,.54,1.50),decor=True)
    for x in (-10,0,10):
        put('Base','Stripe',(x,-15.16,11.58),(9.96,.32,.65),decor=True)
    for side,y in product((-1,1),(-7,7)):
        put('Base','Stripe',(side*15.16,y,11.58),(14,.32,.65),1,decor=True)
    # Each rounded end bears on its own slab. The halves meet at the middle of the shaft.
    outline=[(0,1.55),(4.30,1.55),(4.90,.92),(5.55,.28),(6.12,0),(6.82,0),
             (7.44,.37),(7.71,1.06),(7.49,1.85),(7.06,2.42),(7.48,2.91),
             (7.72,3.57),(7.52,4.27),(6.94,4.84),(6.31,4.93),(5.60,4.63),
             (5.02,4.14),(4.43,3.42),(0,3.42)]
    n=len(outline)
    for side,key in [(-1,'BoneLeft'),(1,'BoneRight')]:
        vertices=[(side*x,y,z) for y in (-1.4,1.4) for x,z in outline]
        faces=[tuple(range(n)),tuple(reversed(range(n,2*n)))]
        for i in range(n):
            j=(i+1)%n
            faces.append((i,i+n,j+n,j))
        if side<0:faces=[face[::-1] for face in faces]
        mesh(key,vertices,faces,[6,6]+[1]*n)
        put(key,'Bone',(side*3.86,-6.7,14.72),(7.72,2.8,5.44),decor=True)
    check_store(decor_count=26)


def pet_store_palettes():
    return [(suffix,[wall,'EEE1B9','395749','315C55',accent,'FFF2CB','FFF0CD','60666A'])
            for suffix,wall,accent in [('', '8CB76E','EBCB64'),
                ('Lagoon','74B8AC','F0BD75'),('Lilac','C3AFE0','F0CC79')]]


def toy_store():
    venue_shell(4,2,glazed=True,split_trim=True)
    box('Sign',4)
    put('Sign','Sign',(0,-15.28,10.88),(9.2,.56,1.72),decor=True)
    solid('BlockBand',[(0,1,0,.54,0,1.75,3),(1,2,0,.54,0,1.75,6),
                       (2,3,0,.54,0,1.75,1)])
    for x in (-10,10):
        put('BlockBand','BlockBand',(x,-15.27,10.65),(9.0,.54,1.75),decor=True)
    # The star block splits over the seam. Each half is welded to its own lower block.
    for side,key,face,color in [(-1,'ToyBlocksLeft','toy_circle',3),(1,'ToyBlocksRight','toy_square',6)]:
        forms=[(0,5.2,-2.50,-2.30,0,4.15,face),(0,5.2,-2.30,2.50,0,4.15,color),
               (0,2.12,-1.94,1.94,4.15,4.35,2),
               (0,2.32,-2.10,-1.90,4.35,8.50,'toy_star'),(0,2.32,-1.90,2.10,4.35,8.50,1)]
        if side<0:forms=[(-high,-low,*rest) for low,high,*rest in forms]
        solid(key,forms)
        put(key,'ToyBlocks',(side*2.6,-6.1,16.25),decor=True)
    check_store(decor_count=21)


def toy_store_palettes():
    return [(suffix,[wall,'F5C454','38496B','4AA9BF',accent,'FFF1C7','E2685D','676B83'])
            for suffix,wall,accent in [('', 'EF8D7D','3B64A4'),
                ('Bubblegum','F0BED0','7658AD'),('Lemon','F3DA7B','3E927E')]]


def gym():
    venue_shell(4,4,glazed=True,split_trim=True,window_base=4.05)
    box('Sign',4)
    put('Sign','Sign',(0,-15.28,10.94),(9.25,.56,1.82),decor=True)
    for side in (-1,1):
        put('Base','Stripe',(side*14.57,-15.225,5.95),(.74,.45,9.15),decor=True)
        for y in (-7,7):
            put('Base','Stripe',(side*15.15,y,8.35),(14,.30,1.18),1,decor=True)
    # Flat sides on the hexagonal weights support each half of the raised handle.
    profile=[(0,.62),(3.12,.62),(3.44,.88),(3.52,2.63),(3.92,3.03),
             (6.25,3.03),(6.46,3.03),(7.02,3.03),(7.42,2.63)]
    bands=[1,1,2,2,2,4,2,2]
    count=6
    for side,key in [(-1,'DumbbellLeft'),(1,'DumbbellRight')]:
        vertices=[(side*x,radius*math.cos(angle),radius*math.sin(angle))
                  for x,radius in profile for i in range(count) for angle in (math.tau*i/count,)]
        faces=[tuple(reversed(range(count)))]
        tiles=[1]
        for row,i in product(range(len(profile)-1),range(count)):
            a=row*count+i
            b=row*count+(i+1)%count
            faces.append((a,b,b+count,a+count))
            tiles.append(bands[row])
        faces.append(tuple(range(len(vertices)-count,len(vertices))))
        tiles.append(2)
        if side<0:faces=[face[::-1] for face in faces]
        mesh(key,vertices,faces,tiles)
        put(key,'Dumbbell',(side*3.71,-5.9,12+sizes[key][2]/2),decor=True)
    check_store(decor_count=25)


def gym_palettes():
    return [(suffix,[wall,'BDC2C8','363C46','314A5D',accent,'E5E6DD','AAB2BD','505667'])
            for suffix,wall,accent in [('', '2C3136','B5E04D'),
                ('Navy','293B56','F6A54D'),('Iron','4D5054','45CAA5')]]


def washer_half(key,side):
    # Closed housing, door rim, and inset blue porthole. The plane through the center caps each half.
    count=17
    rings=[(2.60,None),(-2.10,None),(-2.10,3.02),(-2.55,2.85),(-2.65,2.38),(-2.57,2.20)]
    vertices=[]
    for y,radius in rings:
        for i in range(count):
            theta=math.pi*i/(count-1)
            dx=0 if i in (0,count-1) else math.sin(theta)
            dz=math.cos(theta)
            if radius is None:
                horizontal=4.3/dx if dx>0 else math.inf
                vertical=(4.3/dz if dz>0 else -3.5/dz) if abs(dz)>1e-8 else math.inf
                scale=min(horizontal,vertical)
            else:
                scale=radius
            vertices.append((side*dx*scale,y,3.5+dz*scale))
    faces=[tuple(range(count))]
    tiles=[1]
    for row,tile in enumerate((1,'washer_panel',4,2,2)):
        for i in range(count-1):
            a=row*count+i
            faces.append((a,a+count,a+count+1,a+1))
            tiles.append(tile)
    faces.append(tuple(range(len(vertices)-1,len(vertices)-count-1,-1)))
    faces.append(tuple(range(len(vertices)-count,-1,-count))+
                 tuple(range(count-1,len(vertices),count)))
    tiles.extend(['washer_glass',1])
    if side<0:faces=[face[::-1] for face in faces]
    mesh(key,vertices,faces,tiles)


def laundromat():
    venue_shell(4,4,glazed=True,split_trim=True,window_base=2.65)
    framed_panel('Sign',9.18,1.9,.24,5)
    put('Sign','Sign',(0,-15.3,10.91),decor=True)
    for side,y in product((-1,1),(-7,7)):
        put('Base','Stripe',(side*15.15,y,9.05),(14,.3,.70),1,decor=True)
    for side,key in [(-1,'WasherLeft'),(1,'WasherRight')]:
        washer_half(key,side)
        put(key,'Washer',(side*sizes[key][0]/2,-5.9,12+sizes[key][2]/2),decor=True)
    check_store(decor_count=23)


def laundromat_palettes():
    return [(suffix,[wall,'EEF4EE','435A6F','24486D',accent,'F6F4E8','6EAEC3','68727D'])
            for suffix,wall,accent in [('', 'A9D8D7','3275A5'),
                ('Pearl','D5DDE6','635B9C'),('Fresh','E8E2C7','4B9C7B')]]


def wash_car_body():
    # The lower sill is a flat foot. The upper side faces frame flush blue windows.
    outline=[(0,1.1),(2,1.1),(2,0),(10,0),(10,1.1),(12.2,1.1),(12.2,2.1),
             (11.7,3.05),(8.8,3.05),(7.05,5.1),(3.85,5.1),(2.25,3.05),
             (.55,3.05),(0,2.55)]
    window=[(8.05,3.35),(6.79,4.78),(4.03,4.78),(2.97,3.35)]
    profile=outline+window
    count=len(profile)
    vertices=[(x,y,z) for y in (-1.86,1.86) for x,z in profile]
    panels=[(0,1,2,3,4,5,6,7,8,11,12,13),
            (8,9,15,14),(9,10,16,15),(10,11,17,16),(11,8,14,17),
            (14,15,16,17)]
    faces=panels+[tuple(i+count for i in face[::-1]) for face in panels]
    tiles=[6,6,6,6,6,3]*2
    for i in range(len(outline)):
        j=(i+1)%len(outline)
        faces.append((i,i+count,j+count,j))
        tiles.append({2:2,5:1,8:3,10:3,13:1}.get(i,6))
    mesh('Car',vertices,faces,tiles)


def wash_car_wheel():
    # A shallow bevel and a painted hub keep each tire a single solid.
    count=12
    rings=[(-.64,.64),(-.64,1.19),(-.43,1.39),(0,1.39)]
    vertices=[(radius*math.cos(angle),y,radius*math.sin(angle))
              for y,radius in rings for i in range(count)
              for angle in (math.tau*(i+.5)/count,)]
    faces=[tuple(range(count))]
    tiles=[1]
    for row,i in product(range(len(rings)-1),range(count)):
        a=row*count+i
        b=row*count+(i+1)%count
        faces.append((a,a+count,b+count,b))
        tiles.append(2)
    faces.append(tuple(reversed(range(len(vertices)-count,len(vertices)))))
    tiles.append(2)
    mesh('Wheel',vertices,faces,tiles)


def wash_bubble():
    # The bubbles flatten into disks at the roof, like blobs of suds.
    count=12
    rings=[(0,.46),(.26,.82),(.68,1),(1.14,.89),(1.49,.57)]
    vertices=[(radius*math.cos(angle),radius*math.sin(angle),z)
              for z,radius in rings for i in range(count) for angle in (math.tau*i/count,)]
    vertices.append((0,0,1.64))
    faces=[tuple(reversed(range(count)))]
    tiles=[3]
    for row,i in product(range(len(rings)-1),range(count)):
        a=row*count+i
        b=row*count+(i+1)%count
        faces.append((a,b,b+count,a+count))
        tiles.append(3 if row<2 else 5)
    tip=len(vertices)-1
    for i in range(count):
        faces.append((tip-count+i,tip-count+(i+1)%count,tip))
        tiles.append(5)
    mesh('Bubble',vertices,faces,tiles)


def car_wash():
    venue_shell(4,4,glazed=True,split_trim=True,window_base=3.45)
    framed_panel('Sign',9.65,2.45,.40,5)
    put('Sign','Sign',(0,-15.30,10.675),decor=True)
    for side in (-1,1):
        put('Base','Stripe',(side*10,-15.16,10.34),(9.9,.32,1.15),decor=True)
        for y in (-7,7):
            put('Base','Stripe',(side*15.16,y,10.34),(14,.32,1.15),1,decor=True)

    wash_car_body()
    wash_car_wheel()
    put('Car','Car',(6.25,-6.55,12+sizes['Car'][2]/2),decor=True)
    for x,side in product((3.32,9.23),(-1,1)):
        put('Wheel','Wheel',(x,-6.55+side*2.18,12+sizes['Wheel'][2]/2),
            turn=0 if side<0 else 2,decor=True)
    wash_bubble()
    for x,y,size in [(-5.15,-5.50,5.1),(-9.94,-5.95,3.72),(-1.92,-9.55,2.75)]:
        put('Bubble','Bubble',(x,y,12+size/2),(size*.98,size*.98,size),decor=True)
    check_store(decor_count=31)


def car_wash_palettes():
    return [(suffix,[wall,'F4F5EE','263447','78C7EB','F4F5EE','D8F1FC',car,'4A6179'])
            for suffix,wall,car in [('', '399FD0','F37560'),
                ('Aqua','42BBAF','F5A741'),('Lilac','9290CB','E86A80')]]


SHOPS.update({
    'Bank':(bank,venue_palettes([('','EACFA8','285843','F7E2BC'),
        ('Navy','D2D5D9','283E65','E7E7E3'),('Burgundy','E2B797','742D42','F3D6B0')])),
    'MovieTheater':(movie_theater,venue_palettes([('','8D2332','E8AE40','701625'),
        ('Indigo','392D60','EEC469','221D44'),('Teal','136365','F4B757','12404B')])),
    'Arcade':(arcade,venue_palettes([('','512758','FF328F','0BE0CD'),
        ('Blue','202E68','26BDFF','FFE249'),('Plum','40213E','FF6B39','BD7BFF')])),
    'PoliceStation':(police_station,police_palettes()),
    'DonutShop':(donut_shop,venue_palettes([('','FFE8CB','F26FA7','D89850'),
        ('Berry','FFE6E8','D95390','B98557'),('Peach','FFF2D9','F792B7','CF9052')])),
    'PizzaPlace':(pizza_place,pizza_palettes()),
    'BowlingAlley':(bowling_alley,bowling_palettes()),
    'CornerStore2':(corner_store2,corner_store2_palettes()),
    'GasStation':(gas_station,gas_station_palettes()),
    'BurgerPlace':(burger_place,burger_palettes()),
    'IceCreamShop':(ice_cream_shop,ice_cream_palettes()),
    'PetStore':(pet_store,pet_store_palettes()),
    'ToyStore':(toy_store,toy_store_palettes()),
    'Gym':(gym,gym_palettes()),
    'Laundromat':(laundromat,laundromat_palettes()),
    'CarWash':(car_wash,car_wash_palettes())
})


def render_views():
    scene.render.engine='CYCLES';scene.cycles.samples=8;scene.cycles.use_denoising=True
    if name in VENUES or name in APARTMENT_DERIVATIVES:scene.cycles.samples=4
    scene.render.resolution_percentage=100
    scene.render.resolution_x=1200;scene.render.resolution_y=960
    scene.view_settings.view_transform='Standard'
    scene.world=bpy.data.worlds.new('Daylight');scene.world.use_nodes=True
    bg=scene.world.node_tree.nodes.get('Background')
    bg.inputs[0].default_value=(1,.97,.94,1);bg.inputs[1].default_value=.72
    bpy.ops.mesh.primitive_plane_add(size=1600,location=(0,0,-.01))
    paper=bpy.data.materials.new('Sand');paper.use_nodes=True
    paper.node_tree.nodes.get('Principled BSDF').inputs[0].default_value=(.85,.76,.69,1)
    bpy.context.object.data.materials.append(paper)
    bpy.ops.object.light_add(type='SUN')
    sun=bpy.context.object;sun.data.energy=1.55;sun.data.angle=.33
    sun.rotation_euler=Vector((-.42,.8,-1)).to_track_quat('-Z','Y').to_euler()
    bpy.ops.object.camera_add()
    cam=bpy.context.object;scene.camera=cam;cam.data.type='ORTHO'
    def render(suffix,scale,focus,vec):
        cam.data.ortho_scale=scale
        cam.location=Vector(focus)+Vector(vec)*160
        cam.rotation_euler=(-Vector(vec)).to_track_quat('-Z','Y').to_euler()
        scene.render.filepath=str(ROOT/(name+suffix+'.png'))
        bpy.ops.render.render(write_still=True)
    def render_palette_lineup(view,spacing,scale,focus,height):
        across=Vector((1,view[0],0)).normalized()
        previews=[]
        for index,suffix in [(-1,''),(1,SHOPS[name][1][2][0])]:
            # Use the same meshes with only the packed atlas swapped.
            copies={}
            preview_mat=mat.copy() if suffix else mat
            if suffix:
                next(n for n in preview_mat.node_tree.nodes if n.type=='TEX_IMAGE').image=bpy.data.images[name+suffix]
            for o in assembled:
                clone=o.copy()
                if suffix:
                    if o.data not in copies:
                        copies[o.data]=o.data.copy()
                        copies[o.data].materials[0]=preview_mat
                    clone.data=copies[o.data]
                scene.collection.objects.link(clone)
                clone.location+=across*index*spacing
                previews.append(clone)
        middle=mat.copy()
        next(n for n in middle.node_tree.nodes if n.type=='TEX_IMAGE').image=bpy.data.images[name+SHOPS[name][1][1][0]]
        for o in assembled:
            o.material_slots[0].link='OBJECT'
            o.material_slots[0].material=middle
        scene.render.resolution_x=2200; scene.render.resolution_y=height
        render('',scale,focus,view)
        for o in previews:bpy.data.objects.remove(o,do_unlink=True)
        for o in assembled:o.material_slots[0].link='DATA'
        scene.render.resolution_x=1400; scene.render.resolution_y=1100
    if name=='BrickApartments' or name in APARTMENT_DERIVATIVES:
        if name in APARTMENT_DERIVATIVES:
            render_palette_lineup((.44,-1,.20),44,137,(0,0,18),1080)
        else:
            tex=next(n for n in mat.node_tree.nodes if n.type=='TEX_IMAGE')
            original=tex.image
            sun.rotation_euler=Vector((-.84,.55,-1)).to_track_quat('-Z','Y').to_euler()
            for suffix in ('','Tan','Brown'):
                tex.image=bpy.data.images[name+suffix]
                render(suffix+'Front',54,(0,0,18),(.055,-1,.065))
                render(suffix+'Wall',18,(-7.5,-14.9,18),(.46,-1,.23))
            tex.image=original
            render('',69,(1,0,18),(.56,-1,.26))
        for o,r in zip(assembled,rows):
            k=r['kind'];x,y,z=r['center'];f=r['floor']
            o.location.z+=(f-1)*13
            if k=='Slab':o.location+=Vector((.28*x,.28*y,6))
            elif k=='Panel':
                if abs(y)>=14:
                    o.location+=Vector((x*.25,math.copysign(7 if not r['parent'] else 11 if r['name']!='DoorGlass' else 14,y),0))
                else:o.location+=Vector((math.copysign(7,x),y*.25,0))
            elif k=='Decor':
                if r['mesh']=='Rim':o.location+=Vector((x*.29,y*.29,11))
                elif r['name'].startswith('Book_'):o.location+=Vector((x*.57,-2,7))
                elif r['name'].startswith('Gable_'):o.location+=Vector((x*.55,-3,8))
                elif r['mesh'] in ('Awning','Sign'):
                    lift=5 if name in ('Hospital','BrickApartments2') and r['mesh']=='Sign' else 2
                    o.location+=Vector((x*.34,-16,lift))
                elif r['mesh']=='Balcony':o.location+=Vector((x*.32,-14,2))
                elif r['mesh']=='Pilaster':o.location+=Vector((x*.34,-16,0))
                elif r['mesh']=='Clock':o.location+=Vector((5,-2,7))
                else:o.location+=Vector((14 if r['mesh']=='Stairs' else 10,0,5 if r['mesh']=='Stairs' else 0))
        render('Exploded',119,(4,0,35),(.53,-1,.46))
        return
    if name in VENUES or name in ('Diner','Warehouse','FireStation'):
        render_palette_lineup((.38,-1,.22),40,124,(0,0,8.2),800)
    else:
        render('',49,(0,-1,6.4),(.43,-1,.27))

    for o,r in zip(assembled,rows):
        x,y,z=r['center'];k=r['kind']
        if k=='Slab':o.location+=Vector((x*.25,y*.25,8))
        elif k=='Panel':
            if y< -14:
                distance=9 if not r['parent'] else {'Pane':13,'DoorFrame':15,'DoorGlass':18}[r['name']]
                o.location+=Vector((x*.28,-distance,0))
            elif y>14:o.location+=Vector((x*.28,9,0))
            else:
                spread=14 if name in ('Diner','PetStore') and r['parent'] else 9
                o.location+=Vector((math.copysign(spread,x),y*.28,0))
        elif r['mesh']=='Rim':o.location+=Vector((x*.35,y*.35,14))
        elif name in VENUES and k=='Decor':
            detail=r['name'].split('_')[0]
            if detail in ('Base','Stripe'):
                o.location+=Vector((x*.9,y*.88,2 if detail=='Stripe' else 0))
            elif detail in ('Console','Stick','Button','Joystick'):
                lift={'Console':16,'Stick':19,'Button':19,'Joystick':22}[detail]
                o.location+=Vector((x*.4,0,lift))
            elif detail=='Siren':
                o.location+=Vector((x*.25,0,17))
            elif detail in ('Donut','Slice','Burger','Cone','Bone','ToyBlocks','Dumbbell','Washer'):
                o.location+=Vector((math.copysign(4,x),0,17))
            elif detail in ('Pin','Ball'):
                spread={'PinLeft':-7,'PinRight':-1,'Ball':7}[r['mesh']]
                o.location+=Vector((spread,0,17))
            elif detail=='Awning':
                o.location+=Vector((x*.35,-18,3))
            elif detail=='FruitCrate':
                o.location+=Vector((x*.54,-16,0))
            elif detail in ('Pump','Hose'):
                o.location+=Vector((2 if detail=='Pump' else 7,0,17))
            else:
                distance={'Poster':17,'Pilaster':18,'Bulb':21,'Pediment':12}.get(detail,16)
                o.location+=Vector((x*.45,-distance,10 if detail=='Pediment' else 4))
        elif name=='FireStation' and k=='Decor':
            if r['mesh']=='Base':
                o.location+=Vector((x*.85,y*.85,0))
            elif r['mesh']=='BayTrim':
                o.location+=Vector((x*.42,-17,0))
            else:
                lift={'Bell':18,'BellPost':18,'Cap':23,'Sign':6}[r['name'].split('_')[0]]
                o.location+=Vector((x*.55,-18 if r['mesh']=='Sign' else 2,lift))
        elif name=='Warehouse' and k=='Decor':
            shift,lift={'Belt':(1.4,4),'Gable':(.52,14),'RoofSheet':(.7,21)}[r['mesh']]
            o.location+=Vector((x*shift,y*shift,lift))
        elif name=='Diner' and k=='Decor':
            offsets={'Canopy':(x*.55,2+y*.55,14),'BaseTrim':(x*.75,y*.75,-2),
                     'SignPost':(x*.55,-.5,22),'Sign':(0,-.5,26)}
            o.location+=Vector(offsets[r['name'].split('_')[0]])
        elif k=='Decor':o.location+=Vector((x*.45,-11,8))
    if name in VENUES or name in ('Warehouse','Diner','FireStation'):
        # The exploded render has a lowered backdrop for the detached base trim.
        bpy.data.objects['Plane'].location.z=-2.01
        render('Exploded',88,(0,-4,16),(.47,-1,.61))
    else:
        render('Exploded',88,(0,-4,12),(.51,-1,.63))

def build(label,builder,variants):
    global name,level,scene,folder,ornaments,regions,meshes,sizes,rows,volumes,mat,assembled
    name=label;level=1
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version=0
    bpy.context.preferences.filepaths.file_preview_type='NONE'
    scene=bpy.context.scene
    def group(label,parent):
        c=bpy.data.collections.new(label);parent.children.link(c);return c
    folder=group('Floor01',group('Pieces',scene.collection))
    ornaments=group('Decor',scene.collection)
    regions={};meshes={};sizes={};rows=[];volumes={};assembled=[]
    mat=atlas(variants)
    builder()
    tris={k:sum(len(p.vertices)-2 for p in m.polygons) for k,m in meshes.items()}
    print('CHECK',name,len(rows),tris,flush=True)
    (OUT/(name+'.json')).write_text(json.dumps(dict(colors=variants[0][1],triangles=tris,items=rows),indent=2))
    for area in bpy.context.screen.areas:
        if area.type=='VIEW_3D':
            v=area.spaces.active;v.shading.color_type='TEXTURE'
            apartment=name=='BrickApartments' or name in APARTMENT_DERIVATIVES
            v.region_3d.view_distance=55;v.region_3d.view_location=(0,0,18 if apartment else 6)
            v.region_3d.view_rotation=Vector((-.43,1,-.27)).to_track_quat('-Z','Y')
    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/(name+'.blend')))
    export('')
    bpy.ops.object.select_all(action='DESELECT')
    for i,(key,m) in enumerate(meshes.items()):
        o=bpy.data.objects.new(key,m);scene.collection.objects.link(o)
        o.location=((i%4)*32,(i//4)*32,0);o.select_set(True)
    export('Kit',True)
    kit=list(bpy.context.selected_objects)
    if name=='BrickApartments':
        for ob in kit:ob.select_set(ob.name in RELIEF)
        export('Walls',True)
    for o in kit:bpy.data.objects.remove(o,do_unlink=True)
    render_views()


# (left edge of brick, course starting at zero), in the shared 5 x 2 bond.
# Each list is in facade coordinates including the 1-stud corner return.
RELIEF={
    'BaseBack':[(2.5,1),(5,2),(10,4),(7.5,5)],
    'BaseSideA':[(2.5,1),(5,2),(7.5,3),(10,4)],
    'SideA':[(5,2),(2.5,3),(5,4),(2.5,5)],
    'Window':[(0,0),(5,0),(2.5,5),(7.5,5)],
    'Door':[(2.5,5)], 'Lobby':[(2.5,5)],
}

def brick_wall(key,shape):
    if name in ('BrickApartments2','TownHouses'):
        solid(key,[(*bounds,0 if tile=='brick' else tile) for *bounds,tile in shape])
        return
    # Opposite turns expose opposite faces of the very same side-wall asset.
    # The four brick positions there are through-bricks proud on both faces.
    side=key in ('SideA','BaseSideA')
    boxes=[]
    for x,X,y,Y,z,Z,t in shape:
        if t=='brick':
            y=.2
            if side:Y=.8
        boxes.append((x,X,y,Y,z,Z,t))
    for x,course in RELIEF[key]:
        assert (x+2.5*(course%2))%5==0
        l=x-int(side)+.10
        z=2*course+.10
        for a,b in ([(0,.2),(.8,1)] if side else [(0,.2)]):
            boxes.append((l,round(l+4.8,3),a,b,z,round(z+1.8,3),'return'))
    if key=='SideA':
        # Preserve flush contact on the bottom bed joint and the end mortar joint
        # where the two platforms and the stair stringer meet their supporting walls.
        for a,b in [(0,.2),(.8,1)]:
            boxes.extend([(0,14,a,b,0,.09,'brick'),(13.91,14,a,b,.09,12,'brick')])
    solid(key,boxes)

def apartment_windows(key,width,ground):
    mid=width/2
    # Keep the sill and header proud of the recessed glass, within the one-stud wall.
    l,r=mid-2.8,mid+2.8
    b,t=3.1,9.1
    shape=[]
    def rect(x,X,z,Z,c):shape.append((x,X,0,1,z,Z,c))
    if ground:rect(0,width,0,1.45,1)
    rect(0,width,1.45 if ground else 0,2.38,'brick')
    rect(0,width,9.82,12,'brick')
    for a,d in [(0,l-1),(r+1,width)]:rect(a,d,2.38,9.82,'brick')
    for a,d in [(l-1,l-.44),(r+.44,r+1)]:rect(a,d,b,t,'brick')
    for a,d in [(l-.44,l),(r,r+.44)]:rect(a,d,b,t,2)
    for z,Z in [(2.38,b),(t,9.82)]:rect(l-1,r+1,z,Z,1)
    # Mullions in front of the same continuous pane.
    shape.extend([(l,r,.06,.27,5.85,6.22,2),(mid-.14,mid+.14,.06,.27,6.22,t,2)])
    if name=='TownHouses':
        # The two front colors use the same mesh with opposite facing sides.
        shape.extend([(l,r,.73,.94,5.85,6.22,2),(mid-.14,mid+.14,.73,.94,6.22,t,2)])
    brick_wall(key,shape)

def apartment_entry():
    shape=[(0,10,0,1,9.78,12,'brick'),(.72,9.28,0,1,9.25,9.78,1)]
    if name=='TownHouses':
        shape[:1]=[(0,5,0,1,9.78,12,'brick'),(5,10,0,1,9.78,12,'brick')]
    for a,b,c,d in [(0,.72,.72,1.25),(9.28,10,8.75,9.28)]:
        shape.extend([(a,b,0,1,0,1.45,1),(a,b,0,1,1.45,9.78,'brick'),(c,d,0,1,0,9.25,1)])
    brick_wall('Door',shape)
    for k,x in [('DoorFrame',2.91),('RightFrame',.36)]:
        solid(k,[(0,3.75,0,.2,0,5.75,2),(0,3.75,0,.2,8.33,9.25,2),
            (0,.61,0,.2,5.75,8.33,2),(3.14,3.75,0,.2,5.75,8.33,2),
            (x,x+.48,-.17,0,3.4,4.78,1)])

def escape_meshes(tile=4):
    # Railings close the outer edges and leave the end facing the flight open.
    for key,y in [('LowerLanding',0),('UpperLanding',7.66)]:
        platform=[(0,4,0,8,0,.52,tile),(3.66,4,0,8,3.28,3.58,tile)]
        for v in (0,1.92,3.83,5.74,7.66):
            platform.append((3.66,4,v,v+.34,.52,3.28,tile))
        for u in (0,1.83):
            platform.append((u,u+.34,y,y+.34,.52,3.28,tile))
        platform.append((0,3.66,y,y+.34,3.28,3.58,tile))
        solid(key,platform)
    flight=[]
    for i in range(12):
        # Overlapping heights on successive runs join the two stair stringers.
        for a,b in [(0,.33),(3.17,3.5)]:
            flight.append((a,b,i,i+1,i,i+1.52,tile))
        flight.append((.33,3.17,i,i+1,i+1.28,i+1.52,tile))
    solid('Stairs',flight)

def brick_apartments(exterior_escape=True):
    global level,folder
    box('Column',6);box('Slab',7);box('Pane','glass')
    if name=='Hotel2':
        # Each slab supports its own section of the stepped cornice.
        solid('Rim',[(0,1,0,1.3,0,.28,1),(0,1,.20,1.10,.28,1.06,5),
                     (0,1,0,1.3,1.06,1.4,1)])
    else:
        box('Rim',5 if name in APARTMENT_DERIVATIVES else 3)
    for k,w in [('SideA',14),('Back',15)]:
        brick_wall('Base'+k,[(0,w,0,1,0,1.45,1),(0,w,0,1,1.45,12,'brick')])
        if k!='Back':brick_wall(k,[(0,w,0,1,0,12,'brick')])
    apartment_windows('Lobby',10,True)
    apartment_windows('Window',15,False)
    apartment_entry()
    if exterior_escape:escape_meshes(3 if name=='TownHouses' else 4)
    def glazed(x,y,width):
        k='Lobby' if level==1 else 'Window'
        turn=0 if y<0 else 2
        if name=='TownHouses' and x>0:turn=2-turn
        wall=put(k,k,(x,y,z+6),(width,1,12),turn)
        put('Pane','Pane',(x,y+(.19 if y<0 else -.19),z+6.1),(5.6,.08,6),turn,'Glass',wall)
    for level in range(1,4):
        if level>1:
            folder=bpy.data.collections.new(f'Floor{level:02}')
            bpy.data.collections['Pieces'].children.link(folder)
        z=12*(level-1)
        for x,y in product((-12,12),repeat=2):
            put('Column','Column',(x,y,z+5.5),(2.4,2.4,11))
        for x,y in product((-7,7),repeat=2):
            put('Slab','Slab',(x,y,z+11.5),(14,14,1))
        for s in (-1,1):
            # Mirror the second half around the 15-stud joint. The 5-stud
            # repeating bond is symmetric there, including its staggered courses.
            for j in range(2):
                turn=3 if name=='TownHouses' else (1 if s*(1-2*j)>0 else 3)
                put(('Base' if level==1 else '')+'SideA','Panel',(14.5*s,s*(14*j-7),z+6),(14,1,12),turn)
            if level==1:
                glazed(s*10,-14.5,10)
                put('BaseBack','Panel',(7.5*s,14.5,6),(15,1,12),0 if name=='TownHouses' and s>0 else 2)
            else:
                for y in (-14.5,14.5):glazed(7.5*s,y,15)
        if level==1:
            wall=put('Door','Door',(0,-14.5,6),(10,1,12))
            for s in (-1,1):
                put('DoorFrame' if s<0 else 'RightFrame','DoorFrame',(s*1.875,-15.185,4.625),material='Metal',parent=wall,slide=-s*3.75)
                put('Pane','DoorGlass',(s*1.875,-15.10,7.04),(2.53,.08,2.58),material='Glass',parent=wall,slide=-s*3.75)
        elif exterior_escape:
            put('LowerLanding' if level==2 else 'UpperLanding','Platform',(17,-10 if level==2 else 10,z+1.79),material='Metal',decor=True)
            if level==2:put('Stairs','Stairs',(16.75,0,18.26),material='Metal',decor=True)
    for s in (-1,1):
        if name in APARTMENT_DERIVATIVES:
            half_rim(s,-1,36)
        else:
            put('Rim','Rim',(0,s*14.5,36.9),(30.8,1.8,1.8),decor=True)
            put('Rim','Rim',(s*14.5,0,36.9),(27.2,1.8,1.8),1,decor=True)
    if name in APARTMENT_DERIVATIVES:
        for s in (-1,1):half_rim(s,1,36)
    else:
        verify_apartments()


def verify_apartments(decor=(0,2,5),check_door_sweep=False):
    boxes,clear=validate()
    # Test actual raised brick bounds, separate from attachment points on the mortar.
    for r,A in zip(rows,boxes):
        if r['mesh'] not in RELIEF:continue
        assert np.allclose(sizes[r['mesh']],r['size'])
        if r['center'][0]!=14.5:continue
        for cell in A:
            if not np.allclose(cell[:,1]-cell[:,0],[.2,4.8,1.8]):continue
            for q,B in zip(rows,boxes):
                if q['mesh'] not in ('LowerLanding','UpperLanding','Stairs'):continue
                d=np.minimum(cell[:,1],B[:,:,1])-np.maximum(cell[:,0],B[:,:,0])
                assert np.linalg.norm(np.minimum(d,0),axis=1).min()>=.1-1e-6,(r['name'],q['name'])
    clear([-3.75,-18,0],[3.75,14,9.25])
    assert set(r['floor'] for r in rows)=={1,2,3}
    for f in (1,2,3):
        z=(f-1)*12
        structural=[r for r in rows if r['floor']==f and not r['parent']]
        assert Counter(r['kind'] for r in structural)==+Counter(Column=4,Slab=4,Panel=9 if f==1 else 8,Decor=decor[f-1])
        for r in structural:
            x,y,h=r['center'];w,d,t=r['size']
            if r['kind']=='Column':assert (abs(x),abs(y),h,w,d,t)==(12,12,z+5.5,2.4,2.4,11)
            if r['kind']=='Slab':assert (abs(x),abs(y),h,w,d,t)==(7,7,z+11.5,14,14,1)
            if r['kind']=='Panel':
                assert d==1 and t==12 and h==z+6
                assert (abs(x)==14.5 and w==14) or (abs(y)==14.5 and w==(10 if f==1 and y<0 else 15))
        assert sum(r['name']=='Pane' and r['floor']==f for r in rows)==(2 if f==1 else 4)
    parents={r['name']:r for r in rows if not r['parent']}
    for r,A in zip(rows,boxes):
        if r['parent']:assert parents[r['parent']]['floor']==r['floor']
        if r['slide']:
            assert r['floor']==1 and abs(r['slide'])==3.75 and r['slide']*r['center'][0]<0
            assert abs(r['center'][0]-r['slide'])-r['size'][0]/2>=3.75
            assert A[:,1,1].max()<=-15+1e-6
            if check_door_sweep:check_slide_sweep(r,A,boxes)
        if r['mesh']=='Rim':assert r['floor']==3 and A[:,2,0].min()==36 and A[:,2,1].max()<=38
        if r['mesh'] in ('Stairs','LowerLanding','UpperLanding'):
            assert A[:,0,1].max()<=19 and A[:,0,0].min()==15
            assert any(q['kind']=='Panel' and q['floor']==r['floor'] and q['center'][0]==14.5 and
                np.any(((np.minimum(A[:,None,1:,1],B[None,:,1:,1])-np.maximum(A[:,None,1:,0],B[None,:,1:,0]))>.001).all(2))
                for q,B in zip(rows,boxes))
    print('Verified floors 1-3, clear doorway, direct escape contacts, roof and support',flush=True)

SHOPS['BrickApartments']=(brick_apartments,[(suffix,[brick,'888993','434B59','3A404D','252A33','B5B2A8','979593','585D67'])
    for suffix,brick in [('', 'C55235'),('Tan','D4A26E'),('Brown','744330')]])


def hotel():
    global level
    brick_apartments()
    level=1
    canvas_awning('Awning',9.68,(5,))
    put('Awning','Awning',(0,-15.9,9.855),decor=True)
    box('Sign',5)
    # The two sign sections meet at the floor seam, with one wall supporting each.
    for level,z in [(2,18.65),(3,29.35)]:
        put('Sign','Sign',(-12.8,-15.27,z),(2.55,.54,10.7),decor=True)
    verify_apartments(decor=(1,3,10))


SHOPS['Hotel']=(hotel,[(suffix,[wall,'C7BCA8','434B59','3A404D','252A33',accent,'979593','585D67'])
    for suffix,wall,accent in [('', 'F0DFC1','A43C55'),('Sage','F6EAD0','52765E'),
                               ('Blue','E8D7B6','385A84')]])


def hospital():
    global level
    brick_apartments()
    level=1
    solid('Awning',[(0,9.6,0,2.9,0,.21,1),(0,9.6,0,2.9,.21,1.20,5),
                    (0,9.6,0,2.9,1.20,1.46,1)])
    put('Awning','Awning',(0,-16.45,10.18),decor=True)
    box('Sign',5)
    put('Sign','Sign',(0,-15.27,11.45),(8.6,.54,.96),decor=True)
    level=3
    # The crossbar splits at the wall seam, so each half of the H has its own support.
    for side in (-1,1):
        put('Sign','MedicalMark',(side*1.65,-15.225,30.1),(.70,.85,4.60),decor=True)
        put('Sign','MedicalMark',(side*.65,-15.225,30.1),(1.30,.85,.80),decor=True)
    verify_apartments(decor=(2,2,13),check_door_sweep=True)


SHOPS['Hospital']=(hospital,[(suffix,[wall,'BBD9EC','41617D','4E7188','344A60',accent,'C1C9CE','616D7B'])
    for suffix,wall,accent in [('', 'F2F6F8','347CB8'),('Glacier','E8F3FD','4D91D3'),
                               ('Ivory','FCF9F1','3B849B')]])


def school():
    global level
    brick_apartments()
    box('Sign',5)
    level=1
    put('Sign','Sign',(0,-15.27,11.12),(9.1,.54,1.52),decor=True)
    for level in (2,3):
        z=12*(level-1)+1.02
        for x in (-7.5,7.5):
            put('Sign','Belt',(x,-15.19,z),(14.6,.38,.48),decor=True)
    # One solid, gabled clock tower sits fully inside a single roof slab.
    outline=[(-2.7,0),(2.7,0),(2.7,.55),(2.24,.55),(2.24,4.56),(2.7,4.56),
             (0,6.4),(-2.7,4.56),(-2.24,4.56),(-2.24,.55),(-2.7,.55)]
    vertices=[(x,y,z) for y in (-1.8,1.8) for x,z in outline]
    n=len(outline)
    faces=[tuple(range(n)),tuple(reversed(range(n,2*n)))]
    for i in range(n):
        j=(i+1)%n
        faces.append((i,i+n,j+n,j))
    mesh('Clock',vertices,faces,['clock',1]+[4 if i in (0,1,5,6,10) else 1 for i in range(n)])
    put('Clock','Clock',(6,-5.4,39.2),decor=True)
    verify_apartments(decor=(1,4,12),check_door_sweep=True)


SHOPS['School']=(school,[(suffix,[wall,'EAD5B0','494A51','444A56','363842',accent,'A29C8B','61636B'])
    for suffix,wall,accent in [('', 'AB4B3F','F0D7A4'),('Clay','C1664D','F6E5C6'),
                               ('Russet','8C403B','EAD0A8')]])


def library():
    global level
    brick_apartments()
    level=1
    # The upper capital anchors to one window wall. The shaft leaves room behind it for the sliding leaf.
    solid('Pilaster',[(0,1.2,0,.85,0,.55,1),(.16,1.04,.10,.76,.55,9.55,1),
                      (0,1.2,0,.90,9.55,9.88,1),(0,1.2,0,1.45,9.88,10.75,1)])
    for side in (-1,1):
        put('Pilaster','Pilaster',(side*5.82,-15.525,5.375),decor=True)
    vertices=[(x,y,z) for z in (0,1) for x,y in ((0,0),(1,0),(1,1),(0,1))]
    faces=[(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]
    mesh('Sign',vertices,faces,[5,1,5,5,'book_spine',1])
    put('Sign','Sign',(0,-15.27,11.12),(9.1,.54,1.52),decor=True)
    level=3
    # Reversing the sign mesh exposes the spine and keeps all volumes on one slab.
    for x,width,height in ((2.25,2.85,4.75),(5.55,3.15,6.4),(8.63,2.64,5.4)):
        put('Sign','Book',(x,-5.6,36+height/2),(width,5,height),2,decor=True)
    verify_apartments(decor=(3,2,12),check_door_sweep=True)


SHOPS['Library']=(library,[(suffix,[wall,'F5EBD6','464F55','394650','394149',accent,'B3AB9C','61676D'])
    for suffix,wall,accent in [('', 'E8DBC0','2F5D57'),('Pearl','DFE3DF','405879'),
                               ('Limestone','DDCAA7','74515B')]])


def town_houses():
    global level
    brick_apartments()
    # Ground hoods and roof pediments share one closed gable mesh with two painted faces.
    outline=[(-4,0),(4,0),(4,.24),(0,1.65),(-4,.24)]
    vertices=[(x,y,z) for y in (-.9,.9) for x,z in outline]
    n=len(outline)
    faces=[tuple(range(n)),tuple(reversed(range(n,2*n)))]
    for i in range(n):
        j=(i+1)%n
        faces.append((i,i+n,j+n,j))
    mesh('Awning',vertices,faces,[0,4,1,5,5,5,5])
    level=1
    for side in (-1,1):
        put('Awning','Awning',(side*10,-15.9,10.80),(7.8,1.8,1.65),
            0 if side<0 else 2,decor=True)
    box('Sign',5)
    put('Sign','Sign',(0,-15.27,11.12),(8.4,.54,1.42),decor=True)
    level=3
    for side in (-1,1):
        put('Awning','Gable',(side*7,-6,37.7),(10.8,4.2,3.4),
            0 if side<0 else 2,decor=True)
    verify_apartments(decor=(3,2,11),check_door_sweep=True)


SHOPS['TownHouses']=(town_houses,[(suffix,[left,'F5E9D5','4F545D','3C434E',right,accent,'AAA397','5E6573'])
    for suffix,left,right,accent in [('', 'B2CDB9','E7B398','4F566C'),
        ('Harbor','AFC7E1','E7CD94','3F6070'),('Berry','E1B3C1','B9CCD8','66566D')]])


def brick_apartments2():
    global level
    brick_apartments(exterior_escape=False)
    # Low railings keep the balcony completely below the existing window opening.
    railing=[(0,7.4,0,2.2,0,.42,5),(0,7.4,0,.3,1.54,1.81,4)]
    for x in (0,2.35,4.75,7.1):
        railing.append((x,round(x+.3,3),0,.3,.42,1.54,4))
    for x in (0,7.1):
        end=round(x+.3,3)
        railing.extend([(x,end,1.8,2.1,.42,1.54,4),
                        (x,end,.3,2.1,1.54,1.81,4)])
    solid('Balcony',railing)
    for level in (2,3):
        floor_height=12*(level-1)
        for x in (-7.5,7.5):
            put('Balcony','Balcony',(x,-16.1,floor_height+1),decor=True)
    level=1
    canvas_awning('Awning',9.68,(5,))
    put('Awning','Awning',(0,-15.9,9.855),decor=True)
    box('Sign',5)
    put('Sign','Sign',(0,-15.27,11.18),(8.4,.54,1.38),decor=True)
    verify_apartments(decor=(2,2,10))


SHOPS['BrickApartments2']=(brick_apartments2,[(suffix,[wall,'E7E1D1','45434D','45434D','344854',accent,'A8A5A0','60636B'])
    for suffix,wall,accent in [('', 'B2D2C0','497F79'),('Periwinkle','C4C7E6','646999'),
                               ('Peach','F1C8AF','A65D57')]])


def hotel2():
    global level
    brick_apartments()
    canvas_awning('Awning',8,(5,1,5,1,5))
    for level in (1,2,3):
        x=10 if level==1 else 7.5
        z=12*(level-1)+10.4
        for side in (-1,1):
            put('Awning','Awning',(side*x,-15.9,z),decor=True)
    level=1
    box('Sign',5)
    put('Sign','Sign',(0,-15.27,10.86),(9.1,.54,1.64),decor=True)
    verify_apartments(decor=(3,4,11))


SHOPS['Hotel2']=(hotel2,[(suffix,[wall,'F5E1BD','47404A','40394D','302B36',accent,'9F9489','615B63'])
    for suffix,wall,accent in [('', 'C49169','783E62'),('Terracotta','BD806D','3F6275'),
                               ('Sandstone','DCB783','955143')]])

if __name__=='__main__':
    import sys
    targets=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['BrickApartments']
    if targets==['--sheets']:
        for name,(_,variants) in SHOPS.items():
            regions={}
            atlas(variants)
    else:
        for label in targets:build(label,*SHOPS[label])

