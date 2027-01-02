-- Testing only: an extra plot with a finished vendor stand, the hiring offices, a paint store, all three shacks and a
-- cabin on it, to build on and tear down. It is only made in Studio, so it never appears in the published game.
--   * The blue pad next to spawn takes you there, and another one brings you back.
--   * There are a few trees in the far corner for a lumberjack, and rocks in a front corner for a miner.
--   * The green pad on the plot puts everything back and tops up your materials.
-- It belongs to whoever stepped on the blue pad last. It works like your own plot while you're
-- standing on it (see PlotGrid.plotOf); you keep your own plot too.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BuildingCatalog = require(ReplicatedStorage.Shared.BuildingCatalog)
local MapLayout = require(ReplicatedStorage.Shared.MapLayout)
local PlotGrid = require(ReplicatedStorage.Shared.PlotGrid)
local HouseDoor = require(script.Parent.HouseDoor)
local ResourceField = require(script.Parent.ResourceField)
local StepPad = require(script.Parent.StepPad)

if not RunService:IsStudio() then
	return
end

local SIZE = 160
local CENTER = MapLayout.TEST_PLOT + Vector3.yAxis * 0.5
local PAD_AT_SPAWN = Vector3.new(7, 0, -13)
local MATERIALS = 200 -- the green pad fills you up to this much of each
-- What stands on it: building id and the grid cell of its corner. The fronts face the pads.
local BUILDINGS = {
	{ "VendorStand", 4, 20 },
	{ "HiringOffice", 4, 29 },
	{ "HiringOfficeMedium", 11, 30 },
	{ "HiringOfficeBig", 20, 30 },
	{ "PaintStore", 18, 13 },
	{ "FramedShackLevel1", 9, 20 },
	{ "FramedShackLevel2", 15, 20 },
	{ "FramedShackLevel3", 25, 20 },
	{ "Cabin", 33, 20 },
}

local templates = ReplicatedStorage:WaitForChild("Buildings")

local function block(name: string, size: Vector3, position: Vector3, material: Enum.Material, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size, part.Position = size, position
	part.Material, part.Color = material, color
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	return part
end

-- Somewhere to stand around it.
local floor = block("TestFloor", Vector3.new(760, 20, 300), Vector3.new(CENTER.X, -10, CENTER.Z), Enum.Material.Concrete, Color3.fromRGB(110, 110, 112))
floor.Parent = workspace

local plot = Instance.new("Model")
plot.Name = "TestPlot"
plot:SetAttribute("Test", true) -- PlotSetup never hands this one out
plot:SetAttribute("OwnerUserId", -1)
local ground = block("Ground", Vector3.new(SIZE, 1, SIZE), CENTER, Enum.Material.Grass, Color3.new(0.43, 0.63, 0.35))
ground.Parent = plot
for _, name in { "Buildings", "Resources", "Drops", "Roads" } do
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = plot
end
plot.Parent = workspace:WaitForChild("Plots")

local function fill(player: Player)
	plot.Buildings:ClearAllChildren()
	plot.Drops:ClearAllChildren()
	plot.Roads:ClearAllChildren()
	plot:SetAttribute("OwnerUserId", player.UserId)
	for _, item in BUILDINGS do
		local id, x, z = table.unpack(item)
		local template = templates:WaitForChild(BuildingCatalog.byId[id].model)
		local width, depth = PlotGrid.footprint(template, 0)
		local model = template:Clone()
		model:PivotTo(PlotGrid.pivotFor(ground, template, x, z, 0))
		for name, value in {
			BuildingId = id, OwnerUserId = player.UserId, Rotation = 0,
			CellX = x, CellZ = z, CellsWide = width, CellsDeep = depth, Finished = true,
		} do
			model:SetAttribute(name, value)
		end
		HouseDoor.attach(model)
		model.Parent = plot.Buildings
	end
end

-- A few trees in the far corner for a lumberjack, and rocks and ore in a front corner for a miner.
local TREES = { x = 30, z = 30, every = 3, rows = 3 } -- grid cells
local ROCKS = { x = 2, z = 2, every = 3, wide = 4, deep = 2 }
local function plant()
	plot.Resources:ClearAllChildren()
	for x = 0, TREES.rows - 1 do
		for z = 0, TREES.rows - 1 do
			local spot = PlotGrid.center(ground, TREES.x + x * TREES.every, TREES.z + z * TREES.every, 1, 1)
			ResourceField.spawn(plot.Resources, "Tree", spot, Random.new())
		end
	end
	for x = 0, ROCKS.wide - 1 do
		for z = 0, ROCKS.deep - 1 do
			local spot = PlotGrid.center(ground, ROCKS.x + x * ROCKS.every, ROCKS.z + z * ROCKS.every, 1, 1)
			ResourceField.spawn(plot.Resources, if (x + z) % 2 == 0 then "Rock" else "Ore", spot, Random.new())
		end
	end
end

local function send(player: Player, position: Vector3, lookAt: Vector3)
	local character = player.Character
	if character then
		pcall(player.RequestStreamAroundAsync, player, position, 3)
		character:PivotTo(CFrame.lookAt(position, Vector3.new(lookAt.X, position.Y, lookAt.Z)))
	end
end

local top = CENTER + Vector3.new(0, 0.5, 0)
local arrival = top + Vector3.new(0, 4, -SIZE / 2 + 26)

StepPad.new("ToTestPlot", PAD_AT_SPAWN, "TEST PLOT", "3FA7E0", function(player)
	if plot:GetAttribute("OwnerUserId") ~= player.UserId then
		fill(player)
		plant()
	end
	send(player, arrival, CENTER)
end)
StepPad.new("FromTestPlot", top + Vector3.new(-14, 0, -SIZE / 2 + 16), "BACK TO SPAWN", "3FA7E0", function(player)
	send(player, Vector3.new(0, 4, 8), Vector3.zero)
end)
StepPad.new("ResetTestPlot", top + Vector3.new(14, 0, -SIZE / 2 + 16), "RESET + materials", "6FBF2A", function(player)
	fill(player)
	plant()
	local materials = player:FindFirstChild("Materials")
	for _, value in if materials then materials:GetChildren() else {} do
		if value:IsA("IntValue") then
			value.Value = math.max(value.Value, MATERIALS)
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	if plot:GetAttribute("OwnerUserId") == player.UserId then
		plot.Buildings:ClearAllChildren()
		plot.Resources:ClearAllChildren()
		plot:SetAttribute("OwnerUserId", -1)
	end
end)
