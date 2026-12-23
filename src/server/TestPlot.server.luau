-- Testing only: an extra plot with a finished vendor stand and all three shacks on it, to build
-- on and tear down. It is only made in Studio, so it never appears in the published game.
--   * The blue pad next to spawn takes you there, and another one brings you back.
--   * The green pad on the plot puts everything back and tops up your materials.
-- It belongs to whoever stepped on the blue pad last. It works like your own plot while you're
-- standing on it (see PlotGrid.plotOf); you keep your own plot too.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BuildingCatalog = require(ReplicatedStorage.Shared.BuildingCatalog)
local MapLayout = require(ReplicatedStorage.Shared.MapLayout)
local PlotGrid = require(ReplicatedStorage.Shared.PlotGrid)
local StepPad = require(script.Parent.StepPad)

if not RunService:IsStudio() then
	return
end

local SIZE = 160
local CENTER = Vector3.new(0, 0.5, -MapLayout.EDGE - 150) -- just off the edge of the map
local PAD_AT_SPAWN = Vector3.new(7, 0, -13)
local MATERIALS = 200 -- the green pad fills you up to this much of each
-- What stands on it: building id and the grid cell of its corner. The fronts face the pads.
local BUILDINGS = {
	{ "VendorStand", 4, 20 },
	{ "FramedShackLevel1", 9, 20 },
	{ "FramedShackLevel2", 15, 20 },
	{ "FramedShackLevel3", 25, 20 },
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
for _, name in { "Border", "Buildings", "Resources", "Drops" } do
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = plot
end
local WOOD = Color3.new(0.55, 0.35, 0.17)
for _, side in { -1, 1 } do
	local edge = side * SIZE / 2
	block("Edge", Vector3.new(SIZE + 1, 0.6, 1), CENTER + Vector3.new(0, 0.8, edge), Enum.Material.WoodPlanks, WOOD).Parent = plot.Border
	block("Edge", Vector3.new(1, 0.6, SIZE - 1), CENTER + Vector3.new(edge, 0.8, 0), Enum.Material.WoodPlanks, WOOD).Parent = plot.Border
end
plot.Parent = workspace:WaitForChild("Plots")

local function fill(player: Player)
	plot.Buildings:ClearAllChildren()
	plot.Drops:ClearAllChildren()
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
		model.Parent = plot.Buildings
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
	end
	send(player, arrival, CENTER)
end)
StepPad.new("FromTestPlot", top + Vector3.new(-14, 0, -SIZE / 2 + 16), "BACK TO SPAWN", "3FA7E0", function(player)
	send(player, Vector3.new(0, 4, 8), Vector3.zero)
end)
StepPad.new("ResetTestPlot", top + Vector3.new(14, 0, -SIZE / 2 + 16), "RESET + materials", "6FBF2A", function(player)
	fill(player)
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
		plot:SetAttribute("OwnerUserId", -1)
	end
end)
