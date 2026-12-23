-- A first draft of the map in plain shapes, to walk around and get the sizes right: the hub, the
-- city's blocks and the roads. The sizes are in shared/MapLayout.
-- The boxes in the city are stand-ins. They can't be smashed yet.
-- What the trees, benches and lamps look like is in MapDecor.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapLayout = require(ReplicatedStorage.Shared.MapLayout)
local CollisionGroups = require(script.Parent.CollisionGroups)
local Hitboxes = require(script.Parent.Hitboxes)
local MapDecor = require(script.Parent.MapDecor)
local StepPad = require(script.Parent.StepPad)

local PAVING, SIDEWALK = Color3.fromRGB(196, 182, 160), Color3.fromRGB(150, 150, 152)
local COUNTRYSIDE = Color3.fromRGB(84, 112, 72)
local OLD_TOWN = { Color3.fromRGB(150, 104, 74), Color3.fromRGB(134, 92, 70), Color3.fromRGB(170, 128, 92), Color3.fromRGB(120, 100, 84) }
local MIDTOWN = { Color3.fromRGB(168, 96, 78), Color3.fromRGB(186, 150, 116), Color3.fromRGB(150, 140, 128) }
local DOWNTOWN = { Color3.fromRGB(120, 138, 158), Color3.fromRGB(146, 160, 172), Color3.fromRGB(100, 116, 138) }
local PADS = Color3.fromRGB(127, 90, 200):ToHex()

local ASPHALT, PAINT = Color3.fromRGB(74, 74, 80), Color3.fromRGB(236, 200, 96)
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
local STYLES = {
	{ upTo = 0.25, across = 1, height = { 95, 160 }, colors = DOWNTOWN, material = Enum.Material.Concrete },
	{ upTo = 0.5, across = 1, height = { 50, 90 }, colors = DOWNTOWN, material = Enum.Material.Concrete },
	{ upTo = 0.7, across = 2, height = { 24, 46 }, colors = MIDTOWN, material = Enum.Material.Brick },
	{ upTo = 1, across = 2, height = { 12, 24 }, colors = OLD_TOWN, material = Enum.Material.Brick },
}

-- Greenery and street furniture wait until the trees are ready (see the end).
local decorate: { () -> () } = {}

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
		for ix = 1, style.across do
			for iz = 1, style.across do
				local at = middle + Vector3.new((ix - (style.across + 1) / 2) * lot.X, size.Y, (iz - (style.across + 1) / 2) * lot.Z)
				local building = Vector3.new(lot.X * rng:NextNumber(0.55, 0.72), rng:NextNumber(style.height[1], style.height[2]), lot.Z * rng:NextNumber(0.55, 0.72))
				block("Building", building, at, style.colors[rng:NextInteger(1, #style.colors)], style.material)
			end
		end
	end
end

-- A yellow line down the middle of every street, one piece per block.
local function paint(from: Vector3, to: Vector3)
	local line = block("Line", Vector3.new(0.4, 0.04, (to - from).Magnitude), Vector3.zero, PAINT, Enum.Material.SmoothPlastic)
	line.CFrame = CFrame.lookAt((from + to) / 2 + Vector3.yAxis * 0.02, to + Vector3.yAxis * 0.02)
	line.CanCollide, line.CastShadow = false, false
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
			paint(Vector3.new(at, 0, span.from), Vector3.new(at, 0, span.to))
			paint(Vector3.new(span.from, 0, at), Vector3.new(span.to, 0, at))
		end
	end
end

------------------------------------------------------------------------------------------
-- The bigger roads: round the city, between all the plots, and round the edge of the map
------------------------------------------------------------------------------------------

-- A dashed line, and a sidewalk with lamps and bushes along the sides given in `walks`
-- (1 is the right-hand side going from `from` to `to`, -1 the left).
local function road(from: Vector3, to: Vector3, walks: { number })
	local along, length = (to - from).Unit, (to - from).Magnitude
	local right = along:Cross(Vector3.yAxis)
	for at = 15, length - 10, 30 do
		paint(from + along * (at - 6), from + along * (at + 6))
	end
	for _, side in walks do
		local edge = right * side * (MapLayout.ROAD - WALKWAY) / 2
		local walk = block("Walkway", Vector3.new(WALKWAY, 0.5, length), Vector3.zero, SIDEWALK, Enum.Material.Concrete)
		walk.CFrame = CFrame.lookAt((from + to) / 2 + edge + Vector3.yAxis * 0.25, to + edge + Vector3.yAxis * 0.25)
		table.insert(decorate, function()
			local top = edge + Vector3.yAxis * 0.5
			for at = 40, length - 20, 80 do
				MapDecor.lamp(from + along * at + top)
				if at + 40 < length - 10 then
					MapDecor.bush(from + along * (at + 36) + top)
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
			road(at(ringRoad, side * ROAD / 2), at(ringRoad, side * half), { -side })
			-- Behind each plot, and behind the countryside in the corner.
			road(at(outerRoad, side * ROAD / 2), at(outerRoad, side * half), { side })
			road(at(outerRoad, side * (half + ROAD)), at(outerRoad, side * (half + ROAD + PLOT)), { side })
			-- Between each plot and the countryside.
			road(at(half + ROAD, side * ringRoad), at(half + ROAD + PLOT, side * ringRoad), { -1, 1 })
		end
		-- Between the two plots on this side.
		road(at(half + ROAD, 0), at(half + ROAD + PLOT, 0), { -1, 1 })
		-- A hedge round the edge, so nobody walks off the map.
		MapDecor.hedge(at(EDGE - 1.5, -EDGE), at(EDGE - 1.5, EDGE))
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

------------------------------------------------------------------------------------------
-- Getting around, until there are proper buttons for it
------------------------------------------------------------------------------------------

local function send(player: Player, position: Vector3, lookAt: Vector3)
	local character = player.Character
	if character then
		pcall(player.RequestStreamAroundAsync, player, position, 3)
		character:PivotTo(CFrame.lookAt(position, Vector3.new(lookAt.X, position.Y, lookAt.Z)))
	end
end

StepPad.new("ToMyPlot", Vector3.new(-7, 0.1, -13), "MY PLOT", PADS, function(player)
	for _, model in workspace.Plots:GetChildren() do
		local number = model:GetAttribute("Number")
		if number and model:GetAttribute("OwnerUserId") == player.UserId then
			local plot = MapLayout.plots[number]
			-- Just beside the pad, not on it.
			local along = if math.abs(plot.gate.X - plot.center.X) < 1 then Vector3.xAxis else Vector3.zAxis
			send(player, plot.gate + along * 9 + Vector3.yAxis * 4, plot.center + along * 9)
			return
		end
	end
end)
for number, plot in MapLayout.plots do
	StepPad.new("ToCity" .. number, plot.gate, "TO THE CITY", PADS, function(player)
		send(player, Vector3.new(0, 4, 8), Vector3.zero)
	end)
end

------------------------------------------------------------------------------------------
-- The comparison shacks in the place file stand where the city is now, so while the game runs
-- they move next to the test plot. Delete this along with them.
------------------------------------------------------------------------------------------

local testPlot = -MapLayout.EDGE - 150 -- the same as in TestPlot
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
