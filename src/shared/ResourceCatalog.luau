-- The natural resources that cover every plot, and what it takes to clear them.
-- All active resource kits live in Shared.
--   Trees  Five modular oak shapes from blender/trees.py
--   Rocks  Four fitted boulders from blender/stone.py
-- Legacy Resources.Rocks: FracturedSkies' Low Poly Rock Pack (please keep the credit: "Rocks by FracturedSkies")
--   Ores   Four modular ironstone deposits from blender/ore.py
-- Every model's pivot is the bottom centre of its trunk/base, so PivotTo(ground point) sits it flat.
local ResourceCatalog = {}

export type Kind = {
	folder: string, -- template folder name
	tool: string, -- name shown when the wrong tool is out ("Equip an axe")
	material: string, -- what its drops add to: Materials.Wood / Stone / Metal
	health: number, -- hits with a power-1 tool
	drops: { number }, -- {min, max} pieces dropped when it breaks
	verb: string, -- "Click to chop"
	scale: { number }, -- {min, max} random size when spawned
}

ResourceCatalog.kinds = {
	Tree = { folder = "Oaks", tool = "axe", material = "Wood", health = 12, drops = { 3, 4 }, verb = "chop", scale = { 0.8, 1.15 } },
	Rock = { folder = "Stones", tool = "pickaxe", material = "Stone", health = 12, drops = { 2, 3 }, verb = "mine", scale = { 0.75, 1.25 } },
	Ore = { folder = "IronOre", tool = "pickaxe", material = "Metal", health = 18, drops = { 2, 3 }, verb = "mine", scale = { 0.85, 1.15 } },
} :: { [string]: Kind }

-- How a plot gets covered. One resource per CELL x CELL square (some squares stay empty),
-- nudged around so it doesn't look like a grid. Stone and ore come in patches.
ResourceCatalog.FIELD = {
	CELL = 12, -- studs per square
	FILL = 0.82, -- chance a square gets something
	JITTER = 3.5, -- how far from the square's centre it can move
	EDGE = 4, -- keep this far from the plot border
	PATCH_SIZE = 70, -- studs across a typical stone patch
	PATCH_LEVEL = 0.2, -- higher = fewer, smaller stone patches
	ORE_IN_PATCH = 0.35, -- share of a stone patch that's ore
	ROCK_IN_FOREST = 0.06, -- the odd lone rock among the trees
}

return ResourceCatalog
