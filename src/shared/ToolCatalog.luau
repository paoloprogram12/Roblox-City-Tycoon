-- Every tool in the game, cheapest first. This order is used by the tool belt and the Toolbox.
-- Prices and power come from the design doc's "Tools" table.
-- Client artwork uses the same tool IDs.
local list = {
	{ id = "HammerAndNails", name = "Hammer & Nails", side = "Build", price = 0, power = 1 },
	{ id = "NailGun", name = "Nail Gun", side = "Build", price = 300, power = 4 },
	{ id = "Sledgehammer", name = "Sledgehammer", side = "Destroy", price = 400, power = 5 },
	{ id = "PowerDrill", name = "Power Drill", side = "Build", price = 3000, power = 15 },
	{ id = "WreckingBall", name = "Wrecking Ball", side = "Destroy", price = 4000, power = 20 },
}

local byId = {}
for order, entry in list do
	entry.order = order
	byId[entry.id] = entry
end

return {
	list = list, -- all tools in belt order
	byId = byId, -- look up a tool by its ToolId attribute
}
