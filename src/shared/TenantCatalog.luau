-- Every kind of NPC who can rent a building. Rents are starting values.
--   homes     which buildings they'd live in: the building's `home` and the lowest `level` they accept
--   rent      { least, most } dollars per minute; each NPC rolls their own
-- Better buildings pay more: LEVEL_BONUS is added for every level above 1.
local TenantCatalog = {}

TenantCatalog.OFFERS = 3 -- NPCs to choose from at the Vacant sign
TenantCatalog.REFILL_TIME = 60 -- seconds before a turned-away NPC's spot has someone new
TenantCatalog.LEVEL_BONUS = 5

-- Rent goes into the mailbox once every RENT_TIME seconds. A mailbox holds MAILBOX_HOLDS payments,
-- then tenants wait to pay until it's emptied.
TenantCatalog.RENT_TIME = 60
TenantCatalog.MAILBOX_HOLDS = 10

TenantCatalog.kinds = {
	{
		id = "Homeless", title = "Homeless man", homes = { Shack = 1 }, rent = { 8, 12 },
		names = { "Earl", "Gus", "Otis", "Walt", "Ray" },
		lines = { "Any roof is a good roof.", "I travel light.", "I've slept in worse." },
	},
	{
		id = "Musician", title = "Street musician", homes = { Shack = 1 }, rent = { 8, 18 },
		names = { "Benny", "Miles", "Stevie", "Lou", "Frankie" },
		lines = { "Some days the hat fills up.", "Hope you like banjo.", "Great echo in here." },
	},
	{
		id = "Handyman", title = "Handyman", homes = { Shack = 2, House = 1 }, rent = { 15, 20 },
		names = { "Hank", "Bob", "Dale", "Rick", "Tony" },
		lines = { "I can fix that roof.", "Seen worse. Built worse.", "Got room for my tools?" },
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

-- One random NPC. `taken` holds names already in use, so no two in the list are the same.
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
	return {
		kind = kind.id,
		title = kind.title,
		name = name,
		line = kind.lines[rng:NextInteger(1, #kind.lines)],
		rent = rng:NextInteger(kind.rent[1], kind.rent[2]) + (level - 1) * TenantCatalog.LEVEL_BONUS,
	}
end

return TenantCatalog
