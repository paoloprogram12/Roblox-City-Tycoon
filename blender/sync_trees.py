"""Convert the Blender oak layout to Rojo templates without baking the gallery spacing."""
import json
from math import cos, sin
from pathlib import Path

root=Path(__file__).resolve().parent
layout=json.loads((root/'export/Trees.json').read_text())
assets=json.loads((root/'export/TreeAssets.json').read_text())
models=[]
for name,pieces in layout.items():
    children=[]
    counts={'Log':0,'Crown':0}
    for piece in pieces:
        role=piece['role']
        counts[role]+=1
        c,s=cos(piece['yaw']),sin(piece['yaw'])
        frame=dict(position=piece['position'],orientation=[[c,0,s],[0,1,0],[-s,0,c]])
        size=[a*b for a,b in zip(piece['initial'],piece['scale'])]
        props=dict(MeshId=assets['meshes'][piece['source']],TextureID=assets['texture'],
                   InitialSize=piece['initial'],Size=size,Color=[1,1,1],CFrame=dict(CFrame=frame),
                   Anchored=True,CanTouch=False,CanQuery=role=='Log',CanCollide=role=='Log',
                   DoubleSided=True)
        children.append(dict(name=role+str(counts[role]),className='MeshPart',
                             attributes=dict(TreePart=role),properties=props))
    models.append(dict(name=name,className='Model',children=children))
path=root.parent/'src/shared/Oaks.model.json'
path.write_text(json.dumps(dict(className='Folder',children=models),indent=2)+'\n')
