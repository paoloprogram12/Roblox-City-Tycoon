-- The kinds of road you can paint on your plot, and the steps to build each one by hand.
--   steps   what you do to each patch, in order. There are three kinds of step:
--             tool, hits   swing at it. `tool` is a tool line (ToolCatalog): any level of it will do.
--                          `hits` is for a full patch.
--             hold         hold E and it's done block by block, where you look. This is how many
--                          seconds a block of 4 x 4 squares takes. With `squares`, one Stone is
--                          enough for that many squares.
--             dry          nothing to do: it's done by itself after this many seconds.
--           `fx` is what it looks and sounds like (client/RoadWork).
--   looks   how a patch looks before any step, after the first, and so on. `clumps` is how many
--           squares have a loose bit on them (`clump` is its color, if it isn't the edge's), `joints` the color of the lines every 8 studs.
--   first   how it's saved: one letter per square, starting here and moving on with every step.
local RoadCatalog = {}

local PLASTIC, GROUND = Enum.Material.SmoothPlastic, Enum.Material.Ground
local COBBLE, CONCRETE = Enum.Material.Cobblestone, Enum.Material.Concrete
-- Every road starts as this plan, blueprint blue like a new building. (Not see-through: where the
-- pieces of a round corner overlap, you would see them.)
local PLAN = { color = Color3.fromRGB(66, 138, 188), edge = Color3.fromRGB(176, 224, 246), material = PLASTIC, height = 0.06 }

local DUG = { color = Color3.fromRGB(124, 86, 58), edge = Color3.fromRGB(88, 62, 42), material = GROUND, height = 0.08, clumps = 0.03 }
local DIG = { verb = "dig", fx = "dig", tool = "Pickaxe", hits = 5, need = "Take out your pickaxe to dig" }

RoadCatalog.list = {
	{
		id = "Dirt", name = "Dirt", first = "a", unlocked = true, cost = "Free", how = "Free  •  Dig, then pack it down",
		steps = {
			DIG,
			{ verb = "pack it down", fx = "pack", tool = "Build", hits = 4, need = "Take out your building tool to pack it down" },
		},
		looks = {
			PLAN,
			DUG,
			{ color = Color3.fromRGB(218, 168, 114), edge = Color3.fromRGB(150, 122, 74), material = GROUND, height = 0.12, clumps = 0.008 },
		},
	},
	{
		id = "Stone", name = "Stone", first = "e", unlocked = true, cost = "Uses Stone", how = "1 Stone covers 8 x 8 studs  •  Dig, lay the stones, tap them in",
		steps = {
			DIG,
			{ verb = "lay the stones", fx = "lay", hold = 0.25, squares = 64 },
			{ verb = "tap them in", fx = "tap", tool = "Build", hits = 4, need = "Take out your building tool to tap them in" },
		},
		looks = {
			PLAN,
			DUG,
			{ color = Color3.fromRGB(150, 143, 134), edge = Color3.fromRGB(88, 62, 42), material = COBBLE, height = 0.1, clumps = 0.09, blocks = true },
			{ color = Color3.fromRGB(190, 181, 168), edge = Color3.fromRGB(122, 115, 107), material = COBBLE, height = 0.14 },
		},
	},
	{
		id = "Cement", name = "Cement", first = "j", unlocked = true, cost = "Uses more Stone", how = "1 Stone covers 6 x 8 studs  •  Dig, pour, smooth, let it dry",
		steps = {
			DIG,
			{ verb = "pour the cement", fx = "pour", hold = 0.3, squares = 48 },
			{ verb = "smooth it", fx = "smooth", hold = 0.2 },
			{ verb = "dry", fx = "dry", dry = 12, need = "Let it dry" },
		},
		looks = {
			PLAN,
			DUG,
			{ color = Color3.fromRGB(118, 115, 110), edge = Color3.fromRGB(88, 62, 42), material = PLASTIC, height = 0.12, clumps = 0.12, clump = Color3.fromRGB(104, 101, 97) },
			{ color = Color3.fromRGB(143, 140, 134), edge = Color3.fromRGB(118, 115, 110), material = PLASTIC, height = 0.15 },
			{ color = Color3.fromRGB(205, 203, 197), edge = Color3.fromRGB(150, 149, 146), material = CONCRETE, height = 0.16, joints = Color3.fromRGB(158, 156, 152) },
		},
	},
}

RoadCatalog.byId = {}
for _, kind in RoadCatalog.list do
	RoadCatalog.byId[kind.id] = kind
end

local letters = {}
for _, kind in RoadCatalog.list do
	for stage = 0, #(kind.steps or {}) do
		letters[string.char(string.byte(kind.first) + stage)] = { kind = kind, stage = stage }
	end
end

-- A square's letter -> its kind, and how many steps are done.
function RoadCatalog.read(letter: string)
	local found = letters[letter]
	return found.kind, found.stage
end

function RoadCatalog.letter(kind, stage: number): string
	return string.char(string.byte(kind.first) + stage)
end

-- What's left to do on a square, or nil when it's finished.
function RoadCatalog.nextStep(letter: string)
	local kind, stage = RoadCatalog.read(letter)
	return kind.steps[stage + 1]
end

-- Can this tool (from ToolCatalog) do the step? Some only need your hands.
function RoadCatalog.fits(step, entry): boolean
	return step.hold ~= nil or (step.tool ~= nil and entry ~= nil and entry.line == step.tool)
end

return RoadCatalog
