-- Smashing the city's buildings. Anyone can, and everyone sees it.
--
--   1. The client swings at a piece (client/CitySmashUI) and sends Remotes.SmashCity(part). The
--      server checks the tool, and that you're close and facing it, then damages the piece.
--   2. Every floor stands on its columns. Knock out all of them on one side, or more than half,
--      and everything above tips over that way. It really falls: Roblox's physics swings it round
--      its last columns, then it breaks up into floors, and those into rubble.
--   3. A tower that lands on another building breaks what it hits, which can bring that down too.
--   4. Once a building is mostly gone the rest crumbles. After a while a new one goes up. One that's
--      only damaged is repaired when nobody has touched it for some time.
--   5. What you get for it is in CityLoot.
--
-- Map puts the buildings down with a Folder in workspace.City.Places per building. CityBuildings
-- makes the models.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

-- First, because players look for these while the towers are still being made below.
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local smash = Instance.new("RemoteEvent")
smash.Name = "SmashCity"
smash.Parent = remotes
local fx = Instance.new("RemoteEvent")
fx.Name = "CityFX"
fx.Parent = remotes

local Reach = require(ReplicatedStorage.Shared.Reach)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local Blast = require(script.Parent.Blast)
local CityBuildings = require(script.Parent.CityBuildings)
local CityLoot = require(script.Parent.CityLoot)
local CityParts = require(script.Parent.CityParts)
local CityRoofs = require(script.Parent.CityRoofs)
local CollisionGroups = require(script.Parent.CollisionGroups)

local FLOOR = CityBuildings.FLOOR
local SWING_COOLDOWN = 0.35
local BITS_AT_ONCE = 10 -- pieces that break into all their bits in one hit; past that, fewer each
local HITS = { Panel = 5, Column = 30, Slab = 14, Stairs = 16, Ramp = 16, Railing = 4 } -- damage each kind can take
local SMALL_HITS = 0.4 -- a small shop's columns and roof take this share of that
local CRUSH_COLUMN = 10 -- damage a falling floor does to a column
local ENOUGH = 0.45 -- share of a floor's columns that can just hold up what's above
local BALANCE = 10 -- studs the columns have to reach past the middle on every side (the ones by the doors, at 9.6, don't)
local STEP_TIME = 0.15
local FALL_ANGLE = 60 -- degrees it tips before breaking up
local FALL_PUSH = 0.38 -- how fast it starts to tip
local FALL_LONGEST = 6 -- seconds
local KEEP = { Panel = 0.45, Column = 0.6, Slab = 1, Stairs = 0.7, Ramp = 1, Railing = 0.6 } -- share of the pieces that become rubble; the rest turns to dust
local RUBBLE_TIME = 9
local FADE_TIME = 1.2
local GONE = 0.5 -- share of pieces down that makes the rest crumble
local CRUSH = 7 -- most pieces one falling floor breaks in another building
local AT_ONCE = 3 -- towers falling at the same time; more have to wait
local REBUILD_TIME = 120
local REPAIR_TIME = 180
local RISE_TIME = 0.22 -- per floor

local COLORS = {
	Glass = { Color3.fromRGB(112, 178, 194), Color3.fromRGB(150, 206, 214), Color3.fromRGB(176, 182, 186) },
	Concrete = { Color3.fromRGB(176, 166, 150), Color3.fromRGB(156, 148, 136), Color3.fromRGB(192, 176, 150) },
	Metal = { Color3.fromRGB(150, 156, 164), Color3.fromRGB(120, 126, 136) },
}

local city = workspace:WaitForChild("City")
local rubble = Instance.new("Folder")
rubble.Name = "CityRubble"
rubble.Parent = workspace

local rng = Random.new()
local records: { [Model]: any } = {}
local lastSwing: { [Player]: number } = {}
local fallingNow = 0

------------------------------------------------------------------------------------------
-- A building's pieces, worked out the first time it's damaged
------------------------------------------------------------------------------------------

-- How many columns are left under this slab.
local function columnsUnder(floor, slab): number
	local count = 0
	for _, column in floor.Column do
		if not column.gone and math.abs(column.x - slab.x) <= slab.halfX + 1.5 and math.abs(column.z - slab.z) <= slab.halfZ + 1.5 then
			count += 1
		end
	end
	return count
end

local function setUp(model: Model)
	local known = records[model]
	if known and known.pieces then
		return known
	end
	local pivot = model:GetPivot()
	local data = known
	data.pieces, data.byPart, data.floors, data.down = {}, {}, {}, 0
	for floor = 1, model:GetAttribute("Floors") do
		data.floors[floor] = { Column = {}, Slab = {}, Panel = {}, Stairs = {}, Ramp = {}, Railing = {}, Decor = {} }
	end
	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") or part:GetAttribute("Helper") then
			continue -- doors and what you walk on belong to their piece (see CityParts)
		end
		local decor = part:FindFirstAncestor("Decor") ~= nil
		local frame = pivot:ToObjectSpace(part.CFrame)
		local kind = if decor then "Decor" else part:GetAttribute("Kind")
		local floor = if decor then math.floor(frame.Y / FLOOR) + 1 else part:GetAttribute("Floor")
		floor = math.clamp(floor, 1, #data.floors)
		-- Half its size along the building's own X and Z.
		local right, back = frame.RightVector * part.Size.X / 2, frame.LookVector * part.Size.Z / 2
		local up = frame.UpVector * part.Size.Y / 2
		local piece = {
			part = part, kind = kind, floor = floor,
			x = frame.X, z = frame.Z,
			halfX = math.abs(right.X) + math.abs(back.X) + math.abs(up.X),
			halfZ = math.abs(right.Z) + math.abs(back.Z) + math.abs(up.Z),
			hits = HITS[kind] or 3, left = HITS[kind] or 3, gone = false,
		}
		if data.small and (kind == "Column" or kind == "Slab") then
			piece.hits *= SMALL_HITS
			piece.left = piece.hits
		end
		table.insert(data.floors[floor][kind], piece)
		if not decor then
			table.insert(data.pieces, piece)
			data.byPart[part] = piece
			for _, helper in part:GetChildren() do
				if helper:GetAttribute("Helper") then
					data.byPart[helper] = piece
				end
			end
		end
	end
	data.total = #data.pieces
	-- How many columns every slab normally rests on.
	for _, floor in data.floors do
		for _, slab in floor.Slab do
			slab.rests = columnsUnder(floor, slab)
		end
	end
	-- What a small shop's awning and roof edge are fixed to: the walls and roof they touch.
	for _, floor in if data.small then data.floors else {} do
		for _, trim in floor.Decor do
			trim.on = {}
			-- Some trim covers a whole corner. Only that corner's walls, roof or both hold it.
			local corner = trim.part:GetAttribute("FixedTo")
			-- The newer shops name what each one falls with.
			local names = trim.part:GetAttribute("HeldBy")
			if names then
				for _, kind in { "Panel", "Slab" } do
					for _, piece in floor[kind] do
						if table.find(string.split(names, " "), piece.part.Name) then
							table.insert(trim.on, piece)
						end
					end
				end
				continue
			end
			for _, kind in if corner and corner ~= "Both" then { corner } else { "Panel", "Slab" } do
				for _, piece in floor[kind] do
					if corner then
						if math.abs(piece.x - trim.x) < piece.halfX + trim.halfX - 0.3 and math.abs(piece.z - trim.z) < piece.halfZ + trim.halfZ - 0.3 then
							table.insert(trim.on, piece)
						end
					elseif math.abs(piece.x - trim.x) < piece.halfX + trim.halfX - 0.3 and math.abs(piece.z - trim.z) < piece.halfZ + trim.halfZ + 0.2 then
						table.insert(trim.on, piece)
					elseif math.abs(piece.z - trim.z) < piece.halfZ + trim.halfZ - 0.3 and math.abs(piece.x - trim.x) < piece.halfX + trim.halfX + 0.2 then
						table.insert(trim.on, piece)
					end
				end
			end
		end
	end
	return data
end

local function takeOut(data, piece)
	piece.gone = true
	for _, child in if piece.kind == "Decor" then piece.part:GetChildren() else {} do
		if child.Name:find("^Collider") then
			child:Destroy() -- it would stay behind in the air
		end
	end
	if data.byPart[piece.part] then
		data.byPart[piece.part] = nil
		for _, helper in piece.part:GetChildren() do
			if helper:GetAttribute("Helper") and helper.Name ~= "Pane" then
				data.byPart[helper] = nil
				helper:Destroy()
			end
		end
		data.down += 1
	end
end

------------------------------------------------------------------------------------------
-- Rubble
------------------------------------------------------------------------------------------

local function loosen(part: BasePart, velocity: Vector3, spin: Vector3)
	part.CollisionGroup = CollisionGroups.RUBBLE
	part.CanCollide, part.CanQuery, part.CanTouch = true, false, false
	part.Parent = rubble
	part.Anchored = false
	part.AssemblyLinearVelocity, part.AssemblyAngularVelocity = velocity, spin
end

local function fade(part: BasePart)
	local wait = RUBBLE_TIME + rng:NextNumber(0, 2)
	local info = TweenInfo.new(FADE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, wait)
	TweenService:Create(part, info, { Transparency = 1 }):Play()
	local pane = part:FindFirstChild("Pane")
	if pane then
		TweenService:Create(pane, info, { Transparency = 1 }):Play()
	end
	for _, texture in if pane then pane:GetChildren() else {} do
		if texture:IsA("Texture") then
			TweenService:Create(texture, info, { Transparency = 1 }):Play()
		end
	end
	for _, label in part:GetDescendants() do
		if label:IsA("TextLabel") then
			TweenService:Create(label, info, { TextTransparency = 1 }):Play()
		elseif label:IsA("ImageLabel") then
			TweenService:Create(label, info, { ImageTransparency = 1 }):Play()
		end
	end
	Debris:AddItem(part, wait + FADE_TIME + 0.2)
end

-- Bits of the real thing (see CityParts), thrown out from where they were.
local function scatter(bits, frame: CFrame, push: Vector3, share: number)
	-- Tall bits tip over the way they're pushed, or they'd stay standing like the wall did.
	local way = if push.Magnitude > 1 then push.Unit else frame.LookVector * (if rng:NextNumber() < 0.5 then 1 else -1)
	local tip = Vector3.yAxis:Cross(way)
	for _, bit in bits do
		if rng:NextNumber() > share then
			continue -- turned to dust
		end
		local part = bit.part:Clone()
		part.CFrame = frame * bit.frame
		local out = Vector3.new(rng:NextNumber(-3, 3), rng:NextNumber(0, 5), rng:NextNumber(-3, 3))
		local spin = tip * rng:NextNumber(1.5, 4) + Vector3.new(rng:NextNumber(-1.5, 1.5), rng:NextNumber(-2, 2), rng:NextNumber(-1.5, 1.5))
		loosen(part, push * rng:NextNumber(0.4, 1.3) + out, spin)
		fade(part)
	end
end

-- Breaks one piece into bits where it is. `share` is how many of them stay (all unless given).
local function shatter(data, piece, push: Vector3, share: number?)
	takeOut(data, piece)
	local part = piece.part
	local material = part:GetAttribute("Material") or "Concrete"
	local size, frame = part.Size, part.CFrame
	fx:FireAllClients("break", part.Position, material, piece.kind, if piece.kind == "Panel" then data.chips else nil)
	local bits = CityParts.bits(part)
	if bits then
		scatter(bits, frame, push, share or 1)
		part:Destroy()
		return
	end
	-- They aren't ready, or it's a stand-in: plain chunks.
	-- Cut the two longest sides.
	local cuts = { X = 1, Y = 1, Z = 1 }
	if piece.kind == "Panel" then
		cuts.X, cuts.Y = 3, 2
	elseif piece.kind == "Column" then
		cuts.Y = 3
	elseif piece.kind == "Slab" then
		cuts.X, cuts.Z = 2, 2
	end
	local chunk = Vector3.new(size.X / cuts.X, size.Y / cuts.Y, size.Z / cuts.Z)
	local colors = COLORS[material] or COLORS.Concrete
	for x = 1, cuts.X do
		for y = 1, cuts.Y do
			for z = 1, cuts.Z do
				local bit = Instance.new("Part")
				bit.Name = "Rubble"
				bit.TopSurface, bit.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
				bit.Size = chunk * Vector3.new(rng:NextNumber(0.7, 0.92), rng:NextNumber(0.7, 0.92), 0.92)
				bit.CFrame = frame * CFrame.new((x - (cuts.X + 1) / 2) * chunk.X, (y - (cuts.Y + 1) / 2) * chunk.Y, (z - (cuts.Z + 1) / 2) * chunk.Z)
				bit.Color = if part:IsA("MeshPart") then colors[rng:NextInteger(1, #colors)] else part.Color:Lerp(colors[rng:NextInteger(1, #colors)], 0.35)
				bit.Material = if material == "Concrete" then Enum.Material.Concrete else Enum.Material.SmoothPlastic
				local out = Vector3.new(rng:NextNumber(-3, 3), rng:NextNumber(0, 5), rng:NextNumber(-3, 3))
				loosen(bit, push * rng:NextNumber(0.6, 1.2) + out, Vector3.new(rng:NextNumber(-4, 4), rng:NextNumber(-4, 4), rng:NextNumber(-4, 4)))
				fade(bit)
			end
		end
	end
	part:Destroy()
end

local settle -- below

-- A falling floor breaks what it lands on in other buildings. Returns the buildings it hit.
local function crush(position: Vector3, from, hit: { [Model]: boolean })
	local own = from.model
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { city }
	local broken = 0
	for _, part in workspace:GetPartBoundsInBox(CFrame.new(position), Vector3.new(34, 18, 34), params) do
		local model = part:FindFirstAncestorOfClass("Model")
		if not model or model == own or not records[model] or model:GetAttribute("Rising") then
			continue
		end
		local data = setUp(model)
		local piece = data.byPart[part]
		if piece and piece.kind ~= "Slab" and broken < CRUSH then
			broken += 1
			hit[model] = true
			CityLoot.passOn(from, data, 1)
			if piece.kind == "Column" then
				piece.left -= CRUSH_COLUMN
				part:SetAttribute("Health", math.max(piece.left / piece.hits, 0))
				if piece.left > 0 then
					continue
				end
			end
			local away = (part.Position - position) * Vector3.new(1, 0, 1)
			shatter(data, piece, if away.Magnitude > 0.1 then away.Unit * 10 else Vector3.zero, 0.6)
		end
	end
end

------------------------------------------------------------------------------------------
-- Standing or falling
------------------------------------------------------------------------------------------

local function standing(list)
	local left = {}
	for _, piece in list do
		if not piece.gone then
			table.insert(left, piece)
		end
	end
	return left
end

-- Is there something under (x, z) on this floor to stand on?
local function slabAt(data, floor: number, x: number, z: number): boolean
	if floor == 0 then
		return true
	end
	for _, slab in data.floors[floor].Slab do
		if not slab.gone and math.abs(slab.x - x) <= slab.halfX + 1 and math.abs(slab.z - z) <= slab.halfZ + 1 then
			return true
		end
	end
	return false
end

-- An awning or roof edge comes off when everything it was fixed to is gone.
local function dropTrim(data)
	for _, floor in if data.small then data.floors else {} do
		for _, trim in floor.Decor do
			if not trim.gone and #trim.on > 0 and #standing(trim.on) == 0 then
				takeOut(data, trim)
				loosen(trim.part, Vector3.new(rng:NextNumber(-2, 2), 1, rng:NextNumber(-2, 2)), Vector3.new(rng:NextNumber(-2, 2), 0, rng:NextNumber(-2, 2)))
				fade(trim.part)
			end
		end
	end
end

-- Pieces with nothing holding them any more.
local function hanging(data)
	local loose = {}
	for number, floor in data.floors do
		for _, column in floor.Column do
			if not column.gone and not slabAt(data, number - 1, column.x, column.z) then
				table.insert(loose, column)
			end
		end
		for _, slab in floor.Slab do
			if slab.gone then
				continue
			end
			if columnsUnder(floor, slab) < math.min(2, slab.rests / 2) then
				table.insert(loose, slab)
			end
		end
		for _, kind in { "Stairs", "Ramp", "Railing" } do
			for _, piece in floor[kind] do
				if not piece.gone and not slabAt(data, number - 1, piece.x, piece.z) then
					table.insert(loose, piece)
				end
			end
		end
		for _, panel in floor.Panel do
			if not panel.gone and not slabAt(data, number, panel.x, panel.z) and not slabAt(data, number - 1, panel.x, panel.z) then
				table.insert(loose, panel)
			end
		end
	end
	return loose
end

-- The lowest floor that can't carry what's on it: which one, which way it tips (in the building's
-- own directions), and how far its columns still reach that way.
local function weakFloor(data): (number?, Vector3?, number)
	for number, floor in data.floors do
		local slabs = standing(floor.Slab)
		if #slabs == 0 then
			continue
		end
		-- The middle of what's above.
		local x, z = 0, 0
		for _, slab in slabs do
			x += slab.x / #slabs
			z += slab.z / #slabs
		end
		local columns, strength = standing(floor.Column), 0
		for _, column in columns do
			strength += 0.4 + 0.6 * column.left / column.hits
		end
		local worst, way = math.huge, Vector3.xAxis
		local turn = rng:NextNumber(0, math.pi / 8)
		for i = 0, 15 do
			local angle = i * math.pi / 8 + (if #columns == 0 then turn else 0)
			local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local reach = if #columns == 0 then 0 else -math.huge
			for _, column in columns do
				reach = math.max(reach, (column.x - x) * direction.X + (column.z - z) * direction.Z)
			end
			if reach < worst then
				worst, way = reach, direction
			end
		end
		-- With only four columns, three can still balance it.
		if worst < (if #floor.Column <= 4 then -1 else BALANCE) or strength < #floor.Column * ENOUGH then
			return number, way, math.clamp(worst, -12, 12)
		end
	end
	return nil, nil, 0
end

-- A floor slab that hits the ground breaks up.
local function crack(slab: BasePart)
	if not slab.Parent then
		return
	end
	local size, frame, velocity = slab.Size, slab.CFrame, slab.AssemblyLinearVelocity
	local bits = CityParts.bits(slab)
	if bits then
		scatter(bits, frame, velocity * 0.4, 0.7)
		slab:Destroy()
		return
	end
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			if rng:NextNumber() < 0.2 then
				continue -- ground to dust
			end
			local bit = Instance.new("Part")
			bit.Name = "Rubble"
			bit.TopSurface, bit.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			bit.Size = Vector3.new(size.X / 2 * rng:NextNumber(0.62, 0.92), size.Y, size.Z / 2 * rng:NextNumber(0.62, 0.92))
			bit.CFrame = frame * CFrame.new(x * size.X / 4, 0, z * size.Z / 4) * CFrame.Angles(0, rng:NextNumber(-0.15, 0.15), 0)
			bit.Color, bit.Material = COLORS.Concrete[rng:NextInteger(1, #COLORS.Concrete)], Enum.Material.Concrete
			loosen(bit, velocity * 0.4 + frame:VectorToWorldSpace(Vector3.new(x * 5, 3, z * 5)), Vector3.new(rng:NextNumber(-1.5, 1.5), 0, rng:NextNumber(-1.5, 1.5)))
			fade(bit)
		end
	end
	slab:Destroy()
end

-- Turns a broken-up floor into rubble.
local function breakUp(data, pieces, velocityAt: (Vector3) -> Vector3, spin: Vector3, hit)
	local byFloor: { [number]: { any } } = {}
	for _, piece in pieces do
		byFloor[piece.floor] = byFloor[piece.floor] or {}
		table.insert(byFloor[piece.floor], piece)
	end
	local ground = data.model:GetPivot().Position.Y
	for _, floor in byFloor do
		local kept, middle, dust, slabs = {}, Vector3.zero, {}, {}
		for _, piece in floor do
			if rng:NextNumber() < (KEEP[piece.kind] or 1) then
				table.insert(kept, piece.part)
				if piece.kind == "Slab" then
					table.insert(slabs, piece.part)
				end
				middle += piece.part.Position
			else
				if #dust < 5 then
					table.insert(dust, piece.part.Position)
				end
				piece.part:Destroy()
			end
		end
		if #kept == 0 then
			continue
		end
		middle /= #kept
		local welds = {}
		for i, part in kept do
			part.Size *= 0.96
			part.CollisionGroup = CollisionGroups.RUBBLE
			part.CanCollide, part.CanQuery = true, false
			fade(part)
			if i > 1 then
				local weld = Instance.new("WeldConstraint")
				weld.Part0, weld.Part1 = kept[1], part
				weld.Parent = kept[1]
				table.insert(welds, weld)
			end
		end
		local velocity = velocityAt(middle)
		kept[1].AssemblyLinearVelocity = velocity
		kept[1].AssemblyAngularVelocity = spin + Vector3.new(rng:NextNumber(-0.4, 0.4), rng:NextNumber(-0.3, 0.3), rng:NextNumber(-0.4, 0.4))
		fx:FireAllClients("burst", middle, dust, data.material, data.chips)
		crush(middle, data, hit)
		-- When it reaches the ground, it comes apart.
		local drop = math.max(middle.Y - ground - 5, 0)
		local down = math.max(-velocity.Y, 0)
		local landing = (-down + math.sqrt(down * down + 2 * workspace.Gravity * drop)) / workspace.Gravity + 0.05
		task.delay(landing, function()
			local at = if kept[1].Parent then kept[1].Position else middle
			fx:FireAllClients("land", Vector3.new(at.X, ground, at.Z), data.material)
			local struck = {}
			crush(at, data, struck)
			for model in struck do
				task.spawn(settle, records[model])
			end
			for _, weld in welds do
				weld:Destroy()
			end
			for _, slab in slabs do
				crack(slab)
			end
		end)
	end
end

-- Everything above a floor's columns tips over.
local function topple(data, number: number, way: Vector3, reach: number)
	while fallingNow >= AT_ONCE do
		task.wait(0.2)
	end
	if not data.model.Parent then
		return
	end
	fallingNow += 1
	local pivot = data.model:GetPivot()
	local direction = pivot:VectorToWorldSpace(way)
	local block = {}
	for floor = number, #data.floors do
		for kind, list in data.floors[floor] do
			for _, piece in list do
				if not piece.gone and (floor > number or kind == "Slab" or (kind == "Decor" and floor == #data.floors)) then
					table.insert(block, piece)
				end
			end
		end
	end
	local root = nil
	local middle, height = Vector3.zero, 0
	for _, piece in block do
		if piece.kind == "Slab" and piece.floor == number then
			root = root or piece.part
		end
		middle += piece.part.Position / #block
		height = math.max(height, piece.part.Position.Y - pivot.Y)
	end
	fx:FireAllClients("groan", middle, height)
	task.wait(0.55) -- a moment to run

	local model = Instance.new("Model")
	model.Name = "FallingTower"
	for _, piece in block do
		takeOut(data, piece)
		local part = piece.part
		part.CanCollide, part.CanQuery = false, false
		if part ~= root and not data.pancake then
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = root, part
			weld.Parent = root
		end
		part.Parent = model
	end
	model.Parent = rubble
	Debris:AddItem(model, 30) -- everything in it has faded by then
	if data.pancake then
		-- The floors drop flat on top of each other.
		for _, piece in block do
			piece.part.Anchored = false
		end
		for _, kind in { "Column", "Panel", "Stairs", "Ramp", "Railing" } do
			for _, piece in standing(data.floors[number][kind]) do
				shatter(data, piece, Vector3.zero, 0.5)
			end
		end
		fx:FireAllClients("topple", root, middle, height)
		local hit = {}
		breakUp(data, block, function()
			return Vector3.new(0, -3, 0)
		end, Vector3.zero, hit)
		fallingNow -= 1
		for other in hit do
			task.spawn(settle, records[other])
		end
		return
	end
	-- It swings round the edge of the columns that are left.
	local edge = pivot * Vector3.new(0, number * FLOOR - 1, 0) + direction * reach
	local axis = Vector3.yAxis:Cross(direction)
	local hinge = Instance.new("Part")
	hinge.Name, hinge.Anchored, hinge.Transparency = "Hinge", true, 1
	hinge.CanCollide, hinge.CanQuery, hinge.CanTouch = false, false, false
	hinge.Size, hinge.CFrame = Vector3.one, CFrame.fromMatrix(edge, axis, Vector3.yAxis)
	hinge.Parent = model
	local fixed, moving = Instance.new("Attachment"), Instance.new("Attachment")
	fixed.Parent, moving.Parent = hinge, root
	moving.WorldCFrame = fixed.WorldCFrame
	local joint = Instance.new("HingeConstraint")
	joint.Attachment0, joint.Attachment1 = fixed, moving
	joint.Parent = hinge
	for _, piece in block do
		-- The glass stays in its frame.
		local pane = piece.part:FindFirstChild("Pane")
		if pane then
			local weld = Instance.new("WeldConstraint")
			weld.Name = "PaneWeld"
			weld.Part0, weld.Part1 = piece.part, pane
			weld.Parent = pane
			pane.Massless = true
			pane.Anchored = false
		end
		piece.part.Anchored = false
	end
	root:SetNetworkOwner(nil)
	root.AssemblyAngularVelocity = axis * FALL_PUSH
	root.AssemblyLinearVelocity = (axis * FALL_PUSH):Cross(root.AssemblyCenterOfMass - edge)

	-- What's left of that floor gives way.
	for _, kind in { "Column", "Panel", "Stairs", "Ramp", "Railing" } do
		for _, piece in standing(data.floors[number][kind]) do
			shatter(data, piece, direction * 4, 0.5)
		end
	end
	fx:FireAllClients("topple", root, middle, height)

	-- Until it's far enough over, or hits another building.
	local upright = root.CFrame:VectorToObjectSpace(Vector3.yAxis)
	local top = root.CFrame:PointToObjectSpace(pivot * Vector3.new(0, height, 0))
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { city }
	local started, looked = os.clock(), 0
	while os.clock() - started < FALL_LONGEST and root.Parent do
		RunService.Heartbeat:Wait()
		local angle = math.deg(math.acos(math.clamp(root.CFrame:VectorToWorldSpace(upright).Y, -1, 1)))
		if angle >= FALL_ANGLE then
			break
		end
		if angle > 8 and os.clock() - looked > 0.1 then
			looked = os.clock()
			local struck = false
			for _, share in { 0.55, 0.8, 1 } do
				local at = edge:Lerp(root.CFrame * top, share) + direction * 20
				for _, part in workspace:GetPartBoundsInRadius(at, 10, params) do
					local other = part:FindFirstAncestorOfClass("Model")
					struck = struck or (other ~= nil and other ~= data.model)
				end
			end
			if struck then
				break
			end
		end
	end
	local spin = root.AssemblyAngularVelocity
	for _, item in model:GetDescendants() do
		if (item:IsA("WeldConstraint") and item.Name ~= "PaneWeld") or item:IsA("HingeConstraint") then
			item:Destroy()
		end
	end
	hinge:Destroy()
	local hit = {}
	breakUp(data, block, function(at)
		return spin:Cross(at - edge)
	end, spin * 0.5, hit)
	fallingNow -= 1
	for other in hit do
		task.spawn(settle, records[other])
	end
end

------------------------------------------------------------------------------------------
-- New buildings
------------------------------------------------------------------------------------------

local function occupied(place: CFrame): boolean
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local at = place:PointToObjectSpace(root.Position)
			if math.abs(at.X) < 32 and math.abs(at.Z) < 43 then
				return true
			end
		end
	end
	return false
end

local function putUp(spot, slowly: boolean)
	local model = CityBuildings.make(spot.name, spot.floors, spot.place, spot.look, spot.roof)
	local kind = CityBuildings.byName[model.Name]
	records[model] = { model = model, spot = spot, chips = CityParts.chips(spot.name, spot.look), material = kind.material, pancake = kind.pancake, small = kind.small }
	model.Destroying:Connect(function()
		records[model] = nil
	end)
	if not slowly then
		model.Parent = city
		return
	end
	model:SetAttribute("Rising", true)
	local floors = model.Pieces:GetChildren()
	table.sort(floors, function(a, b)
		return a.Name < b.Name
	end)
	local decor = model:FindFirstChild("Decor")
	for _, folder in floors do
		folder.Parent = nil
	end
	if decor then
		decor.Parent = nil
	end
	model.Parent = city
	for i, folder in floors do
		folder.Parent = model.Pieces
		fx:FireAllClients("rise", spot.place * Vector3.new(0, (i - 0.5) * FLOOR, 0))
		task.wait(RISE_TIME)
	end
	if decor then
		decor.Parent = model
	end
	model:SetAttribute("Rising", nil)
end

local function rebuild(spot, after: number)
	task.delay(after, function()
		while occupied(spot.place) do
			task.wait(2) -- never inside a player
		end
		putUp(spot, true)
	end)
end

-- What's left comes down from the top, and the ground is free again.
local function crumble(data)
	data.finished = true
	for number = #data.floors, 1, -1 do
		local any = false
		for kind, list in data.floors[number] do
			for _, piece in standing(list) do
				any = true
				if kind == "Decor" then
					takeOut(data, piece)
					loosen(piece.part, Vector3.new(0, 3, 0), Vector3.zero)
					fade(piece.part)
				else
					shatter(data, piece, Vector3.zero, 0.5)
				end
			end
		end
		if any then
			task.wait(STEP_TIME)
		end
	end
	fx:FireAllClients("cleared", data.model:GetPivot().Position)
	CityLoot.cleared(data, data.model:GetPivot().Position)
	local spot = data.spot
	data.model:Destroy()
	rebuild(spot, REBUILD_TIME)
end

function settle(data)
	if not data or data.busy or data.finished then
		return
	end
	data.busy = true
	data.lastHit = os.clock()
	while data.model.Parent do
		local floor, way, reach = weakFloor(data)
		if floor then
			topple(data, floor, way :: Vector3, reach)
		else
			local loose = hanging(data)
			if #loose == 0 then
				dropTrim(data)
				break
			end
			for _, piece in loose do
				shatter(data, piece, Vector3.zero)
			end
			task.wait(STEP_TIME)
		end
		if data.down / data.total >= GONE then
			break
		end
	end
	if data.model.Parent and data.down / data.total >= GONE then
		task.wait(1.2)
		crumble(data)
	end
	data.busy = false
end

------------------------------------------------------------------------------------------
-- Hits
------------------------------------------------------------------------------------------

smash.OnServerEvent:Connect(function(player: Player, part: any)
	if typeof(part) ~= "Instance" or not part:IsA("BasePart") or not part:IsDescendantOf(city) then
		return
	end
	local model = part:FindFirstAncestorOfClass("Model")
	if not model or not records[model] or model:GetAttribute("Rising") then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local tool = character and character:FindFirstChildOfClass("Tool")
	local entry = tool and ToolCatalog.byId[tool:GetAttribute("ToolId")]
	if not root or not humanoid or humanoid.Health <= 0 or not entry or not entry.demolish then
		return
	end
	local now = os.clock()
	if now < (lastSwing[player] or 0) then
		return
	end
	lastSwing[player] = now + ToolCatalog.cooldown(entry, SWING_COOLDOWN)
	local ok, why = Reach.check(root, part, Reach.DEMOLISH)
	if not ok then
		smash:FireClient(player, why)
		return
	end
	local data = setUp(model)
	local piece = data.byPart[part]
	if not piece or data.finished then
		return
	end
	data.lastHit = now
	local from = root.Position
	local struck, breaking = { [piece] = true }, 0
	if entry.blast then
		local at = Blast.wait(piece.part, root, entry)
		for _, other in data.pieces do
			if not other.gone and Blast.near(other.part, at, entry.blast) then
				struck[other] = true
			end
		end
	end
	-- When a lot breaks at once, most of it turns to dust, or it would be too much for the game.
	for other in struck do
		if other.left <= (if other.kind == "Panel" then entry.wall else entry.demolish) + 0.001 then
			breaking += 1
		end
	end
	local share = math.clamp(BITS_AT_ONCE / math.max(breaking, 1), 0.08, 1)
	local broke = {}
	for other in struck do
		if data.finished then
			break
		elseif other.gone or not other.part.Parent then
			continue
		end
		-- Walls are only fastened to the floors, so they come off faster than what holds it all up.
		local damage = if other.kind == "Panel" then entry.wall else entry.demolish
		CityLoot.helped(data, player, math.min(damage, other.left))
		other.left -= damage
		local health = math.max(other.left / other.hits, 0)
		other.part:SetAttribute("Health", health)
		if other == piece then
			fx:FireAllClients("hit", part, player, health, from, if other.kind == "Panel" then data.chips else nil)
		end
		if other.left <= 0.001 then
			table.insert(broke, other.part.Position)
			local away = (other.part.Position - from) * Vector3.new(1, 0, 1)
			shatter(data, other, if away.Magnitude > 0.1 then away.Unit * 9 else Vector3.zero, share)
		end
	end
	CityLoot.broke(player, data, broke)
	settle(data)
end)

Players.PlayerRemoving:Connect(function(player)
	lastSwing[player] = nil
end)

------------------------------------------------------------------------------------------

-- Picks the number (1 to `count`) that's used least, first close by and then in the whole city, so
-- neighbours don't look the same. It's the same city every time.
local NEIGHBOR = 160 -- studs
local styleRng = Random.new(12)
local function leastUsed(done, place: CFrame, count: number, get: (any) -> number?): number
	local best, least = 1, math.huge
	for number = 1, count do
		local score = styleRng:NextNumber() * 0.5
		for _, spot in done do
			if get(spot) == number then
				score += if (spot.place.Position - place.Position).Magnitude < NEIGHBOR then 10 else 1
			end
		end
		if score < least then
			best, least = number, score
		end
	end
	return best
end

local spots = {}
for _, at in city:WaitForChild("Places"):GetChildren() do
	local name, place = at:GetAttribute("Building"), at:GetAttribute("Place")
	table.insert(spots, {
		name = name, floors = at:GetAttribute("Floors"), place = place,
		look = leastUsed(spots, place, #CityParts.looks(name), function(spot)
			return if spot.name == name then spot.look else nil
		end),
		roof = {
			leastUsed(spots, place, #CityRoofs.FRONT, function(spot)
				return spot.roof[1]
			end),
			leastUsed(spots, place, #CityRoofs.BACK, function(spot)
				return spot.roof[2]
			end),
		},
	})
end
for _, spot in spots do
	putUp(spot, false)
	task.wait()
end

-- Repairs what's been left alone.
while true do
	task.wait(10)
	for model, data in records do
		if data.pieces and not data.busy and not data.finished and data.down > 0 and os.clock() - (data.lastHit or 0) > REPAIR_TIME and not occupied(data.spot.place) then
			data.finished = true
			local spot = data.spot
			model:Destroy()
			putUp(spot, true)
		end
	end
end
