-- Gives each joining player their own 640x640 plot, and clears it when they leave.
-- Plot 1 is built in src/workspace/Plots/Plot.model.json; the server copies it for other players.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapLayout = require(ReplicatedStorage.Shared.MapLayout)
local ResourceField = require(script.Parent.ResourceField)

local plotsFolder = workspace:WaitForChild("Plots")
local firstPlot = plotsFolder:WaitForChild("Plot")

-- One plot per spot in MapLayout.
for number, spot in MapLayout.plots do
	local plot = if number == 1 then firstPlot else firstPlot:Clone()
	plot.Name = "Plot" .. number
	plot:SetAttribute("Number", number)
	local ground = plot:FindFirstChild("Ground") :: BasePart
	-- Moved and turned to its spot, at the height it already has.
	local place = spot.cframe + Vector3.yAxis * ground.Position.Y
	plot:PivotTo(place * ground.CFrame:ToObjectSpace(plot:GetPivot()))
	plot.Parent = plotsFolder
end

Players.PlayerAdded:Connect(function(player)
	-- In order, so players spread out round the city.
	for number in MapLayout.plots do
		local plot = plotsFolder["Plot" .. number]
		if plot:GetAttribute("OwnerUserId") == 0 then
			plot:SetAttribute("OwnerUserId", player.UserId)
			task.spawn(ResourceField.fill, plot) -- cover it in trees, stone and ore to clear
			break
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	for _, plot in plotsFolder:GetChildren() do
		if plot:GetAttribute("OwnerUserId") == player.UserId and not plot:GetAttribute("Test") then
			plot.Buildings:ClearAllChildren()
			local roads = plot:FindFirstChild("Roads")
			if roads then
				roads:ClearAllChildren()
			end
			ResourceField.clear(plot)
			plot:SetAttribute("OwnerUserId", 0)
		end
	end
end)
