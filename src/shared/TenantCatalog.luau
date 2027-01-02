-- Every kind of NPC who can rent a building. A house takes over twice as long to build as a cabin, so
-- it has to pay well over twice as much to be worth it.
--   homes     which buildings they'd live in: the building's `home` and the lowest `level` they accept
--   rent      { least, most } dollars per minute; each NPC rolls their own
--   rents     what they pay somewhere else than usual, by the building's `home`
--   people    for kinds who move in together: who lives under each name, and pays one rent
-- Better buildings pay more: LEVEL_BONUS is added for every level above 1. The house with a porch is
-- almost twice the work of the small one, so it adds more.
local TenantCatalog = {}

TenantCatalog.OFFERS = 3 -- NPCs to choose from at the Vacant sign
TenantCatalog.REFILL_TIME = 60 -- seconds before a turned-away NPC's spot has someone new
TenantCatalog.LEVEL_BONUS = { Shack = 5, Cabin = 5, House = 80 }

-- Rent goes into the mailbox once every RENT_TIME seconds. A mailbox holds MAILBOX_HOLDS payments,
-- then tenants wait to pay until it's emptied.
TenantCatalog.RENT_TIME = 60
TenantCatalog.MAILBOX_HOLDS = 10

TenantCatalog.kinds = {
	{
		id = "Drifter", title = "Drifter", homes = { Shack = 1 }, rent = { 8, 12 },
		names = { "Earl", "Gus", "Otis", "Walt", "Rosie" },
		lines = { "Any roof is a good roof.", "I travel light.", "I've slept in worse." },
	},
	{
		id = "Musician", title = "Street musician", homes = { Shack = 1 }, rent = { 8, 18 },
		names = { "Benny", "Ruby", "Stevie", "Lou", "Frankie" },
		lines = { "Some days the hat fills up.", "Hope you like banjo.", "Great echo in here." },
	},
	{
		id = "Handyman", title = "Handyman", homes = { Shack = 2, Cabin = 1 }, rent = { 15, 20 }, rents = { Cabin = { 25, 30 } },
		names = { "Hank", "Bob", "Dale", "Rick", "Tony" },
		lines = { "I can fix that roof.", "Seen worse. Built worse.", "Got room for my tools?" },
	},
	{
		id = "Couple", title = "Young couple", homes = { Cabin = 1, House = 1 }, rent = { 85, 105 }, rents = { Cabin = { 28, 35 } },
		names = { "Maya & Leo", "Priya & Sam", "Grace & Theo", "Nina & Zoe" },
		people = {
			["Maya & Leo"] = { "Maya", "Leo" }, ["Priya & Sam"] = { "Priya", "Sam" },
			["Grace & Theo"] = { "Grace", "Theo" }, ["Nina & Zoe"] = { "Nina", "Zoe" },
		},
		lines = { "Our first real place!", "We'll put plants everywhere.", "It feels like home already." },
	},
	{
		id = "Family", title = "Family", homes = { House = 1 }, rent = { 110, 140 },
		names = { "The Parkers", "The Okafors", "The Garcias" },
		people = {
			["The Parkers"] = { "Dana", "Chris", "Lily" }, ["The Okafors"] = { "Ada", "Femi", "Tobi" },
			["The Garcias"] = { "Elena", "Marco", "Sofia", "Mateo" },
		},
		lines = { "The kids picked their rooms.", "Is there a school nearby?", "Sorry about the noise." },
	},
}

-- The kinds who would live in this building.
function TenantCatalog.kindsFor(home: string, level: number)
	local list = {}
	for _, kind in TenantCatalog.kinds do
		local least = kind.homes[home]
		if least and level >= least then
			table.insert(list, kind)
		end
	end
	return list
end

-- Everyone who moves in under this name: the people in the household, or just the one tenant.
function TenantCatalog.peopleOf(kindId: string, name: string): { string }
	for _, kind in TenantCatalog.kinds do
		if kind.id == kindId and kind.people and kind.people[name] then
			return kind.people[name]
		end
	end
	return { name }
end

-- One random NPC or household. `taken` holds names already in use, so no two in the list are the same.
function TenantCatalog.roll(home: string, level: number, taken: { [string]: boolean }, rng: Random)
	local kinds = TenantCatalog.kindsFor(home, level)
	if #kinds == 0 then
		return nil
	end
	local kind, name
	for _ = 1, 30 do
		kind = kinds[rng:NextInteger(1, #kinds)]
		name = kind.names[rng:NextInteger(1, #kind.names)]
		if not taken[name] then
			break
		end
	end
	local rent = kind.rents and kind.rents[home] or kind.rent
	return {
		kind = kind.id,
		title = kind.title,
		name = name,
		line = kind.lines[rng:NextInteger(1, #kind.lines)],
		rent = rng:NextInteger(rent[1], rent[2]) + (level - 1) * (TenantCatalog.LEVEL_BONUS[home] or 0),
	}
end

return TenantCatalog
