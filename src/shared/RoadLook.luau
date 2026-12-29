-- Draws one patch of road so that squares side by side become a single road: outside corners are
-- round, inside corners are filled in, and the darker edge only runs round the outside.
-- The server draws the real roads with it, and the client the plan while you're painting.
local RoadCatalog = require(script.Parent.RoadCatalog)
local RoadGrid = require(script.Parent.RoadGrid)

local CELL, PATCH = RoadGrid.CELL, RoadGrid.PATCH
local EDGE = 0.6 -- how far the darker edge sticks out
local EDGE_HEIGHT = 0.04
local JOINT = 8 -- studs between the lines on a cement road
local ROUND = 2 -- squares: the biggest a corner gets. Narrow roads get smaller ones.
local FILL = 0.9 -- how much of that the filled-in inside corners take up
-- Where a road joins the street, going out from the plot. These follow the sidewalk in the map.
local CURB = 5.75 -- how far the sidewalk and its curb reach
local CURB_HEIGHT = 0.5 -- the sidewalk above the street
local LIP = 0.55 -- the short drop off the curb, which ends just before the street's white line
local PLOT_HEIGHT = 1 -- the plot's ground above the street
local BORDER_DROP = 0.05 -- the driveway's darker border lies this much lower than its middle

local SIDES = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local RoadLook = {}

-- What kind of corner is at (x, z), a point where four squares meet?
--   "out"  only one of the four is road: sx, sz point at it
--   "in"   only one of the four is empty: sx, sz point at it
-- and how big the rounding there can be, in squares (0 = leave it square).
-- `road` gives a square's letter, nil for no road, and true past the plot's edge.
local function cornerAt(road, x: number, z: number): (string?, number, number, number)
	local count, roadX, roadZ, emptyX, emptyZ = 0, 0, 0, 0, 0
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			if road(if sx > 0 then x else x - 1, if sz > 0 then z else z - 1) then
				count += 1
				roadX, roadZ = sx, sz
			else
				emptyX, emptyZ = sx, sz
			end
		end
	end
	if count ~= 1 and count ~= 3 then
		return nil, 0, 0, 0
	end
	local out = count == 1
	local sx, sz = if out then roadX else emptyX, if out then roadZ else emptyZ
	-- Square number i from the point, starting at 0, in the direction s (or away from it).
	local function step(from: number, s: number, i: number): number
		return if s > 0 then from + i else from - 1 - i
	end
	if not out and road(step(x, -sx, 0), step(z, -sz, 0)) == true then
		return "in", sx, sz, 0 -- at the plot's edge, where the road goes on to the street
	end
	-- How far the two sides run on straight from here. Each corner may use half of a side.
	local alongX, alongZ = 0, 0
	while alongX < ROUND * 2 and (road(step(x, sx, alongX), step(z, sz, 0)) ~= nil) == out and (road(step(x, sx, alongX), step(z, -sz, 0)) == nil) == out do
		alongX += 1
	end
	while alongZ < ROUND * 2 and (road(step(x, sx, 0), step(z, sz, alongZ)) ~= nil) == out and (road(step(x, -sx, 0), step(z, sz, alongZ)) == nil) == out do
		alongZ += 1
	end
	local size = math.min(ROUND, alongX // 2, alongZ // 2)
	if out then
		-- The rounded part has to be all one road, inside one patch.
		local letter = road(step(x, sx, 0), step(z, sz, 0))
		local function fits(): boolean
			local last = size - 1
			if step(x, sx, 0) // PATCH ~= step(x, sx, last) // PATCH or step(z, sz, 0) // PATCH ~= step(z, sz, last) // PATCH then
				return false
			end
			for i = 0, size * 2 - 1 do
				for j = 0, size * 2 - 1 do
					local here = road(step(x, sx, i), step(z, sz, j))
					if not here or (i < size and j < size and here ~= letter) then
						return false
					end
				end
			end
			return true
		end
		while size > 0 and not fits() do
			size -= 1
		end
	end
	return if out then "out" else "in", sx, sz, size
end

-- corner   the plot's corner (PlotGrid.corner), wide, deep: its size in road squares
-- get      (x, z) -> letter or nil, for squares inside the plot
-- only     optional (x, z) -> boolean: which squares to draw (the rest still count as neighbours)
function RoadLook.draw(parent: Instance, corner: CFrame, wide: number, deep: number, patchX: number, patchZ: number, get, only)
	local function road(x: number, z: number): any
		-- Past the plot's edge counts as road: that's where it joins the street.
		if x < 0 or z < 0 or x >= wide or z >= deep then
			return true
		end
		return get(x, z)
	end
	local fromX, fromZ = patchX * PATCH, patchZ * PATCH
	-- The letter of a square that this patch draws.
	local letters: { [number]: string } = {}
	for dz = 0, PATCH - 1 do
		for dx = 0, PATCH - 1 do
			local x, z = fromX + dx, fromZ + dz
			if x < wide and z < deep and (not only or only(x, z)) then
				letters[dz * PATCH + dx] = get(x, z)
			end
		end
	end
	if not next(letters) then
		return
	end
	local function mine(x: number, z: number): string?
		local dx, dz = x - fromX, z - fromZ
		return if dx < 0 or dz < 0 or dx >= PATCH or dz >= PATCH then nil else letters[dz * PATCH + dx]
	end
	local function lookOf(letter: string)
		local kind, stage = RoadCatalog.read(letter)
		return kind.looks[stage + 1], stage == #kind.steps
	end

	local function part(class: string, size: Vector3, cframe: CFrame, look, color: Color3): BasePart
		local new = Instance.new(class) :: any
		new.Anchored, new.CanCollide, new.CanTouch, new.CanQuery = true, false, false, false
		new.CastShadow = false
		new.Size, new.CFrame = size, corner * cframe
		new.Color, new.Material, new.Transparency = color, look.material, look.transparency or 0
		new.TopSurface, new.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		new.Parent = parent
		return new
	end
	-- A flat piece from (x0, z0) to (x1, z1), in studs from the corner.
	local function slab(x0: number, z0: number, x1: number, z1: number, height: number, look, color: Color3)
		part("Part", Vector3.new(x1 - x0, height, z1 - z0), CFrame.new((x0 + x1) / 2, height / 2, (z0 + z1) / 2), look, color)
	end
	local function disc(x: number, z: number, across: number, height: number, look, color: Color3)
		local new = part("Part", Vector3.new(height, across, across), CFrame.new(x, height / 2, z) * CFrame.Angles(0, 0, math.pi / 2), look, color) :: Part
		new.Shape = Enum.PartType.Cylinder
	end

	-- Corners.
	local cut: { [number]: boolean } = {} -- squares a round corner takes the place of
	for z = fromZ, fromZ + PATCH do
		for x = fromX, fromX + PATCH do
			local kind, sx, sz, size = cornerAt(road, x, z)
			if not kind or size == 0 then
				continue
			end
			if kind == "out" then
				local squareX, squareZ = if sx > 0 then x else x - 1, if sz > 0 then z else z - 1
				local letter = mine(squareX, squareZ)
				if letter then
					local look = lookOf(letter)
					for i = 0, size - 1 do
						for j = 0, size - 1 do
							cut[(squareZ + sz * j - fromZ) * PATCH + squareX + sx * i - fromX] = true
						end
					end
					local middleX, middleZ, across = (x + sx * size) * CELL, (z + sz * size) * CELL, size * 2 * CELL
					disc(middleX, middleZ, across, look.height - 0.01, look, look.color)
					disc(middleX, middleZ, across + EDGE * 2, EDGE_HEIGHT, look, look.edge)
				end
			else
				-- The inside of a bend. The square opposite the empty one draws it.
				local letter = mine(if sx > 0 then x - 1 else x, if sz > 0 then z - 1 else z)
				if letter then
					local look = lookOf(letter)
					local fill = size * FILL * CELL
					local at = Vector3.new(x * CELL + sx * fill / 2, look.height / 2 - 0.005, z * CELL + sz * fill / 2)
					local a, b = Vector3.new(sx, 0, 0), Vector3.new(0, 0, sz)
					part("WedgePart", Vector3.new(look.height - 0.01, fill, fill), CFrame.fromMatrix(at, a:Cross(-b), a, -b), look, look.color)
				end
			end
		end
	end

	-- Everything else, in as few big pieces as possible.
	for _, piece in RoadGrid.rectangles(function(dx, dz)
		local i = dz * PATCH + dx
		return if cut[i] then nil else letters[i]
	end) do
		local look = lookOf(piece.value)
		local x0, z0 = (fromX + piece.x) * CELL, (fromZ + piece.z) * CELL
		local x1, z1 = x0 + piece.wide * CELL, z0 + piece.deep * CELL
		slab(x0, z0, x1, z1, look.height, look, look.color)
		if look.joints then
			-- The lines between the slabs, always in the same places. Not along the side of the road.
			for x = math.ceil(x0 / JOINT) * JOINT, x1 - 1, JOINT do
				if x > x0 or (road(x - 1, z0) and road(x - 1, z1 - 1)) then
					slab(x - 0.07, z0, x + 0.07, z1, look.height + 0.01, look, look.joints)
				end
			end
			for z = math.ceil(z0 / JOINT) * JOINT, z1 - 1, JOINT do
				if z > z0 or (road(x0, z - 1) and road(x1 - 1, z - 1)) then
					slab(x0, z - 0.07, x1, z + 0.07, look.height + 0.01, look, look.joints)
				end
			end
		end
	end

	-- Where the road meets the street. `from` and `to` run along the plot's edge, `line` is the edge.
	local function joinStreet(sx: number, sz: number, line: number, from: number, to: number, freeFrom: boolean, freeTo: boolean, look, finished: boolean)
		local out = Vector3.new(sx, 0, sz)
		-- First the road, then its darker border: a little lower, and wider where the road ends.
		for _, border in { false, true } do
			local a = if border and freeFrom then from - EDGE else from
			local b = if border and freeTo then to + EDGE else to
			local drop = if border then BORDER_DROP else 0
			local along = (a + b) / 2
			local edge = (if sx ~= 0 then Vector3.new(line, 0, along) else Vector3.new(along, 0, line)) - Vector3.yAxis * PLOT_HEIGHT
			local function solid(class: string, near: number, far: number, bottom: number, top: number): BasePart
				local at = edge + out * (near + far) / 2 + Vector3.yAxis * (bottom + top) / 2
				-- A wedge is tall at its back (+Z), so its back goes against the plot.
				return part(class, Vector3.new(b - a, top - bottom, far - near), CFrame.lookAt(at, at + out), look, if border then look.edge else look.color)
			end
			if finished then
				-- A driveway: a gentle slope over the sidewalk, then a drop at the curb.
				local low, high = CURB_HEIGHT + look.height - drop, PLOT_HEIGHT + look.height - drop
				solid("Part", 0, CURB, 0, low).CanCollide = true
				solid("WedgePart", 0, CURB, low, high).CanCollide = true
				solid("WedgePart", CURB, CURB + LIP, 0, low).CanCollide = true
			else
				-- Not there yet: only cover the grassy side of the plot under the road.
				solid("Part", 0, if border then 0.05 else 0.08, 0, PLOT_HEIGHT + (if border then EDGE_HEIGHT else look.height))
			end
		end
	end

	-- The sides: the darker edge where there's grass next to the road, and the way onto the street.
	for _, side in SIDES do
		local sx, sz = side[1], side[2]
		for row = 0, PATCH - 1 do
			-- Walk along the row and join squares with the same letter and the same thing beside them.
			local start, letter, beside = 0, nil :: string?, nil :: string?
			for i = 0, PATCH do
				local x, z = if sx ~= 0 then fromX + row else fromX + i, if sx ~= 0 then fromZ + i else fromZ + row
				local here = if i < PATCH then mine(x, z) else nil
				local nextTo = nil
				if here then
					local neighbour = road(x + sx, z + sz)
					nextTo = if neighbour == nil then "grass" elseif neighbour == true then "street" else nil
				end
				if here == letter and nextTo == beside then
					continue
				end
				if letter and beside then
					local look, finished = lookOf(letter)
					local line = (row + (if sx ~= 0 then fromX else fromZ) + (if sx + sz > 0 then 1 else 0)) * CELL
					local first = if sx ~= 0 then fromZ else fromX
					local from, to = first + start, first + i
					if beside == "street" then
						local across = row + (if sx ~= 0 then fromX else fromZ)
						local function isFree(at: number): boolean
							return road(if sx ~= 0 then across else at, if sx ~= 0 then at else across) == nil
						end
						joinStreet(sx, sz, line, from * CELL, to * CELL, isFree(from - 1), isFree(to), look, finished)
					else
						local ends = {}
						for n, at in { from, to } do
							local kind, _, _, size = cornerAt(road, if sx ~= 0 then line / CELL else at, if sx ~= 0 then at else line / CELL)
							-- Stop where a round corner starts. Square corners need the edge to go round them.
							local short = if kind ~= "out" then 0 elseif size > 0 then size * CELL elseif sx ~= 0 then -EDGE else 0
							ends[n] = at * CELL + (if n == 1 then short else -short)
						end
						if ends[2] - ends[1] > 0.01 then
							local low, high = math.min(line, line + (sx + sz) * EDGE), math.max(line, line + (sx + sz) * EDGE)
							if sx ~= 0 then
								slab(low, ends[1], high, ends[2], EDGE_HEIGHT, look, look.edge)
							else
								slab(ends[1], low, ends[2], high, EDGE_HEIGHT, look, look.edge)
							end
						end
					end
				end
				start, letter, beside = i, here, nextTo
			end
		end
	end

	-- Loose clumps and pebbles, always in the same places.
	for i, letter in letters do
		local look = lookOf(letter)
		local x, z = fromX + i % PATCH, fromZ + i // PATCH
		if look.clumps and Random.new(x * 4099 + z):NextNumber() < look.clumps then
			-- Not half over the edge.
			if road(x - 1, z) and road(x + 1, z) and road(x, z - 1) and road(x, z + 1) then
				local rng = Random.new(z * 4099 + x)
				local size = rng:NextNumber(0.35, 0.8)
				local clump = part("Part", Vector3.new(size, size, size), CFrame.new((x + rng:NextNumber()) * CELL, look.height, (z + rng:NextNumber()) * CELL), look, look.clump or look.edge) :: Part
				if look.blocks then
					-- A stone that isn't in yet, a bit crooked.
					clump.Size = Vector3.new(size * 1.5, 0.3, size * 1.2)
					clump.CFrame *= CFrame.Angles(rng:NextNumber(-0.15, 0.15), rng:NextNumber(0, 3), rng:NextNumber(-0.15, 0.15))
					clump.Color = look.color
				else
					clump.Shape = Enum.PartType.Ball
				end
			end
		end
	end
end

local LINE = 0.28 -- how thick the outline is
local ARC = 5 -- straight bits that make up a round corner

-- Traces some squares of road (`squares` is a list of { x, z }) with a thin line that follows the
-- same round corners and filled-in bends as the road itself. `road` is like in cornerAt.
function RoadLook.outline(parent: Instance, corner: CFrame, squares: { { number } }, road)
	local function key(x: number, z: number): number
		return (z + 1) * 65536 + x + 1
	end
	local inside: { [number]: boolean } = {}
	for _, square in squares do
		inside[key(square[1], square[2])] = true
	end
	local function has(x: number, z: number): boolean
		return inside[key(x, z)] == true
	end
	local function line(x0: number, z0: number, x1: number, z1: number)
		local from, to = Vector3.new(x0 * CELL, 0.18, z0 * CELL), Vector3.new(x1 * CELL, 0.18, z1 * CELL)
		if (to - from).Magnitude < 0.01 then
			return
		end
		local part = Instance.new("Part")
		part.Name = "Outline"
		part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = true, false, false, false, false
		part.Material = Enum.Material.Neon
		part.Size = Vector3.new(LINE, 0.1, (to - from).Magnitude + LINE * 0.7) -- a bit longer, so the bits meet
		part.CFrame = corner * CFrame.lookAt((from + to) / 2, to)
		part.Parent = parent
	end
	-- Draws the corner at this point (once) and says how much shorter the straight lines get.
	local done: { [number]: number } = {}
	local function turn(x: number, z: number): number
		local known = done[key(x, z)]
		if known then
			return known
		end
		local short = 0
		local kind, sx, sz, size = cornerAt(road, x, z)
		if kind and size > 0 then
			local nearX, nearZ = if sx > 0 then x else x - 1, if sz > 0 then z else z - 1
			local farX, farZ = if sx > 0 then x - 1 else x, if sz > 0 then z - 1 else z
			if kind == "out" and has(nearX, nearZ) then
				short = size
				local middleX, middleZ = x + sx * size, z + sz * size
				for i = 0, ARC - 1 do
					local a, b = i / ARC * math.pi / 2, (i + 1) / ARC * math.pi / 2
					line(
						middleX - sx * size * math.cos(a), middleZ - sz * size * math.sin(a),
						middleX - sx * size * math.cos(b), middleZ - sz * size * math.sin(b)
					)
				end
			elseif kind == "in" and has(farX, farZ) and has(nearX, farZ) and has(farX, nearZ) then
				short = size * FILL
				line(x + sx * short, z, x, z + sz * short)
			end
		end
		done[key(x, z)] = short
		return short
	end
	for _, side in SIDES do
		local sx, sz = side[1], side[2]
		local stepX, stepZ = math.abs(sz), math.abs(sx)
		local function open(x: number, z: number): boolean
			return has(x, z) and not has(x + sx, z + sz)
		end
		for _, square in squares do
			local x, z = square[1], square[2]
			if not open(x, z) or open(x - stepX, z - stepZ) then
				continue
			end
			local length = 1
			while open(x + stepX * length, z + stepZ * length) do
				length += 1
			end
			local x0, z0 = if sx > 0 then x + 1 else x, if sz > 0 then z + 1 else z
			local x1, z1 = x0 + stepX * length, z0 + stepZ * length
			local a, b = turn(x0, z0), turn(x1, z1)
			line(x0 + stepX * a, z0 + stepZ * a, x1 - stepX * b, z1 - stepZ * b)
		end
	end
end

return RoadLook
