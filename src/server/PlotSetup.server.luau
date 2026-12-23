-- Gives each joining player their own 320x320 plot, and clears it when they leave.
-- Plot 1 is built in src/workspace/Plots/Plot.model.json; the server copies it for other players.
local Players = game:GetService("Players")

local ResourceField = require(script.Parent.ResourceField)

local plotsFolder = workspace:WaitForChild("Plots")
local firstPlot = plotsFolder:WaitForChild("Plot")

-- Where each extra plot goes, relative to the first one (in studs). The four plots sit
-- around the spawn (at the origin) with a 20-stud road between them.
local EXTRA_PLOT_OFFSETS = {
	Vector3.new(340, 0, 0),
	Vector3.new(0, 0, -340),
	Vector3.new(340, 0, -340),
}

firstPlot.Name = "Plot1"
for index, offset in EXTRA_PLOT_OFFSETS do
	local copy = firstPlot:Clone()
	copy.Name = "Plot" .. (index + 1)
	copy:PivotTo(firstPlot:GetPivot() + offset)
	copy.Parent = plotsFolder
end

Players.PlayerAdded:Connect(function(player)
	for _, plot in plotsFolder:GetChildren() do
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
			ResourceField.clear(plot)
			plot:SetAttribute("OwnerUserId", 0)
		end
	end
end)
