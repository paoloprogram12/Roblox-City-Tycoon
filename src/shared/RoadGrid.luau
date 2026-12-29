-- Where a plot's roads are. They're painted stud by stud, on a finer grid than the buildings
-- (PlotGrid): "square" here always means a road square of one stud.
--
-- The squares are kept in patches of 16 x 16, which is also what you build at a time. Each patch is
-- a folder in plot.Roads named after its place ("3_7") with a Cells attribute: 256 letters, one per
-- square, "." where there's no road (RoadCatalog explains the letters). Only the server changes them.
local RoadGrid = {}

RoadGrid.CELL = 1 -- studs per road square
RoadGrid.PER_BUILDING_CELL = 4 -- road squares along one of PlotGrid's cells
RoadGrid.PATCH = 16 -- squares along one side of a patch
local PATCH = RoadGrid.PATCH
RoadGrid.BLOCK = 4 -- squares along one side of a block: what one moment of holding E does
RoadGrid.EMPTY = string.rep(".", PATCH * PATCH)

function RoadGrid.name(patchX: number, patchZ: number): string
	return patchX .. "_" .. patchZ
end

-- Which patch a square is in, and which of its letters is the square's.
function RoadGrid.patchOf(x: number, z: number): (number, number, number)
	return x // PATCH, z // PATCH, (z % PATCH) * PATCH + x % PATCH + 1
end

-- The square's letter, or nil if there's no road there.
function RoadGrid.get(plot: Instance, x: number, z: number): string?
	local roads = plot:FindFirstChild("Roads")
	if not roads or x < 0 or z < 0 then
		return nil
	end
	local patchX, patchZ, i = RoadGrid.patchOf(x, z)
	local patch = roads:FindFirstChild(RoadGrid.name(patchX, patchZ))
	local cells = patch and patch:GetAttribute("Cells")
	local letter = cells and string.sub(cells, i, i) or "."
	return if letter == "." then nil else letter
end

-- The same as RoadGrid.get, but quick when you need a lot of squares. It looks at each patch only
-- once, so make a new one after the roads change.
function RoadGrid.reader(plot: Instance): (number, number) -> string?
	local roads = plot:FindFirstChild("Roads")
	local known: { [number]: any } = {}
	return function(x, z)
		if x < 0 or z < 0 or not roads then
			return nil
		end
		local patchX, patchZ = x // PATCH, z // PATCH
		local key = patchZ * 65536 + patchX
		local cells = known[key]
		if cells == nil then
			local patch = roads:FindFirstChild(RoadGrid.name(patchX, patchZ))
			cells = patch and patch:GetAttribute("Cells") or false
			known[key] = cells
		end
		if not cells then
			return nil
		end
		local i = (z % PATCH) * PATCH + x % PATCH + 1
		local letter = string.sub(cells, i, i)
		return if letter == "." then nil else letter
	end
end

-- Is there any road under these building cells?
function RoadGrid.anyIn(plot: Instance, cellX: number, cellZ: number, width: number, depth: number): boolean
	local roads = plot:FindFirstChild("Roads")
	if not roads or #roads:GetChildren() == 0 then
		return false
	end
	local road, per = RoadGrid.reader(plot), RoadGrid.PER_BUILDING_CELL
	for x = cellX * per, (cellX + width) * per - 1 do
		for z = cellZ * per, (cellZ + depth) * per - 1 do
			if road(x, z) then
				return true
			end
		end
	end
	return false
end

-- Splits a patch into as few rectangles as possible, each with one value all over.
-- valueAt(dx, dz) is asked for every square, counted from the patch's corner. nil = leave it out.
function RoadGrid.rectangles(valueAt: (number, number) -> any)
	local values, pieces = {}, {}
	for dz = 0, PATCH - 1 do
		for dx = 0, PATCH - 1 do
			values[dz * PATCH + dx] = valueAt(dx, dz)
		end
	end
	for dz = 0, PATCH - 1 do
		for dx = 0, PATCH - 1 do
			local value = values[dz * PATCH + dx]
			if value == nil then
				continue
			end
			local wide, deep = 1, 1
			while dx + wide < PATCH and values[dz * PATCH + dx + wide] == value do
				wide += 1
			end
			local function rowMatches(row: number): boolean
				for i = 0, wide - 1 do
					if values[row * PATCH + dx + i] ~= value then
						return false
					end
				end
				return true
			end
			while dz + deep < PATCH and rowMatches(dz + deep) do
				deep += 1
			end
			for row = dz, dz + deep - 1 do
				for i = 0, wide - 1 do
					values[row * PATCH + dx + i] = nil
				end
			end
			table.insert(pieces, { x = dx, z = dz, wide = wide, deep = deep, value = value })
		end
	end
	return pieces
end

-- The squares covered by buildings and building sites. Ask with taken(x, z).
function RoadGrid.buildings(plot: Instance): (number, number) -> boolean
	local covered: { [number]: boolean } = {}
	local buildings = plot:FindFirstChild("Buildings")
	for _, model in if buildings then buildings:GetChildren() else {} do
		local cellX, cellZ = model:GetAttribute("CellX"), model:GetAttribute("CellZ")
		if cellX and cellZ then
			for x = cellX, cellX + (model:GetAttribute("CellsWide") or 0) - 1 do
				for z = cellZ, cellZ + (model:GetAttribute("CellsDeep") or 0) - 1 do
					covered[z * 65536 + x] = true
				end
			end
		end
	end
	local per = RoadGrid.PER_BUILDING_CELL
	return function(x, z)
		return covered[(z // per) * 65536 + x // per] == true
	end
end

-- What there is to do on a patch: the step furthest behind, and the squares waiting for it.
-- nil if there's no road, or it's finished.
function RoadGrid.work(cells: string?, RoadCatalog): (any, { number }?)
	local step, waiting, least = nil, {}, math.huge
	for i = 1, #(cells or "") do
		local letter = string.sub(cells :: string, i, i)
		if letter ~= "." then
			local kind, stage = RoadCatalog.read(letter)
			local todo = kind.steps[stage + 1]
			if todo and stage < least then
				step, waiting, least = todo, {}, stage
			end
			if todo and todo == step then
				table.insert(waiting, i)
			end
		end
	end
	return step, if step then waiting else nil
end

-- Of these squares of a patch, the block that's closest to a point (in squares from its corner).
function RoadGrid.block(squares: { number }, atX: number, atZ: number): { number }
	local BLOCK = RoadGrid.BLOCK
	local blocks: { [number]: { number } } = {}
	local best, near = {}, math.huge
	for _, i in squares do
		local blockX, blockZ = ((i - 1) % PATCH) // BLOCK, ((i - 1) // PATCH) // BLOCK
		local key = blockZ * PATCH + blockX
		if not blocks[key] then
			blocks[key] = {}
			local away = ((blockX + 0.5) * BLOCK - atX) ^ 2 + ((blockZ + 0.5) * BLOCK - atZ) ^ 2
			if away < near then
				best, near = blocks[key], away
			end
		end
		table.insert(blocks[key], i)
	end
	return best
end

-- Fewer hits for a patch that's only partly road.
function RoadGrid.hits(step, squares: number): number
	return math.max(1, math.ceil(step.hits * squares / (PATCH * PATCH)))
end

return RoadGrid
