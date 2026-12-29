-- A first draft of the map in plain shapes, to walk around and get the sizes right: the hub, the
-- city's blocks and the roads. The sizes are in shared/MapLayout.
-- What the trees, benches and lamps look like is in MapDecor.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapLayout = require(ReplicatedStorage.Shared.MapLayout)
local CollisionGroups = require(script.Parent.CollisionGroups)
local Hitboxes = require(script.Parent.Hitboxes)
local MapDecor = require(script.Parent.MapDecor)

local PAVING, SIDEWALK = Color3.fromRGB(196, 182, 160), Color3.fromRGB(169, 165, 156)
local COUNTRYSIDE = Color3.fromRGB(84, 112, 72)
local OLD_TOWN = { Color3.fromRGB(150, 104, 74), Color3.fromRGB(134, 92, 70), Color3.fromRGB(170, 128, 92), Color3.fromRGB(120, 100, 84) }
local MIDTOWN = { Color3.fromRGB(168, 96, 78), Color3.fromRGB(186, 150, 116), Color3.fromRGB(150, 140, 128) }
local DOWNTOWN = { Color3.fromRGB(120, 138, 158), Color3.fromRGB(146, 160, 172), Color3.fromRGB(100, 116, 138) }

local ASPHALT, PAINT = Color3.fromRGB(55, 60, 68), Color3.fromRGB(252, 186, 65)
local WALKWAY = 5 -- how wide the sidewalk beside a road is
local PARK_CHANCE = 0.12 -- city blocks that are a park instead

local rng = Random.new(7) -- the same city every time

local map = Instance.new("Folder")
map.Name = "Map"

local function block(name: string, size: Vector3, floor: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.Position = floor + Vector3.yAxis * size.Y / 2 -- stands on the point
	part.Color, part.Material = color, material
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part.Parent = map
	return part
end

------------------------------------------------------------------------------------------
-- Ground and hub
------------------------------------------------------------------------------------------

-- The road surface: everything else sits on top of it. A single part can't be this big, so it's
-- the baseplate and three copies of it.
local baseplate = workspace:WaitForChild("Baseplate") :: BasePart
local EDGE = MapLayout.EDGE
baseplate.Size = Vector3.new(EDGE, baseplate.Size.Y, EDGE)
baseplate.CollisionGroup = CollisionGroups.GROUND
baseplate.Color, baseplate.Material = ASPHALT, Enum.Material.Asphalt
for _, child in baseplate:GetChildren() do
	if child:IsA("Texture") then
		child:Destroy() -- Roblox's checkerboard
	end
end
for _, corner in { Vector3.new(-1, 0, 1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, -1) } do
	local copy = baseplate:Clone()
	copy.Position = corner * EDGE / 2 + Vector3.yAxis * baseplate.Position.Y
	copy.Parent = map
end
baseplate.Position = Vector3.new(EDGE / 2, baseplate.Position.Y, EDGE / 2)

block("Hub", Vector3.new(MapLayout.HUB, 0.1, MapLayout.HUB), Vector3.zero, PAVING, Enum.Material.Cobblestone)

------------------------------------------------------------------------------------------
-- City blocks: downtown towers by the hub, then shorter, then run-down old town at the edge
------------------------------------------------------------------------------------------

-- The blocks from the centre outward along one side, as { from, to }, mirrored on both sides.
-- Ring 1 is the hub itself. A street runs through the middle of the city and lines up with it.
local half, hub, street = MapLayout.CITY / 2, MapLayout.HUB / 2, MapLayout.STREET
local rings = math.max(math.floor((half - hub) / (MapLayout.BLOCK + street) + 0.5), 1)
local wide = (half - hub) / rings - street
local spans = { { from = street / 2, to = hub, ring = 1 } }
for ring = 1, rings do
	local to = hub + ring * (street + wide)
	table.insert(spans, { from = to - wide, to = to, ring = ring + 1 })
end
for i = 1, #spans do
	table.insert(spans, { from = -spans[i].to, to = -spans[i].from, ring = spans[i].ring })
end

-- How the buildings change on the way out. `across` is how many stand side by side on a block.
-- With `floors` (the heights to pick from) and `towers` (which kinds) it's a real building you can smash: CitySmash puts it on the spot marked here.
-- `shops` are small ones you can smash: `each` of them on every block (1, 2 in opposite corners, or 4
-- to fill it), in place of plain boxes you can't. `rng` picks where, the same every time.
local STYLES = {
	{ upTo = 0.25, across = 1, floors = { 7, 10, 14, 8, 11, 6 }, towers = { "OfficeTowerGlass", "SteppedTower", "OfficeTowerConcrete", "BrickTower", "OfficeTowerConcrete", "OfficeTowerGlass", "BrickTower" }, height = { 95, 160 }, colors = DOWNTOWN, material = Enum.Material.Concrete },
	{ upTo = 0.5, across = 1, floors = { 5, 8, 4, 6, 7 }, towers = { "OfficeTowerConcrete", "ParkingGarage", "OfficeTowerGlass", "BrickTower", "OfficeTowerConcrete", "OfficeTowerGlass" }, height = { 50, 90 }, colors = DOWNTOWN, material = Enum.Material.Concrete },
	{ upTo = 0.7, across = 2, height = { 24, 46 }, colors = MIDTOWN, material = Enum.Material.Brick, shops = { "BrickApartments", "Hospital", "TownHouses", "Hotel", "School", "Library" }, each = 4, rng = Random.new(23) },
	{ upTo = 1, across = 2, height = { 12, 24 }, colors = OLD_TOWN, material = Enum.Material.Brick, shops = { "CornerStore", "Bank", "Diner", "FireStation", "Warehouse", "Arcade", "MovieTheater", "PoliceStation", "DonutShop", "BowlingAlley", "PizzaPlace", "GasStation", "PetStore", "Gym", "IceCreamShop", "CarWash", "BurgerPlace", "Laundromat", "ToyStore" }, each = 4, rng = Random.new(19) },
}

-- Greenery and street furniture wait until the trees are ready (see the end).
local decorate: { () -> () } = {}

local city, places = Instance.new("Folder"), Instance.new("Folder")
city.Name, places.Name = "City", "Places"
places.Parent = city
local towerRng = Random.new(31)
local turns: { [any]: number } = {}
-- Goes through a list in turn, so everything on it gets used.
local function nextOf(list: { any }): any
	turns[list] = (turns[list] or 0) % #list + 1
	return list[turns[list]]
end
local function tower(at: Vector3, floors: { number }, towers: { string })
	local place = Instance.new("Configuration")
	place.Name = "Place"
	place:SetAttribute("Building", nextOf(towers))
	place:SetAttribute("Floors", nextOf(floors))
	place:SetAttribute("Place", CFrame.new(at) * CFrame.Angles(0, towerRng:NextInteger(0, 3) * math.pi / 2, 0))
	place.Parent = places
end

-- With its front to the street. `side` is which corner of the block it's on.
local function shop(at: Vector3, side: Vector3, style)
	local out = if style.rng:NextNumber() < 0.5 then Vector3.new(side.X, 0, 0) else Vector3.new(0, 0, side.Z)
	local place = Instance.new("Configuration")
	place.Name = "Place"
	place:SetAttribute("Building", nextOf(style.shops))
	place:SetAttribute("Floors", 1)
	place:SetAttribute("Place", CFrame.lookAlong(at, out))
	place.Parent = places
end

for _, x in spans do
	for _, z in spans do
		local ring = math.max(x.ring, z.ring)
		if ring == 1 then
			continue -- the hub
		end
		local size = Vector3.new(x.to - x.from, 0.6, z.to - z.from)
		local middle = Vector3.new((x.from + x.to) / 2, 0, (z.from + z.to) / 2)
		local outward = (ring - 1) / rings
		if outward > 0.25 and rng:NextNumber() < PARK_CHANCE then
			table.insert(decorate, function()
				MapDecor.park(middle, size, 7)
			end)
			continue
		end
		block("Sidewalk", size, middle, SIDEWALK, Enum.Material.Concrete)
		-- Trees on two corners of the block and lamps on the other two.
		table.insert(decorate, function()
			for _, side in { -1, 1 } do
				local x, z = size.X / 2 - 3.5, size.Z / 2 - 3.5
				MapDecor.tree(middle + Vector3.new(side * x, size.Y, side * z))
				MapDecor.lamp(middle + Vector3.new(side * x, size.Y, -side * z))
			end
		end)
		local style = STYLES[#STYLES]
		for _, each in STYLES do
			if outward <= each.upTo then
				style = each
				break
			end
		end
		local lot = size / style.across
		local shopX, shopZ = 0, 0 -- which lot gets the shop
		if style.shops then
			shopX, shopZ = style.rng:NextInteger(1, style.across), style.rng:NextInteger(1, style.across)
		end
		for ix = 1, style.across do
			for iz = 1, style.across do
				local at = middle + Vector3.new((ix - (style.across + 1) / 2) * lot.X, size.Y, (iz - (style.across + 1) / 2) * lot.Z)
				local building = Vector3.new(lot.X * rng:NextNumber(0.55, 0.72), rng:NextNumber(style.height[1], style.height[2]), lot.Z * rng:NextNumber(0.55, 0.72))
				local color = style.colors[rng:NextInteger(1, #style.colors)]
				if style.floors then
					tower(at, style.floors, style.towers)
				elseif style.each == 4 or (ix == shopX and iz == shopZ) or (style.each == 2 and ix ~= shopX and iz ~= shopZ) then
					shop(at, Vector3.new(math.sign(ix - 1.5), 0, math.sign(iz - 1.5)), style)
				else
					block("Building", building, at, color, style.material)
				end
			end
		end
	end
end

local IVORY = Color3.fromRGB(239, 233, 211)
local CURB = Color3.fromRGB(205, 201, 187)
local GUTTER = Color3.fromRGB(77, 81, 85)

-- Local X runs across the street, negative Z runs along it. All trim is visual only.
local function strip(frame: CFrame, name: string, x: number, distance: number, width: number, length: number, color: Color3, height: number?)
	local h = height or 0.045
	local part = block(name, Vector3.new(width, h, length), Vector3.zero, color, if height then Enum.Material.Concrete else Enum.Material.SmoothPlastic)
	part.CFrame = frame * CFrame.new(x, h / 2, -distance)
	part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = false, false, false, false
end

-- Place the curb beside the pavement. Overlapping their street-facing walls causes flicker.
local function curb(frame: CFrame, edge: number, length: number, height: number)
	local side = math.sign(edge)
	local width, gutter = 0.72, 0.48
	-- Only the north-south runs fill the corner square where two curbs meet.
	local cap = if math.abs(frame.LookVector.Z) > 0.5 then width else 0
	strip(frame, "Curb", edge - side * width / 2, length / 2, width, length + 2 * cap, CURB, height)
	strip(frame, "Gutter", edge - side * (width + gutter / 2), length / 2, gutter, length, GUTTER, 0.055)
end

local function crossing(frame: CFrame, width: number)
	local pitch = (width - 3) / 8
	for i = 0, 7 do
		strip(frame, "Crosswalk", (i - 3.5) * pitch, 4.5, pitch * 0.59, 6, IVORY)
	end
	-- Stop bar on the approaching lane only.
	local lane = width / 2 - 2
	strip(frame, "StopBar", -lane / 2 - 0.65, 9.5, lane, 0.8, IVORY)
end

local function cityStreet(from: Vector3, to: Vector3, at: number, span)
	local frame, length = CFrame.lookAt(from, to), (to - from).Magnitude
	-- Crossings at the plaza and along the main avenues, leaving smaller streets quieter.
	local function setback(point: Vector3, other: Vector3, coordinate: number): number
		if at == 0 or math.abs(coordinate) == street / 2 or (math.abs(at) == hub + street / 2 and math.abs(coordinate) <= hub + street) then
			crossing(CFrame.lookAt(point, other), street)
			return 11
		end
		return 2
	end
	local first = setback(from, to, span.from)
	local last = length - setback(to, from, span.to)
	for _, side in { -1, 1 } do
		strip(frame, "Line", side * 0.38, (first + last) / 2, 0.32, last - first, PAINT)
		local plaza = span.ring == 1 and math.abs(at) == hub + street / 2 and side * frame.RightVector:Dot(from) < 0
		curb(frame, side * street / 2, length, if plaza then 0.14 else 0.64)
	end
end

local streets = { 0 }
for ring = 1, rings do
	local at = hub + (ring - 1) * (street + wide) + street / 2
	table.insert(streets, at)
	table.insert(streets, -at)
end
for _, at in streets do
	for _, span in spans do
		if at ~= 0 or span.ring > 1 then -- not across the hub
			cityStreet(Vector3.new(at, 0, span.from), Vector3.new(at, 0, span.to), at, span)
			cityStreet(Vector3.new(span.from, 0, at), Vector3.new(span.to, 0, at), at, span)
		end
	end
end

------------------------------------------------------------------------------------------
-- The bigger roads: round the city, between all the plots, and round the edge of the map
------------------------------------------------------------------------------------------

local CROSSING = { WIDE = 7, GAP = 2.6 } -- how wide a crosswalk is, and from one stripe to the next

-- A dashed line, and a sidewalk with lamps and bushes along the sides given in `walks`
-- (1 is the right-hand side going from `from` to `to`, -1 the left).
local function road(from: Vector3, to: Vector3, walks: { number }, gate: boolean?)
	local along, length = (to - from).Unit, (to - from).Magnitude
	local right = along:Cross(Vector3.yAxis)
	local frame = CFrame.lookAt(from, to)
	local count = math.max(1, math.round(length / 24))
	for i = 1, count do
		local distance = (i - 0.5) * length / count
		if not gate or math.abs(distance - length / 2) > 10 then
			strip(frame, "Dash", 0, distance, 0.52, 11, PAINT)
		end
	end
	if gate then
		for _, side in { -1, 1 } do
			local limit = MapLayout.ROAD / 2 - (if side == walks[1] then WALKWAY else 0)
			for x = CROSSING.GAP / 2, limit - 1, CROSSING.GAP do
				strip(frame, "Crosswalk", side * x, length / 2, 1.55, CROSSING.WIDE, IVORY)
			end
		end
		-- Break the city-side edging at each side street.
		for _, span in spans do
			if span.from > 0 then
				local start = span.from - MapLayout.ROAD / 2
				curb(frame * CFrame.new(0, 0, -start), -walks[1] * MapLayout.ROAD / 2, span.to - span.from, 0.64)
			end
		end
	end
	for _, side in walks do
		local border = side * (MapLayout.ROAD / 2 - WALKWAY)
		curb(frame, border, length, 0.54)
		-- At a crossing, the line runs right up to the stripes.
		local run = if gate then (length - CROSSING.WIDE) / 2 else length
		strip(frame, "EdgeLine", border - side * 1.5, run / 2, 0.28, run, IVORY)
		if gate then
			strip(frame, "EdgeLine", border - side * 1.5, length - run / 2, 0.28, run, IVORY)
		end
		local edge = right * side * (MapLayout.ROAD - WALKWAY) / 2
		local walk = block("Walkway", Vector3.new(WALKWAY, 0.5, length), Vector3.zero, SIDEWALK, Enum.Material.Concrete)
		walk.CFrame = CFrame.lookAt((from + to) / 2 + edge + Vector3.yAxis * 0.25, to + edge + Vector3.yAxis * 0.25)
		table.insert(decorate, function()
			local top = edge + Vector3.yAxis * 0.5
			for at = 40, length - 20, 80 do
				MapDecor.lamp(from + along * at + top)
				if at + 40 < length - 10 and not (gate and math.abs(at + 40 - length / 2) < 10) then
					MapDecor.bush(from + along * (at + 36) + top, along)
					MapDecor.flowers(from + along * (at + 41) + top)
				end
			end
		end)
	end
end

do
	local ROAD, PLOT = MapLayout.ROAD, MapLayout.PLOT
	local ringRoad, outerRoad = half + ROAD / 2, half + ROAD + PLOT + ROAD / 2
	for _, out in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
		local across = out:Cross(Vector3.yAxis)
		local function at(outward: number, sideways: number): Vector3
			return out * outward + across * sideways
		end
		for _, side in { -1, 1 } do
			-- Between the city and each plot; the sidewalk is on the plot's side.
			road(at(ringRoad, side * ROAD / 2), at(ringRoad, side * half), { -side }, true)
			-- Behind each plot, and behind the countryside in the corner.
			road(at(outerRoad, side * ROAD / 2), at(outerRoad, side * half), { side })
			road(at(outerRoad, side * (half + ROAD)), at(outerRoad, side * (half + ROAD + PLOT)), { side })
			-- Between each plot and the countryside.
			road(at(half + ROAD, side * ringRoad), at(half + ROAD + PLOT, side * ringRoad), { -1, 1 })
		end
		-- Between the two plots on this side.
		road(at(half + ROAD, 0), at(half + ROAD + PLOT, 0), { -1, 1 })
	end
end

------------------------------------------------------------------------------------------
-- The edge of the map: a strip of grass up to the foot of the mountains, the last bit of road into
-- each tunnel, and an invisible wall so nobody walks off. client/Mountains makes the rest.
------------------------------------------------------------------------------------------

do
	local ROAD, VERGE = MapLayout.ROAD, MapLayout.VERGE
	local foot = EDGE + VERGE
	for _, mouth in MapLayout.tunnels do
		-- From the outer road to just inside the tunnel.
		local frame = mouth * CFrame.new(0, 0, 4)
		local length = VERGE + 2
		local asphalt = block("TunnelRoad", Vector3.new(ROAD, 1, length), Vector3.zero, ASPHALT, Enum.Material.Asphalt)
		asphalt.CFrame = frame * CFrame.new(0, -0.5, -length / 2)
		asphalt.CollisionGroup = CollisionGroups.GROUND
		strip(frame, "Dash", 0, length / 2 + 1, 0.52, 9, PAINT)
		for _, side in { -1, 1 } do
			strip(frame, "EdgeLine", side * 13, length / 2, 0.28, length, IVORY)
		end
	end
	-- Where the tunnels are along each side, from the middle.
	local gaps = { -half - ROAD / 2, 0, half + ROAD / 2 }
	for _, out in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
		local across = out:Cross(Vector3.yAxis)
		local function piece(name: string, from: number, to: number, near: number, far: number, bottom: number, top: number, color: Color3, material: Enum.Material): Part
			local part = block(name, Vector3.new(to - from, top - bottom, far - near), Vector3.zero, color, material)
			local at = out * (near + far) / 2 + across * (from + to) / 2 + Vector3.yAxis * (bottom + top) / 2
			part.CFrame = CFrame.lookAt(at, at + out)
			return part
		end
		-- Two of the sides fill the corners.
		local from = if out.Z ~= 0 then -foot else -EDGE
		for i = 1, #gaps + 1 do
			local to = if gaps[i] then gaps[i] - ROAD / 2 else -(if out.Z ~= 0 then -foot else -EDGE)
			piece("Verge", from, to, EDGE, foot + 6, -1, 0.5, COUNTRYSIDE, Enum.Material.Grass).CollisionGroup = CollisionGroups.GROUND
			from = to + ROAD
		end
		local wall = piece("EdgeWall", -foot - 4, foot + 4, foot, foot + 4, -1, 400, COUNTRYSIDE, Enum.Material.SmoothPlastic)
		wall.Transparency, wall.CanQuery, wall.CanTouch, wall.CastShadow = 1, false, false, false
	end
end

------------------------------------------------------------------------------------------
-- Greenery
------------------------------------------------------------------------------------------

-- The hub: a lawn in each corner, and benches and lamps along the paths between them.
table.insert(decorate, function()
	local path, lawn = 30, hub - 8 -- from the centre to where a lawn starts and stops
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			MapDecor.park(Vector3.new(x, 0, z) * (path + lawn) / 2 + Vector3.yAxis * 0.1, Vector3.new(lawn - path, 0, lawn - path), 6)
			MapDecor.lamp(Vector3.new(x * (path - 3), 0.1, z * (path - 3)))
			MapDecor.bench(Vector3.new(x * (path - 3), 0.1, z * 60), Vector3.new(0, 0, z * 60))
			MapDecor.bench(Vector3.new(x * 60, 0.1, z * (path - 3)), Vector3.new(x * 60, 0, 0))
		end
	end
end)

-- The corners of the map: open countryside with scattered trees.
local WILD_SPACING = 46
for _, corner in MapLayout.corners do
	block("Countryside", Vector3.new(MapLayout.PLOT, 0.9, MapLayout.PLOT), corner, COUNTRYSIDE, Enum.Material.Grass)
	local first = -MapLayout.PLOT / 2 + WILD_SPACING / 2
	for x = first, -first, WILD_SPACING do
		table.insert(decorate, function()
			for z = first, -first, WILD_SPACING do
				local at = corner + Vector3.new(x + rng:NextNumber(-14, 14), 0.9, z + rng:NextNumber(-14, 14))
				if rng:NextNumber() < 0.75 then
					MapDecor.tree(at)
				else
					MapDecor.bush(at)
					MapDecor.flowers(at + Vector3.new(5, 0, 3))
				end
			end
		end)
	end
end

MapDecor.folder.Parent = map
task.spawn(function()
	Hitboxes.wait()
	for i, put in decorate do
		put()
		if i % 4 == 0 then
			task.wait() -- a few at a time, so the server never freezes
		end
	end
end)
map.Parent = workspace
city.Parent = workspace

------------------------------------------------------------------------------------------
-- The comparison shacks in the place file stand where the city is now, so while the game runs
-- they move next to the test plot. Delete this along with them.
------------------------------------------------------------------------------------------

local testPlot = MapLayout.TEST_PLOT.Z
for name, offset in {
	NewShacks = Vector3.new(90, 0, testPlot + 40), ShackComparison = Vector3.new(98, 0, testPlot - 425), StarterShack = Vector3.new(-160, 0, testPlot - 30),
} do
	local thing = workspace:FindFirstChild(name)
	for _, model in if not thing then {} elseif thing:IsA("Model") then { thing } else thing:GetChildren() do
		if model:IsA("PVInstance") then
			model:PivotTo(model:GetPivot() + offset)
		end
	end
end
