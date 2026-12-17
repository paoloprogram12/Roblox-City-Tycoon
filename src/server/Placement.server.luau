-- Places buildings on a player's plot when they confirm a spot in build mode.
-- The client only *asks*; this script checks everything again before spending cash.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildingCatalog = require(ReplicatedStorage.Shared.BuildingCatalog)
local PlotGrid = require(ReplicatedStorage.Shared.PlotGrid)

local AssetService = game:GetService("AssetService")

local templates = ReplicatedStorage:WaitForChild("Buildings")
local plotsFolder = workspace:WaitForChild("Plots")

-- Rojo can't fully copy MeshParts from .model.json files: their mesh size comes through
-- as 0,0,0 and the mesh renders hugely oversized. Reload each mesh from Roblox once at startup.
local function repairMeshes()
	for _, meshPart in templates:GetDescendants() do
		if meshPart:IsA("MeshPart") and meshPart.MeshSize == Vector3.zero and meshPart.MeshId ~= "" then
			local size, texture = meshPart.Size, meshPart.TextureID
			local ok, err = pcall(function()
				local fresh = AssetService:CreateMeshPartAsync(Content.fromUri(meshPart.MeshId))
				meshPart:ApplyMesh(fresh)
				fresh:Destroy()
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

local remotes = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
remotes.Name = "Remotes"
remotes.Parent = ReplicatedStorage

local placeBuilding = Instance.new("RemoteFunction")
placeBuilding.Name = "PlaceBuilding"
placeBuilding.Parent = remotes

local lastPlaceTime: { [Player]: number } = {}

local function findPlot(player: Player): Model?
	for _, plot in plotsFolder:GetChildren() do
		if plot:GetAttribute("OwnerUserId") == player.UserId then
			return plot
		end
	end
	return nil
end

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

	local plot = findPlot(player)
	if not plot then
		return false, "You don't have a plot yet"
	end
	local cash = player:FindFirstChild("leaderstats") and player.leaderstats:FindFirstChild("Cash")
	if not cash or cash.Value < building.cost then
		return false, "Not enough cash"
	end

	local ground = plot.Ground
	local width, depth = PlotGrid.footprint(template, rotation)
	if not PlotGrid.inside(ground, cellX, cellZ, width, depth) then
		return false, "That's outside your plot"
	end
	if PlotGrid.blocked(plot, cellX, cellZ, width, depth) then
		return false, "Something is in the way"
	end

	cash.Value -= building.cost

	local model = template:Clone()
	model:PivotTo(PlotGrid.pivotFor(ground, template, cellX, cellZ, rotation))
	model:SetAttribute("BuildingId", building.id)
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("CellX", cellX)
	model:SetAttribute("CellZ", cellZ)
	model:SetAttribute("Rotation", rotation)
	model.Parent = plot.Buildings

	return true, building.name .. " placed!"
end

Players.PlayerRemoving:Connect(function(player)
	lastPlaceTime[player] = nil
end)
