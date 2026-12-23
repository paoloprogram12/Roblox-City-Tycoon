"""Generate the Studio template from Blender-space bounds and uploaded mesh IDs."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent
IDENTITY = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]


def frame(position):
    return dict(CFrame=dict(position=position, orientation=IDENTITY))


def template(items, assets):
    sections = {}
    decor = dict(name="Decor", className="Folder", attributes=dict(Stage=0), children=[])
    for item in items:
        if item["role"] == "Decor":
            folder = decor
        else:
            folder = sections.setdefault(item["section"], dict(
                name=item["section"], className="Folder",
                attributes=dict(Stage=item["stage"], Work=3), children=[]))
        x, y, z = item["center"]
        w, d, h = item["size"]
        # The GLB importer flips Blender X and makes Z the vertical axis.
        attrs = {key: item[key.lower()] for key in ("Section", "Stage", "Material", "Kind", "Role")}
        attrs["Resource"] = item["material"]
        if item["kind"] == "RoofBoard":
            attrs["Span"] = True  # needs both beams, or it falls (shared/Structure)
        folder["children"].append(dict(
            name=item["name"], className="MeshPart", attributes=attrs,
            properties=dict(MeshId=assets["meshes"][item["name"]], TextureID=assets["texture"],
                            InitialSize=[w, h, d], Size=[w, h, d], Color=[1, 1, 1],
                            Anchored=True, CanCollide=folder is not decor, CanTouch=False,
                            CanQuery=folder is not decor, CFrame=frame([-x, z, y]))))
    pieces = dict(name="Pieces", className="Folder", children=list(sections.values()))
    return dict(className="Model", properties=dict(WorldPivot=frame([0, 0, 0])),
                children=[pieces, decor])


if __name__ == "__main__":
    items = json.loads((ROOT / "export/VendorStand.json").read_text())
    assets = json.loads((ROOT / "export/VendorStandAssets.json").read_text())
    path = ROOT.parent / "src/buildings/VendorStand.model.json"
    path.write_text(json.dumps(template(items, assets), indent=2) + "\n")
