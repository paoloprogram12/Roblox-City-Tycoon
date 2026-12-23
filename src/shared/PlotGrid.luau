-- Grid math shared by the client (ghost preview) and the server (real placement),
-- so both always agree on where a building goes.
--
-- Positions are stored as grid cells: (0, 0) is the plot corner with the smallest X and Z.
-- `rotation` is 0-3, in quarter turns.
local RoadGrid = require(script.Parent.RoadGrid)

local PlotGrid = {}

PlotGrid.CELL = 4 -- studs per grid square

-- The plot a player is building on: the one of theirs they're standing on, otherwise their main
-- one. (Only the Studio test plot can give someone two.)
function PlotGrid.plotOf(player: Player): Model?
	local plots = workspace:FindFirstChild("Plots")
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local main = nil
	for _, plot in if plots then plots:GetChildren() else {} do
		if plot:GetAttribute("OwnerUserId") ~= player.UserId then
			continue
		end
		local ground = plot:FindFirstChild("Ground") :: BasePart?
		if ground and root then
			local at = ground.CFrame:PointToObjectSpace(root.Position)
			if math.abs(at.X) <= ground.Size.X / 2 and math.abs(at.Z) <= ground.Size.Z / 2 then
				return plot :: Model
			end
		end
		if not plot:GetAttribute("Test") then
			main = plot
		end
	end
	return main
end

-- The plot corner (smallest X and Z) on top of the ground.
function PlotGrid.corner(ground: BasePart): CFrame
	return ground.CFrame * CFrame.new(-ground.Size.X / 2, ground.Size.Y / 2, -ground.Size.Z / 2)
end

-- Which way the plot is turned, in radians. Its front (-Z) faces the city.
function PlotGrid.yaw(ground: BasePart): number
	local _, yaw = ground.CFrame:ToOrientation()
	return yaw
end

-- How many cells the plot has along X and Z.
function PlotGrid.cellCount(ground: BasePart): (number, number)
	return math.floor(ground.Size.X / PlotGrid.CELL), math.floor(ground.Size.Z / PlotGrid.CELL)
end

-- Size and center offset of a building template, measured once and remembered.
local measured = setmetatable({}, { __mode = "k" })
local function measure(template: Model): (Vector3, CFrame)
	local cached = measured[template]
	if not cached then
		local boxCFrame, size = template:GetBoundingBox()
		cached = { size = size, offset = template:GetPivot():ToObjectSpace(boxCFrame) }
		measured[template] = cached
	end
	return cached.size, cached.offset
end

-- Footprint in cells (width along X, depth along Z) after rotating.
function PlotGrid.footprint(template: Model, rotation: number): (number, number)
	local size = measure(template)
	local width = math.ceil(size.X / PlotGrid.CELL - 0.01)
	local depth = math.ceil(size.Z / PlotGrid.CELL - 0.01)
	if rotation % 2 == 1 then
		width, depth = depth, width
	end
	return width, depth
end

-- Turns a point on the ground into the footprint's starting cell, centered on the point
-- and kept inside the plot.
function PlotGrid.snap(ground: BasePart, point: Vector3, width: number, depth: number): (number, number)
	local localPoint = PlotGrid.corner(ground):PointToObjectSpace(point)
	local cellsX, cellsZ = PlotGrid.cellCount(ground)
	local cellX = math.floor(localPoint.X / PlotGrid.CELL - width / 2 + 0.5)
	local cellZ = math.floor(localPoint.Z / PlotGrid.CELL - depth / 2 + 0.5)
	return math.clamp(cellX, 0, cellsX - width), math.clamp(cellZ, 0, cellsZ - depth)
end

function PlotGrid.inside(ground: BasePart, cellX: number, cellZ: number, width: number, depth: number): boolean
	local cellsX, cellsZ = PlotGrid.cellCount(ground)
	return cellX >= 0 and cellZ >= 0 and cellX + width <= cellsX and cellZ + depth <= cellsZ
end

-- Center of the footprint on the ground.
function PlotGrid.center(ground: BasePart, cellX: number, cellZ: number, width: number, depth: number): CFrame
	return PlotGrid.corner(ground) * CFrame.new((cellX + width / 2) * PlotGrid.CELL, 0, (cellZ + depth / 2) * PlotGrid.CELL)
end

-- Where to put the building's pivot so it sits centered on its footprint, resting on the ground.
function PlotGrid.pivotFor(ground: BasePart, template: Model, cellX: number, cellZ: number, rotation: number): CFrame
	local size, offset = measure(template)
	local width, depth = PlotGrid.footprint(template, rotation)
	local center = PlotGrid.center(ground, cellX, cellZ, width, depth) * CFrame.Angles(0, rotation * math.pi / 2, 0)
	return center * CFrame.new(-offset.X, size.Y / 2 - offset.Y, -offset.Z)
end

-- True if another building already uses any of these cells.
function PlotGrid.blocked(plot: Model, cellX: number, cellZ: number, width: number, depth: number): boolean
	-- Reserve the full rectangle even when the blueprint is still empty.
	for _, model in plot.Buildings:GetChildren() do
		local x, z = model:GetAttribute("CellX"), model:GetAttribute("CellZ")
		local w, d = model:GetAttribute("CellsWide"), model:GetAttribute("CellsDeep")
		if x and z and w and d and cellX < x+w and x < cellX+width and cellZ < z+d and z < cellZ+depth then
			return true
		end
	end
	if RoadGrid.anyIn(plot, cellX, cellZ, width, depth) then
		return true
	end
	local ground = plot:FindFirstChild("Ground") :: BasePart
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local resources = plot:FindFirstChild("Resources")
	-- Curbside holds the Vacant signs and mailboxes in front of buildings.
	params.FilterDescendantsInstances = { plot:FindFirstChild("Buildings") :: Instance, resources, plot:FindFirstChild("Curbside") }
	local boxCFrame = PlotGrid.center(ground, cellX, cellZ, width, depth) * CFrame.new(0, 10, 0)
	-- Slightly smaller than the footprint so buildings can sit right next to each other.
	local boxSize = Vector3.new(width * PlotGrid.CELL - 0.5, 19, depth * PlotGrid.CELL - 0.5)
	for _, hit in workspace:GetPartBoundsInBox(boxCFrame, boxSize, params) do
		if resources and hit:IsDescendantOf(resources) then
			-- Trees, rocks and ore block building until they're cleared. Leaves overhead don't count.
			if hit.CanCollide then return true end
			continue
		end
		local model = hit:FindFirstAncestorOfClass("Model")
		if not model or not model:GetAttribute("CellsWide") then return true end
	end
	return false
end

return PlotGrid
