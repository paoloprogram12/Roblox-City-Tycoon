"""Rebuild the placeable House from the approved Blender manifest and Studio mesh IDs."""
import json
from pathlib import Path
root=Path(__file__).resolve().parent
def load(file):
    return json.loads((root/'export'/(file+'.json')).read_text())
def frame(x,y,z):
    return {'CFrame':dict(position=[x,y,z],orientation=[[1,0,0],[0,1,0],[0,0,1]])}
assets=load('HouseAssets')
kit=load('HouseKit')
folders={}
for r in load('House'):
    name,kind,section,stage=r['name'],r['kind'],r['section'],r['stage']
    x,y,z=r['center']
    key=kit[name]
    assert max(abs(a-b) for a,b in zip(assets['sizes'][key],r['size']))<.001,name
    group={1:'Foundation',2:section+' Frame',3:section+' Siding',4:'Trusses',
           5:'Roof Deck' if kind=='RoofDeck' else 'Roof Trim' if kind=='RoofTrim' else
           'Ridge' if abs(z)<.2 else ('Front Roofing' if z>0 else 'Back Roofing'),
           6:section+' Openings',7:'Ceiling' if section=='Inside' else section+' Drywall',8:'Floor'}[stage]
    folder=folders.setdefault(group,dict(name=group,className='Folder',attributes=dict(Stage=stage,Work=3),children=[]))
    assert folder['attributes']['Stage']==stage
    resource={'Slab':'Stone','Shingle':'Metal','Window':'Metal'}.get(kind,'Wood')
    role='Frame' if kind in ('Slab','Stud','Truss','RoofDeck','FloorPlank') else 'Skin'
    attr=dict(Kind=kind,Resource=resource,Role=role,Section=section,Material=r['material'])
    if kind=='RoofDeck':
        attr.update(SupportKind='Truss',Span=True)
    elif kind in ('Shingle','RoofTrim'):
        attr['SupportKind']='RoofDeck'
    # Pieces you walk through need a real hole. The rest is fine as a simple solid shape.
    doorway=section=='Front' and abs(x)<.01 and kind in ('Board','DoorFrame','Drywall')
    rgb=[int(r['color'][i:i+2],16)/255 for i in (0,2,4)]
    props=dict(Anchored=True,CanCollide=True,DoubleSided=True,
               Color=[1,1,1] if kind in ('Window','Door') else rgb,
               MeshId=assets['meshes'][key],Size=r['size'],InitialSize=assets['sizes'][key],CFrame=frame(-x,y,-z))
    if doorway:
        props['CollisionFidelity']='PreciseConvexDecomposition'
    if kind=='Door':
        props['PivotOffset']=frame(2+x,.7-y,-9.06+z)
    if kind=='Slab':
        props['PivotOffset']=frame(0,-y,0)
        attr['Rojo_Id']='HouseOrigin'
    folder['children'].append(dict(name=name,className='MeshPart',attributes=attr,properties=props))
model=dict(className='Model',attributes=dict(Rojo_Target_PrimaryPart='HouseOrigin'),
    properties=dict(WorldPivot=frame(0,0,0)),children=[dict(name='Pieces',className='Folder',children=list(folders.values()))])
(root.parent/'src/buildings/House.model.json').write_text(json.dumps(model,indent=2)+'\n')
print(len(folders),len(kit))
