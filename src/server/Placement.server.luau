-- Places buildings on a player's plot when they confirm a spot in build mode.
-- The client only *asks*; this script checks everything again before spending cash.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildingCatalog = require(ReplicatedStorage.Shared.BuildingCatalog)
local PlotGrid = require(ReplicatedStorage.Shared.PlotGrid)

local AssetService = game:GetService("AssetService")

local Buildings = require(script.Parent.Buildings)
local Construction = require(script.Parent.Construction)
local makeWindows = require(script.Parent.HouseWindows)
local templates = ReplicatedStorage:WaitForChild("Buildings")

-- Built places serialize InitialSize. Live sync can still skip this hidden property, and the shape
-- that leaves a doorway open (pieces with the attribute Doorway).
local OPEN = Enum.CollisionFidelity.PreciseConvexDecomposition
local function repairMeshes()
	local sources = {}
	for _, name in {"ConstructionKitImport", "SawnTimberLibrary", "WorksiteKit"} do
		local library = game.ServerStorage:FindFirstChild(name)
		if library then
			for _, source in library:GetDescendants() do
				if source:IsA("MeshPart") then sources[source.MeshId .. source.CollisionFidelity.Name] = source end
			end
		end
	end
	for _, meshPart in templates:GetDescendants() do
		if meshPart:FindFirstAncestor("StarterShack") then continue end
		if not meshPart:IsA("MeshPart") then continue end
		local closed = meshPart:GetAttribute("Doorway") and meshPart.CollisionFidelity ~= OPEN
		if (closed or meshPart.MeshSize == Vector3.zero) and meshPart.MeshId ~= "" then
			local size, texture = meshPart.Size, meshPart.TextureID
			local ok, err = pcall(function()
				-- With holes you can walk through, for pieces that ask for it.
				local shape = if closed then OPEN else meshPart.CollisionFidelity
				local key = meshPart.MeshId .. shape.Name
				local fresh = sources[key]
				if not fresh then
					fresh = AssetService:CreateMeshPartAsync(Content.fromUri(meshPart.MeshId), { CollisionFidelity = shape })
					sources[key] = fresh
				end
				meshPart:ApplyMesh(fresh)
			end)
			if ok then
				meshPart.Size = size
				meshPart.TextureID = texture
			else
				warn("Couldn't load mesh for " .. meshPart:GetFullName() .. ": " .. tostring(err))
			end
		end
	end
end
repairMeshes()
for _, name in { "House", "House2" } do
	if templates:FindFirstChild(name) then
		makeWindows(templates[name])
	end
end
templates:SetAttribute("Ready", true) -- Cities waits for this before it puts saved buildings back

local remotes = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
remotes.Name = "Remotes"
remotes.Parent = ReplicatedStorage

local placeBuilding = Instance.new("RemoteFunction")
placeBuilding.Name = "PlaceBuilding"
placeBuilding.Parent = remotes

local interact = Instance.new("RemoteEvent")
interact.Name = "BuildPiece"
interact.Parent = remotes
interact.OnServerEvent:Connect(function(player, site, target)
	if typeof(site) ~= "Instance" or typeof(target) ~= "Instance" then return end
	local message = Construction.interact(player,site,target)
	if message then interact:FireClient(player,message) end
end)

-- Hammer swings: the swinging client already animated itself; tell everyone else.
local toolSwing = Instance.new("RemoteEvent")
toolSwing.Name = "ToolSwing"
toolSwing.Parent = remotes
local lastSwing: { [Player]: number } = {}
toolSwing.OnServerEvent:Connect(function(player, style)
	local now = os.clock()
	if now - (lastSwing[player] or 0) < 0.16 then
		return
	end
	lastSwing[player] = now
	if not (player.Character and player.Character:FindFirstChildOfClass("Tool")) then
		return
	end
	for _, other in Players:GetPlayers() do
		if other ~= player then
			toolSwing:FireClient(other, player, if style == "Pry" then "Pry" else nil)
		end
	end
end)
Players.PlayerRemoving:Connect(function(player)
	lastSwing[player] = nil
end)

local lastPlaceTime: { [Player]: number } = {}

local function isWholeNumber(value: any): boolean
	return typeof(value) == "number" and value % 1 == 0 -- also rejects NaN and infinity
end

-- Returns (success, message). The message is shown to the player.
placeBuilding.OnServerInvoke = function(player: Player, buildingId: any, cellX: any, cellZ: any, rotation: any)
	-- Never trust what the client sends: check every value.
	if typeof(buildingId) ~= "string" or not isWholeNumber(cellX) or not isWholeNumber(cellZ) or not isWholeNumber(rotation) then
		return false, "Something went wrong"
	end
	if rotation < 0 or rotation > 3 then
		return false, "Something went wrong"
	end

	local building = BuildingCatalog.byId[buildingId]
	if not building or not building.unlocked then
		return false, "That building is locked"
	end
	for what, message in { shop = "You already have a shop. Tear it down first", hiring = "You already have a hiring office. Tear it down first", paint = "You already have a paint store" } do
		if not building[what] then
			continue
		end
		local plot = PlotGrid.plotOf(player)
		for _, model in if plot then plot.Buildings:GetChildren() else {} do
			local other = BuildingCatalog.byId[model:GetAttribute("BuildingId")]
			if other and other[what] then
				return false, message
			end
		end
	end
	local template = templates:FindFirstChild(building.model)
	if not template then
		return false, "That building isn't ready yet"
	end

	-- Ignore spam clicks.
	local now = os.clock()
	if lastPlaceTime[player] and now - lastPlaceTime[player] < 0.3 then
		return false, "Slow down!"
	end
	lastPlaceTime[player] = now

	local plot = PlotGrid.plotOf(player)
	if not plot then
		return false, "You don't have a plot yet"
	elseif plot:GetAttribute("Loading") then
		return false, "Your city is still loading"
	end
	local materials = player:FindFirstChild("Materials")
	if not BuildingCatalog.canAfford(building, materials) then
		return false, "Need " .. BuildingCatalog.costText(building, BuildingCatalog.missing(building, materials)) .. " more"
	end

	local ground = plot.Ground
	local width, depth = PlotGrid.footprint(template, rotation)
	if not PlotGrid.inside(ground, cellX, cellZ, width, depth) then
		return false, "That's outside your plot"
	end
	if PlotGrid.blocked(plot, cellX, cellZ, width, depth) then
		return false, "Something is in the way"
	end


	local model = Buildings.make(plot, player, building, template, cellX, cellZ, rotation)
	model.Parent = plot.Buildings
	local ok, message = pcall(Construction.start,player,plot,model,building,cellX,cellZ,width,depth)
	if not ok then
		model:Destroy()
		warn(message)
		return false, "Site could not be created"
	end
	for name, amount in building.cost do
		local value = materials:FindFirstChild(name)
		if value then
			value.Value -= amount
		end
	end

	return true, if building.home == "House" then "Site ready! Fill a bucket at the mixer" else "Site ready! Pick up wood at the crate"
end

Players.PlayerRemoving:Connect(function(player)
	lastPlaceTime[player] = nil
end)
