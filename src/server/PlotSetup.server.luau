-- Gives each joining player their own 100x100 plot, and clears it when they leave.
-- Plot 1 is built in src/workspace/Plots/Plot.model.json; the server copies it for other players.
local Players = game:GetService("Players")

local plotsFolder = workspace:WaitForChild("Plots")
local firstPlot = plotsFolder:WaitForChild("Plot")

-- Where each extra plot goes, relative to the first one (in studs). 10-stud gap between plots.
local EXTRA_PLOT_OFFSETS = {
	Vector3.new(110, 0, 0),
	Vector3.new(0, 0, 110),
	Vector3.new(110, 0, 110),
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
			break
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	for _, plot in plotsFolder:GetChildren() do
		if plot:GetAttribute("OwnerUserId") == player.UserId then
			plot.Buildings:ClearAllChildren()
			plot:SetAttribute("OwnerUserId", 0)
		end
	end
end)
