-- The city buildings you can smash (see CitySmash). Each is made of loose pieces, floor by floor.
--
-- The models are in src/shared/CityBuildings, one file per building:
--   Model > Pieces > Floor01, Floor02... > parts    and    Model > Decor > parts
--   Every part in Pieces has the attributes Floor (1 = ground), Kind (Column, Slab or Panel) and
--   Material (Glass, Concrete or Metal). The pivot is on the ground in the middle, the front is -Z.
-- CityParts adds the doors and stairs.
-- If a model isn't there yet, a plain stand-in with the same pieces is used.
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CityParts = require(script.Parent.CityParts)

local CityBuildings = {}

CityBuildings.FLOOR = 12 -- studs from one floor to the next
local FLOOR = CityBuildings.FLOOR
local LOAD_TIME = 15 -- seconds to wait for the meshes at most

CityBuildings.TYPES = {
	{ name = "OfficeTowerGlass", floors = 11, material = "Glass", colors = { Color3.fromRGB(86, 152, 172), Color3.fromRGB(104, 172, 188) } },
	{ name = "OfficeTowerConcrete", floors = 8, material = "Concrete", colors = { Color3.fromRGB(196, 172, 138), Color3.fromRGB(182, 158, 126) } },
}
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
		if part:IsA("MeshPart") and part.MeshId ~= "" and part.MeshSize == Vector3.zero then
			groups[part.MeshId] = groups[part.MeshId] or {}
			table.insert(groups[part.MeshId], part)
		end
	end
	local waiting = 0
	for id, parts in groups do
		waiting += 1
		task.spawn(function()
			local ok, fresh = pcall(AssetService.CreateMeshPartAsync, AssetService, Content.fromUri(id), { CollisionFidelity = Enum.CollisionFidelity.Box })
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

local templates: { [string]: Model } = {}
for _, kind in CityBuildings.TYPES do
	local folder = ReplicatedStorage.Shared:FindFirstChild("CityBuildings")
	local real = folder and folder:FindFirstChild(kind.name)
	if real and not usable(real) then
		warn(kind.name .. " is missing pieces or attributes, so a stand-in is used")
		real = nil
	end
	local template = if real then real:Clone() :: Model else standIn(kind)
	if real then
		loadMeshes(template)
	end
	template.Name = kind.name
	template:PivotTo(CFrame.identity)
	CityParts.addTo(template, kind.floors)
	-- It would be pitch dark inside. The light hangs from one of the lobby's ceiling slabs.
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
	templates[kind.name] = template
end

-- A new building, not in the world yet. With fewer floors than the model has, some from the middle
-- are left out, so the lobby and the roof stay.
function CityBuildings.make(name: string, floors: number, place: CFrame): Model
	local model = templates[name]:Clone()
	local most = 0
	for _, part in model.Pieces:GetDescendants() do
		if part:IsA("BasePart") then
			most = math.max(most, part:GetAttribute("Floor"))
		end
	end
	local out = math.clamp(most - floors, 0, most - 3)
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
	model:SetAttribute("City", true)
	model:SetAttribute("Floors", most - out)
	model:PivotTo(place)
	return model
end

return CityBuildings
