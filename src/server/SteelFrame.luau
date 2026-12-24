-- Building with steel: a crane lifts a piece over its spot and sets it down, someone on the ground
-- lines it up, and then every bolt gets tightened. Columns first, then the beam on top.
--
-- A site is a Model tagged "SteelSite":
--   Turn, Out, Hook   attributes: where the crane is (see SteelCatalog). Every screen draws the
--                     crane itself, because that's a lot smoother.
--   Base              attribute: the bottom of the mast
--   Operator          attribute: the UserId of whoever is driving the crane, or 0
--   Load              attribute: the name of the piece on the hook, or ""
--   Crane             the moving parts, each with a Group and an Offset
--   Pieces            the steel. Each is a Model with State: "Yard" -> "Hanging" -> "Loose" (set
--                     down, not lined up) -> "Bolts" -> "Done"
--   Spots             the blue outlines of where they go
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SteelCatalog = require(ReplicatedStorage.Shared.SteelCatalog)

local TALL, SPAN = 10, 14 -- how high the columns are, and how far apart
local C = {
	steel = Color3.fromRGB(172, 74, 58), -- red primer, like real steel frames
	dark = Color3.fromRGB(86, 90, 98),
	yellow = Color3.fromRGB(246, 190, 50),
	bolt = Color3.fromRGB(210, 214, 220),
	concrete = Color3.fromRGB(172, 172, 174),
	ghost = Color3.fromRGB(80, 170, 230),
}

local SteelFrame = {}

local remotes = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
remotes.Name = "Remotes"
remotes.Parent = ReplicatedStorage
local work = Instance.new("RemoteEvent")
work.Name = "SteelWork"
work.Parent = remotes
local fx = Instance.new("RemoteEvent")
fx.Name = "SteelFX"
fx.Parent = remotes

local sites: { [Model]: any } = {}
local lastBolt: { [Player]: number } = {}

local function part(name: string, size: Vector3, place: CFrame, color: Color3, parent: Instance?): Part
	local new = Instance.new("Part")
	new.Name = name
	new.Anchored, new.CanTouch = true, false
	new.TopSurface, new.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	new.Material = Enum.Material.SmoothPlastic
	new.Size, new.CFrame, new.Color = size, place, color
	new.Parent = parent
	return new
end

-- The shape of a piece, around its middle, and where its bolts are.
local function shape(kind: string): ({ any }, { Vector3 }, Vector3)
	if kind == "Column" then
		return {
			{ Vector3.new(1.5, TALL - 0.6, 0.25), CFrame.new(0, 0, 0.6) },
			{ Vector3.new(1.5, TALL - 0.6, 0.25), CFrame.new(0, 0, -0.6) },
			{ Vector3.new(0.25, TALL - 0.62, 0.95), CFrame.identity },
			{ Vector3.new(3, 0.3, 3), CFrame.new(0, -TALL / 2 + 0.15, 0) },
			{ Vector3.new(2.2, 0.3, 2.2), CFrame.new(0, TALL / 2 - 0.15, 0) },
		}, { Vector3.new(-1.1, -TALL / 2 + 0.4, -1.1), Vector3.new(1.1, -TALL / 2 + 0.4, -1.1) }, Vector3.new(3, TALL, 3)
	end
	local long = SPAN + 2.2
	return {
		{ Vector3.new(long, 0.25, 1.5), CFrame.new(0, 0.6, 0) },
		{ Vector3.new(long, 0.25, 1.5), CFrame.new(0, -0.6, 0) },
		{ Vector3.new(long - 0.02, 0.95, 0.25), CFrame.identity },
	}, {
		Vector3.new(-SPAN / 2, -0.38, -0.5), Vector3.new(-SPAN / 2, -0.38, 0.5),
		Vector3.new(SPAN / 2, -0.38, -0.5), Vector3.new(SPAN / 2, -0.38, 0.5),
	}, Vector3.new(long, 1.45, 1.5)
end

local PIECES = {
	{ name = "Column1", kind = "Column", at = CFrame.new(-SPAN / 2, TALL / 2, 0), stage = 1 },
	{ name = "Column2", kind = "Column", at = CFrame.new(SPAN / 2, TALL / 2, 0), stage = 1 },
	{ name = "Beam", kind = "Beam", at = CFrame.new(0, TALL + 0.73, 0), stage = 2 },
}

local function move(piece, place: CFrame, solid: boolean)
	piece.model:SetAttribute("Place", place)
	for _, each in piece.model:GetChildren() do
		if each:IsA("BasePart") then
			each.CFrame = place * each:GetAttribute("Offset")
			each.CanCollide = solid
		end
	end
end

local function openSpots(site)
	-- The next ones only show once everything under them is bolted.
	local stage = math.huge
	for _, piece in site.pieces do
		if piece.model:GetAttribute("State") ~= "Done" then
			stage = math.min(stage, piece.stage)
		end
	end
	site.stage = stage
	for _, piece in site.pieces do
		local waiting = piece.model:GetAttribute("State") == "Yard" or piece.model:GetAttribute("State") == "Hanging"
		local spot = site.spots:FindFirstChild(piece.name)
		if waiting and piece.stage == stage and not spot then
			spot = Instance.new("Model")
			spot.Name = piece.name
			spot:SetAttribute("Kind", piece.kind)
			spot:SetAttribute("Place", piece.at)
			for _, look in (shape(piece.kind)) do
				local ghost = part("Ghost", look[1] * 0.98, piece.at * look[2], C.ghost, spot)
				ghost.Transparency, ghost.CanCollide, ghost.CanQuery, ghost.CastShadow = 0.7, false, false, false
			end
			spot.Parent = site.spots
		end
	end
	if stage == math.huge and not site.model:GetAttribute("Finished") then
		site.model:SetAttribute("Finished", true)
		fx:FireAllClients("finish", site.model)
	end
end

local function buildCrane(site)
	local base = site.base
	local top = SteelCatalog.MAST
	part("Foot", Vector3.new(5, 0.8, 5), base * CFrame.new(0, 0.4, 0), C.concrete, site.model)
	for _, x in { -0.8, 0.8 } do
		for _, z in { -0.8, 0.8 } do
			part("Mast", Vector3.new(0.4, top, 0.4), base * CFrame.new(x, top / 2, z), C.yellow, site.model)
		end
	end
	for y = 3, top - 2, 3 do
		part("Rung", Vector3.new(1.9, 0.25, 1.9), base * CFrame.new(0, y, 0), C.yellow, site.model)
	end
	local function moving(group: string, size: Vector3, offset: CFrame, color: Color3, shape_: Enum.PartType?)
		local new = part(group, size, base, color, site.crane)
		new.CanCollide, new.CanQuery = false, false
		if shape_ then
			new.Shape = shape_
		end
		new:SetAttribute("Group", group)
		new:SetAttribute("Offset", offset)
	end
	-- X points along the arm.
	local long = SteelCatalog.OUT_MAX + 2
	for _, z in { -0.7, 0.7 } do
		moving("Arm", Vector3.new(long + 10, 0.35, 0.35), CFrame.new(long / 2 - 5, 0, z), C.yellow)
	end
	moving("Arm", Vector3.new(long, 0.35, 0.35), CFrame.new(long / 2, 1.5, 0), C.yellow)
	for x = 1, long - 1, 3 do
		moving("Arm", Vector3.new(0.25, 1.9, 0.25), CFrame.new(x, 0.75, 0.35) * CFrame.Angles(math.rad(-25), 0, math.rad(25)), C.yellow)
		moving("Arm", Vector3.new(0.25, 1.9, 0.25), CFrame.new(x + 1.5, 0.75, -0.35) * CFrame.Angles(math.rad(25), 0, math.rad(-25)), C.yellow)
	end
	moving("Arm", Vector3.new(3, 2.6, 2.6), CFrame.new(-8, -0.8, 0), C.concrete)
	moving("Arm", Vector3.new(2.4, 2.4, 2.2), CFrame.new(0.4, -1.5, 2), C.dark)
	moving("Trolley", Vector3.new(1.8, 0.5, 1.9), CFrame.new(0, -0.45, 0), C.dark)
	moving("Cable", Vector3.new(0.14, 1, 0.14), CFrame.identity, C.dark)
	moving("Hook", Vector3.new(1, 0.9, 0.6), CFrame.new(0, 0.3, 0), C.yellow)
	moving("Hook", Vector3.new(0.35, 0.7, 0.35), CFrame.new(0, -0.4, 0), C.dark)
end

----------------------------------------------------------------------------------------------------

local function body(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and humanoid and humanoid.Health > 0 then root :: BasePart else nil
end

local function hookAt(site): Vector3
	return SteelCatalog.hook(site.base, site.Turn, site.Out, site.Hook)
end

-- Where a piece hangs from the hook. It never turns, so it's always the right way round.
local function hangs(site, piece): CFrame
	local _, _, size = shape(piece.kind)
	return CFrame.new(hookAt(site) - Vector3.yAxis * (SteelCatalog.CHAIN + size.Y / 2)) * site.place.Rotation
end

local function leave(site)
	site.model:SetAttribute("Operator", 0)
	if site.died then
		site.died:Disconnect()
		site.died = nil
	end
end

local actions = {}

function actions.operate(player, site)
	local root = body(player)
	local operator = site.model:GetAttribute("Operator")
	if operator == player.UserId then
		leave(site)
	elseif root and operator == 0 and (site.controls.Position - root.Position).Magnitude <= SteelCatalog.CONTROLS + 3 then
		local humanoid = (player.Character :: Model):FindFirstChildOfClass("Humanoid") :: Humanoid
		humanoid:UnequipTools()
		site.model:SetAttribute("Operator", player.UserId)
		site.moved = os.clock()
		site.died = humanoid.Died:Connect(function()
			leave(site)
		end)
	elseif operator ~= 0 then
		return "Someone else is driving it"
	end
	return
end

function actions.move(player, site, turn, out, hook)
	if site.model:GetAttribute("Operator") ~= player.UserId then
		return
	end
	for _, number in { turn, out, hook } do
		if typeof(number) ~= "number" or number ~= number or math.abs(number) > 1e6 then
			return
		end
	end
	-- The player's own screen drives it; this only makes sure it isn't faster than it can be.
	local now = os.clock()
	local time = math.min(now - site.moved, 0.5) * 1.3 + 0.05
	site.moved = now
	local function toward(name: string, goal: number, speed: number, low: number, high: number)
		goal = math.clamp(goal, low, high)
		site[name] += math.clamp(goal - site[name], -speed * time, speed * time)
		site.model:SetAttribute(name, site[name])
	end
	toward("Turn", turn, SteelCatalog.TURN_SPEED, -1e6, 1e6)
	toward("Out", out, SteelCatalog.OUT_SPEED, SteelCatalog.OUT_MIN, SteelCatalog.OUT_MAX)
	toward("Hook", hook, SteelCatalog.HOOK_SPEED, SteelCatalog.HOOK_MIN, SteelCatalog.HOOK_MAX)
	return
end

-- Picks up the piece under the hook, or sets down the one that's hanging.
function actions.hook(player, site)
	if site.model:GetAttribute("Operator") ~= player.UserId then
		return
	end
	local load = site.pieces[site.model:GetAttribute("Load")]
	if not load then
		local at, best, near = hookAt(site), nil, SteelCatalog.GRAB
		for _, piece in site.pieces do
			if piece.model:GetAttribute("State") == "Yard" then
				local offset = piece.model:GetAttribute("Place").Position - at
				local distance = (offset * Vector3.new(1, 0.6, 1)).Magnitude
				if distance < near then
					best, near = piece, distance
				end
			end
		end
		if not best then
			return "Lower the hook onto a piece of steel"
		elseif best.stage ~= site.stage then
			return "Put up the columns first"
		end
		best.model:SetAttribute("State", "Hanging")
		site.model:SetAttribute("Load", best.name)
		move(best, hangs(site, best), false)
		fx:FireAllClients("hook", best.model)
		return
	end
	local spots, at = {}, hangs(site, load).Position
	for _, spot in site.spots:GetChildren() do
		if spot:GetAttribute("Kind") == load.kind then
			table.insert(spots, spot)
		end
	end
	for _, spot in spots do
		local offset = at - spot:GetAttribute("Place").Position
		if (offset * Vector3.new(1, 0, 1)).Magnitude <= SteelCatalog.LAND and offset.Y > -0.6 and offset.Y <= SteelCatalog.LAND_HIGH then
			-- The two columns are the same, so either one fits either spot.
			local other = site.pieces[spot.Name]
			if other ~= load then
				other.at, load.at = load.at, other.at
				other.name, load.name = load.name, other.name
				other.model.Name, load.model.Name = other.name, load.name
				site.pieces[other.name], site.pieces[load.name] = other, load
			end
			spot:Destroy()
			local off = math.random(9, 15) * (if math.random() < 0.5 then -1 else 1)
			load.model:SetAttribute("Off", off)
			move(load, load.at * CFrame.Angles(0, math.rad(off), 0), true)
			load.model:SetAttribute("State", "Loose")
			site.model:SetAttribute("Load", "")
			fx:FireAllClients("land", load.model)
			return
		end
	end
	return "Line it up with a blue outline first"
end

function actions.lined(player, site, model)
	local root = body(player)
	local piece = if typeof(model) == "Instance" then site.pieces[model.Name] else nil
	if not root or not piece or piece.model:GetAttribute("State") ~= "Loose" or not SteelCatalog.near(root.Position, piece.at.Position, Vector3.new(SPAN / 2, 0, 0)) then
		return
	end
	move(piece, piece.at, true)
	piece.model:SetAttribute("State", "Bolts")
	local _, bolts = shape(piece.kind)
	piece.left = #bolts
	for _, at in bolts do
		local down = piece.kind == "Column"
		local bolt = part("Bolt", Vector3.new(0.35, 0.7, 0.7), piece.at * CFrame.new(at + Vector3.yAxis * (if down then 0.35 else 0.35)) * CFrame.Angles(0, 0, math.rad(90)), C.bolt, piece.model)
		bolt.Shape = Enum.PartType.Cylinder
		bolt.CanCollide = false
		bolt:SetAttribute("Offset", CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90)))
		bolt:SetAttribute("Open", true)
	end
	fx:FireAllClients("lined", piece.model)
	return
end

function actions.bolt(player, site, bolt, good)
	local root = body(player)
	local now = os.clock()
	if not root or typeof(bolt) ~= "Instance" or not bolt:IsDescendantOf(site.model) or not bolt:GetAttribute("Open") or now < (lastBolt[player] or 0) then
		return
	end
	if not SteelCatalog.near(root.Position, (bolt :: any).Position) then
		return "Move closer"
	end
	lastBolt[player] = now + SteelCatalog.TIGHTEN * SteelCatalog.GREEN_FROM * 0.8
	local piece = site.pieces[(bolt.Parent :: any).Name]
	fx:FireAllClients("bolt", bolt, good == true)
	if good ~= true then
		return
	end
	bolt:SetAttribute("Open", nil);
	(bolt :: any).Color = C.yellow;
	(bolt :: any).CFrame = piece.at * bolt:GetAttribute("Offset")
	piece.left -= 1
	if piece.left == 0 then
		piece.model:SetAttribute("State", "Done")
		fx:FireAllClients("tight", piece.model)
		openSpots(site)
	end
	return
end

work.OnServerEvent:Connect(function(player: Player, action: any, model: any, ...)
	local site = if typeof(model) == "Instance" then sites[model] else nil
	if site and actions[action] then
		local message = actions[action](player, site, ...)
		if message then
			work:FireClient(player, message)
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	lastBolt[player] = nil
	for _, site in sites do
		if site.model:GetAttribute("Operator") == player.UserId then
			leave(site)
		end
	end
end)

-- `ground` is the middle of the frame, on the ground. The crane stands to its left.
function SteelFrame.new(parent: Instance, ground: CFrame): Model
	local model = Instance.new("Model")
	model.Name = "SteelSite"
	local site: any = { model = model, place = ground * CFrame.new(0, 0.4, 0), base = ground * CFrame.new(-17, 0, 9), pieces = {}, Turn = 45, Out = 14, Hook = 16, moved = 0, stage = 1 }
	for key, name in { crane = "Crane", spots = "Spots", steel = "Pieces" } do
		local folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = model
		site[key] = folder
	end
	model:SetAttribute("Center", site.place.Position)
	model:SetAttribute("Base", site.base)
	model:SetAttribute("Operator", 0)
	model:SetAttribute("Load", "")
	for _, name in { "Turn", "Out", "Hook" } do
		model:SetAttribute(name, site[name])
	end
	for _, x in { -SPAN / 2, SPAN / 2 } do
		part("Pad", Vector3.new(4.4, 0.4, 4.4), ground * CFrame.new(x, 0.2, 0), C.concrete, model).Material = Enum.Material.Concrete
	end
	buildCrane(site)
	-- The controls, facing the frame.
	site.controls = part("Controls", Vector3.new(2, 2.6, 1.2), site.base * CFrame.new(5, 1.3, -3), C.dark, model)
	part("Panel", Vector3.new(1.7, 0.2, 1.1), site.base * CFrame.new(5, 2.7, -3) * CFrame.Angles(math.rad(15), 0, 0), C.yellow, model)
	-- The steel lies behind the frame, on two blocks.
	for i, plan in PIECES do
		local steel = Instance.new("Model")
		steel.Name = plan.name
		steel:SetAttribute("State", "Yard")
		steel:SetAttribute("Kind", plan.kind)
		local looks = shape(plan.kind)
		for _, look in looks do
			part("Steel", look[1], CFrame.identity, C.steel, steel):SetAttribute("Offset", look[2])
		end
		steel.Parent = site.steel
		local piece = { name = plan.name, kind = plan.kind, stage = plan.stage, at = site.place * plan.at, model = steel, left = 0 }
		site.pieces[plan.name] = piece
		local lying = if plan.kind == "Column" then CFrame.Angles(0, 0, math.rad(90)) else CFrame.identity
		move(piece, ground * CFrame.new(0, 1.8, 10 + i * 4) * lying, true)
	end
	for _, x in { -3, 3 } do
		part("Block", Vector3.new(0.8, 0.4, 13), ground * CFrame.new(x, 0.2, 18), Color3.fromRGB(214, 180, 128), model)
	end
	sites[model] = site
	openSpots(site)
	CollectionService:AddTag(model, SteelCatalog.TAG)
	model.Destroying:Once(function()
		leave(site)
		sites[model] = nil
	end)
	model.Parent = parent
	return model
end

return SteelFrame
