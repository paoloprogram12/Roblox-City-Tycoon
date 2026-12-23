-- Every tool in the game, cheapest first. This order is used by the tool belt and the Toolbox.
-- Prices and power come from the design doc's "Tools" table.
-- Client artwork uses the same tool IDs.
-- `demolish` is the damage a tool does to your own finished buildings (Demolition.server.luau).
-- `pry` replaces it on boards and roofing, which are only nailed to the frame, and makes the
-- tool pull back on each hit instead of smashing.
local list = {
	{ id = "HammerAndNails", name = "Hammer & Nails", side = "Build", price = 0, power = 1 },
	-- Gathering tools: `gathers` lists the resource kinds (ResourceCatalog) each one can clear.
	{ id = "Axe", name = "Axe", side = "Gather", price = 0, power = 1, gathers = { Tree = true } },
	{ id = "Pickaxe", name = "Pickaxe", side = "Gather", price = 0, power = 1, gathers = { Rock = true, Ore = true } },
	{ id = "Crowbar", name = "Crowbar", side = "Destroy", price = 0, power = 1, demolish = 0.75, pry = 1.5 },
	{ id = "NailGun", name = "Nail Gun", side = "Build", price = 300, power = 4 },
	{ id = "Sledgehammer", name = "Sledgehammer", side = "Destroy", price = 400, power = 5, demolish = 5 },
	{ id = "PowerDrill", name = "Power Drill", side = "Build", price = 3000, power = 15 },
	{ id = "WreckingBall", name = "Wrecking Ball", side = "Destroy", price = 4000, power = 20, demolish = 20 },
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
