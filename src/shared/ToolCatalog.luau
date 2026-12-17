-- Every tool in the game, cheapest first. This order is used by the tool belt and the Toolbox.
-- Prices and power come from the design doc's "Tools" table.
-- Icons are emoji placeholders until we make real icon images.
local list = {
	{ id = "HammerAndNails", name = "Hammer & Nails", side = "Build", price = 0, power = 1, icon = "🔨" },
	{ id = "DemoHammer", name = "Hammer", side = "Destroy", price = 0, power = 1, icon = "⚒️" },
	{ id = "NailGun", name = "Nail Gun", side = "Build", price = 300, power = 4, icon = "📌" },
	{ id = "Sledgehammer", name = "Sledgehammer", side = "Destroy", price = 400, power = 5, icon = "🪓" },
	{ id = "PowerDrill", name = "Power Drill", side = "Build", price = 3000, power = 15, icon = "🪛" },
	{ id = "WreckingBall", name = "Wrecking Ball", side = "Destroy", price = 4000, power = 20, icon = "🏗️" },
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
