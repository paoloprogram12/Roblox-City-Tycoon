-- What gets added to the city's towers so you can go inside, and the bits they break into.
--
--   Walls    Rebuilt as a solid frame with a separate glass pane. In the model the whole wall is
--            see-through, frame and all, so its back showed through its front.
--   Doors    The two front door walls get a real opening, and a glass door each that slides into
--            the wall. The doors move on each player's side (client/CityDoors).
--   Stairs   Up through a hole in every floor, all the way to the roof.
--   Rubble   Every kind of piece is broken once when the server starts: frames, plaster, glass and
--            concrete, in the building's own colours. CitySmash copies those bits.
--
-- The window and door walls follow the measurements and the paint in blender/office_towers.py. If
-- those change there, change them here too.
local CollectionService = game:GetService("CollectionService")
local GeometryService = game:GetService("GeometryService")
local ServerStorage = game:GetService("ServerStorage")

local CityParts = {}

local FLOOR = 12
local DOOR_COLUMN = 9.6 -- how far the columns by the doors are from the middle
local Fidelity = Enum.CollisionFidelity

-- Paint, by its number in office_towers.py.
local SHARED = { [4] = "6D747B", [6] = "C0AE9B", [7] = "EDF0E8", [8] = "FFCA62", [10] = "958A81" }
local LOOKS = {
	OfficeTowerGlass = {
		paint = { [0] = "E5D7C5", [1] = "FCF1E1", [2] = "AA9584", [3] = "356064" },
		sill = 0.54, top = 11.46, jamb = 0.61,
		glass = Color3.fromRGB(11, 154, 161), shine = Color3.fromRGB(18, 203, 207),
	},
	OfficeTowerConcrete = {
		paint = { [0] = "DCAB70", [1] = "F4C98E", [2] = "AE7245", [3] = "394553" },
		sill = 1.55, top = 10.45, jamb = 1.05,
		glass = Color3.fromRGB(60, 79, 101), shine = Color3.fromRGB(84, 106, 135),
	},
}

local function paint(look, number: number): Color3
	return Color3.fromHex(look.paint[number] or SHARED[number])
end

local function box(size: Vector3, frame: CFrame, color: Color3): Part
	local part = Instance.new("Part")
	part.Anchored, part.CanTouch = true, false
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part.Material = Enum.Material.SmoothPlastic
	part.Size, part.CFrame, part.Color = size, frame, color
	return part
end

local function helper(part: BasePart, parent: BasePart)
	part:SetAttribute("Helper", true)
	part:SetAttribute("Floor", parent:GetAttribute("Floor"))
	part.Parent = parent
end

-- Boxes joined into one part that keeps their colours, with its middle in the middle.
local function join(boxes: { BasePart }, fidelity: Enum.CollisionFidelity): BasePart
	local first = boxes[1]
	first.Parent = ServerStorage -- it has to be in the game to be joined
	local ok, result = pcall(function()
		return first:UnionAsync({ table.unpack(boxes, 2) }, fidelity)
	end)
	for _, part in boxes do
		part:Destroy()
	end
	if not ok then
		error(result)
	end
	result.Anchored, result.CanTouch = true, false
	return result
end

------------------------------------------------------------------------------------------
-- Walls: 14 wide, 12 high, 1 deep, with the front facing -Z
------------------------------------------------------------------------------------------

-- `left` and `right` are measured from the left edge as you look at the front, `low` and `high` from
-- the bottom, `front` and `back` from the front.
local function slice(left, right, low, high, front, back, color: Color3): Part
	return box(
		Vector3.new(right - left, high - low, back - front),
		CFrame.new(7 - (left + right) / 2, (low + high) / 2 - FLOOR / 2, (front + back) / 2 - 0.5),
		color
	)
end

-- Where the glass is.
local function opening(look, kind: string)
	if kind == "DoorL" then
		return 6.2, 13.76, 0, 9.25
	elseif kind == "DoorR" then
		return 0.24, 7.8, 0, 9.25
	elseif kind == "Lobby" then
		return look.jamb, 14 - look.jamb, 1.65, 9.25
	end
	return look.jamb, 14 - look.jamb, look.sill, look.top
end

local function frameAround(look, left, right, low, high): { Part }
	local trim = paint(look, 3)
	return {
		slice(left, left + 0.19, low, high, 0.29, 0.6, trim),
		slice(right - 0.19, right, low, high, 0.29, 0.6, trim),
		slice(left + 0.19, right - 0.19, low, low + 0.2, 0.29, 0.6, trim),
		slice(left + 0.19, right - 0.19, high - 0.2, high, 0.29, 0.6, trim),
	}
end

-- A wall without its glass. With `open`, a door wall has no door frame and no post in the middle.
local function wall(look, kind: string, open: boolean?): { BasePart }
	local left, right, low, high = opening(look, kind)
	local door = kind == "DoorL" or kind == "DoorR"
	if open then
		left, right = if kind == "DoorL" then left else 0, if kind == "DoorL" then 14 else right
	end
	local parts = {}
	local function add(l, r, b, t, front, back, color)
		if r - l > 0.01 and t - b > 0.01 then
			table.insert(parts, slice(l, r, b, t, front, back, paint(look, color)))
		end
	end
	add(0, 14, high, FLOOR, 0.09, 0.78, 0)
	add(0, 14, high, FLOOR, 0.78, 1, 7)
	add(0, 14, 11.53, FLOOR, 0, 0.09, 1)
	add(0, 14, 0, low, 0.09, 0.78, 0)
	add(0, 14, 0, low, 0.78, 1, 7)
	if not door then
		add(0, 14, 0, 0.43, 0, 0.09, 2)
	end
	for _, side in { { 0, left }, { right, 14 } } do
		add(side[1], side[2], low, high, 0.08, 0.78, 0)
		add(side[1], side[2], low, high, 0.78, 1, 7)
	end
	if door then
		local lamp = if kind == "DoorL" then 9.9 else 4.1
		add(lamp - 1.55, lamp + 1.55, 9.63, 10.24, 0.01, 0.09, 8)
	end
	if not open then
		for _, part in frameAround(look, left, right, low, high) do
			table.insert(parts, part)
		end
	end
	return parts
end

-- Glass with the painted reflection of the model's windows, straight from the texture sheet.
local function glassPane(left, right, low, high, front, back, sheet: string): Part
	local pane = slice(left, right, low, high, front, back, Color3.new(1, 1, 1))
	pane.Transparency, pane.CastShadow = 1, false
	local width, height = pane.Size.X / 0.988, pane.Size.Y / 0.738
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local texture = Instance.new("Texture")
		texture.Face = face
		texture.Texture = sheet
		texture.StudsPerTileU, texture.StudsPerTileV = width, height
		texture.OffsetStudsU, texture.OffsetStudsV = 0.006 * width, 0.006 * height
		texture.Parent = pane
	end
	return pane
end

-- The same wall as in the model, with a solid frame. Made once per kind and width, then copied.
local function windowWall(look, kind: string, width: number, sheet: string): BasePart
	local new = join(wall(look, kind), Fidelity.Box)
	local narrow = Vector3.new(width / 14, 1, 1)
	new.Size *= narrow
	local left, right, low, high = opening(look, kind)
	left, right = 7 + (left - 7) * narrow.X, 7 + (right - 7) * narrow.X
	local pane = glassPane(left, right, low, high, 0.42, 0.5, sheet)
	pane.Name = "Pane" -- falls with its wall (see CitySmash)
	pane.CanCollide, pane.CanQuery = false, false
	helper(pane, new)
	return new
end

-- A door wall you can walk through, in place of the model's own.
local function doorWall(look, kind: string, old: BasePart, sheet: string): BasePart
	local new = join(wall(look, kind, true), Fidelity.PreciseConvexDecomposition)
	new.Name, new.CFrame = old.Name, old.CFrame
	for name, value in old:GetAttributes() do
		new:SetAttribute(name, value)
	end
	-- The door: 7.8 wide, up against the other one in the middle.
	local leftHand = kind == "DoorL"
	local left, right = if leftHand then 6.2 else 0, if leftHand then 14 else 7.8
	local bars = frameAround(look, left, right, 0, 9.25)
	local handle = if leftHand then 13.1 else 0.9
	table.insert(bars, slice(handle - 0.2, handle + 0.2, 3.4, 5.9, 0.12, 0.8, paint(look, 1)))
	local frame = join(bars, Fidelity.Box)
	frame.Name = "DoorFrame"
	frame.CanCollide, frame.CanQuery = false, false
	local pane = glassPane(left, right, 0, 9.25, 0.42, 0.5, sheet)
	pane.Name = "DoorGlass"
	for _, part in { frame, pane } do
		part.CFrame = old.CFrame * part.CFrame
		part:SetAttribute("Slide", if leftHand then 6 else -6) -- along the wall's X when it opens
		helper(part, new)
		CollectionService:AddTag(part, "CityDoor")
	end
	return new
end

------------------------------------------------------------------------------------------
-- Stairs: two flights with a landing halfway, in the back corner of every floor
------------------------------------------------------------------------------------------

local HOLE = { x = 14, width = 11, front = 12, back = 26 } -- studs, from the middle of the building
local STEPS = 8 -- per flight
local RISE = FLOOR / 2 / STEPS
local WIDE = 4.75 -- a flight
local LANDING = HOLE.front + 0.5 + STEPS

local function stairs(look): BasePart
	local concrete, trim, metal = paint(look, 6), paint(look, 10), paint(look, 4)
	local parts = {}
	local function add(x1, x2, y1, y2, z1, z2, color)
		table.insert(parts, box(Vector3.new(x2 - x1, y2 - y1, z2 - z1), CFrame.new((x1 + x2) / 2, (y1 + y2) / 2, (z1 + z2) / 2), color))
	end
	local function bar(from: Vector3, to: Vector3, thick: number)
		table.insert(parts, box(Vector3.new(thick, thick, (to - from).Magnitude), CFrame.lookAt((from + to) / 2, to), metal))
	end
	local up, down = HOLE.x + 0.25, HOLE.x - 0.25 -- the first flight is on the +X side, the second on the other
	for i = 1, STEPS do
		local z = HOLE.front + 0.5 + i - 1
		add(up, up + WIDE, math.max(i * RISE - 1.3, 0), i * RISE - 0.15, z, z + 1, trim)
		add(up, up + WIDE, i * RISE - 0.15, i * RISE, z - 0.12, z + 1, concrete)
		local top, back = FLOOR / 2 + i * RISE, LANDING - i + 1
		add(down - WIDE, down, top - 1.3, top - 0.15, back - 1, back, trim)
		add(down - WIDE, down, top - 0.15, top, back - 1, back + 0.12, concrete)
	end
	add(down - WIDE, up + WIDE, FLOOR / 2 - 0.7, FLOOR / 2 - 0.15, LANDING, HOLE.back, trim)
	add(down - WIDE, up + WIDE, FLOOR / 2 - 0.15, FLOOR / 2, LANDING, HOLE.back, concrete)
	add(down - WIDE, down, FLOOR - 0.7, FLOOR, HOLE.front, HOLE.front + 0.5, concrete)
	-- Handrails up the middle.
	local low, high = HOLE.front + 0.7, LANDING + 0.3
	for _, rail in { { up + 0.15, 0.75, FLOOR / 2 + 0.2 }, { down - 0.15, FLOOR, FLOOR / 2 + 0.55 } } do
		bar(Vector3.new(rail[1], rail[2] + 2.7, low), Vector3.new(rail[1], rail[3] + 2.7, high), 0.22)
		for _, share in { 0, 0.5, 1 } do
			local y, z = rail[2] + (rail[3] - rail[2]) * share, low + (high - low) * share
			add(rail[1] - 0.09, rail[1] + 0.09, y - 0.8, y + 2.7, z - 0.09, z + 0.09, metal)
		end
	end
	-- The edge of the hole above, and a railing round it.
	local x1, x2 = HOLE.x - HOLE.width / 2, HOLE.x + HOLE.width / 2
	for _, x in { x1, x2 } do
		local inward = if x == x1 then 0.2 else -0.2
		add(math.min(x, x + inward), math.max(x, x + inward), FLOOR - 1.02, FLOOR + 0.12, HOLE.front, HOLE.back, concrete)
		add(x + inward / 2 - 0.11, x + inward / 2 + 0.11, FLOOR + 2.6, FLOOR + 2.82, HOLE.front, HOLE.back, metal)
		add(x + inward / 2 - 0.07, x + inward / 2 + 0.07, FLOOR + 1.3, FLOOR + 1.44, HOLE.front, HOLE.back, metal)
		for _, z in { HOLE.front + 0.1, (HOLE.front + HOLE.back) / 2, HOLE.back - 0.1 } do
			add(x + inward / 2 - 0.1, x + inward / 2 + 0.1, FLOOR, FLOOR + 2.7, z - 0.1, z + 0.1, metal)
		end
	end
	add(x1, x2, FLOOR - 1.02, FLOOR + 0.12, HOLE.back - 0.2, HOLE.back, concrete)
	add(x1, x2, FLOOR + 2.6, FLOOR + 2.82, HOLE.back - 0.21, HOLE.back, metal)
	add(x1, x2, FLOOR - 1.02, FLOOR, HOLE.front, HOLE.front + 0.5, concrete)

	local whole = join(parts, Fidelity.Box)
	whole.Name = "Stairs"
	whole.CanCollide, whole.CanQuery = false, false
	return whole
end

-- What you really walk on: smooth ramps, and walls where the railings are.
local function walkways(): { Part }
	local parts = {}
	local function add(size: Vector3, frame: CFrame)
		local part = box(size, frame, Color3.new(1, 1, 1))
		part.Name, part.Transparency, part.CastShadow = "Walk", 1, false
		table.insert(parts, part)
	end
	local function ramp(x: number, from: Vector2, to: Vector2) -- from and to are (z, y)
		local a, b = Vector3.new(x, from.Y, from.X), Vector3.new(x, to.Y, to.X)
		add(Vector3.new(WIDE, 0.6, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, -0.3, 0))
	end
	local half = FLOOR / 2
	ramp(HOLE.x + 0.25 + WIDE / 2, Vector2.new(HOLE.front - 0.5, 0), Vector2.new(LANDING - 1, half))
	ramp(HOLE.x - 0.25 - WIDE / 2, Vector2.new(LANDING + 1, half), Vector2.new(HOLE.front + 1.5, FLOOR))
	add(Vector3.new(WIDE * 2 + 0.5, 0.6, HOLE.back - LANDING + 1), CFrame.new(HOLE.x, half - 0.3, (HOLE.back + LANDING - 1) / 2))
	add(Vector3.new(WIDE, 0.6, 1.6), CFrame.new(HOLE.x - 0.25 - WIDE / 2, FLOOR - 0.3, HOLE.front + 0.75))
	for _, side in { -1, 1 } do
		add(Vector3.new(0.5, 3, HOLE.back - HOLE.front), CFrame.new(HOLE.x + side * (HOLE.width / 2 - 0.1), FLOOR + 1.5, (HOLE.front + HOLE.back) / 2))
	end
	add(Vector3.new(HOLE.width, 3, 0.4), CFrame.new(HOLE.x, FLOOR + 1.5, HOLE.back - 0.1))
	-- The handrails up the middle, one along each flight.
	local function fence(x: number, from: Vector2, to: Vector2)
		local a, b = Vector3.new(x, from.Y, from.X), Vector3.new(x, to.Y, to.X)
		add(Vector3.new(0.4, 2.8, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, 1.1, 0))
	end
	fence(HOLE.x + 0.4, Vector2.new(HOLE.front + 0.5, 0.75), Vector2.new(LANDING + 0.3, half + 0.4))
	fence(HOLE.x - 0.4, Vector2.new(LANDING + 0.3, half + 0.4), Vector2.new(HOLE.front + 0.5, FLOOR + 0.2))
	return parts
end

------------------------------------------------------------------------------------------
-- Rubble
------------------------------------------------------------------------------------------

export type Bit = { part: BasePart, frame: CFrame }
local broken: { [string]: { Bit } } = {}
local rng = Random.new(7)

-- Points spread over a box, a bit untidy. Each becomes one bit.
local function sites(size: Vector3, across: number, up: number, deep: number): { Vector3 }
	local list = {}
	for x = 1, across do
		for y = 1, up do
			for z = 1, deep do
				table.insert(list, Vector3.new(
					((x - 0.5) / across - 0.5 + (if across > 1 then rng:NextNumber(-0.3, 0.3) / across else 0)) * size.X,
					((y - 0.5) / up - 0.5 + (if up > 1 then rng:NextNumber(-0.3, 0.3) / up else 0)) * size.Y,
					((z - 0.5) / deep - 0.5 + (if deep > 1 then rng:NextNumber(-0.3, 0.3) / deep else 0)) * size.Z
				))
			end
		end
	end
	return list
end

-- Breaks `whole` (standing in the piece's own space) and adds the bits to `list`.
local function shatter(list: { Bit }, whole: BasePart, points: { Vector3 }, transparency: number?)
	local frame = whole.CFrame
	for i, point in points do
		points[i] = whole.CFrame * point
	end
	-- One bit per point: the few slivers that aren't connected stay with it.
	local bits = GeometryService:FragmentAsync(whole, points, { CollisionFidelity = Fidelity.Box, SplitApart = false })
	for _, item in bits do
		local part = item.Instance :: BasePart
		part.Name = "Rubble"
		part.Material = Enum.Material.SmoothPlastic
		part.Transparency = transparency or 0
		table.insert(list, { part = part, frame = part.CFrame })
	end
	whole:Destroy()
	return frame
end

local function breakWall(look, kind: string): { Bit }
	local list = {}
	local frame = join(wall(look, kind), Fidelity.Box)
	shatter(list, frame, sites(Vector3.new(14, 12, 1), 4, 3, 1))
	local left, right, low, high = opening(look, kind)
	local pane = slice(left, right, low, high, 0.45, 0.53, look.glass)
	-- The bright stripe runs from the bottom left to the top right.
	local width, height = right - left, high - low
	local along = Vector2.new(0.71 * width, height)
	local stripe = box(Vector3.new(0.23 * width * height / along.Magnitude, 40, 0.1), pane.CFrame * CFrame.new(-0.03 * width + 0.1, 0, 0) * CFrame.Angles(0, 0, math.atan2(along.X, along.Y)), look.shine)
	local keep = box(Vector3.new(width, height, 1), pane.CFrame, look.shine)
	local inside = GeometryService:IntersectAsync(stripe, { keep }, { SplitApart = false })
	local glass: BasePart = pane
	if inside[1] then
		glass = GeometryService:UnionAsync(pane, inside, { SplitApart = false })[1]
	end
	shatter(list, glass, sites(Vector3.new(width, height, 0), 3, 2, 1), 0.35)
	return list
end

-- The bits of a piece, with their places in its own space. Nil until they're ready.
function CityParts.bits(piece: BasePart): { Bit }?
	local key = piece:GetAttribute("Breaks")
	return key and broken[key]
end

local function prepare(name: string, stair: BasePart?)
	local look = LOOKS[name]
	local jobs: { [string]: () -> { Bit } } = {
		Column = function()
			local list = {}
			shatter(list, box(Vector3.new(2.4, 11, 2.4), CFrame.identity, paint(look, 6)), sites(Vector3.new(2.4, 11, 2.4), 1, 4, 1))
			return list
		end,
		Slab = function()
			local list = {}
			shatter(list, box(Vector3.new(27, 1, 27), CFrame.identity, paint(look, 10)), sites(Vector3.new(27, 1, 27), 3, 1, 2))
			return list
		end,
	}
	for _, kind in { "Window", "Lobby", "DoorL", "DoorR" } do
		jobs[kind] = function()
			return breakWall(look, kind)
		end
	end
	if stair then
		jobs.Stairs = function()
			local list, copy = {}, stair:Clone()
			copy:ClearAllChildren()
			copy.CFrame = CFrame.identity
			shatter(list, copy, sites(copy.Size, 2, 2, 2))
			return list
		end
	end
	for kind, job in jobs do
		local ok, result = pcall(job)
		if ok then
			broken[name .. "/" .. kind] = result
		else
			warn(`No rubble for {name} {kind}: {result}`)
		end
		task.wait()
	end
end

------------------------------------------------------------------------------------------

-- Adds the doors, stairs and holes to a building's model, which stands at the origin.
function CityParts.addTo(model: Model, floors: number)
	local look = LOOKS[model.Name]
	if not look then
		return
	end
	-- The walls' own texture can't be read from here, but every part uses the same sheet.
	local sheet, slabs = "", {}
	for _, part in model:GetDescendants() do
		if part:IsA("MeshPart") and part.TextureID ~= "" then
			sheet = part.TextureID
			break
		end
	end
	local walls: { [string]: BasePart } = {}
	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") or part:GetAttribute("Helper") then
			continue
		end
		local kind = part.Name:match("^(%a+)_") or ""
		if part:FindFirstAncestor("Decor") then
			if kind == "Steps" then
				-- One low step, so you don't climb over it into the lobby.
				part.Size *= Vector3.new(1, 0.25, 1)
				part.Position *= Vector3.new(1, 0.25, 1)
				part.CanCollide = true
			elseif part.Position.Y > floors * FLOOR then
				part.CanCollide = true -- you can get up here now
			end
			continue
		end
		part:SetAttribute("Breaks", model.Name .. "/" .. if kind == "" then part:GetAttribute("Kind") else kind)
		if kind == "DoorL" or kind == "DoorR" then
			local ok, new = pcall(doorWall, look, kind, part, sheet)
			if ok then
				new.Parent = part.Parent
				part:Destroy()
			else
				warn(`{model.Name} keeps its closed door: {new}`)
			end
		elseif kind == "Window" or kind == "Lobby" then
			local key = kind .. part.Size.X
			local ok, problem = pcall(function()
				walls[key] = walls[key] or windowWall(look, kind, part.Size.X, sheet)
			end)
			if not ok then
				warn(`{model.Name} keeps a see-through {kind}: {problem}`)
				continue
			end
			local new = walls[key]:Clone()
			new.Name = part.Name
			new.CFrame = part.CFrame
			for name, value in part:GetAttributes() do
				new:SetAttribute(name, value)
			end
			for _, pane in new:GetChildren() do
				pane.CFrame = part.CFrame * pane.CFrame
				pane:SetAttribute("Floor", part:GetAttribute("Floor"))
			end
			new.Parent = part.Parent
			part:Destroy()
		elseif kind == "Column" and part:GetAttribute("Floor") == 1 and math.abs(part.Position.X) < 1 and part.Position.Z < -20 then
			-- This one stood right behind the front doors: one on each side of them instead.
			for _, x in { -DOOR_COLUMN, DOOR_COLUMN } do
				local new = part:Clone()
				new.Position = Vector3.new(x, part.Position.Y, part.Position.Z)
				new.Parent = part.Parent
			end
			part:Destroy()
		elseif part:GetAttribute("Kind") == "Slab" and part.Position.X > 0 and part.Position.Z > 0 then
			table.insert(slabs, part)
		end
	end

	local stair = nil
	local ok, problem = pcall(function()
		local whole = stairs(look)
		local sample = slabs[1]:Clone()
		local hole = box(Vector3.new(HOLE.width, 4, HOLE.back - HOLE.front), CFrame.new(HOLE.x, sample.Position.Y, (HOLE.front + HOLE.back) / 2), Color3.new())
		local cut = GeometryService:SubtractAsync(sample, { hole }, { SplitApart = false, CollisionFidelity = Fidelity.PreciseConvexDecomposition })[1]
		for _, slab in slabs do
			local floor = slab:GetAttribute("Floor")
			local lift = Vector3.yAxis * (floor - 1) * FLOOR
			local new = cut:Clone()
			new.Name, new.CFrame = slab.Name, slab.CFrame
			new.Anchored, new.CanTouch = true, false
			for name, value in slab:GetAttributes() do
				new:SetAttribute(name, value)
			end
			new.Parent = slab.Parent
			local flight = whole:Clone()
			flight.CFrame += lift
			flight:SetAttribute("Floor", floor)
			flight:SetAttribute("Kind", "Stairs")
			flight:SetAttribute("Material", "Concrete")
			flight:SetAttribute("Breaks", model.Name .. "/Stairs")
			for _, part in walkways() do
				part.CFrame += lift
				helper(part, flight)
			end
			flight.Parent = slab.Parent
			slab:Destroy()
		end
		stair = whole
	end)
	if not ok then
		warn(`{model.Name} has no stairs: {problem}`)
	end
	task.spawn(prepare, model.Name, stair)
end

return CityParts
