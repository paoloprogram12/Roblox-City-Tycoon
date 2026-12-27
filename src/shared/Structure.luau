-- Works out what holds a building up. Pure math, no Roblox calls, so it can be tested
-- outside Studio (tests/test_structure.py) and reused by any building.
--
-- Each piece is a box: { min={x,y,z}, max={x,y,z}, mass=number, health=0..1, gone=bool }.
--   Bearing  a piece rests on another one below it. Its middle has to sit between the
--            things it rests on, so a roof board needs a wall at both ends.
--   Hanging  a piece nailed to the side of its neighbour stays up, but only MAX_HANG studs
--            out from something that is properly supported.
--   Skin     (skin=true) siding, roofing and trim. It is nailed to the frame and holds nothing
--            but other skin of its own section, so walls can be stripped off a standing frame,
--            and fall when the frame behind them goes. The floor doesn't hold skin up.
--   Span     (span=true) a wide roof panel that has to rest on something at both ends: it
--            never hangs from one side.
--   Boxes    (boxes={{min=,max=},...}) a piece with a corner or a hole in it only touches others with
--            the boxes it's made of. Its min and max still go round all of them.
--   Load     every piece passes its weight, and all it carries, down to its supports. Lose
--            some supports and the rest carry more; past their limit they snap too.
-- (Kept to plain Lua syntax on purpose, so the outside test can run this exact file.)
local Structure = {}

Structure.MAX_HANG = 2.6 -- studs a piece can hang out sideways from solid support
Structure.SAFETY = 2.4 -- a piece snaps when it carries this many times its normal load

local FLOOR_HEIGHT = 2 -- taller things standing on the ground are posts, which do hold skin up
local TOUCH = 0.15 -- gaps smaller than this still count as touching

local function overlap(a, b, axis)
	return math.max(a.min[axis], b.min[axis]), math.min(a.max[axis], b.max[axis])
end

-- Where two pieces touch: how far they overlap along X and Z, and if any of it is on top of the
-- other. Nil if they don't touch.
local function touching(a, b)
	local x0, x1, z0, z1, on = math.huge, -math.huge, math.huge, -math.huge, false
	for _, one in ipairs(a.boxes or { a }) do
		for _, two in ipairs(b.boxes or { b }) do
			local xa, xb = overlap(one, two, 1)
			local ya, yb = overlap(one, two, 2)
			local za, zb = overlap(one, two, 3)
			if xb - xa > -TOUCH and yb - ya > -TOUCH and zb - za > -TOUCH then
				x0, x1 = math.min(x0, xa), math.max(x1, xb)
				z0, z1 = math.min(z0, za), math.max(z1, zb)
				on = on or (xb - xa > 0.1 and zb - za > 0.1)
			end
		end
	end
	if x1 == -math.huge then
		return nil
	end
	return x0, x1, z0, z1, on
end

-- Finds which pieces touch. Call once, while the building is intact.
function Structure.connect(pieces)
	local ground = math.huge
	for _, piece in ipairs(pieces) do
		ground = math.min(ground, piece.min[2])
	end
	for index, piece in ipairs(pieces) do
		piece.index = index
		piece.grounded = piece.min[2] <= ground + 0.301 -- exactly 0.3 counts
		piece.links = {}
	end
	for i, a in ipairs(pieces) do
		for j, b in ipairs(pieces) do
			if i ~= j then
				local x0, x1, z0, z1, on = touching(a, b)
				-- Skin can't hold up the frame, or other sections; the floor can't hold up skin.
				local holds = not b.skin or (a.skin and a.section == b.section)
				if a.skin and b.grounded and not b.skin and b.max[2] - b.min[2] < FLOOR_HEIGHT then
					holds = false
				end
				-- Sloped house pieces have tall boxes that also touch the walls.
				if a.supportKind and b.kind ~= a.supportKind then holds = false end
				-- You walk on stairs: they hold their railing, never the floor above.
				if b.kind == "Stairs" and a.kind ~= "Railing" then holds = false end
				if holds and x0 then
					local above = on and b.min[2] < a.min[2] - 0.3
					-- Sideways distance from middle to middle, by way of where they touch.
					local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
					local ax, az = (a.min[1] + a.max[1]) / 2, (a.min[3] + a.max[3]) / 2
					local bx, bz = (b.min[1] + b.max[1]) / 2, (b.min[3] + b.max[3]) / 2
					local reach = math.sqrt((ax - cx) ^ 2 + (az - cz) ^ 2) + math.sqrt((bx - cx) ^ 2 + (bz - cz) ^ 2)
					-- Nailed to the frame: only its own overhang counts, wherever it is nailed.
					if a.skin and not b.skin then
						reach = math.sqrt((ax - cx) ^ 2 + (az - cz) ^ 2)
					end
					table.insert(a.links, { other = b, bears = above, frame = not b.skin, x0 = x0, x1 = x1, z0 = z0, z1 = z1, reach = reach })
				end
			end
		end
	end
end

-- Can `piece` stand on what is already known to be supported? Returns how far it hangs out
-- from solid support, and the pieces holding it. Returns nil if it can't.
local function support(piece, held)
	local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
	local bearers, nearest = {}, math.huge
	for _, link in ipairs(piece.links) do
		local cost = held[link.other]
		-- Anything fixed to the frame at both ends spans the gap, even without resting on it.
		if (link.bears or link.frame) and cost then
			table.insert(bearers, link.other)
			nearest = math.min(nearest, cost)
			x0, x1 = math.min(x0, link.x0, link.x1), math.max(x1, link.x0, link.x1)
			z0, z1 = math.min(z0, link.z0, link.z1), math.max(z1, link.z0, link.z1)
		end
	end
	local cx, cz = (piece.min[1] + piece.max[1]) / 2, (piece.min[3] + piece.max[3]) / 2
	if #bearers > 0 and cx >= x0 - 0.1 and cx <= x1 + 0.1 and cz >= z0 - 0.1 and cz <= z1 + 0.1 then
		return nearest + 0.01, bearers
	end
	if piece.span then
		return nil
	end
	local best, holder = Structure.MAX_HANG, nil
	for _, link in ipairs(piece.links) do
		local cost = held[link.other]
		if cost and cost + link.reach <= best then
			best, holder = cost + link.reach, link.other
		end
	end
	if holder then
		return best, { holder }
	end
	-- Trim (rafters, steps) hangs on whatever it is nailed to, for as long as that stands.
	if piece.trim then
		nearest = math.huge
		for _, link in ipairs(piece.links) do
			local cost = held[link.other]
			if cost and cost + 0.5 < nearest then
				nearest, holder = cost + 0.5, link.other
			end
		end
		if holder then
			return nearest, { holder }
		end
	end
	return nil
end

-- Returns (falling, load): the pieces nothing holds up any more, and what each piece carries.
function Structure.solve(pieces)
	local held, order, waiting = {}, {}, {}
	for _, piece in ipairs(pieces) do
		if not piece.gone then
			if piece.grounded then
				held[piece] = 0
				table.insert(order, { piece = piece, by = {} })
			else
				table.insert(waiting, piece)
			end
		end
	end
	-- Add the best supported piece each time round, so support always spreads up from the ground.
	while #waiting > 0 do
		local bestCost, bestIndex, bestBy = math.huge, nil, nil
		for index, piece in ipairs(waiting) do
			local cost, by = support(piece, held)
			if cost and cost < bestCost then
				bestCost, bestIndex, bestBy = cost, index, by
			end
		end
		if not bestIndex then
			break
		end
		local piece = table.remove(waiting, bestIndex)
		held[piece] = bestCost
		table.insert(order, { piece = piece, by = bestBy })
	end
	-- Weight travels back down in the opposite order.
	local load = {}
	for _, entry in ipairs(order) do
		load[entry.piece] = entry.piece.mass
	end
	for i = #order, 1, -1 do
		local entry = order[i]
		for _, bearer in ipairs(entry.by) do
			load[bearer] = load[bearer] + load[entry.piece] / #entry.by
		end
	end
	return waiting, load
end

-- Remembers each piece's normal load, which sets how much it can take.
function Structure.prepare(pieces)
	Structure.connect(pieces)
	-- Pieces the rules above can't explain in the intact building are treated as trim.
	for _, piece in ipairs((Structure.solve(pieces))) do
		piece.trim = true
		if #piece.links == 0 then
			local nearest, gap = nil, math.huge
			for _, other in ipairs(pieces) do
				if other ~= piece then
					local sum = 0
					for axis = 1, 3 do
						local low, high = overlap(piece, other, axis)
						sum = sum + math.max(low - high, 0) ^ 2
					end
					if sum < gap then
						nearest, gap = other, sum
					end
				end
			end
			if nearest then
				table.insert(piece.links, { other = nearest, bears = false, x0 = 0, x1 = 0, z0 = 0, z1 = 0, reach = math.huge })
			end
		end
	end
	local falling, load = Structure.solve(pieces)
	for _, piece in ipairs(pieces) do
		piece.limit = math.max((load[piece] or 0) * Structure.SAFETY, piece.mass * 3)
	end
	return falling -- should be empty: anything here floats even in the intact building
end

-- Pieces carrying more than they can take, worst first. Damaged pieces take less.
function Structure.overloaded(pieces, load)
	local list = {}
	for _, piece in ipairs(pieces) do
		if not piece.gone and not piece.grounded and load[piece] then
			local strain = load[piece] / (piece.limit * (0.5 + 0.5 * (piece.health or 1)))
			if strain > 1 then
				table.insert(list, { piece = piece, strain = strain })
			end
		end
	end
	table.sort(list, function(a, b)
		return a.strain > b.strain
	end)
	return list
end

-- Splits falling pieces into chunks that are still nailed together, so a wall comes down as
-- a panel. `key(piece)` keeps chunks inside one section; `most` caps their size.
function Structure.chunks(falling, key, most)
	local isFalling, used, result = {}, {}, {}
	for _, piece in ipairs(falling) do
		isFalling[piece] = true
	end
	for _, first in ipairs(falling) do
		if not used[first] then
			used[first] = true
			local chunk, at = { first }, 1
			while at <= #chunk and #chunk < most do
				for _, link in ipairs(chunk[at].links) do
					local other = link.other
					if #chunk < most and isFalling[other] and not used[other] and key(other) == key(first) then
						used[other] = true
						table.insert(chunk, other)
					end
				end
				at = at + 1
			end
			table.insert(result, chunk)
		end
	end
	return result
end

return Structure
