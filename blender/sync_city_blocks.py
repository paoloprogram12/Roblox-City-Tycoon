"""Generate only the three new city templates from validated Blender manifests and Roblox IDs."""
from pathlib import Path
import json, math
from collections import Counter

ROOT=Path(__file__).resolve().parent
DEST=ROOT.parent/'src/shared/CityBuildings'

def frame(position,turn=0):
    c,s=[(1,0),(0,1),(-1,0),(0,-1)][turn]
    return dict(CFrame=dict(position=position,orientation=[[c,0,s],[0,1,0],[-s,0,c]]))

def folder(label):
    return dict(name=label,className='Folder',children=[])

def colliders(part, item):
    """Live Rojo imports use Box fidelity even for concave MeshParts.
    Only the invisible helpers collide. CitySmash removes them with the parent.
    """
    key=item['mesh']
    if key not in ('DoorL','DoorR','EntryDeck','ExitDeck','Ramp'):
        return
    props=part['properties']
    props.update(CanCollide=False,CanQuery=False)
    x,y,z=props['CFrame']['CFrame']['position']
    def add(center,size,pitch=0):
        cf=frame(center)
        if pitch:
            c,s=math.cos(pitch),math.sin(pitch)
            cf['CFrame']['orientation']=[[1,0,0],[0,c,-s],[0,s,c]]
        children=part.setdefault('children',[])
        children.append(dict(name='Collider_'+str(len(children)+1),className='Part',
            attributes=dict(part['attributes'],Helper=True),
            properties=dict(Anchored=True,CanTouch=False,CanCollide=True,CanQuery=True,
                            Transparency=1,CastShadow=False,CFrame=cf,Size=size)))
    if key.startswith('Door'):
        width=props['Size'][0]
        sign=1 if x>0 else -1
        add([sign*(width+7.5)/2,4.625,z],[width-7.5,9.25,1])
        add([x,10.625,z],[width,2.75,1])
    elif key=='Ramp':
        # Flush riding surface from (z=-22,y=base) to (z=22,y=base+12).
        pitch=-math.atan(12/44)
        add([x,y-.18*math.cos(pitch),z-.18*math.sin(pitch)],
            [12,.36,math.hypot(44,12)],pitch)
    else:
        add([1,y,z],[2,1,38])
        add([20.5,y,z],[13,1,38])
        add([8,y,math.copysign(30,z)],[12,1,16])


def prepare(name, items):
    """Another script can change the pieces before they're written (see sync_small_shops.py)."""
    return items


def generate(name):
    def read(suffix):
        return json.loads((ROOT/'export'/(name+suffix+'.json')).read_text())
    manifest,kit=read(''),read('Assets')
    assert set(kit['meshes'])==set(manifest['triangles']) and len(kit['meshes'])<=16
    pieces,decor=folder('Pieces'),folder('Decor')
    floors={}; parents={}
    counts=Counter()
    for item in prepare(name,manifest['items']):
        key=item['mesh']; label=item['name']; floor=item['floor']
        x,y,z=item['center']; w,d,h=item['size']
        center=[-x,z,y]
        helper=item['parent']
        solid=item['kind']!='Decor'
        counts['helpers' if helper else 'pieces' if solid else 'decor']+=1
        props=dict(Anchored=True,CanTouch=False,CanQuery=solid and not helper,
                   CanCollide=solid and (not helper or label=='DoorGlass'),
                   Size=[w,h,d],InitialSize=kit['sizes'][key],
                   MeshId=kit['meshes'][key],TextureID=kit['texture'],
                   Color=[1,1,1],CFrame=frame(center,item['turn']))
        attrs=dict(Floor=floor,Kind=item['kind'],Material=item['material'])
        part=dict(className='MeshPart',name=label,properties=props,attributes=attrs)
        if helper:
            attrs['Helper']=True
            if item['slide']:
                attrs['Slide']=item['slide']
                props['Tags']={'Tags':['CityDoor']}
            parents[helper].setdefault('children',[]).append(part)
        elif solid:
            floors.setdefault(floor,folder(f'Floor{floor:02}'))['children'].append(part)
            parents[label]=part
        else:
            decor['children'].append(part)
        if key=='Pane':
            props.update(TextureID='',Transparency=.02,CastShadow=False,DoubleSided=False)
            part['children']=[dict(name='WindowFinish',className='SurfaceAppearance',
                properties=dict(ColorMap=kit['texture'],AlphaMode='Transparency'))]
        colliders(part,item)
    pieces['children']=list(floors.values())
    # Explicit fallback for Studio sync versions that ignore WorldPivot.
    anchor=floors[1]['children'][0]
    post=anchor['properties']
    post['PivotOffset']=frame([-v for v in post['CFrame']['CFrame']['position']])
    anchor['attributes']['Rojo_Id']=name+'Origin'
    model=dict(className='Model',properties=dict(WorldPivot=frame([0,0,0])),
               attributes=dict(Rojo_Target_PrimaryPart=name+'Origin'),children=[pieces,decor])
    path=DEST/(name+'.model.json')
    path.write_text(json.dumps(model,indent=2)+'\n')
    print(name,dict(counts),'triangles',sum(manifest['triangles'][r['mesh']] for r in manifest['items']))

if __name__=='__main__':
    DEST.mkdir(exist_ok=True)
    for name in ['BrickTower','SteppedTower','ParkingGarage']:
        generate(name)
