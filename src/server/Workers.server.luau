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

local HiringCatalog = require(ReplicatedStorage.Shared.HiringCatalog)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local UIStyle = require(ReplicatedStorage.Shared.UIStyle)
local Blast = require(script.Parent.Blast)
local CityState = require(script.Parent.CityState)
local Construction = require(script.Parent.Construction)
local WorkerNPC = require(script.Parent.WorkerNPC)

local remotes = ReplicatedStorage:WaitForChild("Remotes")
-- "look", "hire" slot, "pass" slot, "fire" number. Returns what the menu should show, and a message.
local action = Instance.new("RemoteFunction")
action.Name = "HiringAction"
action.Parent = remotes

local REACH = 22 -- how close to the office you have to be
local TICK = 0.5
local COLLECT_TIME = 0.7 -- seconds at each mailbox
local HAMMER_TIME = 0.75 -- seconds between a builder's hits; yours take 0.4
local IMPACT = 0.22 -- seconds into a swing the hammer lands (client/ToolSwing)
local ARM = 8 -- studs a builder reaches without walking on
-- Where workers wait: beside the office, out of the way of the door. X is from its side and Z from
-- its middle; a negative X is the other side.
local WAIT_SPOTS = { Vector3.new(3.4, 0, -5), Vector3.new(-3.4, 0, -5), Vector3.new(3.4, 0, 0), Vector3.new(-3.4, 0, 0), Vector3.new(3.4, 0, 5) }

local rng = Random.new()
local offices: { [Player]: BasePart } = {} -- the spot at the counter
local offers: { [Player]: { any } } = {}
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

-- Rests at the office. Lower tiers do that after every `often` times `tier.breakEvery` things done.
local function onBreak(worker, at, often: number, keepGoing: () -> boolean): boolean
	local tier = HiringCatalog.tierById[worker.tier]
	if not tier.breakEvery or at.done < tier.breakEvery * often then
		return false
	end
	at.doing = "Going on a break"
	if at.npc.near(at.home) or at.npc.goTo(at.home, keepGoing) then
		at.doing = "On a break"
		local back = os.clock() + tier.breakTime
		while keepGoing() and os.clock() < back do
			task.wait(0.25)
		end
		at.done = 0
	end
	return true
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
	local pause = HAMMER_TIME * tier.speed / worker.speed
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

local function refreshOffers(player: Player, level: number)
	-- A better office gets different people.
	local list = if offersFor[player] == level then offers[player] else nil
	local first = list == nil
	list = list or {}
	offers[player] = list
	offersFor[player] = level
	local now, taken, looking = workspace:GetServerTimeNow(), {}, {}
	for _, worker in workersOf(player) do
		taken[worker.name] = true
	end
	for _, offer in list do
		if offer.name then
			taken[offer.name] = true
			looking[offer.job] = (looking[offer.job] or 0) + 1
		end
	end
	for i = 1, HiringCatalog.OFFERS do
		local offer = list[i]
		if not offer or (offer.readyAt and now >= offer.readyAt) then
			-- The first time there's always one of each, so you see what's on offer.
			local only = if first then HiringCatalog.FIRST[level][i] else nil
			local fresh = HiringCatalog.roll(level, taken, looking, rng, only)
			if fresh then
				taken[fresh.name] = true
				looking[fresh.job] = (looking[fresh.job] or 0) + 1
				list[i] = fresh
			end
		end
	end
	return list
end

local function view(player: Player, office: BasePart)
	local list = {}
	for i, worker in workersOf(player) do
		local at = bodies[worker]
		local room = i <= slotsOf(office)
		list[i] = {
			name = worker.name, job = worker.job, tier = worker.tier, speed = worker.speed, pay = worker.pay,
			doing = if not room then "No room for them here" elseif at then at.doing else "Getting ready", facts = facts[worker.job](player, office, worker),
			left = math.max(worker.left or 0, 0),
		}
	end
	return { slots = slotsOf(office), workers = list, offers = refreshOffers(player, levelOf(office)) }
end

local actions = {}

function actions.look()
	return nil
end

function actions.hire(player: Player, slot: any, office: BasePart)
	local offer = offers[player] and offers[player][slot]
	if not offer or not offer.name then
		return "They're not available anymore"
	end
	local workers = workersOf(player)
	if #workers >= slotsOf(office) then
		return "Your office is full. Let someone go first"
	end
	local cash = cashOf(player)
	if not cash or cash.Value < offer.hire then
		return `You need ${offer.hire - (if cash then cash.Value else 0)} more`
	end
	cash.Value -= offer.hire
	offers[player][slot] = { readyAt = workspace:GetServerTimeNow() + HiringCatalog.REFILL_TIME }
	table.insert(workers, {
		name = offer.name, job = offer.job, tier = offer.tier, speed = offer.speed, pay = offer.pay,
		collected = 0, left = HiringCatalog.PAY_TIME,
	})
	return offer.name .. " is hired!"
end

actions["pass"] = function(player: Player, slot: any)
	local offer = offers[player] and offers[player][slot]
	if offer and offer.name then
		offers[player][slot] = { readyAt = workspace:GetServerTimeNow() + HiringCatalog.REFILL_TIME }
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
	return worker.name .. " doesn't work for you anymore"
end

action.OnServerInvoke = function(player: Player, what: any, number: any)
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
	local message = run(player, number, office)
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
