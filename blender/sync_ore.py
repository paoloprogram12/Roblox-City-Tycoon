"""Generate stone and iron targets from the Blender layout and Roblox asset IDs."""
import json
from pathlib import Path

root = Path(__file__).resolve().parent


def sync(name_prefix, folder, attribute):
    layout = json.loads((root/f'export/{name_prefix}.json').read_text())
    assets = json.loads((root/f'export/{name_prefix}Assets.json').read_text())
    models = []
    for name, parts in layout.items():
        children = []
        for part in parts:
            frame = dict(position=part['position'], orientation=[[1,0,0],[0,1,0],[0,0,1]])
            props = dict(MeshId=assets['meshes'][part['name']], TextureID=assets['texture'],
                         Size=part['size'], InitialSize=part['size'], Color=part.get('color', [1,1,1]),
                         Anchored=True, CanCollide=True, CanTouch=False, DoubleSided=True,
                         CFrame=dict(CFrame=frame))
            children.append(dict(name=part['name'], className='MeshPart', properties=props,
                                 attributes={attribute: part['role']}))
        models.append(dict(name=name, className='Model', children=children))
    path = root.parent/f'src/shared/{folder}.model.json'
    path.write_text(json.dumps(dict(className='Folder', children=models), indent=2)+'\n')


sync("IronOre", "IronOre", "OrePart")
sync("Stone", "Stones", "StonePart")
