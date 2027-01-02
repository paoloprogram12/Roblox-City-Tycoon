-- Every building players can place. `model` is the template's name in ReplicatedStorage.Buildings.
-- `cost` is in materials (Wood / Stone / Metal), gathered by clearing your plot.
-- `home` and `level` decide which NPCs would live there (TenantCatalog); their rent is the income.
-- `shop` is the tool shop's level. Each plot can only have one shop at a time.
-- `hiring` is the hiring office's level (HiringCatalog). Only one of those at a time too.
-- `paint` is for the paint store, where you get paint for your buildings (PaintCatalog).
-- `income` is only a guide for buildings that don't take tenants yet.
local MATERIALS = { "Wood", "Stone", "Metal" }

-- Which shacks the build menu offers: true = the new ones with a load-bearing frame,
-- false = the originals.
local USE_FRAMED_SHACKS = true

local shack = {
	id = "Shack", name = "Shack", model = "ShackLevel1", cost = { Wood = 10, Stone = 4, Metal = 2 }, income = 1, home = "Shack", level = 1, unlocked = true,
}
local house = {
	id = "House", name = "House", model = "House", cost = { Wood = 40, Stone = 25, Metal = 10 }, income = 8, home = "House", level = 1, unlocked = true,
}
local list = {
	{ id = "VendorStand", name = "Vendor Stand", model = "VendorStand", cost = { Wood = 6, Stone = 0, Metal = 0 }, shop = 1, unlocked = true },
	{ id = "HiringOffice", name = "Hiring Office", model = "HiringOffice", cost = { Wood = 35, Stone = 10, Metal = 6 }, hiring = 1, unlocked = true },
	{ id = "HiringOfficeMedium", name = "Medium Office", model = "HiringOfficeMedium", cost = { Wood = 70, Stone = 60, Metal = 20 }, hiring = 2, unlocked = true },
	{ id = "HiringOfficeBig", name = "Big Office", model = "HiringOfficeBig", cost = { Wood = 140, Stone = 110, Metal = 40 }, hiring = 3, unlocked = true },
	{ id = "PaintStore", name = "Paint Store", model = "PaintStore", cost = { Wood = 35, Stone = 10, Metal = 6 }, paint = 1, unlocked = true },
	shack,
	{ id = "Cabin", name = "Log Cabin", model = "Cabin", cost = { Wood = 25, Stone = 10, Metal = 0 }, income = 4, home = "Cabin", level = 1, unlocked = true },
	house,
	{ id = "Apartment", name = "Apartment", model = "Apartment", cost = { Wood = 120, Stone = 150, Metal = 80 }, income = 60, unlocked = false },
}

local byId = {}
for order, entry in list do
	entry.order = order
	byId[entry.id] = entry
end

-- All three variants use the current shack economy until material purchasing lands.
local shacks = {shack}
for level = 2, 3 do
	local entry = table.clone(shack)
	entry.id = "ShackLevel" .. level
	entry.level = level
	entry.model = entry.id
	byId[entry.id] = entry
	table.insert(shacks, entry)
end

-- Shacks with a load-bearing frame inside.
local framedShacks = {}
for level = 1, 3 do
	local entry = table.clone(shack)
	entry.id = "FramedShackLevel" .. level
	entry.level = level
	entry.model = entry.id
	byId[entry.id] = entry
	table.insert(framedShacks, entry)
end

-- A bigger house with a porch.
local porchHouse = table.clone(house)
porchHouse.id, porchHouse.model, porchHouse.level = "House2", "House2", 2
porchHouse.cost, porchHouse.income = { Wood = 80, Stone = 50, Metal = 20 }, 14
byId.House2 = porchHouse

-- What's still missing to afford `building`, given the player's Materials folder.
-- Returns a table like { Stone = 3 } (empty when they can afford it).
local function missing(building, materials: Instance?): { [string]: number }
	local short = {}
	for _, name in MATERIALS do
		local need = building.cost[name] or 0
		local value = materials and materials:FindFirstChild(name)
		local have = if value then value.Value else 0
		if need > have then
			short[name] = need - have
		end
	end
	return short
end

local function canAfford(building, materials: Instance?): boolean
	return next(missing(building, materials)) == nil
end

-- "10 Wood  4 Stone  2 Metal" (or what's missing: "Need 3 Stone")
local function costText(building, amounts: { [string]: number }?): string
	local parts = {}
	for _, name in MATERIALS do
		local amount = (amounts or building.cost)[name]
		if amount and amount > 0 then
			table.insert(parts, amount .. " " .. name)
		end
	end
	return table.concat(parts, "  ")
end

return {
	MATERIALS = MATERIALS,
	shacks = shacks,
	framedShacks = framedShacks,
	-- The levels you can pick in the build menu, by the building's `home`.
	menuLevels = { Shack = if USE_FRAMED_SHACKS then framedShacks else shacks, House = { house, porchHouse } },
	list = list,
	byId = byId,
	missing = missing,
	canAfford = canAfford,
	costText = costText,
}
