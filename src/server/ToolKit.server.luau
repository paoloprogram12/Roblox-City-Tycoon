-- Your tools and upgrades: builds the tools, puts the right ones in your backpack and sells the next
-- levels (and packs of materials) at your shop. Everything there is to buy is in shared/ToolCatalog.
-- Your level in each line is an attribute on the Player; Cities puts them back from your save.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPack = game:GetService("StarterPack")

local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local ToolShapes = require(ReplicatedStorage.Shared.ToolShapes)
local CityState = require(script.Parent.CityState)

local SCALE = 1 / 20 -- studs per unit of the drawing
local SHOP_REACH = 20 -- studs from your shop's counter

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local buy = Instance.new("RemoteFunction")
buy.Name = "Buy"
buy.Parent = remotes

------------------------------------------------------------------------------------------
-- The tools
------------------------------------------------------------------------------------------

local function build(entry): Tool
	local shape = ToolShapes[entry.id]
	local SCALE = SCALE * (shape.size or 1)
	local tool = Instance.new("Tool")
	tool.Name = entry.id
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size, handle.Transparency = Vector3.one * 0.2, 1
	handle.Parent = tool
	for _, look in shape do
		if typeof(look) ~= "table" or typeof(look[5]) ~= "string" then
			continue -- `turn` and `grip`
		end
		local x, y, width, height, color, depth, _, angle, kind, z = table.unpack(look, 1, 10)
		local part = Instance.new("Part")
		part.Name = "Piece"
		part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		local glows = string.sub(color, 1, 1) == "*"
		part.Material, part.Color = if glows then Enum.Material.Neon else Enum.Material.SmoothPlastic, Color3.fromHex((string.gsub(color, "*", "")))
		part.Reflectance = if shape.gold then 0.15 else 0
		part.Size = Vector3.new(width, height, depth) * SCALE
		local frame = CFrame.new((x - 32) * SCALE, (32 - y) * SCALE, (z or 0) * SCALE) * CFrame.Angles(0, 0, -math.rad(angle or 0))
		if kind == "Ball" then
			local round = Instance.new("SpecialMesh")
			round.MeshType = Enum.MeshType.Sphere
			round.Parent = part
		elseif kind == "Tube" then
			part.Shape = Enum.PartType.Cylinder -- lies along X
		elseif kind == "Disc" then
			part.Shape = Enum.PartType.Cylinder
			part.Size = Vector3.new(depth, width, height) * SCALE
			frame *= CFrame.Angles(0, math.pi / 2, 0)
		end
		part.CFrame = frame
		part.Parent = tool
	end
	for _, part in tool:GetChildren() do
		if part:IsA("BasePart") then
			part.CanCollide, part.CanTouch, part.CanQuery, part.Massless = false, false, false, true
			if part ~= handle then
				local weld = Instance.new("WeldConstraint")
				weld.Part0, weld.Part1 = handle, part
				weld.Parent = part
			end
		end
	end
	local grip = shape.grip or { 32, 46 }
	-- The front of the drawing points away from you.
	tool.Grip = CFrame.new((grip[1] - 32) * SCALE, (32 - grip[2]) * SCALE, 0) * CFrame.fromMatrix(Vector3.zero, Vector3.new(0, 0, 1), Vector3.yAxis, Vector3.new(-1, 0, 0))
	tool:SetAttribute("Welded", true)
	return tool
end

local templates: { [string]: Tool } = {}
-- Real models win from the drawings. They move out of StarterPack, or everyone would get all of them.
for _, tool in StarterPack:GetChildren() do
	local id = tool:GetAttribute("ToolId")
	if tool:IsA("Tool") and ToolCatalog.byId[id] then
		tool.Parent = nil
		templates[id] = tool
	end
end
for _, entry in ToolCatalog.list do
	local tool = templates[entry.id] or build(entry)
	tool.RequiresHandle, tool.CanBeDropped = true, false
	tool.ToolTip = entry.name
	tool:SetAttribute("ToolId", entry.id)
	tool:SetAttribute("Fast", entry.fast or nil)
	tool:SetAttribute("Auto", entry.auto or nil)
	templates[entry.id] = tool
end

CityState.toolModel = function(id: string): Tool
	return templates[id]:Clone()
end

-- Puts the tool of your level in your backpack for every line, and takes the older ones away.
local function sync(player: Player)
	local backpack = player:FindFirstChildOfClass("Backpack")
	local character = player.Character
	if not backpack then
		return
	end
	for _, line in ToolCatalog.lines do
		if not line.tool then
			continue
		end
		local want = ToolCatalog.current(player, line.id)
		local has, inHand = false, false
		for _, place in { backpack, character } :: { Instance } do
			for _, tool in place:GetChildren() do
				local entry = tool:IsA("Tool") and ToolCatalog.byId[tool:GetAttribute("ToolId") or ""]
				if not entry or entry.line ~= line.id then
					continue
				elseif entry == want and not has then
					has = true
				else
					inHand = inHand or place == character
					tool:Destroy()
				end
			end
		end
		if not has then
			local tool = templates[want.id]:Clone()
			tool.Parent = backpack
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if inHand and humanoid then
				humanoid:EquipTool(tool)
			end
		end
	end
end

local function watch(player: Player)
	for _, line in ToolCatalog.lines do
		local name = ToolCatalog.attribute(line.id)
		if not player:GetAttribute(name) then
			player:SetAttribute(name, 1)
		end
		player:GetAttributeChangedSignal(name):Connect(function()
			sync(player)
		end)
	end
	local function strength()
		player:SetAttribute("CarryCapacity", math.min(ToolCatalog.current(player, "Carry").stat, ToolCatalog.HANDS))
	end
	player:GetAttributeChangedSignal(ToolCatalog.attribute("Carry")):Connect(strength)
	strength()
	player.CharacterAdded:Connect(function()
		player:WaitForChild("Backpack", 10)
		task.wait() -- whatever Roblox puts in it comes first
		sync(player)
	end)
	sync(player)
end
Players.PlayerAdded:Connect(watch)
for _, player in Players:GetPlayers() do
	task.spawn(watch, player)
end

------------------------------------------------------------------------------------------
-- Buying
------------------------------------------------------------------------------------------

local function atShop(player: Player): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	for _, spot in CollectionService:GetTagged("ShopSpot") do
		if root and spot:GetAttribute("OwnerUserId") == player.UserId and (spot.Position - root.Position).Magnitude < SHOP_REACH then
			return true
		end
	end
	return false
end

-- Takes the money, if there's enough.
local function pay(player: Player, price: number): (boolean, string?)
	local stats = player:FindFirstChild("leaderstats")
	local cash = stats and stats:FindFirstChild("Cash") :: IntValue?
	if not cash or cash.Value < price then
		return false, `You need ${price - (if cash then cash.Value else 0)} more`
	end
	cash.Value -= price
	return true, nil
end

-- Buy("Level", line, level) or Buy("Pack", material, which). Returns whether it worked, and a message.
buy.OnServerInvoke = function(player: Player, what: any, id: any, number: any)
	if typeof(id) ~= "string" or typeof(number) ~= "number" then
		return false, "Something went wrong"
	end
	if not atShop(player) then
		return false, "Go to your shop to buy that"
	end
	if what == "Level" and ToolCatalog.lineById[id] then
		local _, nextUp = ToolCatalog.current(player, id)
		-- The level has to be the one you saw, so a double click can't buy two.
		if not nextUp or nextUp.level ~= number then
			return false, nil
		end
		local ok, why = pay(player, nextUp.price)
		if ok then
			player:SetAttribute(ToolCatalog.attribute(id), nextUp.level)
		end
		return ok, why or `New: {nextUp.name}!`
	elseif what == "Pack" then
		local pack = ToolCatalog.packs[number]
		local materials = player:FindFirstChild("Materials")
		local value = materials and materials:FindFirstChild(id) :: IntValue?
		if not pack or not pack[id] or not value then
			return false, "Something went wrong"
		end
		local ok, why = pay(player, pack[id])
		if ok then
			value.Value += pack.amount
		end
		return ok, why or `+{pack.amount} {id}`
	end
	return false, "Something went wrong"
end
