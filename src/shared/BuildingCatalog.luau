-- Every building players can place. `model` is the template's name in ReplicatedStorage.Buildings.
-- Costs and income come from the design doc's "Buildings" table.
local list = {
	{ id = "Shack", name = "Shack", model = "ShackLevel1", cost = 50, income = 1, unlocked = true },
	{ id = "House", name = "House", model = "House", cost = 500, income = 8, unlocked = false },
	{ id = "Apartment", name = "Apartment", model = "Apartment", cost = 5000, income = 60, unlocked = false },
}

local byId = {}
for order, entry in list do
	entry.order = order
	byId[entry.id] = entry
end

-- All three variants use the current shack economy until material purchasing lands.
local shacks = {list[1]}
for level = 2, 3 do
	local entry = table.clone(list[1])
	entry.id = "ShackLevel" .. level
	entry.model = entry.id
	byId[entry.id] = entry
	table.insert(shacks, entry)
end

return {
	shacks = shacks,
	list = list,
	byId = byId,
}
