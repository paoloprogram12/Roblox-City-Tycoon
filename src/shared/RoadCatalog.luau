-- The kinds of road you can paint on your plot, and the steps to build each one by hand.
--   steps   what you do to each patch, in order. `tool` is the tool's id; `any` lets every tool of
--           that side do it (a nail gun packs dirt as well as a hammer). `hits` is for a full patch.
--   looks   how a patch looks before any step, after the first, and so on.
--   first   how it's saved: one letter per square, starting here and moving on with every step.
local RoadCatalog = {}

local PLASTIC, GROUND = Enum.Material.SmoothPlastic, Enum.Material.Ground
-- Every road starts as this plan, blueprint blue like a new building. (Not see-through: where the
-- pieces of a round corner overlap, you would see them.)
local PLAN = { color = Color3.fromRGB(66, 138, 188), edge = Color3.fromRGB(176, 224, 246), material = PLASTIC, height = 0.06 }

RoadCatalog.list = {
	{
		id = "Dirt", name = "Dirt", first = "a", unlocked = true, cost = "Free",
		steps = {
			{ verb = "dig", tool = "Pickaxe", hits = 5, need = "Take out your pickaxe to dig" },
			{ verb = "pack it down", tool = "HammerAndNails", any = "Build", hits = 4, need = "Take out your hammer to pack it down" },
		},
		looks = {
			PLAN,
			{ color = Color3.fromRGB(124, 86, 58), edge = Color3.fromRGB(88, 62, 42), material = GROUND, height = 0.08, clumps = 0.03 },
			{ color = Color3.fromRGB(218, 168, 114), edge = Color3.fromRGB(150, 122, 74), material = GROUND, height = 0.12, clumps = 0.008 },
		},
	},
	{ id = "Stone", name = "Stone", first = "e", unlocked = false },
	{ id = "Cement", name = "Cement", first = "j", unlocked = false },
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

-- Can this tool (from ToolCatalog) do the step?
function RoadCatalog.fits(step, entry): boolean
	return entry ~= nil and (entry.id == step.tool or (step.any ~= nil and entry.side == step.any))
end

return RoadCatalog
