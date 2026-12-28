-- Everyone you can hire at the hiring office, and what they cost.
--
--   JOBS   what a worker does. `hire` and `pay` multiply the tier's prices, so harder jobs cost more.
--          `ready` = false hides a job until server/Workers can do it. `note` shows when you hire one.
--          `line` is the kind of tool they use (ToolCatalog). `area`: you pick where they work, and
--          these are the words for it: what they clear, and what they say. With `building` = true
--          you pick one of your buildings instead.
--   TIERS  how good they are, worst first.
--     hire       dollars to hire them, once          pay    dollars a minute while they work
--     speed      walking speed (you walk at 16)      boxes  how many mailboxes a rent collector looks after
--     tool       which level of tool they work like you with
--     swing      seconds between their hits; yours take about 0.4
--     grab       a lumberjack or miner picks up everything within this many studs at once
--     wreck      how much harder a wrecker hits than you with the same tool
--     breakEvery, breakTime   rests this many seconds after this many mailboxes. A builder rests
--                after HITS_PER_BREAK times as many hits.
--     office     the level of hiring office they turn up at     chance   how often they do
-- Everyone rolls their own speed and price, a bit above or below their tier's.
-- What they wear is in NPCLooks, under the job's id.
local HiringCatalog = {}

HiringCatalog.OFFERS = 3 -- people to choose from, for every job
HiringCatalog.REFILL_TIME = 60 -- seconds before a passed person's place has someone new
HiringCatalog.PAY_TIME = 60 -- seconds between paydays
HiringCatalog.SLOTS = { 1, 3, 5 } -- how many workers you can have, by office level
-- Who's there the first time you look, so you see what's on offer. The third one is anybody.
HiringCatalog.FIRST = { { "Rookie", "Regular" }, { "Regular", "Pro" }, { "Pro", "Expert" } }
HiringCatalog.SPREAD = 0.15 -- how far speed and pay can be from the tier's
HiringCatalog.HIRE_SPREAD = 0.1
HiringCatalog.HITS_PER_BREAK = 12

HiringCatalog.JOBS = {
	RentCollector = {
		title = "rent collector", hire = 1, pay = 1, ready = true,
		note = "Rent goes straight into your cash.",
		names = { "Rosa", "Tyrell", "Mei", "Omar", "Janelle", "Pete", "Lupe", "Hana" },
	},
	Builder = {
		title = "builder", hire = 1.5, pay = 1.5, ready = true, line = "Build",
		note = "You place the pieces, they hammer them.",
		names = { "Diego", "Bea", "Marcus", "Ines", "Kofi", "Pam", "Ravi", "Tess" },
	},
	Lumberjack = {
		title = "lumberjack", hire = 1, pay = 1, ready = true, line = "Axe",
		area = { icon = "Axe", things = "trees", ask = "Which trees should I cut?", work = "Chopping", collect = "Picking up logs", left = "Trees left", done = "Cut so far" },
		note = "Now pick which trees to clear.",
		names = { "Jack", "Hazel", "Bjorn", "Willow", "Ash", "Olive", "Forrest", "Juniper" },
	},
	Miner = {
		title = "miner", hire = 1.25, pay = 1.25, ready = true, line = "Pickaxe",
		area = { icon = "Pickaxe", things = "rocks", ask = "Which rocks should I mine?", work = "Mining", collect = "Picking up pieces", left = "Rocks left", done = "Mined so far" },
		note = "Now pick which rocks to clear.",
		names = { "Rocky", "Opal", "Flint", "Jade", "Clay", "Pearl", "Dusty", "Gemma" },
	},
	WreckingCrew = {
		title = "wrecker", hire = 2, pay = 2, ready = true, line = "Destroy",
		area = { icon = "WreckingBall", things = "building", building = true, ask = "Which building should I tear down?" },
		note = "Now pick a building to tear down.",
		names = { "Bruno", "Rhonda", "Tank", "Maxine", "Boomer", "Stella", "Dozer", "Roxy" },
	},
} :: { [string]: any }

-- The buttons in the menu, top to bottom. A job that isn't ready yet says "soon".
HiringCatalog.LIST = {
	{ id = "RentCollector", label = "RENT\nCOLLECTOR", icon = "Mailbox" },
	{ id = "Builder", label = "BUILDER", icon = "Hammer" },
	{ id = "Lumberjack", label = "LUMBERJACK", icon = "Axe" },
	{ id = "Miner", label = "MINER", icon = "Pickaxe" },
	{ id = "WreckingCrew", label = "WRECKING\nCREW", icon = "WreckingBall" },
}

-- How big an area can be: the length of a side in PlotGrid squares.
HiringCatalog.AREAS = { 10, 16, 24, 40 }

-- "5 rocks and 2 ore", from how many there are of each kind of resource.
local NAMES = { { "Tree", "tree", "trees" }, { "Rock", "rock", "rocks" }, { "Ore", "ore", "ore" } }
function HiringCatalog.countText(counts: { [string]: number }): string
	local list = {}
	for _, name in NAMES do
		local count = counts[name[1]] or 0
		if count > 0 then
			table.insert(list, `{count} {if count == 1 then name[2] else name[3]}`)
		end
	end
	return table.concat(list, " and ")
end

function HiringCatalog.isReady(id: any): boolean
	local job = HiringCatalog.JOBS[id]
	return job ~= nil and job.ready == true
end

HiringCatalog.TIERS = {
	{ id = "Rookie", hire = 1500, pay = 20, speed = 8, boxes = 5, tool = 1, swing = 0.75, grab = 6, wreck = 3, breakEvery = 4, breakTime = 20, office = 1, chance = 3, color = "8D6E5A" },
	{ id = "Regular", hire = 5000, pay = 60, speed = 12, boxes = 15, tool = 3, swing = 0.65, grab = 8, wreck = 2, breakEvery = 12, breakTime = 15, office = 1, chance = 2, color = "4E9A3B" },
	{ id = "Pro", hire = 15000, pay = 150, speed = 16, boxes = 40, tool = 5, swing = 0.52, grab = 11, wreck = 1.5, office = 2, chance = 2, color = "3B7FC4" },
	{ id = "Expert", hire = 50000, pay = 300, speed = 22, boxes = math.huge, tool = 7, swing = 0.43, grab = 15, wreck = 1, office = 3, chance = 1, color = "D69A1C" },
} :: { any }

HiringCatalog.tierById = {}
for number, tier in HiringCatalog.TIERS do
	tier.number = number
	HiringCatalog.tierById[tier.id] = tier
end

HiringCatalog.GREETINGS = {
	"Looking for some help?",
	"Good people, fair prices!",
	"Let someone else do the walking!",
	"Everyone here works hard. Mostly.",
	"Need a hand? I've got plenty.",
}

local function around(rng: Random, value: number, spread: number): number
	return value * rng:NextNumber(1 - spread, 1 + spread)
end

-- Someone looking for work as a `jobId`. `taken` holds names already in use. `only` picks the tier.
function HiringCatalog.roll(office: number, jobId: string, taken: { [string]: boolean }, rng: Random, only: string?)
	local job = HiringCatalog.JOBS[jobId]
	local free = {}
	for _, name in job.names do
		if not taken[name] then
			table.insert(free, name)
		end
	end
	if #free == 0 then
		return nil
	end
	local total = 0
	for _, tier in HiringCatalog.TIERS do
		total += if tier.office <= office then tier.chance else 0
	end
	local pick, tier = rng:NextNumber(0, total), HiringCatalog.TIERS[1]
	for _, each in HiringCatalog.TIERS do
		if each.office <= office then
			tier = each
			pick -= each.chance
			if pick <= 0 then
				break
			end
		end
	end
	tier = if only then HiringCatalog.tierById[only] else tier
	return {
		job = jobId, tier = tier.id, name = free[rng:NextInteger(1, #free)],
		speed = math.round(around(rng, tier.speed, HiringCatalog.SPREAD) * 10) / 10,
		pay = math.round(around(rng, tier.pay * job.pay, HiringCatalog.SPREAD)),
		hire = math.round(around(rng, tier.hire * job.hire, HiringCatalog.HIRE_SPREAD) / 50) * 50,
	}
end

return HiringCatalog
