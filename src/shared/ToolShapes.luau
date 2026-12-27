-- What each tool is made of: simple blocks on a 64 x 64 canvas, seen from the side with the handle
-- down and the front to the right. server/ToolKit builds the tool you hold from it and
-- client/Artwork draws the button, so changing it here changes both.
-- These are stand-ins. When a tool gets a real model, put that in src/starterpack with the same
-- ToolId and it's used instead (like the hammer, axe, pickaxe and crowbar).
--   { x, y, width, height, color, depth, radius, angle, kind, z }    kind: Ball, Tube (lying), Disc
--   A color that starts with * glows.
--   turn  how far the button is tilted      grip  where the hand goes      size  how big it is in 3D
type Shape = { turn: number, grip: { number }?, [number]: { any } }

local WOOD, DARK_WOOD, LIGHT_WOOD = "C9772B", "84451C", "E2A35A"
local IRON, STEEL, SHINE, DARK = "686377", "A9A6B8", "DCD9E4", "3C3844"
local RUST, DARK_RUST = "C96A34", "E8A76A"
local STONE, LIGHT_STONE = "8E93A3", "B9BDC9"
local RED, ORANGE, YELLOW, BLUE, TAN = "D8412F", "F27730", "F7C531", "3E7CB8", "DDBB86"

local function shaft(color: string, grip: string?): (any, any)
	return { 32, 38, 9, 48, color, 7, 3 }, { 32, 52, 11, 18, grip or DARK_WOOD, 9, 3 }
end

local function pick(wood: string, grip: string?, head: string, tip: string, size: number): Shape
	local handle, hold = shaft(wood, grip)
	local w, h = 22 * size, 9 * size
	return {
		turn = 35, handle, hold,
		{ 32 - w * 0.5, 15, w, h, head, h * 0.8, 3, -12 }, { 32 + w * 0.5, 15, w, h, head, h * 0.8, 3, 12 },
		{ 32 - w * 0.95, 20, w * 0.35, h * 0.7, tip, h * 0.6, 2, -30 }, { 32 + w * 0.95, 20, w * 0.35, h * 0.7, tip, h * 0.6, 2, 30 },
		{ 32, 14, 14, h + 4, tip, 11, 3 },
	}
end

local function axe(wood: string, grip: string?, head: string, edge: string, both: boolean?): Shape
	local handle, hold = shaft(wood, grip)
	local shape: any = {
		turn = 35, handle, hold,
		{ 32, 17, 14, 16, head, 9, 3 }, { 42, 17, 14, 20, head, 6, 3 }, { 51, 17, 7, 30, edge, 3, 3 },
	}
	if both then
		table.insert(shape, { 22, 17, 14, 20, head, 6, 3 })
		table.insert(shape, { 13, 17, 7, 30, edge, 3, 3 })
	end
	return shape
end

local function chainsaw(color: string, size: number): Shape
	return {
		turn = -18, grip = { 14, 30 },
		{ 40 + 8 * size, 38, 34 * size, 13 * size, DARK, 3, 5 }, { 39 + 8 * size, 38, 30 * size, 7 * size, SHINE, 4, 3 },
		{ 16, 38, 26 * size, 20 * size, color, 14, 5 }, { 14, 24, 24, 6, DARK, 6, 3 }, { 4, 31, 6, 16, DARK, 6, 2 },
		{ 26, 31, 5, 20, DARK, 16, 2 }, { 15, 40, 10, 8, YELLOW, 15, 2 },
	}
end

local function gun(color: string, trim: string): any
	return { turn = 0, grip = { 22, 44 }, { 22, 44, 11, 28, trim, 9, 3, 8 }, { 30, 24, 38, 20, color, 13, 5 }, { 13, 24, 8, 14, trim, 14, 3 } }
end

local function with(shape: any, ...: any): any
	for _, piece in { ... } do
		table.insert(shape, piece)
	end
	return shape
end

local function planks(count: number): Shape
	local shape: any = { turn = -10 }
	for i = 1, count do
		table.insert(shape, { 32, 54 - (i - 1) * 13, 54, 10, if i % 2 == 1 then WOOD else LIGHT_WOOD, 10, 3 })
	end
	return shape
end

local function shoe(color: string, trim: string): Shape
	return {
		turn = -8, { 32, 50, 54, 9, "FFF5DE", 14, 4 }, { 40, 41, 36, 14, color, 12, 6 }, { 20, 33, 24, 28, color, 12, 6 },
		{ 20, 20, 24, 6, trim, 13, 3 }, { 36, 36, 14, 4, trim, 13, 2, 20 }, { 30, 42, 14, 4, trim, 13, 2, 20 },
	}
end

local function hammer(wood: string, grip: string, head: string, tip: string): any
	local handle, hold = shaft(wood, grip)
	return { turn = 33, handle, hold, { 32, 15, 34, 17, head, 14, 3 }, { 51, 15, 10, 23, tip, 18, 3 }, { 13, 15, 10, 23, tip, 18, 3 } }
end

local function sledge(wood: string, grip: string, head: string, cap: string, band: string): any
	local handle, hold = shaft(wood, grip)
	return { turn = 32, handle, hold, { 32, 16, 46, 27, head, 24, 3 }, { 9, 16, 8, 30, cap, 27, 3 }, { 55, 16, 8, 30, cap, 27, 3 }, { 32, 16, 12, 30, band, 26, 2 } }
end

local function drill(color: string, trim: string): any
	return with(gun(color, trim), { 50, 24, 8, 24, STEEL, 24, 2, 0, "Tube" }, { 56, 24, 7, 17, SHINE, 17, 2, 0, "Tube" }, { 61, 24, 6, 10, STEEL, 10, 1, 0, "Tube" })
end

-- Level 8: the same, but huge.
local function giant(shape: any): any
	shape.size = 1.65
	return shape
end

-- Level 9: two of them side by side.
local function double(shape: any, spread: number): any
	local both: any = { turn = shape.turn, grip = shape.grip }
	for _, side in { 1, -1 } do
		for _, look in ipairs(shape) do
			local new = table.clone(look)
			new[1] += side * 4
			new[2] -= side * 5
			new[8] = new[8] or 0
			new[9] = new[9] or "Block"
			new[10] = -side * spread
			table.insert(both, new)
		end
	end
	return both
end

-- Level 10: a flame out of the back, at (x, y).
local function turbo(shape: any, x: number, y: number): any
	return with(shape, { x + 4, y, 8, 15, STEEL, 14, 2 }, { x - 4, y, 11, 12, "*FF8A1E", 10, 5 }, { x - 10, y, 9, 7, "*FFE05A", 6, 3 })
end

-- Level 11: glowing blue, with sparks.
local function shock(shape: any): any
	return with(shape, { 22, 5, 4, 11, "*FFE95A", 3, 1, 35 }, { 41, 3, 4, 11, "*FFE95A", 3, 1, -30 }, { 58, 30, 4, 9, "*FFE95A", 3, 1, 25 })
end

-- Level 13: a robot arm that holds something.
local function robot(...: any): any
	return with({ turn = 0, grip = { 18, 50 }, { 18, 50, 13, 24, DARK, 12, 3 }, { 20, 33, 13, 22, SHINE, 13, 3, 12 }, { 24, 21, 15, 15, ORANGE, 16, 7, 0, "Disc" }, { 37, 21, 22, 11, SHINE, 11, 3 } }, ...)
end

-- Level 14: dark, with purple rocks that float round it.
local function gravity(shape: any): any
	return with(shape, { 12, 34, 8, 7, "*C79BFF", 7, 3, 20 }, { 54, 38, 7, 8, "*C79BFF", 7, 3, -15 }, { 50, 3, 6, 6, "*C79BFF", 6, 2, 30 })
end

-- Level 15: the tool you started with, in gold.
local GOLDS = { "F7C531", "FFE07A", "E3A21C" }
local function golden(shape: any): any
	local new: any = { turn = shape.turn, grip = shape.grip, gold = true }
	for i, look in ipairs(shape) do
		local piece = table.clone(look)
		piece[5] = GOLDS[(i - 1) % 3 + 1]
		table.insert(new, piece)
	end
	return new
end

local steelHandle, steelHold = shaft(BLUE, DARK)
local malletHandle, malletHold = shaft(WOOD)
local sledgeHandle, sledgeHold = shaft(WOOD)
local heavyHandle, heavyHold = shaft(DARK, RED)

local shapes: { [string]: any } = {
	-- Build
	BuildRock = { turn = 0, grip = { 32, 40 }, { 32, 34, 42, 34, STONE, 34, 16, 0, "Ball" }, { 27, 26, 22, 14, LIGHT_STONE, 26, 7, -12, "Ball" } },
	Mallet = { turn = 33, malletHandle, malletHold, { 32, 16, 42, 25, LIGHT_WOOD, 25, 5, 0, "Tube" }, { 15, 16, 6, 28, DARK_WOOD, 28, 2, 0, "Tube" }, { 49, 16, 6, 28, DARK_WOOD, 28, 2, 0, "Tube" } },
	SteelHammer = { turn = 33, steelHandle, steelHold, { 32, 15, 28, 14, STEEL, 11, 3 }, { 50, 15, 11, 20, SHINE, 16, 3 }, { 14, 17, 18, 7, STEEL, 9, 2, -18 } },
	NailGun = with(gun(ORANGE, DARK), { 50, 32, 8, 26, STEEL, 8, 2 }, { 40, 46, 8, 30, STEEL, 5, 2, -28 }),
	PowerDrill = with(gun(YELLOW, DARK), { 52, 24, 9, 13, DARK, 12, 3 }, { 61, 24, 12, 4, SHINE, 4, 1 }, { 20, 60, 24, 10, DARK, 15, 3 }),
	AutoNailer = with(gun(RED, DARK), { 53, 24, 10, 16, STEEL, 14, 2 }, { 61, 24, 9, 8, SHINE, 8, 1 }, { 40, 42, 24, 24, DARK, 14, 12, 0, "Disc" }, { 40, 42, 9, 9, YELLOW, 16, 4, 0, "Disc" }, { 30, 10, 26, 6, YELLOW, 6, 2 }),
	-- Trees
	StoneHatchet = with(axe(DARK_WOOD, WOOD, STONE, LIGHT_STONE), { 32, 17, 16, 5, TAN, 12, 1, 35 }, { 32, 17, 16, 5, TAN, 12, 1, -35 }),
	RustyAxe = axe(DARK_WOOD, nil, RUST, DARK_RUST),
	SteelAxe = axe(BLUE, DARK, STEEL, SHINE),
	DoubleAxe = axe(RED, DARK, IRON, SHINE, true),
	Chainsaw = chainsaw(ORANGE, 1),
	BigChainsaw = chainsaw(RED, 1.25),
	-- Rocks and metal
	StonePick = with(pick(DARK_WOOD, WOOD, STONE, LIGHT_STONE, 1), { 32, 16, 16, 5, TAN, 13, 1, 35 }, { 32, 16, 16, 5, TAN, 13, 1, -35 }),
	RustyPickaxe = pick(DARK_WOOD, nil, RUST, DARK_RUST, 1),
	SteelPickaxe = pick(BLUE, DARK, STEEL, SHINE, 1),
	HeavyPickaxe = pick(RED, DARK, IRON, SHINE, 1.25),
	Jackhammer = { turn = 0, grip = { 32, 12 }, { 32, 12, 46, 7, DARK, 7, 3 }, { 32, 20, 14, 12, IRON, 11, 2 }, { 32, 33, 24, 24, YELLOW, 18, 4 }, { 32, 47, 16, 8, DARK, 14, 2 }, { 32, 57, 7, 16, SHINE, 6, 1 } },
	RockDrill = with(gun(RED, DARK), { 50, 24, 8, 24, STEEL, 24, 2, 0, "Tube" }, { 56, 24, 7, 17, SHINE, 17, 2, 0, "Tube" }, { 61, 24, 6, 10, STEEL, 10, 1, 0, "Tube" }, { 34, 40, 7, 16, DARK, 7, 2 }),
	-- Destroy
	SteelCrowbar = { turn = 30, grip = { 27, 44 }, { 27, 36, 8, 46, BLUE, 7, 3 }, { 27, 14, 9, 14, STEEL, 8, 3 }, { 36, 9, 26, 8, STEEL, 8, 3, 5 }, { 48, 13, 11, 8, SHINE, 9, 2, 30 }, { 27, 59, 13, 8, STEEL, 8, 2 } },
	Sledgehammer = { turn = 32, sledgeHandle, sledgeHold, { 32, 15, 48, 22, IRON, 20, 3 }, { 32, 15, 13, 24, RED, 21, 2 } },
	HeavySledgehammer = { turn = 32, heavyHandle, heavyHold, { 32, 16, 50, 28, IRON, 25, 3 }, { 7, 16, 8, 30, SHINE, 27, 3 }, { 57, 16, 8, 30, SHINE, 27, 3 }, { 32, 16, 12, 30, YELLOW, 26, 2 } },
	DemolitionHammer = with(gun(ORANGE, DARK), { 51, 24, 8, 14, DARK, 13, 2 }, { 61, 24, 18, 6, SHINE, 6, 1 }, { 36, 40, 7, 16, DARK, 18, 2 }),
	ConcreteSaw = { turn = -10, grip = { 16, 34 }, { 46, 38, 36, 36, STEEL, 3, 18, 0, "Disc" }, { 46, 38, 11, 11, DARK, 8, 5, 0, "Disc" }, { 42, 26, 34, 12, YELLOW, 9, 5, -20 }, { 17, 40, 28, 20, YELLOW, 14, 4 }, { 15, 25, 24, 6, DARK, 6, 3 }, { 5, 32, 6, 15, DARK, 6, 2 } },
	Dynamite = { turn = 12, grip = { 32, 44 }, { 22, 38, 11, 40, RED, 11, 4 }, { 42, 38, 11, 40, RED, 11, 4 }, { 32, 38, 11, 42, "EF5B45", 13, 4 }, { 32, 38, 34, 8, DARK, 15, 2 }, { 34, 12, 3, 14, TAN, 3, 1, 12 }, { 36, 4, 8, 8, YELLOW, 8, 4, 0, "Ball" } },
	-- Only on buttons
	Strength1 = planks(1), Strength2 = planks(2), Strength3 = planks(3), Strength4 = planks(4),
	Shoes1 = shoe("9A6B45", DARK_WOOD), Shoes2 = shoe(BLUE, "FFF5DE"), Shoes3 = shoe(RED, YELLOW), Shoes4 = shoe(YELLOW, RED),
}

local WHITE, PURPLE = "F1F1F6", "6B3FD1"
local PLUM, VIOLET = "3A2A5E", "*9B5CFF"
for id, shape in {
	GiantHammer = giant(hammer(RED, DARK, IRON, SHINE)),
	DoubleNailGun = double(shapes.NailGun, 9),
	TurboNailer = turbo(with(gun(BLUE, DARK), { 53, 24, 10, 16, STEEL, 14, 2 }, { 61, 24, 9, 8, SHINE, 8, 1 }, { 40, 40, 9, 20, DARK, 8, 3, -14 }), 8, 24),
	ShockHammer = shock(hammer(DARK, BLUE, "*1E9BD8", "*39D5FF")),
	LaserNailer = with(gun(WHITE, DARK), { 51, 24, 6, 14, DARK, 12, 2 }, { 62, 24, 18, 5, "*FF3B4E", 5, 2 }, { 30, 24, 26, 5, "*FF3B4E", 14, 2 }),
	RobotArm = robot({ 52, 21, 13, 27, IRON, 15, 3 }, { 60, 21, 6, 30, STEEL, 18, 2 }),
	GravityHammer = gravity(hammer(PLUM, PURPLE, VIOLET, "*7A3FE0")),
	GoldenRock = golden(shapes.BuildRock),

	GiantAxe = giant(axe(WOOD, DARK, STEEL, SHINE)),
	DoubleChainsaw = double(chainsaw(ORANGE, 1), 9),
	TurboSaw = turbo(chainsaw(BLUE, 1.15), 2, 40),
	ShockAxe = shock(axe(DARK, BLUE, "*1E9BD8", "*39D5FF")),
	LaserSaw = with(chainsaw(WHITE, 1), { 49, 38, 36, 8, "*FF3B4E", 5, 3 }),
	RobotSaw = robot({ 54, 21, 28, 28, STEEL, 3, 14, 0, "Disc" }, { 54, 21, 9, 9, DARK, 8, 4, 0, "Disc" }),
	GravityAxe = gravity(axe(PLUM, PURPLE, VIOLET, "*7A3FE0")),
	GoldenHatchet = golden(shapes.StoneHatchet),

	GiantPickaxe = giant(pick(WOOD, DARK, STEEL, SHINE, 1.15)),
	DoubleJackhammer = double(shapes.Jackhammer, 14),
	TurboDrill = turbo(drill(BLUE, DARK), 8, 24),
	ShockPickaxe = shock(pick(DARK, BLUE, "*1E9BD8", "*39D5FF", 1.1)),
	LaserDrill = with(gun(WHITE, DARK), { 51, 24, 7, 18, DARK, 17, 2 }, { 62, 24, 18, 9, "*4BE36A", 9, 3, 0, "Tube" }, { 30, 24, 26, 5, "*4BE36A", 14, 2 }),
	RobotDrill = robot({ 51, 21, 8, 24, STEEL, 24, 2, 0, "Tube" }, { 58, 21, 7, 16, SHINE, 16, 2, 0, "Tube" }, { 63, 21, 5, 9, STEEL, 9, 1, 0, "Tube" }),
	GravityPickaxe = gravity(pick(PLUM, PURPLE, VIOLET, "*7A3FE0", 1.1)),
	GoldenPick = golden(shapes.StonePick),

	GiantSledge = giant(sledge(WOOD, RED, STEEL, IRON, RED)),
	DoubleDemo = double(shapes.DemolitionHammer, 9),
	RocketHammer = turbo(sledge(WOOD, DARK, RED, SHINE, WHITE), 2, 16),
	ShockSledge = shock(sledge(DARK, BLUE, "*1E9BD8", "*39D5FF", DARK)),
	LaserCutter = with(gun(WHITE, DARK), { 51, 24, 8, 20, DARK, 18, 3 }, { 63, 24, 20, 7, "*FF3B4E", 7, 3 }, { 30, 14, 24, 5, "*FF3B4E", 8, 2 }),
	RobotFist = robot({ 54, 21, 21, 24, RED, 22, 5 }, { 65, 14, 6, 6, IRON, 20, 2 }, { 65, 21, 6, 6, IRON, 20, 2 }, { 65, 28, 6, 6, IRON, 20, 2 }),
	GravityCannon = with(gun(PLUM, DARK), { 56, 13, 20, 6, PURPLE, 7, 2, -12 }, { 56, 35, 20, 6, PURPLE, 7, 2, 12 }, { 60, 24, 14, 14, VIOLET, 14, 7, 0, "Ball" }, { 30, 13, 24, 6, "*C79BFF", 7, 2 }),
	GoldenCrowbar = golden(shapes.SteelCrowbar),

	-- Things to move pieces with: only the buttons. What they really look like is in server/Carts.
	Wheelbarrow = { turn = 0, { 34, 28, 40, 18, RED, 8, 4 }, { 34, 21, 46, 6, DARK_WOOD, 8, 2 }, { 9, 24, 18, 5, WOOD, 6, 2, 12 }, { 20, 43, 5, 16, DARK, 5, 2 }, { 48, 45, 20, 20, DARK, 6, 10 }, { 48, 45, 8, 8, SHINE, 6, 4 } },
	BigWheelbarrow = { turn = 0, { 34, 25, 44, 24, BLUE, 8, 4 }, { 34, 15, 50, 6, DARK, 8, 2 }, { 7, 24, 16, 5, WOOD, 6, 2, 12 }, { 18, 44, 5, 18, DARK, 5, 2 }, { 48, 46, 22, 22, DARK, 6, 11 }, { 48, 46, 9, 9, SHINE, 6, 4 } },
	FlatbedCart = { turn = 0, { 34, 36, 50, 8, WOOD, 8, 2 }, { 9, 24, 5, 30, DARK, 5, 2 }, { 20, 48, 13, 13, DARK, 6, 7 }, { 49, 48, 13, 13, DARK, 6, 7 }, { 36, 27, 38, 8, LIGHT_WOOD, 8, 2 } },
	GiantWheelbarrow = { turn = 0, { 34, 22, 52, 28, ORANGE, 8, 5 }, { 34, 10, 58, 6, DARK, 8, 2 }, { 5, 24, 14, 6, WOOD, 6, 2, 12 }, { 16, 45, 6, 20, DARK, 5, 2 }, { 47, 46, 28, 28, DARK, 6, 14 }, { 47, 46, 11, 11, YELLOW, 6, 5 } },
	TwoStoryCart = { turn = 0, { 34, 41, 50, 7, WOOD, 8, 2 }, { 34, 21, 50, 7, WOOD, 8, 2 }, { 12, 27, 5, 34, DARK, 5, 2 }, { 56, 29, 5, 30, DARK, 5, 2 }, { 34, 33, 34, 8, LIGHT_WOOD, 8, 2 }, { 34, 13, 34, 8, LIGHT_WOOD, 8, 2 }, { 20, 52, 12, 12, DARK, 6, 6 }, { 49, 52, 12, 12, DARK, 6, 6 } },
	MotorCart = { turn = 0, { 38, 36, 44, 10, RED, 8, 3 }, { 12, 42, 18, 6, DARK, 8, 2 }, { 13, 25, 5, 32, STEEL, 5, 2 }, { 13, 10, 16, 5, DARK, 5, 2 }, { 17, 50, 14, 14, DARK, 6, 7 }, { 51, 50, 14, 14, DARK, 6, 7 }, { 40, 26, 32, 9, LIGHT_WOOD, 8, 2 }, { 59, 36, 5, 6, "*FFE95A", 5, 2 } },
	HoverCart = { turn = 0, { 32, 34, 52, 10, WHITE, 8, 4 }, { 32, 24, 36, 9, LIGHT_WOOD, 8, 2 }, { 18, 45, 15, 6, "*39D5FF", 8, 3 }, { 46, 45, 15, 6, "*39D5FF", 8, 3 } },
	LaserLift = { turn = 0, { 32, 26, 50, 8, DARK, 8, 4 }, { 32, 17, 34, 9, LIGHT_WOOD, 8, 2 }, { 17, 44, 5, 28, "*FF3B4E", 5, 2 }, { 32, 44, 5, 28, "*FF3B4E", 5, 2 }, { 47, 44, 5, 28, "*FF3B4E", 5, 2 } },
	RobotHelper = { turn = 0, { 32, 40, 30, 26, SHINE, 8, 5 }, { 32, 18, 24, 17, STEEL, 8, 5 }, { 27, 18, 5, 6, "*39D5FF", 8, 2 }, { 38, 18, 5, 6, "*39D5FF", 8, 2 }, { 32, 6, 4, 8, ORANGE, 4, 2 }, { 11, 38, 8, 20, ORANGE, 6, 3 }, { 53, 38, 8, 20, ORANGE, 6, 3 }, { 32, 57, 34, 8, DARK, 8, 4 } },
	GravityGlove = { turn = 0, { 32, 44, 26, 26, PLUM, 8, 6 }, { 32, 58, 22, 8, PURPLE, 8, 3 }, { 21, 28, 6, 14, PLUM, 6, 3 }, { 29, 25, 6, 17, PLUM, 6, 3 }, { 37, 25, 6, 17, PLUM, 6, 3 }, { 45, 29, 6, 13, PLUM, 6, 3 }, { 32, 43, 12, 12, VIOLET, 8, 6 }, { 32, 9, 22, 7, "*C79BFF", 6, 2, 8 } },
	GoldenGloves = { turn = 0, { 32, 44, 28, 26, "F7C531", 8, 6 }, { 32, 58, 24, 8, "E3A21C", 8, 3 }, { 21, 27, 6, 16, "FFE07A", 6, 3 }, { 29, 24, 6, 19, "FFE07A", 6, 3 }, { 37, 24, 6, 19, "FFE07A", 6, 3 }, { 45, 28, 6, 15, "FFE07A", 6, 3 }, { 50, 44, 8, 13, "F7C531", 6, 3, 25 } },
} do
	shapes[id] = shape
end

return shapes
