"""Writes the city templates for the small shops (src/shared/CityBuildings) from small_shops.py's
exports. It works like sync_city_blocks.py, but these have one door wall in the middle of the front.
"""
import sync_city_blocks as city

DOORWAY = (7.5, 9.25)  # how wide and high the hole in the door wall is
EDGES = dict(Canopy=2.83, Rim=1.4)  # how wide the L-shaped roof edges are
VENUES = ['FireStation', 'Bank', 'MovieTheater', 'Arcade', 'PoliceStation', 'DonutShop', 'PizzaPlace', 'BowlingAlley',
          'GasStation', 'BurgerPlace', 'IceCreamShop', 'PetStore', 'ToyStore', 'Gym', 'Laundromat', 'CarWash']
TALL = ['Hotel', 'Hospital', 'School', 'Library', 'TownHouses']  # 3 floors, built like the brick apartments
HULLS = ('Pediment', 'Bell', 'Ball', 'SirenRed', 'SirenBlue', 'DonutLeft', 'DonutRight', 'SliceLeft', 'SliceRight',
         'PinLeft', 'PinRight', 'Awning', 'Clock', 'Pump', 'Hose', 'BurgerLeft', 'BurgerRight', 'ConeLeft', 'ConeRight',
         'BoneLeft', 'BoneRight', 'ToyBlocksLeft', 'ToyBlocksRight', 'DumbbellLeft', 'DumbbellRight',
         'WasherLeft', 'WasherRight', 'Car', 'Wheel', 'Bubble')  # trim that needs its own shape, not a box
ON_DOOR = ('Sign', 'Marquee', 'Pediment', 'Bulb')  # comes down with the door wall
STRIPS = ('Rim', 'Base', 'Pink', 'Aqua')  # plain boxes, so they can be cut
held_by = {}  # trim -> the walls or roof pieces it falls with
# What the big pieces of trim are fixed to in their own corner of the building (see CitySmash).
FIXED_TO = dict(Canopy='Both', BaseTrim='Panel', BaseTrimLeft='Panel', BaseTrimRight='Panel',
                Belt='Panel', Gable='Slab', RoofSheet='Slab')


def away(a, b):
    """How far a's middle is from b's box."""
    w, d = b['size'][:2] if b['turn'] % 2 == 0 else b['size'][1::-1]
    return max(abs(a['center'][0] - b['center'][0]) - w / 2, 0) + max(abs(a['center'][1] - b['center'][1]) - d / 2, 0)


def tall(items):
    """Like the brick apartments, but every strip, sign, awning and thing on the roof falls with what it's on."""
    for item in items:
        if item['mesh'] in ('Rim', 'Sign', 'Awning', 'Pilaster', 'Clock'):
            kind = 'Slab' if item['center'][2] > 36 else 'Panel'
            on = [i for i in items if i['kind'] == kind and i['floor'] == item['floor'] and not i['parent']]
            held_by[item['name']] = min(on, key=lambda i: away(item, i))['name']
    return items


def prepare(name, items):
    """The newer shops say exactly what every bit of trim is fixed to. A strip along a whole side is
    cut in half, one for each wall, so it doesn't hang across the hole when one of them is gone."""
    held_by.clear()
    if name in TALL:
        return tall(items)
    if name not in VENUES:
        return items
    halves = []
    for item in items:
        if item['mesh'] in STRIPS and item['size'][0] > 16:
            width = item['size'][0] / 2
            for i, way in enumerate((-1, 1)):
                center = list(item['center'])
                center[item['turn'] % 2] += way * width / 2
                halves.append(dict(item, name=item['name'] + 'ab'[i], center=center, size=[width] + item['size'][1:]))
        else:
            halves.append(item)
    walls = [i for i in items if i['kind'] == 'Panel' and not i['parent']]
    slabs = [i for i in items if i['kind'] == 'Slab']
    door = next(i for i in walls if i['mesh'] == 'Door')

    for item in halves:
        if item['kind'] != 'Decor':
            continue
        if item['mesh'] in ON_DOOR:
            on = [door]
        elif item['mesh'] == 'Rim':
            on = [min(slabs, key=lambda s: away(item, s))]
        elif item['center'][2] > 12:  # stands on the roof
            on = [s for s in slabs if all(abs(item['center'][k] - s['center'][k]) < 7 + item['size'][k] / 2 - .3 for k in (0, 1))]
        else:
            on = [min(walls, key=lambda w: away(item, w))]
        held_by[item['name']] = ' '.join(i['name'] for i in on)
    return halves


def colliders(part, item):
    """Live sync gives every mesh a plain box, which would close the doorway. So the door wall
    itself isn't solid; three boxes round the hole are. A diner's roof edge is L-shaped, so it gets
    a box along each side. A sloping roof is solid in its own shape (see CityBuildings)."""
    if item['mesh'] in FIXED_TO:
        part['attributes']['FixedTo'] = FIXED_TO[item['mesh']]
    if item['mesh'] in ('Gable', 'RoofSheet'):
        part['attributes']['Sloped'] = True
    if item['name'] in held_by:
        part['attributes']['HeldBy'] = held_by[item['name']]
        part['attributes']['Sloped'] = item['mesh'] in HULLS or None
        part['attributes'] = {k: v for k, v in part['attributes'].items() if v is not None}
    if item['mesh'] == 'Canopy' or item['mesh'] == 'Rim' and item['size'][0] == item['size'][1]:
        edge = EDGES[item['mesh']]
        part['attributes']['Corner'] = True if item['mesh'] == 'Rim' else None
        part['attributes'] = {k: v for k, v in part['attributes'].items() if v is not None}
        width, height, _ = part['properties']['Size']
        out = (width - edge) / 2
        x, y, z = part['properties']['CFrame']['CFrame']['position']
        c, s = [(1, 0), (0, 1), (-1, 0), (0, -1)][item['turn']]
        for i, (dx, dz, size) in enumerate([(-out, 0, [edge, height, width]), (0, out, [width, height, edge])], 1):
            part.setdefault('children', []).append(dict(
                name=f'Collider_{i}', className='Part', attributes=dict(part['attributes'], Helper=True),
                properties=dict(Anchored=True, CanTouch=False, CanCollide=True, CanQuery=False,
                                Transparency=1, CastShadow=False, Size=size,
                                CFrame=city.frame([x + c * dx + s * dz, y, z - s * dx + c * dz], item['turn']))))
        return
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
    city.colliders, city.prepare = colliders, prepare
    for name in ['CornerStore', 'BrickApartments', 'Diner', 'Warehouse'] + TALL + VENUES:
        city.generate(name)
