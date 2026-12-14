-- Builds one player plot with empty lots and gives it to a player when they join
local Players = game:GetService("Players")

local LOT_COUNT = 4   -- starting lots per plot
local LOT_SIZE = 24
local GAP = 8

local plotsFolder = Instance.new("Folder")
plotsFolder.Name = "Plots"
plotsFolder.Parent = workspace

local function makePlot(origin: Vector3)
	local plot = Instance.new("Model")
	plot.Name = "Plot"

	local ground = Instance.new("Part")
	ground.Name = "Ground"
	ground.Anchored = true
	ground.Size = Vector3.new(LOT_COUNT * (LOT_SIZE + GAP) + GAP, 1, LOT_SIZE + GAP * 2)
	ground.Position = origin
	ground.Material = Enum.Material.Grass
	ground.Color = Color3.fromRGB(110, 160, 90)
	ground.Parent = plot
	plot.PrimaryPart = ground

	local lots = Instance.new("Folder")
	lots.Name = "Lots"
	lots.Parent = plot

	local startX = origin.X - ground.Size.X / 2 + GAP + LOT_SIZE / 2
	for i = 1, LOT_COUNT do
		local lot = Instance.new("Part")
		lot.Name = "Lot" .. i
		lot.Anchored = true
		lot.Size = Vector3.new(LOT_SIZE, 0.2, LOT_SIZE)
		lot.Position = Vector3.new(startX + (i - 1) * (LOT_SIZE + GAP), origin.Y + 0.6, origin.Z)
		lot.Material = Enum.Material.Concrete
		lot.Color = Color3.fromRGB(150, 140, 120)
		lot:SetAttribute("Tier", 0) -- 0 = empty lot
		lot.Parent = lots
	end

	plot:SetAttribute("OwnerUserId", 0) -- 0 = unclaimed
	plot.Parent = plotsFolder
	return plot
end

makePlot(Vector3.new(0, 0.5, 0))

-- Give each joining player a free plot, and free it when they leave
Players.PlayerAdded:Connect(function(player)
	for _, plot in plotsFolder:GetChildren() do
		if plot:GetAttribute("OwnerUserId") == 0 then
			plot:SetAttribute("OwnerUserId", player.UserId)
			break
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	for _, plot in plotsFolder:GetChildren() do
		if plot:GetAttribute("OwnerUserId") == player.UserId then
			plot:SetAttribute("OwnerUserId", 0)
		end
	end
end)