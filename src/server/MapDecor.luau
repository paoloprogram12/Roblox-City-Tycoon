-- Reusable city props. Map.server supplies ground positions.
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

-- Each template has its pivot at ground level, facing local -Z.
local library = Instance.new("Folder")
library.Name = "CityDecor"
library.Parent = game:GetService("ServerStorage")

local function asset(name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	model.WorldPivot = CFrame.identity
	model.Parent = library
	return model
end

local function place(template: Model, pivot: CFrame, scale: number?)
	local copy = template:Clone()
	if scale then copy:ScaleTo(scale) end
	copy:PivotTo(pivot)
	copy.Parent = folder
end

local function detail(model, name, size, frame, color, material, kind)
	-- A Ball part forces equal axes. Scale a sphere mesh to keep broad leaves and flat petals.
	local part = shape(name, size, frame, color, material, nil, model)
	if kind == Enum.PartType.Ball then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	end
	part.CanCollide, part.CanQuery, part.CastShadow = false, false, false
	return part
end

local V, CF = Vector3.new, CFrame.new
local grass, metal, wood = Enum.Material.Grass, Enum.Material.Metal, Enum.Material.Wood
local ball = Enum.PartType.Ball
local shrubs, beds = {}, {}
local foliage = Random.new(97)

-- The long axis follows the sidewalk. Each crown is {x, y, z, width, height, depth}.
local varieties = {
	-- Low spreading juniper
	{"426F50", {-1.65,1,.1,3.2,1.9,2.7}, {1.58,1.1,-.2,3.3,2,2.5}, {-.25,1.55,.2,3.8,2,2.9}, {.97,1,1,2.55,1.6,1.6}},
	-- Upright evergreen
	{"326347", {-.95,1.5,.2,2.3,2.9,2}, {1.03,1.65,-.1,2,3.2,2.2}, {-.15,2.45,-.3,2.15,4.7,2.1}, {.46,1.45,.9,1.75,2.6,1.6}},
	-- Dense boxwood
	{"588538", {-1.13,1.44,0,2.98,2.8,2.94}, {1.12,1.42,0,3,2.8,3}, {0,1.94,0,3.4,3.2,3.35}},
	-- Twin peaks
	{"778B3B", {-1.18,1.94,-.12,2.6,3.8,2.58}, {1.18,1.64,.19,2.72,3.18,2.47}, {0,1.06,.88,2.42,2,1.9}, {.45,1.21,-.8,2.68,2.25,1.82}},
	-- Sloping bank
	{"497F41", {-1.68,1.66,0,2.67,3.25,2.7}, {.12,1.37,-.35,3.25,2.56,2.63}, {2,1,.25,2.37,1.93,2.27}, {-.62,1,.95,2.81,1.89,1.7}},
	-- Broad sage
	{"638861", {-1.55,1.12,-.3,2.93,2.17,2.56}, {1.41,1.27,-.45,3,2.44,2.4}, {0,1.86,.1,2.9,2.65,2.71}, {-1.14,.93,1,2.17,1.81,1.6}, {1.22,.92,1,2.28,1.8,1.57}},
}
-- Reuse the oak atlas and irregular leaf sprays without inheriting harvest behavior.
local oaks = game:GetService("ReplicatedStorage").Shared.Oaks
local sprays = {oaks.SpreadingOak.Crown2, oaks.ForkedOak.Crown4, oaks.YoungOak.Crown1, oaks.TallOak.Crown3}
for i, variety in varieties do
	local shrub = asset("Shrub" .. i)
	local green = Color3.fromHex(variety[1])
	local function branch(index, size, frame, shade)
		local leaves = sprays[(i + index) % #sprays + 1]:Clone()
		leaves.Name = "Foliage"
		leaves:SetAttribute("TreePart", nil)
		leaves.Anchored = true
		leaves.CanCollide, leaves.CanQuery, leaves.CanTouch = false, false, false
		leaves.CastShadow = false
		leaves.Size, leaves.CFrame = size, frame
		leaves.Color = green:Lerp(Color3.new(1,1,1),shade)
		leaves.Parent = shrub
	end
	branch(1,V(4.2,1.75,2.65),CF(0,.32,0),.48)
	for j = 2, #variety do
		local x,y,z,w,h,d = table.unpack(variety[j])
		-- Fan the branches away from the root while keeping the narrow axis across the path.
		local tilt = math.clamp(-x*.2,-.32,.32)
		local yaw = if (i+j)%2 == 0 then math.pi else 0
		local frame = CF(x,y-.34,z)*CFrame.Angles(0,0,tilt)*CFrame.Angles(0,yaw,0)
		branch(j,V(w*1.06,h*.88,d),frame,math.min(.96,.61+y*.14))
	end
	table.insert(shrubs,shrub)
end

for i, color in PETALS do
	local bed = asset("Wildflowers" .. i)
	detail(bed,"Leaves",V(2.65,.54,1.32),CF(0,.27,0),LEAVES[3],grass,ball)
	for j, position in {V(-.86,.81,.17), V(0,1.08,-.22), V(.85,.7,.18)} do
		local h = position.Y
		detail(bed,"Stem",V(.1,h,.1),CF(position.X,h/2,position.Z),LEAVES[1],grass)
		local head = CF(position) * CFrame.Angles(-.42,j*1.7,.28)
		local tint = if j == 2 then PETALS[i % #PETALS + 1] else color
		for k = 0, 1 do
			detail(bed,"Petals",V(.83,.24,.36),head*CFrame.Angles(0,k*math.pi/2,0),tint,Enum.Material.SmoothPlastic,ball)
		end
		detail(bed,"Pollen",V(.29,.21,.29),head*CF(0,.12,0),Color3.fromRGB(255,171,40),Enum.Material.SmoothPlastic,ball)
	end
	table.insert(beds,bed)
end

function MapDecor.bush(at: Vector3, along: Vector3?)
	local shrub = shrubs[rng:NextInteger(1,#shrubs)]
	local angle = foliage:NextNumber(0,2*math.pi)
	local scale = rng:NextNumber(1,1.25)
	if along then
		-- Keep the widest crowns inside the five-stud sidewalk.
		angle = math.atan2(-along.Z,along.X) + (if angle < math.pi then 0 else math.pi)
		scale *= .86
	end
	place(shrub, CF(at)*CFrame.Angles(0,angle,0), scale)
end

function MapDecor.flowers(at: Vector3)
	place(beds[foliage:NextInteger(1,#beds)], CF(at)*CFrame.Angles(0,foliage:NextNumber(0,6.28),0))
end

local bench = asset("ParkBench")
local cedar = Color3.fromRGB(181,116,65)
for i = -1,1 do
	shape("Slat",V(6.6,.2,.61),CF(0,1.49,i*.66),if i == 0 then WOOD else cedar,wood,nil,bench)
end
for i = 0,2 do
	shape("Back",V(6.6,.44,.17),CF(0,2.06+i*.51,.93+i*.06)*CFrame.Angles(.12,0,0),if i == 1 then WOOD else cedar,wood,nil,bench)
end
for _, side in {-1,1} do
	local x = side*2.76
	for _, z in {-.72,.72} do
		shape("Leg",V(.24,1.39,.24),CF(x,.695,z),IRON,metal,nil,bench)
		shape("Foot",V(.46,.14,.45),CF(x,.07,z),IRON,metal,nil,bench)
	end
	shape("Rail",V(.32,.2,2),CF(x,1.29,0),IRON,metal,nil,bench)
	shape("Upright",V(.22,2.1,.2),CF(x,2.29,1.17)*CFrame.Angles(.12,0,0),IRON,metal,nil,bench)
	shape("ArmSupport",V(.18,.7,.18),CF(x,1.94,-.66),IRON,metal,nil,bench)
	shape("Armrest",V(.35,.17,1.87),CF(x,2.3,.12),IRON,metal,nil,bench)
	detail(bench,"BrassCap",V(.36,.18,.16),CF(x,2.3,-.84),BRASS,metal)
	for _, y in {2.06,3.08} do
		detail(bench,"Bolt",V(.14,.14,.14),CF(x,y,.84+(y-2.06)*.12),BRASS,metal,ball)
	end
	local seat = Instance.new("Seat")
	seat.Name = "Seat"
	seat.Anchored, seat.Transparency = true, 1
	seat.Size, seat.CFrame = V(2.35,.2,1.65), CF(side*1.32,1.51,-.1)
	seat.Parent = bench
end

function MapDecor.bench(at: Vector3, toward: Vector3)
	place(bench,CFrame.lookAt(at,V(toward.X,at.Y,toward.Z)))
end

local bin = asset("ParkBin")
local function drum(name, y, width, height, tint, material)
	shape(name,V(height,width,width),CF(0,y,0)*CFrame.Angles(0,0,math.pi/2),tint,material,Enum.PartType.Cylinder,bin)
end
drum("Base",.14,1.95,.28,IRON,metal)
drum("Barrel",1.24,1.8,1.92,WOOD,wood)
drum("Trim",2.24,1.9,.08,BRASS,metal)
drum("Rim",2.41,2,.26,IRON,metal)
drum("Opening",2.55,1.46,.02,Color3.fromRGB(24,23,24),Enum.Material.SmoothPlastic)
for i = 1,8 do
	detail(bin,"Rib",V(.1,1.92,.12),CFrame.Angles(0,i*math.pi/4,0)*CF(0,1.24,.89),IRON,metal)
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
lampTemplate.Parent = library
function MapDecor.lamp(at: Vector3)
	place(lampTemplate, CFrame.new(at))
end

-- Grass with trees round the edge, bushes, flowers and two benches. `size` is how wide and deep.
function MapDecor.park(middle: Vector3, size: Vector3, trees: number)
	local lawn = shape("Lawn", Vector3.new(size.X, 0.5, size.Z), CFrame.new(middle + Vector3.yAxis * 0.25), Color3.fromRGB(106, 156, 82), Enum.Material.Grass)
	local top = lawn.Position.Y + 0.25
	place(bin, CF(middle.X+4.9, top, middle.Z+size.Z*.12))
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

return MapDecor
