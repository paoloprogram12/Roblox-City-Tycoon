"""Writes the city templates for the small shops (src/shared/CityBuildings) from small_shops.py's
exports. It works like sync_city_blocks.py, but these have one door wall in the middle of the front.
"""
import sync_city_blocks as city

DOORWAY = (7.5, 9.25)  # how wide and high the hole in the door wall is


def colliders(part, item):
    """Live sync gives every mesh a plain box, which would close the doorway. So the door wall
    itself isn't solid; three boxes round the hole are."""
    if item['mesh'] != 'Door':
        return
    part['properties'].update(CanCollide=False, CanQuery=False)
    x, y, z = part['properties']['CFrame']['CFrame']['position']
    width, height, deep = part['properties']['Size']
    side = (width - DOORWAY[0]) / 2
    boxes = [([x + s * (width - side) / 2, DOORWAY[1] / 2, z], [side, DOORWAY[1], deep]) for s in (-1, 1)]
    boxes.append(([x, (DOORWAY[1] + height) / 2, z], [width, height - DOORWAY[1], deep]))
    for i, (center, size) in enumerate(boxes, 1):
        part.setdefault('children', []).append(dict(
            name=f'Collider_{i}', className='Part', attributes=dict(part['attributes'], Helper=True),
            properties=dict(Anchored=True, CanTouch=False, CanCollide=True, CanQuery=True,
                            Transparency=1, CastShadow=False, CFrame=city.frame(center), Size=size)))


if __name__ == '__main__':
    city.colliders = colliders
    for name in ['CornerStore', 'BrickApartments']:
        city.generate(name)
