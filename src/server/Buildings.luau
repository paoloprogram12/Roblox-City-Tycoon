-- Puts a building on a plot's grid: a new one (Placement) or one from a save (Cities).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlotGrid = require(ReplicatedStorage.Shared.PlotGrid)

local Buildings = {}

-- Not in the world yet, so more can be set on it first.
function Buildings.make(plot: Model, player: Player, building, template: Model, cellX: number, cellZ: number, rotation: number): Model
	local width, depth = PlotGrid.footprint(template, rotation)
	local model = template:Clone()
	model:PivotTo(PlotGrid.pivotFor(plot:FindFirstChild("Ground") :: BasePart, template, cellX, cellZ, rotation))
	for name, value in {
		BuildingId = building.id, OwnerUserId = player.UserId, Rotation = rotation,
		CellX = cellX, CellZ = cellZ, CellsWide = width, CellsDeep = depth,
	} do
		model:SetAttribute(name, value)
	end
	return model
end

return Buildings
