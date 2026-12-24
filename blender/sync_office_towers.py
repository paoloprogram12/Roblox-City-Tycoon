"""Generate the two Rojo models from Blender bounds and approved Roblox kit IDs."""
from collections import Counter
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DEST = ROOT.parent / "src/shared/CityBuildings"


def frame(position, turn=0):
    c, s = [(1,0), (0,1), (-1,0), (0,-1)][turn]
    return dict(CFrame=dict(position=position, orientation=[[c,0,s],[0,1,0],[-s,0,c]]))


def folder(name):
    return dict(className="Folder", name=name, children=[])


def generate(style, count):
    name = "OfficeTower" + style
    data = json.loads((ROOT / "export" / (name + ".json")).read_text())
    kit = json.loads((ROOT / "export" / (name + "Assets.json")).read_text())
    assert set(kit["meshes"]) == set(data["triangles"])
    assert len(set(kit["meshes"].values())) <= 12
    pieces, decor = folder("Pieces"), folder("Decor")
    floors = [folder(f"Floor{i+1:02}") for i in range(count)]
    pieces["children"] = floors
    triangles = 0
    for row in data["items"]:
        key, level = row["mesh"], row["floor"]
        solid = level > 0
        target = floors[level-1] if solid else decor
        x,y,z = row["center"]
        w,d,h = row["size"]
        size = [w,h,d]
        initial = kit["sizes"][key]
        assert key == "Coping" or all(abs(a-b)<.001 for a,b in zip(size,initial)) or (
            key in ("Window","Lobby") and row["turn"]%2 and
            all(abs(a-b)<.001 for a,b in zip(size[1:],initial[1:])))
        triangles += data["triangles"][key]
        part = dict(name=row["name"], className="MeshPart", properties=dict(
            MeshId=kit["meshes"][key], TextureID=kit["texture"], Color=[1,1,1],
            Size=size, InitialSize=initial, Anchored=True, CanTouch=False,
            CanQuery=solid, CanCollide=solid, CFrame=frame([-x,z,y],row["turn"])))
        if row["kind"] == "Panel":
            # Enable smooth alpha blending while the atlas keeps trim opaque.
            part["properties"].update(Transparency=.02, TextureID="", DoubleSided=False)
            part["children"] = [dict(name="WindowFinish", className="SurfaceAppearance",
                properties=dict(ColorMap=kit["texture"], AlphaMode="Transparency"))]
        if solid:
            part["attributes"] = dict(Floor=level, Kind=row["kind"], Material=row["material"])
        target["children"].append(part)
    for floor in floors:
        assert Counter(p["attributes"]["Kind"] for p in floor["children"]) == dict(Column=9, Slab=4, Panel=16)
    model = dict(className="Model", properties=dict(WorldPivot=frame([0,0,0])), children=[pieces,decor])
    # Rojo live sync can skip WorldPivot. Pin the origin to the ground-floor center post.
    post = next(p for p in floors[0]["children"] if p["name"] == "Column_004")
    post["properties"]["PivotOffset"] = frame([0,-5.5,0])
    post["attributes"]["Rojo_Id"] = name + "Origin"
    model["attributes"] = dict(Rojo_Target_PrimaryPart=name + "Origin")
    DEST.mkdir(exist_ok=True)
    (DEST / (name+".model.json")).write_text(json.dumps(model, indent=2)+"\n")
    print(name, count*29, len(decor["children"]), len(set(kit["meshes"].values())), triangles)


if __name__ == "__main__":
    generate("Glass",11)
    generate("Concrete",8)
