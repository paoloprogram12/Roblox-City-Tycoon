-- Puts a 640x640 plot on every spot in MapLayout. Cities.server hands them out to players.
-- Plot 1 is built in src/workspace/Plots/Plot.model.json; the server copies it for other players.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapLayout = require(ReplicatedStorage.Shared.MapLayout)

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
