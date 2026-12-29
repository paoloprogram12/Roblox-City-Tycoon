-- Every tool line and its levels. The plan for all 15 levels is in the design doc under "Tools".
--
-- A player's level in a line is the attribute "<line>Level" on the Player (server/ToolKit sets it,
-- Cities saves it). Buying a level swaps out the tool you had.
--   power     work done per hit on trees, rocks and building pieces. Trees, rocks and a section of a
--             building take 12 work, ore takes 18, so level 1 needs 12 hits and level 7 needs 4.
--   count     how many trees, rocks or pieces one hit reaches (from level 8)
--   demolish  damage to columns, floors and posts      wall   damage to a wall in the city
--   pry       damage to the boards of your own buildings
--   style     "Pry" hooks in and pulls back instead of smashing
--   move      how a power tool moves instead of swinging (client/ToolWork)
--   auto      keeps going while you hold the button
--   fast      swings twice as fast
--   blast     hits everything this many studs around it       fuse   goes off a moment later
--   glow      the color of the ring you see when a hit reaches further
-- What the tools look like (in your hand and on the buttons) is in ToolShapes.
local ToolCatalog = {}

-- One number per level. The prices are set so everything takes about 20 hours of playing to buy with
-- shacks, cabins and houses. Raise them from level 8 up when apartments start paying rent.
local PRICES = { 0, 40, 120, 400, 1200, 3500, 8000, 15000, 25000, 40000, 65000, 100000, 160000, 250000, 500000 }
local POWER = { 1, 1.2, 1.5, 1.72, 2, 2.4, 3, 4, 4, 4, 6, 6, 6, 6, 12 }
local HITS = { 12, 10, 8, 7, 6, 5, 4, 3, 3, 3, 2, 2, 2, 2, 1 } -- what POWER comes to, for the shop
local COUNT = { 1, 1, 1, 1, 1, 1, 1, 2, 3, 4, 6, 8, 12, 16, 25 }
local WALL_HITS = { 8, 7, 6, 5, 4, 3, 2, 2, 2, 2, 2, 2, 2, 2, 1 }
local COLUMN_HITS = { 40, 34, 28, 22, 16, 12, 8, 6, 6, 6, 4, 4, 4, 4, 2 }
local BLAST = { [7] = 8, [8] = 7, [9] = 9, [10] = 11, [11] = 13, [12] = 16, [13] = 21, [14] = 28, [15] = 42 }
local PRY = { 1.5, 1.7, 2, 2.5, 3, 4, 5, 6, 7, 8, 10, 12, 15, 20, 50 }
local GLOW = { [7] = "FFB43A", [8] = "FFFFFF", [9] = "FFFFFF", [10] = "FF8A1E", [11] = "39D5FF", [12] = "FF3B4E", [13] = "9FE8C0", [14] = "9B5CFF", [15] = "FFD84A" }
local AUTO_FROM = 5
local MOVES = {
	Nail = { "NailGun", "AutoNailer", "DoubleNailGun", "TurboNailer", "LaserNailer", "GravityCannon" },
	Drill = { "PowerDrill", "RobotArm", "RockDrill", "TurboDrill", "LaserDrill", "RobotDrill", "DemolitionHammer", "DoubleDemo", "LaserCutter", "RobotFist" },
	Saw = { "Chainsaw", "BigChainsaw", "DoubleChainsaw", "TurboSaw", "LaserSaw", "RobotSaw", "ConcreteSaw" },
	Jack = { "Jackhammer", "DoubleJackhammer" },
	Throw = { "Dynamite" },
}

ToolCatalog.lines = {
	{
		id = "Build", title = "Building tool", side = "Build", tool = true, unit = "hits",
		levels = { { "BuildRock", "Rock" }, { "Mallet", "Wooden mallet" }, { "HammerAndNails", "Hammer" }, { "SteelHammer", "Steel hammer" }, { "NailGun", "Nail gun" }, { "PowerDrill", "Power drill" }, { "AutoNailer", "Auto nailer" }, { "GiantHammer", "Giant hammer" }, { "DoubleNailGun", "Double nail gun" }, { "TurboNailer", "Turbo nailer" }, { "ShockHammer", "Shock hammer" }, { "LaserNailer", "Laser nailer" }, { "RobotArm", "Robot arm" }, { "GravityHammer", "Gravity hammer" }, { "GoldenRock", "Golden rock" } },
	},
	{
		id = "Axe", title = "Axe", side = "Gather", tool = true, unit = "hits a tree", gathers = { Tree = true },
		levels = { { "StoneHatchet", "Stone hatchet" }, { "RustyAxe", "Rusty axe" }, { "Axe", "Axe" }, { "SteelAxe", "Steel axe" }, { "DoubleAxe", "Double axe" }, { "Chainsaw", "Chainsaw" }, { "BigChainsaw", "Big chainsaw" }, { "GiantAxe", "Giant axe" }, { "DoubleChainsaw", "Double chainsaw" }, { "TurboSaw", "Turbo saw" }, { "ShockAxe", "Shock axe" }, { "LaserSaw", "Laser saw" }, { "RobotSaw", "Robot saw arm" }, { "GravityAxe", "Gravity axe" }, { "GoldenHatchet", "Golden hatchet" } },
	},
	{
		id = "Pickaxe", title = "Pickaxe", side = "Gather", tool = true, unit = "hits a rock", gathers = { Rock = true, Ore = true },
		levels = { { "StonePick", "Stone pick" }, { "RustyPickaxe", "Rusty pickaxe" }, { "Pickaxe", "Pickaxe" }, { "SteelPickaxe", "Steel pickaxe" }, { "HeavyPickaxe", "Heavy pickaxe" }, { "Jackhammer", "Jackhammer" }, { "RockDrill", "Rock drill" }, { "GiantPickaxe", "Giant pickaxe" }, { "DoubleJackhammer", "Dbl. jackhammer" }, { "TurboDrill", "Turbo drill" }, { "ShockPickaxe", "Shock pickaxe" }, { "LaserDrill", "Laser drill" }, { "RobotDrill", "Robot drill arm" }, { "GravityPickaxe", "Gravity pickaxe" }, { "GoldenPick", "Golden pick" } },
	},
	{
		id = "Destroy", title = "Demolition tool", side = "Destroy", tool = true, unit = "hits a wall",
		levels = { { "Crowbar", "Crowbar" }, { "SteelCrowbar", "Steel crowbar" }, { "Sledgehammer", "Sledgehammer" }, { "HeavySledgehammer", "Heavy sledge" }, { "DemolitionHammer", "Demo hammer" }, { "ConcreteSaw", "Concrete saw" }, { "Dynamite", "Dynamite" }, { "GiantSledge", "Giant sledge" }, { "DoubleDemo", "Dbl. demo hammer" }, { "RocketHammer", "Rocket hammer" }, { "ShockSledge", "Shock sledge" }, { "LaserCutter", "Laser cutter" }, { "RobotFist", "Robot fist" }, { "GravityCannon", "Gravity cannon" }, { "GoldenCrowbar", "Golden crowbar" } },
	},
	-- Walking takes longer than hammering, so carrying more costs double up to level 7.
	-- From level 5 you get something to move the pieces with (server/Carts); how much you take in your
	-- arms stays at 4.
	{
		id = "Carry", title = "Strength", side = "Carry", unit = "pieces a trip", prices = { 0, 80, 240, 800, 2400, 7000, 16000, 20000, 30000, 45000, 65000, 100000, 160000, 250000, 500000 }, stats = { 1, 2, 3, 4, 6, 8, 12, 15, 20, 25, 30, 40, 50, 75, 150 },
		levels = { { "Strength1", "Strength 1" }, { "Strength2", "Strength 2" }, { "Strength3", "Strength 3" }, { "Strength4", "Strength 4" }, { "Wheelbarrow", "Wheelbarrow" }, { "BigWheelbarrow", "Big wheelbarrow" }, { "FlatbedCart", "Flatbed cart" }, { "GiantWheelbarrow", "Giant barrow" }, { "TwoStoryCart", "Two-story cart" }, { "MotorCart", "Motor cart" }, { "HoverCart", "Hover cart" }, { "LaserLift", "Laser lift" }, { "RobotHelper", "Robot helper" }, { "GravityGlove", "Gravity glove" }, { "GoldenGloves", "Golden gloves" } },
	},
	{
		id = "Shoes", title = "Running shoes", side = "Extras", unit = "sprint speed", prices = { 0, 250, 1000, 4000 }, stats = { 28, 31, 34, 37 },
		levels = { { "Shoes1", "Old shoes" }, { "Shoes2", "Running shoes" }, { "Shoes3", "Fast shoes" }, { "Shoes4", "Super shoes" } },
	},
} :: { any }

-- Packs of materials in the shop: how many, and the price of each kind. Big packs are cheaper.
ToolCatalog.packs = {
	{ amount = 10, Wood = 60, Stone = 80, Metal = 120 },
	{ amount = 50, Wood = 270, Stone = 360, Metal = 540 },
} :: { any }

ToolCatalog.HANDS = 4 -- the most pieces you can have in your arms

ToolCatalog.list = {} -- every tool you can hold
ToolCatalog.byId = {} -- look up a tool by its ToolId attribute
ToolCatalog.lineById = {}

for lineNumber, line in ToolCatalog.lines do
	ToolCatalog.lineById[line.id] = line
	line.entries = {}
	for level, names in line.levels do
		local entry: any = {
			id = names[1], name = names[2], line = line.id, level = level, side = line.side,
			price = (line.prices or PRICES)[level], order = lineNumber * 100 + level,
			stat = if line.stats then line.stats[level] elseif line.id == "Destroy" then WALL_HITS[level] else HITS[level],
		}
		if line.tool then
			entry.power = POWER[level]
			entry.gathers = line.gathers
			entry.count, entry.glow = COUNT[level], GLOW[level]
			entry.auto = level >= AUTO_FROM
			-- The biggest blasts break so much at once that they swing at the normal speed.
			entry.fast = entry.auto and (line.id ~= "Destroy" or level <= 9)
			if line.id == "Destroy" then
				entry.wall = 5 / WALL_HITS[level]
				entry.demolish = 30 / COLUMN_HITS[level]
				entry.pry = PRY[level]
				entry.blast = BLAST[level]
				entry.style = if level <= 2 then "Pry" else nil
			end
			table.insert(ToolCatalog.list, entry)
			ToolCatalog.byId[entry.id] = entry
		end
		line.entries[level] = entry
	end
end
for move, ids in MOVES do
	for _, id in ids do
		ToolCatalog.byId[id].move = move
	end
end
local dynamite = ToolCatalog.byId.Dynamite
dynamite.fast, dynamite.auto, dynamite.fuse = false, false, true

function ToolCatalog.attribute(lineId: string): string
	return lineId .. "Level"
end

function ToolCatalog.levelOf(player: Player, lineId: string): number
	return player:GetAttribute(ToolCatalog.attribute(lineId)) or 1
end

-- What the player has in a line now, and the next level (nil when they have the best one).
function ToolCatalog.current(player: Player, lineId: string): (any, any)
	local line = ToolCatalog.lineById[lineId]
	local level = ToolCatalog.levelOf(player, lineId)
	return line.entries[level], line.entries[level + 1]
end

-- The next level of every line, cheapest first.
function ToolCatalog.upcoming(player: Player): { any }
	local list = {}
	for _, line in ToolCatalog.lines do
		local _, nextUp = ToolCatalog.current(player, line.id)
		if nextUp then
			table.insert(list, nextUp)
		end
	end
	table.sort(list, function(a, b)
		return if a.price ~= b.price then a.price < b.price else a.order < b.order
	end)
	return list
end

-- The server's shortest time between two hits: shorter for fast tools.
function ToolCatalog.cooldown(entry: any, usual: number): number
	return if entry.fuse then 1 elseif entry.fast then usual * 0.4 else usual
end

return ToolCatalog
