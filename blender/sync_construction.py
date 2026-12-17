"""Rebuild Rojo templates from the Blender manifest and approved mesh IDs."""
from pathlib import Path
import json
root = Path(__file__).resolve().parent
assets = json.loads((root/'export/ConstructionAssets.json').read_text())
boards = json.loads((root/"export/PlankAssets.json").read_text())
items = json.loads((root/'export/ConstructionKit.json').read_text())
# The dedicated worksite file replaces the original blockout scenery.
worksite = json.loads((root/'export/WorksiteAssets.json').read_text())
sizes = json.loads((root/'export/Worksite.json').read_text())
items = [i for i in items if i['level'] or i['section'] not in sizes]
for name,size in sizes.items():
    items.append(dict(name=name,section=name,source=name,kind=name,level=0,
                      center=[0,size[1]/2,0],size=size,material='Site'))
def frame(pos):
    return dict(CFrame=dict(position=pos,orientation=[[1,0,0],[0,1,0],[0,0,1]]))
for level in range(4):
    sections={}
    for item in items:
        if item['level']!=level: continue
        section=item['section']
        parts=sections.setdefault(section,[])
        # Studio turns glTF mesh-local space 180 degrees about Y during import.
        x,y,z=item['center']
        timber = level > 0 and item["material"] == "Wood"
        library = worksite if item["material"]=="Site" else boards if timber else assets
        color = [round(int(item["color"][j:j+2],16)/255,5) for j in (0,2,4)] if timber else [1,1,1]
        parts.append(dict(name=item['name'] if level else section,className='MeshPart',
            attributes=dict(Resource=item["material"],Kind=item["kind"]),properties=dict(
                MeshId=library['meshes'][item['source']],TextureID='' if timber else library.get('texture',''),
                InitialSize=item['size'],Size=item['size'],DoubleSided=True,Anchored=True,
                Color=color,CFrame=frame([-x,y,-z]))))
        if timber:
            # TextureID alone ignores the wood stain. SurfaceAppearance multiplies
            # the shared grayscale grain by the individual plank's color.
            parts[-1]['children']=[dict(name='Timber',className='SurfaceAppearance',
                properties=dict(ColorMap=library['texture'],Color=color))]
    if level:
        groups=[]
        for section,children in sections.items():
            stage=next(p['stage'] for p in items if p['level']==level and p['section']==section)
            groups.append(dict(name=section,className='Folder',attributes=dict(Stage=stage,Work=3),children=children))
        model=dict(className='Model',properties=dict(WorldPivot=frame([0,0,0])),
                   children=[dict(name='Pieces',className='Folder',children=groups)])
        path=root.parent/f'src/buildings/ShackLevel{level}.model.json'
    else:
        model=dict(className='Folder',children=[v[0] for v in sections.values()])
        path=root.parent/'src/buildings/SiteKit.model.json'
    path.write_text(json.dumps(model,indent=2)+'\n')
