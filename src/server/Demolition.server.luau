-- Tearing down your own finished buildings, with real collapse.
--
--   1. The client swings at a board (client/DemolitionUI) and sends Remotes.Demolish(part) at
--      the moment of impact. The server checks it's your finished building, the tool, and
--      that you're close enough and facing it, then damages that board.
--   2. When a board breaks it's taken out of the building's Structure (shared/Structure).
--      Anything left with no support falls, still nailed together in panels. Boards that now
--      carry too much creak, then snap, which can bring down more: one step at a time, so
--      you see it spread.
--   3. Fallen boards pay back materials as they come down: HALF the build cost in total, with
--      the last part paid as a bonus when the site is cleared. Cash isn't paid, so building
--      and smashing on repeat can never make a profit.
--   4. At CLEAR_AT of the boards the rest gives way, the rubble fades and the spot is free.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local BuildingCatalog = require(ReplicatedStorage.Shared.BuildingCatalog)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local Reach = require(ReplicatedStorage.Shared.Reach)
local Structure = require(ReplicatedStorage.Shared.Structure)
local CityState = require(script.Parent.CityState)
local Blast = require(script.Parent.Blast)
local CollisionGroups = require(script.Parent.CollisionGroups)

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local demolish = Instance.new("RemoteEvent")
demolish.Name = "Demolish"
demolish.Parent = remotes
local fx = Instance.new("RemoteEvent")
fx.Name = "DemolitionFX"
fx.Parent = remotes

local SWING_COOLDOWN = 0.35
local REFUND = 0.5 -- share of the build cost you get back
local BONUS = 0.4 -- share of the refund held back until the site is cleared
local CLEAR_AT = 0.7 -- share of boards down that counts as cleared
local CREAK_TIME = 0.45 -- an overloaded board groans this long before it snaps
local STEP_TIME = 0.18 -- pause between steps of a collapse
local PANEL_SIZE = 6 -- most boards that fall as one connected panel
local LOOSE = 0.96 -- boards shrink this much as they come off
local RUBBLE_TIME = 9 -- rubble lies this long, then fades
local FADE_TIME = 1

-- Hits with a power-1 tool to break each kind of board.
local HEALTH = {
	-- Frame: worth going for, but tough.
	Post = 6, Plate = 6, Ridge = 6, Beam = 4, Rail = 3, Stairs = 8, Railing = 2,
	-- Floor and skin.
	-- A house: whole wall sections, so they take a bit more.
	Slab = 12, Stud = 3, Truss = 6, RoofDeck = 6, Shingle = 1, RoofTrim = 1, FloorPlank = 1, Window = 2, Glass = 1, Door = 3, DoorFrame = 2, Drywall = 2, Corner = 2,
	PorchSlab = 8, PorchStep = 3, PorchPost = 4, PorchBeam = 3, PorchRafter = 2, PorchDeck = 3, PorchShingle = 1, PorchTrim = 1, PorchRail = 2,
	-- A cabin.
	Log = 5, WindowFrame = 2,
	Plank = 5, Board = 3, Siding = 3, Brace = 2, RoofBoard = 4, Batten = 2, Rafter = 4, Step = 2,
}
local DEFAULT_HEALTH = 3
-- Which kinds hold the building up, for buildings whose pieces have no Role.
local FRAME = { Plank = true, Post = true, Plate = true, Ridge = true, Beam = true, Rail = true, Rafter = true, Log = true }

local rng = Random.new()
local buildings: { [Model]: any } = {}
local lastHit: { [Player]: number } = {}

------------------------------------------------------------------------------------------
-- Setting up a building the first time it's hit
------------------------------------------------------------------------------------------

-- Decorations (a lantern on the counter) come down with whatever they stand on. The ones on
-- the ground stay until the site is cleared. They don't count as boards.
local function restDecor(model: Model, pieces, pivot: CFrame)
	local folder = model:FindFirstChild("Decor")
	for _, part in if folder then folder:GetChildren() else {} do
		if part:GetAttribute("Hangs") then
			continue -- a shop's signs fall off at the first hit (see Shop)
		end
		local spot = pivot:PointToObjectSpace(part.Position)
		local bottom = spot.Y - part.Size.Y / 2
		for _, piece in pieces do
			if
				math.abs(piece.max[2] - bottom) < 0.2
				and spot.X > piece.min[1] and spot.X < piece.max[1]
				and spot.Z > piece.min[3] and spot.Z < piece.max[3]
			then
				piece.decor = piece.decor or {}
				table.insert(piece.decor, part)
				break
			end
		end
	end
end

local function setUp(model: Model, player: Player)
	local pivot = model:GetPivot()
	local pieces, byPart = {}, {}
	local parts = model.Pieces:GetDescendants()
	local entry = BuildingCatalog.byId[model:GetAttribute("BuildingId")]
	if entry and entry.home == "House" then
		-- Building one by hand changes the order. A save needs the same order every time.
		table.sort(parts, function(a, b)
			return a.Name < b.Name
		end)
	end
	for _, part in parts do
		if not part:IsA("BasePart") or part.Name == "Knob" then -- a doorknob goes with its door
			continue
		end
		-- The board's box, measured along the building's own axes so rotated buildings work.
		local frame = pivot:ToObjectSpace(part:GetAttribute("ClosedFrame") or part.CFrame)
		local half = part.Size / 2
		local right, up, back = frame.RightVector * half.X, frame.UpVector * half.Y, frame.LookVector * half.Z
		local reach = Vector3.new(
			math.abs(right.X) + math.abs(up.X) + math.abs(back.X),
			math.abs(right.Y) + math.abs(up.Y) + math.abs(back.Y),
			math.abs(right.Z) + math.abs(up.Z) + math.abs(back.Z)
		)
		local low, high = frame.Position - reach, frame.Position + reach
		local kind, role = part:GetAttribute("Kind"), part:GetAttribute("Role")
		local hits = HEALTH[kind] or DEFAULT_HEALTH
		local piece = {
			part = part,
			-- What it's nailed to can be put up in another step (NailedTo).
			section = model.Pieces:FindFirstChild(part:GetAttribute("NailedTo") or "") or part.Parent,
			kind = kind,
			supportKind = part:GetAttribute("SupportKind"),
			skin = role == "Skin", -- nailed on; holds nothing up
			span = part:GetAttribute("Span") == true, -- falls unless both ends are held
			pryable = if role then role == "Skin" else not FRAME[kind],
			min = { low.X, low.Y, low.Z },
			max = { high.X, high.Y, high.Z },
			mass = part.Size.X * part.Size.Y * part.Size.Z,
			health = 1, -- 0..1, used by Structure
			hits = hits,
			left = hits,
		}
		-- What a piece with a corner or a hole in it is made of.
		local shape = part:GetAttribute("Boxes")
		if shape then
			piece.boxes = {}
			for _, text in string.split(shape, ";") do
				local n = {}
				for _, value in string.split(text, " ") do
					table.insert(n, tonumber(value) :: number)
				end
				local at, size = frame * Vector3.new(n[1], n[2], n[3]), Vector3.new(n[4], n[5], n[6]) / 2
				local side, along = frame.RightVector * size.X, frame.LookVector * size.Z
				local span = Vector3.new(math.abs(side.X) + math.abs(along.X), size.Y, math.abs(side.Z) + math.abs(along.Z))
				local least, most = at - span, at + span
				table.insert(piece.boxes, { min = { least.X, least.Y, least.Z }, max = { most.X, most.Y, most.Z } })
			end
		end
		table.insert(pieces, piece)
		byPart[part] = piece
	end
	Structure.prepare(pieces)
	restDecor(model, pieces, pivot)

	-- Every unit of material that comes back, spread evenly over the demolition.
	local refund = {}
	for _, name in BuildingCatalog.MATERIALS do
		for i = 1, math.floor((entry and entry.cost[name] or 0) * REFUND) do
			table.insert(refund, { name = name, at = i / math.floor(entry.cost[name] * REFUND) })
		end
	end
	table.sort(refund, function(a, b)
		return a.at < b.at
	end)
	local data = {
		model = model,
		player = player,
		name = entry and entry.name or "Building",
		pieces = pieces,
		byPart = byPart,
		total = #pieces,
		down = 0,
		refund = refund,
		early = math.floor(#refund * (1 - BONUS)), -- units paid before the site is cleared
		paid = 0,
		busy = false,
		cleared = false,
	}
	buildings[model] = data
	model.Destroying:Connect(function()
		buildings[model] = nil
	end)
	return data
end

------------------------------------------------------------------------------------------
-- Paying out
------------------------------------------------------------------------------------------

local function pay(data, upTo: number, position: Vector3)
	local gained = {}
	local materials = data.player:FindFirstChild("Materials")
	while data.paid < math.min(upTo, #data.refund) do
		data.paid += 1
		local name = data.refund[data.paid].name
		local value = materials and materials:FindFirstChild(name)
		if value then
			value.Value += 1
			gained[name] = (gained[name] or 0) + 1
		end
	end
	if next(gained) then
		fx:FireClient(data.player, "pay", position, gained)
	end
end

------------------------------------------------------------------------------------------
-- Boards coming loose
------------------------------------------------------------------------------------------

local function release(data, part: BasePart, velocity: Vector3, spin: Vector3)
	local plot = data.model.Parent and data.model.Parent.Parent
	part.Size *= LOOSE -- a snug board would stay wedged between its neighbours
	part.CollisionGroup = CollisionGroups.RUBBLE
	part.CanCollide = true
	part.CanQuery = false -- so clicks reach whatever is still standing behind it
	part.CanTouch = false
	part.Anchored = false
	part.Parent = plot and plot:FindFirstChild("Drops") or workspace -- cleared with the plot
	part.AssemblyLinearVelocity = velocity
	part.AssemblyAngularVelocity = spin
	local fading = { part }
	for _, child in part:GetChildren() do
		if child.Name == "Knob" then
			table.insert(fading, child)
		end
	end
	for _, thing in fading do
		TweenService:Create(
			thing,
			TweenInfo.new(FADE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, RUBBLE_TIME),
			{ Transparency = 1 }
		):Play()
	end
	Debris:AddItem(part, RUBBLE_TIME + FADE_TIME + 0.2)
end

local function takeOut(data, piece)
	piece.gone = true
	data.byPart[piece.part] = nil
	data.down += 1
	for _, part in piece.decor or {} do
		release(data, part, Vector3.new(rng:NextNumber(-3, 3), 4, rng:NextNumber(-3, 3)), Vector3.new(rng:NextNumber(-4, 4), 0, rng:NextNumber(-4, 4)))
	end
end

-- Logs land rolling, away from the middle of the building, or the way they were hit.
local LOG = PhysicalProperties.new(0.7, 0.6, 0.15) -- weight, friction, bounce
local function roll(data, part, push: Vector3?)
	if part:GetAttribute("Kind") ~= "Log" then
		return
	end
	part.CustomPhysicalProperties = LOG
	local along = if part.Size.X > part.Size.Z then part.CFrame.RightVector else part.CFrame.LookVector
	local side = along:Cross(Vector3.yAxis)
	local toward = push or part.Position - data.model:GetPivot().Position
	if toward:Dot(side) < 0 then
		side = -side
	end
	local speed = rng:NextNumber(6, 11)
	part.AssemblyLinearVelocity += side * speed
	-- Spinning the way a wheel does at that speed.
	part.AssemblyAngularVelocity = Vector3.yAxis:Cross(side) * speed / (part.Size.Y / 2)
end

-- One board snaps where it is. Long straight ones break in two.
local function snap(data, piece, push: Vector3)
	local part = piece.part
	local position, size = part.Position, part.Size
	takeOut(data, piece)
	fx:FireAllClients("snap", position, size, part:GetAttribute("Resource"))
	local kind = part:GetAttribute("Kind")
	if (kind == "Board" or kind == "Siding" or kind == "Post") and size.Y > 4 and math.max(size.X, size.Z) < 4 then
		local other = part:Clone()
		local frame, cut = part.CFrame, rng:NextNumber(0.35, 0.65)
		part.Size = Vector3.new(size.X, size.Y * cut * 0.97, size.Z)
		part.CFrame = frame * CFrame.new(0, -size.Y * (1 - cut) / 2, 0)
		other.Size = Vector3.new(size.X, size.Y * (1 - cut) * 0.97, size.Z)
		other.CFrame = frame * CFrame.new(0, size.Y * cut / 2, 0)
		release(data, other, push * 1.4, Vector3.yAxis:Cross(push) * 0.35)
		push *= 0.6
	end
	release(data, part, push, Vector3.yAxis:Cross(push) * 0.2)
	roll(data, part, push)
end

-- Unsupported boards fall in panels: nailed together until they land, then they scatter.
local function fall(data, falling)
	local base = data.model:GetPivot().Position.Y
	local chunks = Structure.chunks(falling, function(piece)
		return piece.section
	end, PANEL_SIZE)
	for _, chunk in chunks do
		local center = Vector3.zero
		for _, piece in chunk do
			takeOut(data, piece)
			center += piece.part.Position / #chunk
		end
		local welds = {}
		local first = chunk[1].part
		for i = 2, if chunk[1].kind == "Log" then 1 else #chunk do -- logs are only stacked
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = first, chunk[i].part
			weld.Parent = first
			table.insert(welds, weld)
		end
		local spin = Vector3.new(rng:NextNumber(-0.5, 0.5), rng:NextNumber(-0.2, 0.2), rng:NextNumber(-0.5, 0.5))
		for _, piece in chunk do
			release(data, piece.part, Vector3.new(0, -2, 0), spin)
			roll(data, piece.part)
		end
		local drop = math.max(center.Y - base, 0.5)
		local landing = math.sqrt(2 * drop / workspace.Gravity) + 0.1
		fx:FireAllClients("fall", center, #chunk, landing, base)
		task.delay(landing + 0.1, function()
			for _, weld in welds do
				weld:Destroy()
			end
		end)
	end
end

------------------------------------------------------------------------------------------
-- Settling: keep going until what's left can stand
------------------------------------------------------------------------------------------

local function standing(data)
	local list = {}
	for _, piece in data.pieces do
		if not piece.gone then
			table.insert(list, piece)
		end
	end
	return list
end

local function clear(data)
	data.cleared = true
	local center = data.model:GetBoundingBox().Position
	local rest = standing(data)
	if #rest > 0 then
		task.wait(CREAK_TIME)
		fall(data, rest)
	end
	local decor = data.model:FindFirstChild("Decor")
	for _, part in if decor then decor:GetChildren() else {} do
		release(data, part, Vector3.new(0, 5, 0), Vector3.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(-3, 3)))
	end
	pay(data, #data.refund, center)
	fx:FireAllClients("cleared", center, data.player, data.name)
	-- The rubble is outside the model now, so the ground can be built on straight away.
	data.model:Destroy()
end

local function settle(data)
	if data.busy then
		return
	end
	data.busy = true
	while data.model.Parent do
		local pivot = data.model:GetPivot().Position
		local progress = math.min(data.down / data.total / CLEAR_AT, 1)
		pay(data, math.floor(data.early * progress), pivot + Vector3.new(0, 6, 0))
		data.model:SetAttribute("Demolished", progress)
		if progress >= 1 then
			clear(data)
			break
		end
		local falling, load = Structure.solve(data.pieces)
		if #falling > 0 then
			fall(data, falling)
			task.wait(STEP_TIME)
		else
			local strained = Structure.overloaded(data.pieces, load)
			if #strained == 0 then
				break
			end
			-- The two worst go together; what they were carrying decides what happens next.
			for i = 1, math.min(2, #strained) do
				fx:FireAllClients("creak", strained[i].piece.part)
			end
			task.wait(CREAK_TIME)
			for i = 1, math.min(2, #strained) do
				local piece = strained[i].piece
				if not piece.gone and piece.part.Parent then
					local side = piece.part.CFrame.LookVector * Vector3.new(1, 0, 1)
					snap(data, piece, side * rng:NextNumber(-3, 3))
				end
			end
			task.wait(STEP_TIME)
		end
	end
	data.busy = false
end

------------------------------------------------------------------------------------------
-- Saving (see Cities): which boards are gone ("0110", in the model's own order)
------------------------------------------------------------------------------------------

CityState.damageOf = function(model: Model)
	local data = buildings[model]
	if not data or data.down == 0 then
		return nil
	elseif data.cleared then
		return "gone"
	end
	local gone = {}
	for i, piece in data.pieces do
		gone[i] = if piece.gone then "1" else "0"
	end
	return { gone = table.concat(gone), paid = data.paid }
end

CityState.damage = function(model: Model, player: Player, saved)
	local data = setUp(model, player)
	if #saved.gone ~= data.total then
		return -- the building was redesigned since: it's whole again
	end
	for i, piece in data.pieces do
		if string.sub(saved.gone, i, i) == "1" then
			piece.gone = true
			data.byPart[piece.part] = nil
			data.down += 1
			for _, part in piece.decor or {} do
				part:Destroy()
			end
			piece.part:Destroy()
		end
	end
	data.paid = saved.paid
	task.spawn(settle, data)
end

------------------------------------------------------------------------------------------
-- Hits
------------------------------------------------------------------------------------------

-- The finished building a board belongs to, if it's really a standing building.
local function buildingOf(part: Instance): (Model?, Model?)
	local model = part:FindFirstAncestorOfClass("Model")
	local folder = model and model.Parent
	local plot = folder and folder.Name == "Buildings" and folder.Parent
	if plot and plot.Parent == workspace.Plots and model:GetAttribute("Finished") and model:FindFirstChild("Pieces") then
		return model, plot :: Model
	end
	return nil, nil
end

-- One hit on a board. `root` is who hits it, and `by` the player or a hired worker's body.
local function strike(player: Player, model: Model, part: BasePart, entry: any, root: BasePart, by: Instance)
	local data = buildings[model] or setUp(model, player)
	local piece = data.byPart[part]
	if not piece or data.cleared then
		return
	end
	local from = root.Position
	local struck = { [part] = piece }
	if entry.blast then
		local at = Blast.wait(part, root, entry)
		for each, other in data.byPart do
			if Blast.near(each, at, entry.blast) then
				struck[each] = other
			end
		end
	end
	for each, other in struck do
		if data.cleared or data.byPart[each] ~= other then
			continue -- it fell already
		end
		other.left -= if other.pryable then entry.pry else entry.demolish
		other.health = math.max(other.left / other.hits, 0)
		local away = (each.Position - from) * Vector3.new(1, 0, 1)
		away = if away.Magnitude > 0.01 then away.Unit else Vector3.zAxis
		if each == part then
			fx:FireAllClients("hit", each, by, other.health, from, entry.style == "Pry")
		end
		if other.left <= 0.001 then
			-- A pried board comes off toward you; a smashed one flies away.
			local push = if entry.style == "Pry" and other.pryable then away * -5 else away * (7 + math.min(entry.demolish * 3, 20))
			snap(data, other, push + Vector3.new(0, 3, 0))
		end
	end
	if data.cleared then
		return
	end
	-- A damaged board can take less weight, so even a hit that doesn't break it can matter.
	settle(data)
end

CityState.wreck = {
	boards = function(owner: Player, model: Model)
		local data = buildings[model] or setUp(model, owner)
		return if data.cleared then {} else standing(data)
	end,
	hit = function(owner: Player, model: Model, part: BasePart, entry: any, body: Model)
		strike(owner, model, part, entry, body:FindFirstChild("HumanoidRootPart") :: BasePart, body)
	end,
}

demolish.OnServerEvent:Connect(function(player: Player, part: any)
	if typeof(part) ~= "Instance" or not part:IsA("BasePart") then
		return
	end
	local model, plot = buildingOf(part)
	if not model or not plot or plot:GetAttribute("OwnerUserId") ~= player.UserId then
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
	if now < (lastHit[player] or 0) then
		return
	end
	lastHit[player] = now + ToolCatalog.cooldown(entry, SWING_COOLDOWN)
	local ok, why = Reach.check(root, part, Reach.DEMOLISH)
	if not ok then
		demolish:FireClient(player, why)
		return
	end

	strike(player, model, part, entry, root, player)
end)

Players.PlayerRemoving:Connect(function(player)
	lastHit[player] = nil
end)
