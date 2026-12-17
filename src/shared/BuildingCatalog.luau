-- Every building players can place. `model` is the template's name in ReplicatedStorage.Buildings.
-- Costs and income come from the design doc's "Buildings" table.
local list = {
	{ id = "Shack", name = "Shack", model = "StarterShack", cost = 50, income = 1, unlocked = true },
	{ id = "House", name = "House", model = "House", cost = 500, income = 8, unlocked = false },
	{ id = "Apartment", name = "Apartment", model = "Apartment", cost = 5000, income = 60, unlocked = false },
}

local byId = {}
for order, entry in list do
	entry.order = order
	byId[entry.id] = entry
end

return {
	list = list,
	byId = byId,
}
