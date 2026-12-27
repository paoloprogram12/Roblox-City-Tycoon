-- Everyone you can hire at the hiring office, and what they cost.
--
--   JOBS   what a worker does. `hire` and `pay` multiply the tier's prices, so harder jobs cost more.
--          `ready` = false hides a job until server/Workers can do it. `note` is in the worker's menu.
--   TIERS  how good they are, worst first.
--     hire       dollars to hire them, once          pay    dollars a minute while they work
--     speed      walking speed (you walk at 16)      boxes  how many mailboxes a rent collector looks after
--     tool       which level of tool they work like you with
--     breakEvery, breakTime   rests this many seconds after this many mailboxes. A builder rests
--                after HITS_PER_BREAK times as many hits.
--     office     the level of hiring office they turn up at     chance   how often they do
-- Everyone rolls their own speed and price, a bit above or below their tier's.
-- What they wear is in NPCLooks, under the job's id.
local HiringCatalog = {}

HiringCatalog.OFFERS = 3 -- people to choose from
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
		title = "builder", hire = 1.5, pay = 1.5, ready = true,
		note = "You place the pieces, they hammer them.",
		names = { "Diego", "Bea", "Marcus", "Ines", "Kofi", "Pam", "Ravi", "Tess" },
	},
} :: { [string]: any }

HiringCatalog.TIERS = {
	{ id = "Rookie", hire = 1500, pay = 20, speed = 8, boxes = 5, tool = 1, breakEvery = 4, breakTime = 20, office = 1, chance = 3, color = "8D6E5A" },
	{ id = "Regular", hire = 5000, pay = 60, speed = 12, boxes = 15, tool = 3, breakEvery = 12, breakTime = 15, office = 1, chance = 2, color = "4E9A3B" },
	{ id = "Pro", hire = 15000, pay = 150, speed = 16, boxes = 40, tool = 5, office = 2, chance = 2, color = "3B7FC4" },
	{ id = "Expert", hire = 50000, pay = 400, speed = 22, boxes = math.huge, tool = 7, office = 3, chance = 1, color = "D69A1C" },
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

-- Someone looking for work. `taken` holds names already in use, and `looking` how many people there
-- already are for each job, so there's always a mix. `only` picks the tier.
function HiringCatalog.roll(office: number, taken: { [string]: boolean }, looking: { [string]: number }, rng: Random, only: string?)
	local jobs, fewest = {}, math.huge
	for id, job in HiringCatalog.JOBS do
		local count = looking[id] or 0
		if job.ready and count <= fewest then
			if count < fewest then
				jobs, fewest = {}, count
			end
			table.insert(jobs, id)
		end
	end
	local jobId = jobs[rng:NextInteger(1, #jobs)]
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
