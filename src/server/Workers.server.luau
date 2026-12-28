-- The people you hire at your hiring office. Who they are and what they cost is in
-- shared/HiringCatalog; the manager behind the counter is in server/Shop; the menu is client/HiringUI.
--
--   * You pay to hire someone, and then every minute they work. The first minute is in the price.
--   * If you can't pay, they stop and wait. They start again by themselves once you can.
--   * They only work while your office is standing, and cost nothing when it isn't or when you're away.
--   * CityState.workers holds everyone's workers. Cities saves it.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildingCatalog = require(ReplicatedStorage.Shared.BuildingCatalog)
local HiringCatalog = require(ReplicatedStorage.Shared.HiringCatalog)
local PlotGrid = require(ReplicatedStorage.Shared.PlotGrid)
local ResourceCatalog = require(ReplicatedStorage.Shared.ResourceCatalog)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local UIStyle = require(ReplicatedStorage.Shared.UIStyle)
local Blast = require(script.Parent.Blast)
local CityState = require(script.Parent.CityState)
local Construction = require(script.Parent.Construction)
local WorkerNPC = require(script.Parent.WorkerNPC)

local remotes = ReplicatedStorage:WaitForChild("Remotes")
-- "look", "hire" slot job, "pass" slot job, "fire" number, "area" number { x, z, size } (or a building, or "stop"). Returns what the menu should show, and a message.
local action = Instance.new("RemoteFunction")
action.Name = "HiringAction"
action.Parent = remotes

local REACH = 22 -- how close to the office you have to be
local TICK = 0.5
local COLLECT_TIME = 0.7 -- seconds at each mailbox
local FASTEST = 0.43 -- a swing takes this long to play
local IMPACT = 0.22 -- seconds into a swing the hammer lands (client/ToolSwing)
local ARM = 8 -- studs a builder reaches without walking on
local WRECK_ARM, WRECK_HIGH = 7, 8 -- studs a wrecker reaches without walking on, and how high up
local GRAB_TIME = 0.25 -- seconds to pick up what fell
local ROLL = 24 -- studs outside the area where its logs can end up
-- Where workers wait: beside the office, out of the way of the door. X is from its side and Z from
-- its middle; a negative X is the other side.
local WAIT_SPOTS = { Vector3.new(3.4, 0, -5), Vector3.new(-3.4, 0, -5), Vector3.new(3.4, 0, 0), Vector3.new(-3.4, 0, 0), Vector3.new(3.4, 0, 5) }

local rng = Random.new()
local offices: { [Player]: BasePart } = {} -- the spot at the counter
local offers: { [Player]: { [string]: { any } } } = {} -- by job
local targets: { [any]: Model } = {} -- wrecker -> the building to tear down. Not saved: you pick again next time.
local bodies: { [any]: any } = {} -- worker -> its WorkerNPC and what it's doing
local offersFor: { [Player]: number } = {} -- which level of office the offers were made for
local lastAction: { [Player]: number } = {}

local function notify(player: Player, text: string)
	local notice = remotes:FindFirstChild("Notice") :: RemoteEvent?
	if notice then
		notice:FireClient(player, text)
	end
end

local function cashOf(player: Player): IntValue?
	local stats = player:FindFirstChild("leaderstats")
	return stats and stats:FindFirstChild("Cash") :: IntValue?
end

local function workersOf(player: Player): { any }
	CityState.workers[player] = CityState.workers[player] or {}
	return CityState.workers[player]
end

local function plotOf(office: BasePart): Model?
	return office.Parent and office.Parent.Parent :: Model?
end

local function levelOf(office: BasePart): number
	return office:GetAttribute("Level") or 1
end

local function slotsOf(office: BasePart): number
	return HiringCatalog.SLOTS[levelOf(office)]
end

------------------------------------------------------------------------------------------
-- The jobs. Each is called over and over while the worker is paid; it does one thing and returns.
------------------------------------------------------------------------------------------

-- The mailboxes a rent collector looks after: the ones closest to the office that the collectors
-- hired before them don't have already.
local function roundOf(player: Player, office: BasePart, worker): { any }
	local plot = plotOf(office)
	local boxes = if plot and CityState.mailboxes then CityState.mailboxes(player, plot) else {}
	table.sort(boxes, function(a, b)
		return (a.spot.Position - office.Position).Magnitude < (b.spot.Position - office.Position).Magnitude
	end)
	local first = 1
	for number, other in workersOf(player) do
		if other == worker or number > slotsOf(office) then
			break
		elseif other.job == worker.job then
			first += HiringCatalog.tierById[other.tier].boxes
		end
	end
	local mine = {}
	for i = first, math.min(first + HiringCatalog.tierById[worker.tier].boxes - 1, #boxes) do
		table.insert(mine, boxes[i])
	end
	return mine
end

-- Rests at the office, or where they are if that's too far to walk (`here`). Lower tiers do that after every `often` times `tier.breakEvery` things done.
local function onBreak(worker, at, often: number, keepGoing: () -> boolean, here: boolean?): boolean
	local tier = HiringCatalog.tierById[worker.tier]
	if not tier.breakEvery or at.done < tier.breakEvery * often then
		return false
	end
	at.doing = "Going on a break"
	if here or at.npc.near(at.home) or at.npc.goTo(at.home, keepGoing) then
		at.doing = "On a break"
		local back = os.clock() + tier.breakTime
		while keepGoing() and os.clock() < back do
			task.wait(0.25)
		end
		at.done = 0
	end
	return true
end

-- Seconds between their hits. Someone quick for their tier also swings quicker.
local function swingTime(worker): number
	local tier = HiringCatalog.tierById[worker.tier]
	return math.max(tier.swing * tier.speed / worker.speed, FASTEST)
end

local jobs = {}

function jobs.RentCollector(player: Player, office: BasePart, worker, at, keepGoing: () -> boolean)
	if onBreak(worker, at, 1, keepGoing) then
		return
	end
	-- The fullest one first, and the closest of those.
	local best, bestScore
	for _, box in roundOf(player, office, worker) do
		if box.mail > 0 then
			local score = box.payments * 1000 - (box.spot.Position - at.npc.position()).Magnitude
			if not best or score > bestScore then
				best, bestScore = box, score
			end
		end
	end
	if not best then
		at.doing = "Waiting for rent"
		if not at.npc.near(at.home) then
			at.npc.goTo(at.home, keepGoing)
		end
		task.wait(1)
		return
	end
	at.doing = "Collecting rent"
	-- In front of the mailbox, looking at it.
	if at.npc.goTo(best.spot * CFrame.new(0, 0, -3) * CFrame.Angles(0, math.pi, 0), keepGoing) then
		task.wait(COLLECT_TIME)
		if keepGoing() then
			local amount = (CityState.collectRent :: any)(best.model)
			worker.collected = (worker.collected or 0) + amount
			at.done += 1
		end
	end
end

-- Next to a building that's going up, as close as you can get to `target` and out of the way of the
-- crate and the table.
local function besideSite(plot: Model, model: Model, target: Vector3, from: Vector3): CFrame
	local middle, size = WorkerNPC.footprint(plot, model)
	local half = size / 2
	local at = middle:PointToObjectSpace(target)
	local x, z = math.clamp(at.X, -half.X + 1, half.X - 1), math.clamp(at.Z, -half.Z + 1, half.Z - 1)
	local out = 3 -- clear of the tape (see WorkerNPC.markBuildings)
	local params = OverlapParams.new()
	params.FilterDescendantsInstances = { plot:FindFirstChild("Ground") :: Instance, plot:FindFirstChild("Workers") :: Instance }
	local best, bestScore
	for _, spot in { Vector3.new(x, 0, -half.Z - out), Vector3.new(x, 0, half.Z + out), Vector3.new(-half.X - out, 0, z), Vector3.new(half.X + out, 0, z) } do
		local point = middle:PointToWorldSpace(spot)
		-- Close to the work first, then close to where the builder is now.
		local score = (spot - Vector3.new(at.X, 0, at.Z)).Magnitude + (point - from).Magnitude * 0.05
		for _, part in workspace:GetPartBoundsInBox(CFrame.new(point) * CFrame.new(0, 3, 0), Vector3.new(2.2, 4.5, 2.2), params) do
			if part.CanCollide and not part:FindFirstAncestorWhichIsA("Tool") and part.CollisionGroup ~= "Characters" then
				score += 50
				break
			end
		end
		if not best or score < bestScore then
			best, bestScore = point, score
		end
	end
	local toward = Vector3.new(target.X, best.Y, target.Z)
	return if (toward - best).Magnitude > 0.1 then CFrame.lookAt(best, toward) else CFrame.new(best)
end

-- The corners to walk past to get from one side of a site to another, or nil if you aren't next to it.
-- The shorter way round, unless the crate or something else is in the way.
local function aroundSite(plot: Model, model: Model, from: Vector3, to: Vector3): { Vector3 }?
	local middle, size = WorkerNPC.footprint(plot, model)
	local half = size / 2 + Vector3.new(3, 0, 3)
	local a, b = middle:PointToObjectSpace(from), middle:PointToObjectSpace(to)
	if math.max(math.abs(a.X) - half.X, math.abs(a.Z) - half.Z) > 4 or (math.abs(a.X) < half.X - 2 and math.abs(a.Z) < half.Z - 2) then
		return nil
	end
	local corners = { Vector3.new(-half.X, 0, -half.Z), Vector3.new(half.X, 0, -half.Z), Vector3.new(half.X, 0, half.Z), Vector3.new(-half.X, 0, half.Z) }
	-- Which side a point is on: 1 is from corner 1 to 2, and so on.
	local function sideOf(p: Vector3): number
		local gaps = { math.abs(p.Z + half.Z), math.abs(p.X - half.X), math.abs(p.Z - half.Z), math.abs(p.X + half.X) }
		local side = 1
		for i = 2, 4 do
			side = if gaps[i] < gaps[side] then i else side
		end
		return side
	end
	local start, finish = sideOf(a), sideOf(b)
	local params = OverlapParams.new()
	params.FilterDescendantsInstances = { plot:FindFirstChild("Ground") :: Instance, plot:FindFirstChild("Workers") :: Instance }
	local best, bestCost
	for _, way in if start == finish then { 0 } else { 1, -1 } do
		local points, side = {}, start
		while way ~= 0 and side ~= finish do
			table.insert(points, corners[if way == 1 then side % 4 + 1 else side])
			side = (side - 1 + way) % 4 + 1
		end
		table.insert(points, Vector3.new(b.X, 0, b.Z))
		local cost, last = 0, Vector3.new(a.X, 0, a.Z)
		for i, point in points do
			local step = point - last
			cost += step.Magnitude
			if step.Magnitude > 0.5 then
				local box = middle * CFrame.lookAt((last + point) / 2 + Vector3.yAxis * 3, point + Vector3.yAxis * 3)
				for _, part in workspace:GetPartBoundsInBox(box, Vector3.new(1.8, 3, step.Magnitude), params) do
					if part.CanCollide and part.CollisionGroup ~= "Characters" then
						cost += 500
						break
					end
				end
			end
			last = point
			points[i] = middle:PointToWorldSpace(point)
		end
		if not best or cost < bestCost then
			best, bestCost = points, cost
		end
	end
	return if bestCost < 500 then best else nil
end

-- Hammers whatever you've put in place, wherever you're building.
function jobs.Builder(player: Player, office: BasePart, worker, at, keepGoing: () -> boolean)
	local npc, tier = at.npc, HiringCatalog.tierById[worker.tier]
	local plot = plotOf(office)
	if not plot then
		return
	end
	if at.done >= (tier.breakEvery or math.huge) * HiringCatalog.HITS_PER_BREAK then
		npc.hold(nil)
	end
	if onBreak(worker, at, HiringCatalog.HITS_PER_BREAK, keepGoing) then
		return
	end
	local here = npc.position()
	-- The closest piece that only needs hammering.
	at.target = nil
	-- Builders spread out: a piece next to where another one is hammering counts as further away.
	local taken = {}
	for _, other in bodies do
		if other ~= at and other.player == player and other.target then
			table.insert(taken, other.target)
		end
	end
	local best, bestPart, bestAway, bestScore
	for _, job in Construction.loose(player) do
		if job.model:IsDescendantOf(plot) then
			for _, part in job.parts do
				local away = (Blast.nearest(part, here) - here) * Vector3.new(1, 0.3, 1)
				local score = away.Magnitude
				for _, spot in taken do
					score += if (part.Position - spot).Magnitude < 5 then 25 else 0
				end
				if not best or score < bestScore then
					best, bestPart, bestAway, bestScore = job, part, away.Magnitude, score
				end
			end
		end
	end
	if not best then
		npc.hold(nil)
		local site
		for _, model in Construction.open(player) do
			site = site or (model:IsDescendantOf(plot) and model)
		end
		at.doing = if site then "Waiting for you to place pieces" else "Nothing to build right now"
		if site then
			local middle, size = WorkerNPC.footprint(plot, site)
			if (middle.Position - here).Magnitude > size.Magnitude / 2 + 8 then
				npc.goTo(besideSite(plot, site, here, here), keepGoing)
			end
		elseif not npc.near(at.home) then
			npc.goTo(at.home, keepGoing)
		end
		task.wait(0.5)
		return
	end
	at.doing = "Hammering"
	at.target = bestPart.Position
	local entry = ToolCatalog.lineById.Build.entries[tier.tool]
	npc.hold(entry.id)
	local function wanted(): boolean
		return keepGoing() and best.needed()
	end
	if bestAway > ARM then
		local spot = besideSite(plot, best.model, bestPart.Position, here)
		local points = aroundSite(plot, best.model, here, spot.Position)
		if not (points and npc.walk(points, wanted)) and not (wanted() and npc.goTo(spot, wanted)) then
			return
		end
	end
	-- A quick worker also hammers quicker.
	local pause = swingTime(worker)
	npc.face(bestPart.Position)
	while keepGoing() and best.needed() do
		npc.swing()
		task.wait(IMPACT)
		if not best.needed() then
			break -- you beat them to it
		end
		best.hit(entry, npc.body, bestPart)
		at.done += 1
		if not best.needed() then
			worker.fastened = (worker.fastened or 0) + 1
		end
		task.wait(pause - IMPACT)
	end
end

-- Inside the area the player picked for this worker? `more` studs outside it still counts.
local function inArea(plot: Model, area, point: Vector3, more: number): boolean
	local at = PlotGrid.corner(plot:FindFirstChild("Ground") :: BasePart):PointToObjectSpace(point)
	local x, z, size = area.x * PlotGrid.CELL, area.z * PlotGrid.CELL, area.size * PlotGrid.CELL
	return at.X >= x - more and at.X <= x + size + more and at.Z >= z - more and at.Z <= z + size + more
end

-- The area they're set to, if it's on this plot: one from the test plot means nothing on your own.
local function areaOf(plot: Model?, worker): any?
	local area = worker.area
	return if plot and area and (area.test == true) == (plot.Name == "TestPlot") then area else nil
end

-- Everything in the area that this kind of worker's tools are for.
local function leftIn(plot: Model, worker): { Model }
	local list = {}
	local kinds = ToolCatalog.lineById[HiringCatalog.JOBS[worker.job].line].gathers
	local area = areaOf(plot, worker)
	for _, model in if area then plot.Resources:GetChildren() else {} do
		if kinds[model:GetAttribute("Kind") or ""] and not model:GetAttribute("Broken") and inArea(plot, area, model:GetPivot().Position, 0) then
			table.insert(list, model)
		end
	end
	return list
end

-- Where to stand next to a tree or rock: the closest side that's free.
local function besideTarget(plot: Model, target: Model, here: Vector3): CFrame
	local base = target:GetPivot().Position
	local trunk, whole = target.PrimaryPart, target:GetExtentsSize()
	-- A tree is much wider at the top, so only its trunk counts.
	local width = if target:GetAttribute("Kind") ~= "Tree" then math.max(whole.X, whole.Z) elseif trunk then trunk.Size.X else 2
	local out = width / 2 + 2.2
	local params = OverlapParams.new()
	params.FilterDescendantsInstances = { plot:FindFirstChild("Ground") :: Instance, plot:FindFirstChild("Workers") :: Instance, plot:FindFirstChild("Drops") :: Instance }
	local best, bestScore
	for i = 0, 11 do
		local angle = i * math.pi / 6
		local point = base + Vector3.new(math.cos(angle), 0, math.sin(angle)) * out
		local score = (point - here).Magnitude
		for _, part in workspace:GetPartBoundsInBox(CFrame.new(point + Vector3.yAxis * 3), Vector3.new(2, 4, 2), params) do
			if part.CanCollide and part.CollisionGroup ~= "Characters" then
				score += 1000
				break
			end
		end
		if not best or score < bestScore then
			best, bestScore = point, score
		end
	end
	return CFrame.lookAt(best, Vector3.new(base.X, best.Y, base.Z))
end

-- Lumberjacks and miners: clears the area you picked, and picks up what falls out.
local function gather(player: Player, office: BasePart, worker, at, keepGoing: () -> boolean)
	local npc, tier = at.npc, HiringCatalog.tierById[worker.tier]
	local plot, harvest = plotOf(office), CityState.harvest
	if not plot or not harvest then
		return
	end
	local job = HiringCatalog.JOBS[worker.job]
	local words, line = job.area, ToolCatalog.lineById[job.line]
	local materials = {}
	for kind in line.gathers do
		materials[ResourceCatalog.kinds[kind].material] = true
	end
	local area = areaOf(plot, worker)
	local function wanted(): boolean
		return keepGoing() and areaOf(plot, worker) == area
	end
	local here = npc.position()
	at.gathering, at.drop = nil, nil

	-- Drops first. Trees fall outward, so logs can end up a bit outside the area.
	local function mine(part: Instance): boolean
		return part:IsA("BasePart") and materials[part:GetAttribute("Material") or ""] and part:GetAttribute("OwnerUserId") == player.UserId
			and not part:GetAttribute("Taken") and inArea(plot, area, part.Position, ROLL)
	end
	local found, foundAway
	for _, part in if area then plot.Drops:GetChildren() else {} do
		if mine(part) then
			local away, free = (part.Position - here).Magnitude, true
			for _, other in bodies do
				free = free and (other == at or other.drop ~= part)
			end
			if free and (not found or away < foundAway) then
				found, foundAway = part, away
			end
		end
	end
	if found then
		at.doing = words.collect
		at.drop = found
		local function stillThere(): boolean
			return wanted() and found.Parent ~= nil and not found:GetAttribute("Taken")
		end
		if ((found.Position - here) * Vector3.new(1, 0, 1)).Magnitude > tier.grab then
			local y = PlotGrid.corner(plot:FindFirstChild("Ground") :: BasePart).Position.Y
			local spot = Vector3.new(found.Position.X, y, found.Position.Z)
			local back = (here - spot) * Vector3.new(1, 0, 1)
			local stand = spot + (if back.Magnitude > 0.1 then back.Unit else Vector3.zAxis) * (tier.grab - 2)
			if not npc.goTo(CFrame.lookAt(stand, spot), stillThere) then
				return
			end
		end
		npc.face(found.Position)
		task.wait(GRAB_TIME)
		-- Everything they can reach from here.
		local center = npc.position()
		for _, part in if wanted() then plot.Drops:GetChildren() else {} do
			if mine(part) and ((part.Position - center) * Vector3.new(1, 0, 1)).Magnitude <= tier.grab + 0.5 then
				harvest.pickUp(player, part, npc.body)
			end
		end
		return
	end
	if onBreak(worker, at, HiringCatalog.HITS_PER_BREAK, keepGoing, true) then
		return
	end

	-- The closest one nobody else is working on.
	local target, away
	local left = leftIn(plot, worker)
	for _, model in left do
		local far = (model:GetPivot().Position - here).Magnitude
		local free = true
		for _, other in bodies do
			free = free and (other == at or other.gathering ~= model)
		end
		if free and (not target or far < away) then
			target, away = model, far
		end
	end
	if not target then
		npc.hold(nil)
		if area and #left == 0 and not area.done then
			area.done = true
			notify(player, `{worker.name} cleared the area! Pick a new one at your office`)
		end
		at.doing = if not area then words.ask elseif area.done then "All done here!" else "Waiting for my turn"
		if not area and not npc.near(at.home) then
			npc.goTo(at.home, wanted)
		end
		task.wait(0.5)
		return
	end
	at.doing = words.work
	at.gathering = target
	area.done = nil
	local entry = line.entries[tier.tool]
	npc.hold(entry.id)
	local function standing(): boolean
		return wanted() and target.Parent ~= nil and not target:GetAttribute("Broken")
	end
	if not npc.goTo(besideTarget(plot, target, here), standing) then
		return
	end
	local pause = swingTime(worker)
	npc.face(target:GetPivot().Position)
	while standing() do
		npc.swing()
		task.wait(IMPACT)
		if not standing() then
			break -- you beat them to it
		end
		harvest.strike(player, plot, target, entry.power, npc.body) -- waits until a tree is down
		at.done += 1
		if target:GetAttribute("Broken") then
			worker.cut = (worker.cut or 0) + 1
			task.wait(0.6) -- until the pieces lie still
		else
			task.wait(pause - IMPACT)
		end
	end
end

jobs.Lumberjack, jobs.Miner = gather, gather

-- The building a wrecker is set to, if it's still standing on this plot.
local function targetOf(plot: Model?, worker): Model?
	local model = targets[worker]
	return if model and plot and model.Parent == plot:FindFirstChild("Buildings") then model else nil
end

-- Tears down the building you picked. It falls the same way as when you do it (server/Demolition).
function jobs.WreckingCrew(player: Player, office: BasePart, worker, at, keepGoing: () -> boolean)
	local npc, tier = at.npc, HiringCatalog.tierById[worker.tier]
	local plot, wreck = plotOf(office), CityState.wreck
	if not plot or not wreck then
		return
	end
	local model = targetOf(plot, worker)
	if at.wrecking and at.wrecking ~= model then
		if not at.wrecking.Parent then
			worker.cut = (worker.cut or 0) + 1
			if targets[worker] == at.wrecking then
				targets[worker] = nil
			end
		end
		at.wrecking = nil
	end
	if not model then
		npc.hold(nil)
		at.target = nil
		at.doing = HiringCatalog.JOBS[worker.job].area.ask
		if not npc.near(at.home) then
			npc.goTo(at.home, function()
				return keepGoing() and not targetOf(plot, worker)
			end)
		end
		task.wait(0.5)
		return
	end
	if onBreak(worker, at, HiringCatalog.HITS_PER_BREAK, keepGoing, true) then
		return
	end
	at.doing = `Tearing it down: {math.floor((model:GetAttribute("Demolished") or 0) * 100)}%`
	local entry = ToolCatalog.lineById.Destroy.entries[tier.tool]
	local force = table.clone(entry) -- it's their job, so they hit harder than you
	force.demolish *= tier.wreck
	force.pry *= tier.wreck
	local here = npc.position()
	local ground = PlotGrid.corner(plot:FindFirstChild("Ground") :: BasePart).Position.Y

	-- The closest board they can reach from the ground. Posts and walls go first: they hold up the rest.
	local taken = {}
	for _, other in bodies do
		if other ~= at and other.target then
			table.insert(taken, other.target)
		end
	end
	local best, bestScore
	for _, piece in wreck.boards(player, model) do
		local near = Blast.nearest(piece.part, here)
		local score = ((near - here) * Vector3.new(1, 0, 1)).Magnitude + math.max(near.Y - ground - WRECK_HIGH, 0) * 50
		score += if piece.skin and entry.style ~= "Pry" then 4 else 0
		for _, spot in taken do
			score += if (near - spot).Magnitude < 5 then 12 else 0
		end
		if not best or score < bestScore then
			best, bestScore = piece.part, score
		end
	end
	if not best then
		task.wait(0.5) -- the last of it is coming down
		return
	end
	local function wanted(): boolean
		return keepGoing() and targetOf(plot, worker) == model and best:IsDescendantOf(model)
	end
	npc.hold(entry.id)
	local function gap(from: Vector3): number
		return ((Blast.nearest(best, from) - from) * Vector3.new(1, 0, 1)).Magnitude
	end
	if gap(here) > WRECK_ARM then
		local spot = besideSite(plot, model, Blast.nearest(best, here), here)
		if gap(spot.Position) > WRECK_ARM then
			-- Too deep inside to reach from the edge: they walk in.
			local near = Blast.nearest(best, spot.Position)
			local point = Vector3.new(near.X, spot.Position.Y, near.Z)
			point += (spot.Position - point).Unit * (WRECK_ARM - 3)
			spot = CFrame.lookAt(point, Vector3.new(near.X, point.Y, near.Z))
		end
		local points = aroundSite(plot, model, here, spot.Position)
		if not (points and npc.walk(points, wanted)) and not (wanted() and npc.goTo(spot, wanted)) then
			return
		end
	end
	at.target = Blast.nearest(best, npc.position())
	at.wrecking = model
	local pause = math.max(swingTime(worker), ToolCatalog.cooldown(entry, 0))
	npc.face(at.target)
	while wanted() do
		npc.swing(entry.style)
		task.wait(IMPACT)
		if not wanted() then
			break
		end
		wreck.hit(player, model, best, force, npc.body)
		at.done += 1
		at.doing = `Tearing it down: {math.floor((model:GetAttribute("Demolished") or 0) * 100)}%`
		task.wait(pause - IMPACT)
	end
end

-- What the menu shows about each: { name, value, and whether it's good news }.
local facts = {}

function facts.RentCollector(player: Player, office: BasePart, worker)
	local plot = plotOf(office)
	local round = #roundOf(player, office, worker)
	local homes = if plot and CityState.mailboxes then #CityState.mailboxes(player, plot) else 0
	return {
		-- Says so when they can't get to all of them.
		{ "Mailboxes", if round == 0 and homes > 0 then "The others have them all" elseif homes > round then `{round} of your {homes}` else tostring(round) },
		{ "Collected so far", UIStyle.formatMoney(worker.collected or 0), true },
	}
end

function facts.Builder(_: Player, _: BasePart, worker)
	return {
		{ "Works with", ToolCatalog.lineById.Build.entries[HiringCatalog.tierById[worker.tier].tool].name },
		{ "Finished so far", tostring(worker.fastened or 0), true },
	}
end

local function gatherFacts(_: Player, office: BasePart, worker)
	local plot, words = plotOf(office), HiringCatalog.JOBS[worker.job].area
	return {
		{ words.left, if plot and areaOf(plot, worker) then tostring(#leftIn(plot, worker)) else "No area yet" },
		{ words.done, tostring(worker.cut or 0), true },
	}
end
facts.Lumberjack, facts.Miner = gatherFacts, gatherFacts

function facts.WreckingCrew(_: Player, office: BasePart, worker)
	local model = targetOf(plotOf(office), worker)
	local entry = model and BuildingCatalog.byId[model:GetAttribute("BuildingId")]
	return {
		{ "Tearing down", if entry then entry.name elseif model then "Building" else "Nothing yet" },
		{ "Torn down so far", tostring(worker.cut or 0), true },
	}
end

------------------------------------------------------------------------------------------
-- Turning up for work, and going home
------------------------------------------------------------------------------------------

local function waitSpot(office: BasePart, number: number): CFrame
	local plot = plotOf(office) :: Model
	local ground = plot:FindFirstChild("Ground") :: BasePart
	local top = ground.Position.Y + ground.Size.Y / 2
	local middle, half = office:GetAttribute("Office") :: CFrame, office:GetAttribute("Half") :: Vector3
	local params = OverlapParams.new()
	params.FilterDescendantsInstances = { ground, office.Parent }
	local first
	for i = 1, #WAIT_SPOTS do
		local from = WAIT_SPOTS[(i + number - 2) % #WAIT_SPOTS + 1]
		local spot = middle * CFrame.new(from.X + math.sign(from.X) * half.X, 0, from.Z)
		spot = CFrame.new(spot.X, top, spot.Z) * middle.Rotation
		first = first or spot
		local free = true
		for _, part in workspace:GetPartBoundsInBox(spot * CFrame.new(0, 3.2, 0), Vector3.new(3, 5, 3), params) do
			free = free and not part.CanCollide
		end
		for _, other in bodies do
			free = free and (other.home.Position - spot.Position).Magnitude > 2
		end
		if free then
			return spot
		end
	end
	return first
end

local function start(player: Player, office: BasePart, worker, number: number)
	local plot = plotOf(office) :: Model
	local folder = plot:FindFirstChild("Workers")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Workers"
		folder.Parent = plot
		WorkerNPC.markBuildings(plot, folder)
	end
	local home = waitSpot(office, number)
	local at: any = { player = player, office = office, home = home, doing = "Getting ready", done = 0 }
	bodies[worker] = at
	task.spawn(function()
		local npc = WorkerNPC.new(worker, HiringCatalog.JOBS[worker.job].title, home, folder)
		at.npc = npc
		if bodies[worker] ~= at then
			npc.remove() -- fired, or the office went, while getting dressed
			return
		end
		local function keepGoing(): boolean
			return npc.alive and bodies[worker] == at and not at.unpaid
		end
		while bodies[worker] == at and npc.body.Parent do
			if at.unpaid then
				at.doing = "Waiting to be paid"
				npc.hold(nil)
				if not npc.near(home) then
					npc.goTo(home, function()
						return npc.alive and at.unpaid
					end)
				end
			else
				jobs[worker.job](player, office, worker, at, keepGoing)
			end
			task.wait(0.1)
		end
	end)
end

local function stop(worker, leaving: boolean)
	local at = bodies[worker]
	bodies[worker] = nil
	if at and at.npc then
		if leaving then
			at.npc.leave()
		else
			at.npc.remove()
		end
	end
end

local function openOffice(spot: Instance)
	local player = Players:GetPlayerByUserId(spot:GetAttribute("OwnerUserId") or 0)
	if player then
		offices[player] = spot :: BasePart
	end
end
CollectionService:GetInstanceAddedSignal("HiringSpot"):Connect(openOffice)
for _, spot in CollectionService:GetTagged("HiringSpot") do
	openOffice(spot)
end
CollectionService:GetInstanceRemovedSignal("HiringSpot"):Connect(function(spot)
	for player, office in offices do
		if office == spot then
			offices[player] = nil
			-- Another office of theirs takes over (only the test plot can give you two).
			for _, other in CollectionService:GetTagged("HiringSpot") do
				if other ~= spot then
					openOffice(other)
				end
			end
		end
	end
end)

------------------------------------------------------------------------------------------
-- The menu
------------------------------------------------------------------------------------------

-- Three people for every job.
local function refreshOffers(player: Player, level: number)
	-- A better office gets different people.
	local all = if offersFor[player] == level then offers[player] else nil
	local first = all == nil
	all = all or {}
	offers[player] = all
	offersFor[player] = level
	local now = workspace:GetServerTimeNow()
	for job in HiringCatalog.JOBS do
		if not HiringCatalog.isReady(job) then
			continue
		end
		local list, taken = all[job] or {}, {}
		all[job] = list
		for _, worker in workersOf(player) do
			taken[worker.name] = true
		end
		for _, offer in list do
			if offer.name then
				taken[offer.name] = true
			end
		end
		for i = 1, HiringCatalog.OFFERS do
			local offer = list[i]
			if not offer or (offer.readyAt and now >= offer.readyAt) then
				-- The first time there's always one of each, so you see what's on offer.
				local only = if first then HiringCatalog.FIRST[level][i] else nil
				local fresh = HiringCatalog.roll(level, job, taken, rng, only)
				if fresh then
					taken[fresh.name] = true
					list[i] = fresh
				end
			end
		end
	end
	return all
end

local function offerAt(player: Player, job: any, slot: any)
	local list = offers[player] and typeof(job) == "string" and offers[player][job]
	local offer = list and list[slot]
	return if offer and offer.name then offer else nil
end

local function view(player: Player, office: BasePart)
	local list = {}
	for i, worker in workersOf(player) do
		local at, target = bodies[worker], targetOf(plotOf(office), worker)
		local room = i <= slotsOf(office)
		list[i] = {
			name = worker.name, job = worker.job, tier = worker.tier, speed = worker.speed, pay = worker.pay,
			doing = if not room then "No room for them here" elseif at then at.doing else "Getting ready", facts = facts[worker.job](player, office, worker),
			left = math.max(worker.left or 0, 0), area = if target then { model = target } else areaOf(plotOf(office), worker),
		}
	end
	return { slots = slotsOf(office), workers = list, offers = refreshOffers(player, levelOf(office)) }
end

local actions = {}

function actions.look()
	return nil
end

function actions.hire(player: Player, slot: any, office: BasePart, job: any)
	local offer = offerAt(player, job, slot)
	if not offer then
		return "They're not available anymore"
	end
	local workers = workersOf(player)
	if #workers >= slotsOf(office) then
		return "Your office is full. Let someone go first"
	end
	local cash = cashOf(player)
	if not cash or cash.Value < offer.hire then
		return `You need {UIStyle.formatMoney(offer.hire - (if cash then cash.Value else 0))} more`
	end
	cash.Value -= offer.hire
	offers[player][job][slot] = { readyAt = workspace:GetServerTimeNow() + HiringCatalog.REFILL_TIME }
	table.insert(workers, {
		name = offer.name, job = offer.job, tier = offer.tier, speed = offer.speed, pay = offer.pay,
		collected = 0, left = HiringCatalog.PAY_TIME,
	})
	return `{offer.name} is hired! {HiringCatalog.JOBS[job].note}`
end

actions["pass"] = function(player: Player, slot: any, _: BasePart, job: any)
	if offerAt(player, job, slot) then
		offers[player][job][slot] = { readyAt = workspace:GetServerTimeNow() + HiringCatalog.REFILL_TIME }
	end
	return nil
end

function actions.fire(player: Player, number: any)
	local workers = workersOf(player)
	local worker = workers[number]
	if not worker then
		return nil
	end
	table.remove(workers, number)
	stop(worker, true)
	targets[worker] = nil
	return worker.name .. " doesn't work for you anymore"
end

-- Which building a wrecker tears down, or "stop".
local function pickBuilding(player: Player, worker, plot: Model, office: BasePart, model: any)
	if model == "stop" then
		targets[worker] = nil
		return worker.name .. " stopped"
	end
	if typeof(model) ~= "Instance" or not model:IsA("Model") or model.Parent ~= plot:FindFirstChild("Buildings") then
		return nil
	end
	if model:GetAttribute("OwnerUserId") ~= player.UserId or not model:GetAttribute("Finished") or not model:FindFirstChild("Pieces") then
		return "Pick a finished building"
	end
	local middle, size = WorkerNPC.footprint(plot, model)
	local at = middle:PointToObjectSpace(office.Position)
	if math.abs(at.X) < size.X / 2 and math.abs(at.Z) < size.Z / 2 then
		return "They won't tear down their own office!"
	end
	targets[worker] = model
	local entry = BuildingCatalog.byId[model:GetAttribute("BuildingId")]
	return `{worker.name} will tear down the {if entry then entry.name else "building"}!`
end

-- Where a lumberjack or miner works, in PlotGrid squares from the corner of the plot.
function actions.area(player: Player, number: any, office: BasePart, area: any)
	local worker, plot = workersOf(player)[number], plotOf(office)
	local words = worker and HiringCatalog.JOBS[worker.job].area
	if not plot or not words then
		return nil
	elseif words.building then
		return pickBuilding(player, worker, plot, office, area)
	elseif typeof(area) ~= "table" then
		return nil
	end
	local x, z, size = area.x, area.z, area.size
	if typeof(x) ~= "number" or typeof(z) ~= "number" or x % 1 ~= 0 or z % 1 ~= 0 or not table.find(HiringCatalog.AREAS, size) then
		return nil
	end
	if not PlotGrid.inside(plot:FindFirstChild("Ground") :: BasePart, x, z, size, size) then
		return nil
	end
	local new = { x = x, z = z, size = size, test = if plot.Name == "TestPlot" then true else nil }
	local counts = {}
	for _, model in leftIn(plot, { job = worker.job, area = new }) do
		local kind = model:GetAttribute("Kind")
		counts[kind] = (counts[kind] or 0) + 1
	end
	if not next(counts) then
		return `There are no {HiringCatalog.JOBS[worker.job].area.things} there`
	end
	worker.area = new
	return `{worker.name} will clear {HiringCatalog.countText(counts)}!`
end

action.OnServerInvoke = function(player: Player, what: any, number: any, job: any)
	local office = offices[player]
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	-- Only the test plot can give you two offices. Your workers move to the one you use.
	for _, spot in if root then CollectionService:GetTagged("HiringSpot") else {} do
		if spot:GetAttribute("OwnerUserId") == player.UserId and (not office or (spot.Position - root.Position).Magnitude < (office.Position - root.Position).Magnitude) then
			office = spot
			offices[player] = office
		end
	end
	local run = typeof(what) == "string" and actions[what]
	if not run or not office or not root or (root.Position - office.Position).Magnitude > REACH then
		return nil
	end
	if what ~= "look" then
		if typeof(number) ~= "number" then
			return nil
		end
		local now = os.clock()
		if now < (lastAction[player] or 0) then
			return view(player, office)
		end
		lastAction[player] = now + 0.15
	end
	local message = run(player, number, office, job)
	return view(player, office), message
end

------------------------------------------------------------------------------------------
-- Payday, and keeping everyone at the right office
------------------------------------------------------------------------------------------

Players.PlayerRemoving:Connect(function(player)
	for worker, at in table.clone(bodies) do
		if at.player == player then
			stop(worker, false)
		end
	end
	for _, worker in CityState.workers[player] or {} do
		targets[worker] = nil
	end
	offices[player], offers[player], offersFor[player], lastAction[player] = nil, nil, nil, nil
end)

local function payday(player: Player, worker, at, passed: number)
	worker.left = (worker.left or 0) - passed
	if worker.left > 0 then
		return
	end
	local cash = cashOf(player)
	if cash and cash.Value >= worker.pay then
		cash.Value -= worker.pay
		worker.left += HiringCatalog.PAY_TIME
		at.unpaid = false
	else
		worker.left = 0
		if not at.unpaid then
			at.unpaid = true
			notify(player, `{worker.name} stopped working. You can't pay ${worker.pay}!`)
		end
	end
end

while true do
	local passed = task.wait(TICK)
	local working = {}
	for _, player in Players:GetPlayers() do
		local office, wages = offices[player], 0
		for number, worker in CityState.workers[player] or {} do
			working[worker] = true
			local at = bodies[worker]
			if at and at.office ~= office then
				stop(worker, office == nil)
				at = nil
			end
			if at and office and number > slotsOf(office) then
				stop(worker, true) -- a smaller office
			elseif office and office.Parent and plotOf(office) and number <= slotsOf(office) then
				if not at then
					start(player, office, worker, number)
					at = bodies[worker]
				end
				payday(player, worker, at, passed)
				wages += if at.unpaid then 0 else worker.pay
			end
		end
		player:SetAttribute("Wages", wages) -- Tenants takes it off the income you see
	end
	-- Workers from a city that was reset or loaded again.
	for worker in table.clone(bodies) do
		if not working[worker] then
			stop(worker, false)
		end
	end
end
