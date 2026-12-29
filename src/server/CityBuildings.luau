-- The city buildings you can smash (see CitySmash). Each is made of loose pieces, floor by floor.
--
-- The models are in src/shared/CityBuildings, one file per building:
--   Model > Pieces > Floor01, Floor02... > parts    and    Model > Decor > parts
--   Every part in Pieces has the attributes Floor (1 = ground), Kind (Column, Slab or Panel) and
--   Material (Glass, Concrete or Metal). The pivot is on the ground in the middle, the front is -Z.
-- CityParts adds the doors, the stairs and the colours, CityRoofs what stands on top.
-- If a model isn't there yet, a plain stand-in with the same pieces is used.
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CityParts = require(script.Parent.CityParts)
local CityRoofs = require(script.Parent.CityRoofs)

local CityBuildings = {}

CityBuildings.FLOOR = 12 -- studs from one floor to the next
local FLOOR = CityBuildings.FLOOR
local LOAD_TIME = 15 -- seconds to wait for the meshes at most

-- `tallest` is how high they can go: floors 3 and 4 are repeated. `every` is how many floors apart
-- the ledges are. `kit` ones come with everything but stairs, and `least` is the lowest they can be.
-- `small` ones have weaker columns, and their trim falls with the wall it's on (see CitySmash).
CityBuildings.TYPES = {
	{ name = "OfficeTowerGlass", floors = 11, tallest = 15, every = 2, material = "Glass", colors = { Color3.fromRGB(86, 152, 172), Color3.fromRGB(104, 172, 188) } },
	{ name = "OfficeTowerConcrete", floors = 8, tallest = 14, every = 1, material = "Concrete", colors = { Color3.fromRGB(196, 172, 138), Color3.fromRGB(182, 158, 126) } },
	{ name = "BrickTower", kit = true, floors = 14, least = 10, every = 2, material = "Concrete", colors = { Color3.fromRGB(158, 72, 52), Color3.fromRGB(140, 64, 46) } },
	{ name = "SteppedTower", kit = true, floors = 12, least = 12, every = 1, material = "Glass", colors = { Color3.fromRGB(221, 201, 169), Color3.fromRGB(200, 180, 150) } },
	{ name = "ParkingGarage", kit = true, floors = 4, least = 4, every = 1, material = "Concrete", pancake = true, colors = { Color3.fromRGB(194, 180, 165), Color3.fromRGB(160, 147, 135) } },
	{ name = "CornerStore", kit = true, small = true, floors = 1, least = 1, every = 1, material = "Concrete", pancake = true, colors = { Color3.fromRGB(255, 176, 58), Color3.fromRGB(217, 58, 58) } },
	{ name = "Diner", kit = true, small = true, floors = 1, least = 1, every = 1, material = "Concrete", pancake = true, colors = { Color3.fromRGB(255, 229, 188), Color3.fromRGB(0, 153, 159) } },
	{ name = "Warehouse", kit = true, small = true, floors = 1, least = 1, every = 1, material = "Concrete", pancake = true, colors = { Color3.fromRGB(197, 105, 68), Color3.fromRGB(119, 123, 132) } },
	{ name = "FireStation", kit = true, small = true, floors = 1, least = 1, every = 1, material = "Concrete", pancake = true, colors = { Color3.fromRGB(190, 54, 56), Color3.fromRGB(245, 241, 236) } },
	{ name = "Bank", kit = true, small = true, floors = 1, least = 1, every = 1, material = "Concrete", pancake = true, colors = { Color3.fromRGB(234, 207, 168), Color3.fromRGB(40, 88, 67) } },
	{ name = "MovieTheater", kit = true, small = true, floors = 1, least = 1, every = 1, material = "Concrete", pancake = true, colors = { Color3.fromRGB(141, 35, 50), Color3.fromRGB(232, 174, 64) } },
	{ name = "Arcade", kit = true, small = true, floors = 1, least = 1, every = 1, material = "Concrete", pancake = true, colors = { Color3.fromRGB(81, 39, 88), Color3.fromRGB(255, 50, 143) } },
	{ name = "PoliceStation", kit = true, small = true, floors = 1, least = 1, every = 1, material = "Concrete", pancake = true, colors = { Color3.fromHex("233B63"), Color3.fromHex("F4F0E6") } },
	{ name = "DonutShop", kit = true, small = true, floors = 1, least = 1, every = 1, material = "Concrete", pancake = true, colors = { Color3.fromHex("FFE8CB"), Color3.fromHex("F26FA7") } },
	{ name = "PizzaPlace", kit = true, small = true, floors = 1, least = 1, every = 1, material = "Concrete", pancake = true, colors = { Color3.fromHex("D64E42"), Color3.fromHex("39834E") } },
	{ name = "BowlingAlley", kit = true, small = true, floors = 1, least = 1, every = 1, material = "Concrete", pancake = true, colors = { Color3.fromHex("32BCB9"), Color3.fromHex("FF8544") } },
	{ name = "Hotel", kit = true, small = true, floors = 3, least = 3, every = 1, material = "Concrete", colors = { Color3.fromHex("F0DFC1"), Color3.fromHex("A43C55") } },
	{ name = "BrickApartments", kit = true, small = true, floors = 3, least = 3, every = 1, material = "Concrete", colors = { Color3.fromRGB(197, 82, 53), Color3.fromRGB(136, 137, 147) } },
	{ name = "Hospital", kit = true, small = true, floors = 3, least = 3, every = 1, material = "Concrete", colors = { Color3.fromHex("F2F6F8"), Color3.fromHex("347CB8") } },
	{ name = "School", kit = true, small = true, floors = 3, least = 3, every = 1, material = "Concrete", colors = { Color3.fromHex("AB4B3F"), Color3.fromHex("F0D7A4") } },
	{ name = "Library", kit = true, small = true, floors = 3, least = 3, every = 1, material = "Concrete", colors = { Color3.fromHex("E8DBC0"), Color3.fromHex("2F5D57") } },
	{ name = "TownHouses", kit = true, small = true, floors = 3, least = 3, every = 1, material = "Concrete", colors = { Color3.fromHex("B2CDB9"), Color3.fromHex("E7B398") } },
	{ name = "GasStation", kit = true, small = true, floors = 1, least = 1, every = 1, material = "Concrete", pancake = true, colors = { Color3.fromHex("E7E6DA"), Color3.fromHex("E86D37") } },
	{ name = "BurgerPlace", kit = true, small = true, floors = 1, least = 1, every = 1, material = "Concrete", pancake = true, colors = { Color3.fromHex("F5C66B"), Color3.fromHex("B94745") } },
	{ name = "IceCreamShop", kit = true, small = true, floors = 1, least = 1, every = 1, material = "Concrete", pancake = true, colors = { Color3.fromHex("C5DDF4"), Color3.fromHex("7053AA") } },
	{ name = "PetStore", kit = true, small = true, floors = 1, least = 1, every = 1, material = "Concrete", pancake = true, colors = { Color3.fromHex("8CB76E"), Color3.fromHex("EBCB64") } },
	{ name = "ToyStore", kit = true, small = true, floors = 1, least = 1, every = 1, material = "Concrete", pancake = true, colors = { Color3.fromHex("EF8D7D"), Color3.fromHex("3B64A4") } },
	{ name = "Gym", kit = true, small = true, floors = 1, least = 1, every = 1, material = "Concrete", pancake = true, colors = { Color3.fromHex("2C3136"), Color3.fromHex("B5E04D") } },
	{ name = "Laundromat", kit = true, small = true, floors = 1, least = 1, every = 1, material = "Concrete", pancake = true, colors = { Color3.fromHex("A9D8D7"), Color3.fromHex("3275A5") } },
	{ name = "CarWash", kit = true, small = true, floors = 1, least = 1, every = 1, material = "Concrete", pancake = true, colors = { Color3.fromHex("399FD0"), Color3.fromHex("F4F5EE") } },
}
CityBuildings.byName = {}
for _, kind in CityBuildings.TYPES do
	CityBuildings.byName[kind.name] = kind
end
local STAND_IN = 56 -- how wide a stand-in is

-- A plain version with the same pieces as the real models will have.
local function standIn(kind): Model
	local model = Instance.new("Model")
	local pieces, decor = Instance.new("Folder"), Instance.new("Folder")
	pieces.Name, decor.Name = "Pieces", "Decor"
	pieces.Parent, decor.Parent = model, model
	for floor = 1, kind.floors do
		local folder = Instance.new("Folder")
		folder.Name = string.format("Floor%02d", floor)
		folder.Parent = pieces
		local function piece(what: string, size: Vector3, at: CFrame, color: Color3, material: string)
			local part = Instance.new("Part")
			part.Name = what
			part.Anchored, part.CanTouch = true, false
			part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			part.Size, part.CFrame = size, at + Vector3.yAxis * (floor - 1) * FLOOR
			part.Color, part.Material = color, if material == "Glass" then Enum.Material.SmoothPlastic else Enum.Material.Concrete
			part:SetAttribute("Floor", floor)
			part:SetAttribute("Kind", what)
			part:SetAttribute("Material", material)
			part.Parent = folder
		end
		for _, x in { -25, 0, 25 } do
			for _, z in { -25, 0, 25 } do
				piece("Column", Vector3.new(2.4, FLOOR - 1, 2.4), CFrame.new(x, (FLOOR - 1) / 2, z), Color3.fromRGB(150, 146, 140), "Concrete")
			end
		end
		for _, x in { -14, 14 } do
			for _, z in { -14, 14 } do
				-- A little smaller than the walls, so they don't share a surface.
				piece("Slab", Vector3.new(27, 1, 27), CFrame.new(x - math.sign(x) * 0.5, FLOOR - 0.5, z - math.sign(z) * 0.5), Color3.fromRGB(166, 162, 154), "Concrete")
			end
		end
		for i = 1, 4 do
			local along = (i - 2.5) * 14
			local color = kind.colors[(floor + i) % 2 + 1]
			for _, side in { -1, 1 } do
				piece("Panel", Vector3.new(14, FLOOR, 1), CFrame.new(along, FLOOR / 2, side * (STAND_IN / 2 - 0.5)), color, kind.material)
				piece("Panel", Vector3.new(13.5, FLOOR, 1), CFrame.new(side * (STAND_IN / 2 - 0.5), FLOOR / 2, (i - 2.5) * 13.5) * CFrame.Angles(0, math.pi / 2, 0), color, kind.material)
			end
		end
	end
	model.WorldPivot = CFrame.identity
	return model
end

-- Live sync can leave meshes unloaded (see Placement), so fetch each one that is.
local function loadMeshes(model: Model)
	local groups: { [string]: { MeshPart } } = {}
	for _, part in model:GetDescendants() do
		if part:IsA("MeshPart") and part.MeshId ~= "" and (part.MeshSize == Vector3.zero or (part:GetAttribute("Sloped") and part.CollisionFidelity ~= Enum.CollisionFidelity.Hull)) then
			groups[part.MeshId] = groups[part.MeshId] or {}
			table.insert(groups[part.MeshId], part)
		end
	end
	local waiting = 0
	for id, parts in groups do
		waiting += 1
		task.spawn(function()
			local ok, fresh = pcall(AssetService.CreateMeshPartAsync, AssetService, Content.fromUri(id), {
				-- A box, but a sloping roof has to be solid in its own shape.
				CollisionFidelity = if parts[1]:GetAttribute("Sloped") then Enum.CollisionFidelity.Hull else Enum.CollisionFidelity.Box,
			})
			if ok then
				for _, part in parts do
					local size, texture = part.Size, part.TextureID
					part:ApplyMesh(fresh)
					part.Size, part.TextureID = size, texture
				end
			else
				warn("Couldn't load a city mesh: " .. tostring(fresh))
			end
			waiting -= 1
		end)
	end
	local giveUp = os.clock() + LOAD_TIME
	while waiting > 0 and os.clock() < giveUp do
		task.wait()
	end
end

-- Does it have what CitySmash needs?
local function usable(model: Instance): boolean
	local pieces = model:FindFirstChild("Pieces")
	local seen = {}
	for _, part in if pieces then pieces:GetDescendants() else {} do
		if part:IsA("BasePart") then
			if type(part:GetAttribute("Floor")) ~= "number" then
				return false
			end
			seen[part:GetAttribute("Kind") or ""] = true
		end
	end
	return (seen.Column and seen.Slab and seen.Panel) == true
end

-- Makes the model taller by repeating floors 3 and 4.
local function stretch(model: Model, extra: number)
	local function lift(part: BasePart, floors: number)
		part.CFrame += Vector3.yAxis * floors * FLOOR
		if part:GetAttribute("Floor") then
			part:SetAttribute("Floor", part:GetAttribute("Floor") + floors)
		end
	end
	local copies = {}
	for _, folder in model.Pieces:GetChildren() do
		local number = tonumber(folder.Name:match("%d+")) :: number
		if number == 3 or number == 4 then
			table.insert(copies, { from = folder, number = number })
		elseif number > 4 then
			folder.Name = string.format("Floor%02d", number + extra)
			for _, part in folder:GetChildren() do
				lift(part, extra)
			end
		end
	end
	for _, part in model.Decor:GetChildren() do
		local number = math.floor(part.Position.Y / FLOOR) + 1
		if number == 3 or number == 4 then
			table.insert(copies, { from = part, number = number })
		elseif number > 4 then
			lift(part, extra)
		end
	end
	for _, copy in copies do
		for more = 2, extra, 2 do
			local new = copy.from:Clone()
			if new:IsA("Folder") then
				new.Name = string.format("Floor%02d", copy.number + more)
				for _, part in new:GetChildren() do
					lift(part, more)
				end
			else
				lift(new, more)
			end
			new.Parent = copy.from.Parent
		end
	end
end

-- It would be pitch dark inside. The light hangs from one of the lobby's ceiling slabs.
local function lightUp(template: Model)
	for _, part in template.Pieces:GetDescendants() do
		if part:IsA("BasePart") and part:GetAttribute("Floor") == 1 and part:GetAttribute("Kind") == "Slab" then
			local lamp = Instance.new("Attachment")
			lamp.Name = "Lamp"
			lamp.WorldPosition = Vector3.new(0, FLOOR - 4, 0)
			lamp.Parent = part
			lamp.WorldPosition = Vector3.new(0, FLOOR - 4, 0)
			local light = Instance.new("PointLight")
			light.Color, light.Range, light.Brightness = Color3.fromRGB(255, 226, 184), 46, 1.6
			light.Shadows = false
			light.Parent = lamp
			break
		end
	end
end

local bases: { [string]: Model } = {}
local sheets: { [string]: string } = {}
for _, kind in CityBuildings.TYPES do
	local folder = ReplicatedStorage.Shared:FindFirstChild("CityBuildings")
	local real = folder and folder:FindFirstChild(kind.name)
	if real and not usable(real) then
		warn(kind.name .. " is missing pieces or attributes, so a stand-in is used")
		real = nil
	end
	if kind.kit and not real then
		CityBuildings.byName[kind.name] = nil -- there's no stand-in for these: see CityBuildings.make
		continue
	end
	local base = if real then real:Clone() :: Model else standIn(kind)
	if real then
		loadMeshes(base)
	end
	base.Name = kind.name
	base:PivotTo(CFrame.identity)
	-- The walls' own texture can't be read from here, but every part uses the same sheet.
	for _, part in base:GetDescendants() do
		if part:IsA("MeshPart") and part.TextureID ~= "" then
			sheets[kind.name] = part.TextureID
			break
		end
	end
	if not kind.kit then
		CityRoofs.collect(base, kind.floors)
		stretch(base, kind.tallest - kind.floors)
	end
	bases[kind.name] = base
end

-- One of every building in every look.
local templates: { [string]: { Model } } = {}
for _, kind in CityBuildings.byName do
	if kind.kit then
		local looks = CityParts.looks(kind.name)
		templates[kind.name] = {}
		for number in looks do
			local template = if #looks > 1 then bases[kind.name]:Clone() else bases[kind.name]
			CityParts.addToKit(template, if #looks > 1 then number else nil)
			lightUp(template)
			templates[kind.name][number] = template
		end
		continue
	end
	templates[kind.name] = {}
	for number, look in CityParts.looks(kind.name) do
		local template = bases[kind.name]:Clone()
		CityParts.addTo(template, kind.tallest, look, sheets)
		lightUp(template)
		templates[kind.name][number] = template
	end
end

-- A new building, not in the world yet. With fewer floors than the model has, some from the middle
-- are left out, so the lobby and the roof stay. `look` and `roof` are { front, back } numbers from
-- CityParts.looks and CityRoofs.
function CityBuildings.make(name: string, floors: number, place: CFrame, look: number, roof: { number }): Model
	local kind = CityBuildings.byName[name] or CityBuildings.byName.OfficeTowerConcrete
	name = kind.name
	local model = (templates[name][look] or templates[name][1]):Clone()
	floors = math.max(floors, kind.least or 0)
	local most = 0
	for _, part in model.Pieces:GetDescendants() do
		if part:IsA("BasePart") then
			most = math.max(most, part:GetAttribute("Floor"))
		end
	end
	local out = math.clamp(most - floors, 0, math.max(most - 3, 0))
	out -= out % kind.every -- keeps the ledges evenly spaced
	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") then
			continue
		end
		local floor = part:GetAttribute("Floor")
		if part:FindFirstAncestor("Decor") then
			floor = math.floor(part.Position.Y / FLOOR) + 1
		end
		if floor > 2 + out then
			part.CFrame -= Vector3.yAxis * out * FLOOR
			part:SetAttribute("Floor", floor - out)
		elseif floor > 2 and out > 0 then
			part:Destroy()
		end
	end
	if not kind.kit then
		CityRoofs.add(model, most - out, roof[1], roof[2])
	end
	CityParts.hangPosters(model)
	model:SetAttribute("City", true)
	model:SetAttribute("Floors", most - out)
	model:PivotTo(place)
	return model
end

return CityBuildings
