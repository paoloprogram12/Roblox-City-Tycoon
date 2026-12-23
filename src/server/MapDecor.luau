-- Little things to dress the map with, made of plain shapes: trees, bushes, flowers, benches and
-- street lamps. Map.server decides where they go. Swap in proper models here later.
local ResourceField = require(script.Parent.ResourceField)

local LEAVES = { Color3.fromRGB(78, 128, 58), Color3.fromRGB(92, 142, 66), Color3.fromRGB(66, 112, 54) }
local PETALS = { Color3.fromRGB(236, 96, 96), Color3.fromRGB(250, 206, 84), Color3.fromRGB(240, 240, 235), Color3.fromRGB(176, 120, 214) }
local WOOD, IRON = Color3.fromRGB(150, 102, 62), Color3.fromRGB(48, 50, 54)
local GLOW = Color3.fromRGB(255, 209, 132)
local BRASS = Color3.fromRGB(191, 132, 66)

local MapDecor = {}

local rng = Random.new(11) -- looks the same every time
local folder = Instance.new("Folder")
folder.Name = "Decor"
MapDecor.folder = folder

local function shape(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, kind: Enum.PartType?, parent: Instance?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored, part.CanTouch = true, false
	part.Shape = kind or Enum.PartType.Block
	part.Size, part.CFrame = size, cframe
	part.Color, part.Material = color, material
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part.Parent = parent or folder
	return part
end

-- One of the plots' oaks, but only for show: these can't be chopped down.
function MapDecor.tree(at: Vector3)
	local tree = ResourceField.spawn(folder, "Tree", CFrame.new(at), rng)
	tree.Name = "Oak"
	for _, name in { "Kind", "Health", "MaxHealth" } do
		tree:SetAttribute(name, nil)
	end
end

function MapDecor.bush(at: Vector3)
	local size = rng:NextNumber(2.6, 4.4)
	local bush = shape("Bush", Vector3.one * size, CFrame.new(at + Vector3.yAxis * size * 0.25), LEAVES[rng:NextInteger(1, #LEAVES)], Enum.Material.Grass, Enum.PartType.Ball)
	bush.CastShadow = false
end

function MapDecor.flowers(at: Vector3)
	for _ = 1, 5 do
		local spot = at + Vector3.new(rng:NextNumber(-2, 2), 0.4, rng:NextNumber(-2, 2))
		local flower = shape("Flower", Vector3.one * 0.7, CFrame.new(spot), PETALS[rng:NextInteger(1, #PETALS)], Enum.Material.SmoothPlastic, Enum.PartType.Ball)
		flower.CanCollide, flower.CastShadow = false, false
	end
end

-- You sit facing `toward`.
function MapDecor.bench(at: Vector3, toward: Vector3)
	local base = CFrame.lookAt(at, Vector3.new(toward.X, at.Y, toward.Z))
	shape("BenchSeat", Vector3.new(6, 0.3, 1.6), base * CFrame.new(0, 1.5, 0), WOOD, Enum.Material.WoodPlanks)
	shape("BenchBack", Vector3.new(6, 1.4, 0.3), base * CFrame.new(0, 2.4, 0.75), WOOD, Enum.Material.WoodPlanks)
	for _, side in { -1, 1 } do
		shape("BenchLeg", Vector3.new(0.4, 1.4, 1.4), base * CFrame.new(side * 2.4, 0.7, 0), IRON, Enum.Material.Metal)
	end
end

-- Build once with the pivot at pavement level. Only the central post blocks movement.
local function streetLamp(): Model
	local lamp = Instance.new("Model")
	lamp.Name = "StreetLamp"
	local function metal(name: string, width: number, bottom: number, height: number, color: Color3?, x: number?, z: number?)
		local center = CFrame.new(x or 0, bottom + height / 2, z or 0)
		local part = shape(name, Vector3.new(width, height, width), center, color or IRON, Enum.Material.Metal, nil, lamp)
		part.CanCollide = name == "LampPost"
		part.CanQuery = part.CanCollide
	end

	metal("LampPost", 0.5, 0, 9.6)
	metal("Foot", 1.34, 0, 0.28)
	metal("Pedestal", 0.94, 0.28, 1.3)
	metal("Band", 1, 1.58, 0.16, BRASS)
	metal("Collar", 0.82, 9.28, 0.32, BRASS)
	metal("Tray", 1.94, 9.6, 0.24)
	local glass = shape("LampBulb", Vector3.new(1.52, 1.95, 1.52), CFrame.new(0, 10.815, 0), GLOW, Enum.Material.Neon, nil, lamp)
	glass.CanCollide, glass.CanQuery, glass.CastShadow = false, false, false
	for _, x in { -0.76, 0.76 } do
		for _, z in { -0.76, 0.76 } do
			metal("Frame", 0.16, 9.84, 1.95, IRON, x, z)
		end
	end
	metal("Eaves", 2.22, 11.79, 0.2)
	metal("Cap", 1.62, 11.99, 0.32)
	metal("Finial", 0.48, 12.31, 0.38, BRASS)

	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = GLOW, 17, 1.25
	light.Shadows = false
	light.Parent = glass
	lamp.WorldPivot = CFrame.identity
	return lamp
end

local lampTemplate = streetLamp()
function MapDecor.lamp(at: Vector3)
	local lamp = lampTemplate:Clone()
	lamp:PivotTo(CFrame.new(at))
	lamp.Parent = folder
end

-- Grass with trees round the edge, bushes, flowers and two benches. `size` is how wide and deep.
function MapDecor.park(middle: Vector3, size: Vector3, trees: number)
	local lawn = shape("Lawn", Vector3.new(size.X, 0.5, size.Z), CFrame.new(middle + Vector3.yAxis * 0.25), Color3.fromRGB(106, 156, 82), Enum.Material.Grass)
	local top = lawn.Position.Y + 0.25
	local function spot(least: number, most: number): Vector3
		local angle, out = rng:NextNumber(0, 2 * math.pi), rng:NextNumber(least, most)
		return Vector3.new(middle.X + math.cos(angle) * size.X / 2 * out, top, middle.Z + math.sin(angle) * size.Z / 2 * out)
	end
	for i = 1, trees do
		-- Spread evenly round the lawn, so they never bunch up.
		local angle = (i + rng:NextNumber(-0.2, 0.2)) / trees * 2 * math.pi
		MapDecor.tree(Vector3.new(middle.X + math.cos(angle) * size.X * 0.36, top, middle.Z + math.sin(angle) * size.Z * 0.36))
	end
	for _ = 1, 6 do
		MapDecor.bush(spot(0.3, 0.85))
	end
	for _ = 1, 4 do
		MapDecor.flowers(spot(0.1, 0.6))
	end
	for _, side in { -1, 1 } do
		MapDecor.bench(Vector3.new(middle.X, top, middle.Z + side * size.Z * 0.12), Vector3.new(middle.X, top, middle.Z - side * 100))
	end
end

function MapDecor.hedge(from: Vector3, to: Vector3)
	local middle = (from + to) / 2 + Vector3.yAxis * 3
	shape("Hedge", Vector3.new(3, 6, (to - from).Magnitude), CFrame.lookAt(middle, middle + (to - from)), LEAVES[1], Enum.Material.Grass)
end

return MapDecor
