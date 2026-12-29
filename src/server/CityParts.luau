-- What gets added to the city's towers so you can go inside, and the bits they break into.
--
--   Walls    Rebuilt as a solid frame with a separate glass pane. In the model the whole wall is
--            see-through, frame and all, so its back showed through its front.
--   Doors    The two front door walls get a real opening, and a glass door each that slides into
--            the wall. The doors move on each player's side (client/CityDoors).
--   Stairs   Up through a hole in every floor, all the way to the roof.
--   Rubble   Every kind of piece is broken once when the server starts: frames, plaster, glass and
--            concrete, in the building's own colours. CitySmash copies those bits.
--
-- The window and door walls follow the measurements and the paint in blender/office_towers.py. If
-- those change there, change them here too.
local CollectionService = game:GetService("CollectionService")
local GeometryService = game:GetService("GeometryService")
local ServerStorage = game:GetService("ServerStorage")

local CityParts = {}

local FLOOR = 12
local DOOR_COLUMN = 9.6 -- how far the columns by the doors are from the middle
local Fidelity = Enum.CollisionFidelity

-- Paint, by its number in office_towers.py.
local SHARED = { [4] = "6D747B", [6] = "C0AE9B", [7] = "EDF0E8", [8] = "FFCA62", [10] = "958A81" }
-- Every tower comes in a few looks. The first is the model's own. `paint` is 0 the walls, 1 the
-- light trim, 2 the base, 3 the window frames. `tint` colours the painted glass, and `sheet` says
-- whose glass it is; `glass` and `shine` are the same colours for the broken bits.
type Look = { name: string, paint: { [number]: string }, glass: Color3, shine: Color3, tint: Color3?, sheet: string?, own: boolean?, sill: number, top: number, jamb: number }
local LOOKS: { [string]: { Look } } = {
	OfficeTowerGlass = {
		{ name = "Teal", own = true, paint = { [0] = "E5D7C5", [1] = "FCF1E1", [2] = "AA9584", [3] = "356064" }, glass = Color3.fromRGB(11, 154, 161), shine = Color3.fromRGB(18, 203, 207) },
		{ name = "Graphite", paint = { [0] = "4F565F", [1] = "77808A", [2] = "33383E", [3] = "23272C" }, glass = Color3.fromRGB(11, 112, 177), shine = Color3.fromRGB(18, 148, 228), tint = Color3.new(1, 0.73, 1.1) },
		{ name = "Bronze", paint = { [0] = "8E5F41", [1] = "B98459", [2] = "5C3D2A", [3] = "3B2A20" }, glass = Color3.fromRGB(150, 118, 76), shine = Color3.fromRGB(210, 159, 101), tint = Color3.new(2.5, 1.5, 0.75), sheet = "OfficeTowerConcrete" },
		{ name = "Emerald", paint = { [0] = "F2F0E6", [1] = "FFFFFF", [2] = "B9BDB4", [3] = "2F5A45" }, glass = Color3.fromRGB(16, 146, 89), shine = Color3.fromRGB(27, 193, 114), tint = Color3.new(1.5, 0.95, 0.55) },
	},
	OfficeTowerConcrete = {
		{ name = "Tan", own = true, paint = { [0] = "DCAB70", [1] = "F4C98E", [2] = "AE7245", [3] = "394553" }, glass = Color3.fromRGB(60, 79, 101), shine = Color3.fromRGB(84, 106, 135) },
		{ name = "Slate", paint = { [0] = "7F8C9B", [1] = "A9B5C2", [2] = "56606C", [3] = "2B323A" }, glass = Color3.fromRGB(60, 79, 101), shine = Color3.fromRGB(84, 106, 135) },
		{ name = "Cream", paint = { [0] = "F1E7D3", [1] = "FFFFFF", [2] = "5D8A86", [3] = "3F6E6A" }, glass = Color3.fromRGB(54, 103, 121), shine = Color3.fromRGB(76, 138, 162), tint = Color3.new(0.9, 1.3, 1.2) },
		{ name = "Terracotta", paint = { [0] = "CB7154", [1] = "E59A78", [2] = "83432F", [3] = "3A2A28" }, glass = Color3.fromRGB(60, 79, 101), shine = Color3.fromRGB(84, 106, 135) },
		{ name = "Sage", paint = { [0] = "93A47F", [1] = "BAC8A6", [2] = "61704F", [3] = "2F3A2C" }, glass = Color3.fromRGB(60, 79, 101), shine = Color3.fromRGB(84, 106, 135) },
	},
}
local SHAPES = {
	OfficeTowerGlass = { sill = 0.54, top = 11.46, jamb = 0.61 },
	OfficeTowerConcrete = { sill = 1.55, top = 10.45, jamb = 1.05 },
}
for name, list in LOOKS do
	for _, look in list do
		for key, value in SHAPES[name] do
			(look :: any)[key] = value
		end
	end
end

-- The buildings from blender/city_blocks.py. Their walls, glass and doors are ready to use, so they
-- only need stairs at most. `stairs` is where those go, compared to HOLE below, and `last` the highest floor
-- that has them. The colours are for broken glass, and for the crumbs that fly off.
local KITS = {
	BrickTower = { stairs = Vector3.new(-7, 0, -11), last = 14, glass = Color3.fromRGB(60, 79, 101), shine = Color3.fromRGB(84, 106, 135), chips = { "9E4834", "F2D3A5" } },
	-- The gold crown covers its roof.
	SteppedTower = { stairs = Vector3.new(-7, 0, -11), last = 11, glass = Color3.fromRGB(11, 154, 161), shine = Color3.fromRGB(18, 203, 207), chips = { "DDC9A9", "F8E7CA" } },
	-- No stairs: you use the ramps.
	ParkingGarage = { chips = { "C2B4A5", "A09387" } },
	-- From blender/small_shops.py. One texture sheet per colour; the glass is the same in all of them.
	CornerStore = {
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://129803376079045", chips = { "FFB03A", "D93A3A" } }, -- yellow
			{ sheet = "rbxassetid://122674336322292", chips = { "2FA8A0", "F08A3C" } }, -- teal
			{ sheet = "rbxassetid://102405373776777", chips = { "B4492F", "4E9A5A" } }, -- brick red
		},
	},
	-- The sign on the roof is blank in the model, so the word is added here.
	Diner = {
		sign = "DINER",
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://102910086880559", chips = { "FFE5BC", "00999F" } }, -- cream
			{ sheet = "rbxassetid://106125129730770", chips = { "8FD1C6", "246F78" } }, -- teal
			{ sheet = "rbxassetid://116636971261976", chips = { "FFD879", "C65436" } }, -- yellow
		},
	},
	Warehouse = {
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://83688503488848", chips = { "C56944", "505562" } }, -- orange
			{ sheet = "rbxassetid://108675568579337", chips = { "59816A", "505562" } }, -- green
			{ sheet = "rbxassetid://139981003074353", chips = { "AB4338", "505562" } }, -- red
		},
	},
	FireStation = {
		sign = { word = "FIRE STATION", color = Color3.fromRGB(174, 36, 46) },
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://124575018525322", chips = { "BE3638", "F5F1EC" } }, -- red
			{ sheet = "rbxassetid://116043918405952", chips = { "CE8752", "F5F1EC" } }, -- tan
			{ sheet = "rbxassetid://124951373695558", chips = { "687788", "F5F1EC" } }, -- slate
		},
	},
	Bank = {
		sign = { word = "BANK" },
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://137717984071813", chips = { "EACFA8", "285843" } }, -- green
			{ sheet = "rbxassetid://93367413040412", chips = { "D2D5D9", "283E65" } }, -- navy
			{ sheet = "rbxassetid://100232712055115", chips = { "E2B797", "742D42" } }, -- burgundy
		},
	},
	MovieTheater = {
		sign = { word = "MOVIES", low = 0.72 }, -- under the bulbs
		posters = { -- the pictures are in blender/posters
			"rbxassetid://126948862516243", -- Rent Is Due
			"rbxassetid://102334530964193", -- Crowbar 2
			"rbxassetid://84124147525389", -- Love at First Hammer
			"rbxassetid://138647940069090", -- Attack of the Giant Wheelbarrow
			"rbxassetid://137880239034634", -- My Landlord Is a Raccoon
			"rbxassetid://119228515007508", -- The Last Brick
		},
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://116161900266739", chips = { "8D2332", "E8AE40" } }, -- red
			{ sheet = "rbxassetid://99960381469755", chips = { "392D60", "EEC469" } }, -- indigo
			{ sheet = "rbxassetid://101265418038902", chips = { "136365", "F4B757" } }, -- teal
		},
	},
	Arcade = {
		sign = { word = "ARCADE" },
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://118138251702455", chips = { "512758", "FF328F" } }, -- purple
			{ sheet = "rbxassetid://97541172699293", chips = { "202E68", "26BDFF" } }, -- blue
			{ sheet = "rbxassetid://87554301027358", chips = { "40213E", "FF6B39" } }, -- plum
		},
	},
	PoliceStation = {
		sign = { word = "POLICE", color = Color3.fromRGB(35, 59, 99) },
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://128627580892181", chips = { "233B63", "F4F0E6" } }, -- navy
			{ sheet = "rbxassetid://114640786428812", chips = { "45546D", "E3EBF4" } }, -- slate
			{ sheet = "rbxassetid://89016211901679", chips = { "17263E", "B7CBDF" } }, -- midnight
		},
	},
	DonutShop = {
		sign = { word = "DONUTS" },
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://113032244371510", chips = { "FFE8CB", "F26FA7" } }, -- pink
			{ sheet = "rbxassetid://82780591206913", chips = { "FFE6E8", "D95390" } }, -- berry
			{ sheet = "rbxassetid://135144106944721", chips = { "FFF2D9", "F792B7" } }, -- peach
		},
	},
	PizzaPlace = {
		sign = { word = "PIZZA", color = Color3.fromRGB(190, 48, 42) },
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://83388329109638", chips = { "D64E42", "39834E" } }, -- red
			{ sheet = "rbxassetid://101066011788838", chips = { "F4E5C7", "42794F" } }, -- cream
			{ sheet = "rbxassetid://135976326793027", chips = { "A9C19A", "306944" } }, -- green
		},
	},
	BowlingAlley = {
		sign = { word = "BOWLING" },
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://89096639819482", chips = { "32BCB9", "FF8544" } }, -- turquoise
			{ sheet = "rbxassetid://77844398931019", chips = { "64CEC4", "EC713A" } }, -- mint
			{ sheet = "rbxassetid://84819961701398", chips = { "278D9E", "FAB362" } }, -- lagoon
		},
	},
	-- The stairs go in the back corner, between the walls and the column.
	BrickApartments = {
		stairs = Vector3.new(-8.3, 0, -12), last = 3,
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://97329623790837", chips = { "C55235", "888993" } }, -- red
			{ sheet = "rbxassetid://137203452507115", chips = { "D4A26E", "888993" } }, -- tan
			{ sheet = "rbxassetid://70528026392829", chips = { "744330", "888993" } }, -- brown
		},
	},
	-- Two tall signs, one on each upper floor.
	Hotel = {
		stairs = Vector3.new(-8.3, 0, -12), last = 3,
		sign = { down = { [3] = "GRAND", [2] = "HOTEL" } },
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://74436311004072", chips = { "F0DFC1", "A43C55" } }, -- red
			{ sheet = "rbxassetid://137550619639126", chips = { "F6EAD0", "52765E" } }, -- sage
			{ sheet = "rbxassetid://113536584370446", chips = { "E8D7B6", "385A84" } }, -- blue
		},
	},
	Hospital = {
		stairs = Vector3.new(-8.3, 0, -12), last = 3,
		sign = { word = "HOSPITAL" },
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://135347629783676", chips = { "F2F6F8", "347CB8" } }, -- blue
			{ sheet = "rbxassetid://70916760289080", chips = { "E8F3FD", "4D91D3" } }, -- glacier
			{ sheet = "rbxassetid://120407334634011", chips = { "FCF9F1", "3B849B" } }, -- ivory
		},
	},
	School = {
		stairs = Vector3.new(-8.3, 0, -12), last = 3,
		sign = { word = "SCHOOL", color = Color3.fromHex("8C403B") },
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://124166412774111", chips = { "AB4B3F", "F0D7A4" } }, -- brick
			{ sheet = "rbxassetid://137108056115379", chips = { "C1664D", "F6E5C6" } }, -- clay
			{ sheet = "rbxassetid://105181530741282", chips = { "8C403B", "EAD0A8" } }, -- russet
		},
	},
	Library = {
		stairs = Vector3.new(-8.3, 0, -12), last = 3,
		sign = { word = "LIBRARY" },
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://76500306527677", chips = { "E8DBC0", "2F5D57" } }, -- green
			{ sheet = "rbxassetid://134496239481162", chips = { "DFE3DF", "405879" } }, -- pearl
			{ sheet = "rbxassetid://98300254442778", chips = { "DDCAA7", "74515B" } }, -- limestone
		},
	},
	TownHouses = {
		stairs = Vector3.new(-8.3, 0, -12), last = 3,
		sign = { word = "TOWN HOUSES" },
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://119852105047189", chips = { "B2CDB9", "E7B398" } }, -- sage and peach
			{ sheet = "rbxassetid://121653685623461", chips = { "AFC7E1", "E7CD94" } }, -- blue and yellow
			{ sheet = "rbxassetid://77707124239746", chips = { "E1B3C1", "B9CCD8" } }, -- pink and gray
		},
	},
	GasStation = {
		sign = { word = "GAS" },
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://89309149747924", chips = { "E7E6DA", "E86D37" } }, -- orange
			{ sheet = "rbxassetid://70897707812265", chips = { "F0DBB6", "338968" } }, -- sand
			{ sheet = "rbxassetid://129181661333673", chips = { "D9E5EA", "287A9B" } }, -- harbor
		},
	},
	BurgerPlace = {
		sign = { word = "BURGERS" },
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://130029745535280", chips = { "F5C66B", "B94745" } }, -- yellow
			{ sheet = "rbxassetid://74636188255850", chips = { "F8E5BB", "A64D35" } }, -- vanilla
			{ sheet = "rbxassetid://123038042305921", chips = { "E6A879", "902E45" } }, -- sunset
		},
	},
	IceCreamShop = {
		sign = { word = "ICE CREAM" },
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://83589119734558", chips = { "C5DDF4", "7053AA" } }, -- blue
			{ sheet = "rbxassetid://131163308906377", chips = { "CEECD9", "A75281" } }, -- mint
			{ sheet = "rbxassetid://70612527715510", chips = { "F4DEC8", "D27353" } }, -- creamsicle
		},
	},
	PetStore = {
		sign = { word = "PETS" },
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://87831313606230", chips = { "8CB76E", "EBCB64" } }, -- green
			{ sheet = "rbxassetid://92732536717500", chips = { "74B8AC", "F0BD75" } }, -- lagoon
			{ sheet = "rbxassetid://93613840023930", chips = { "C3AFE0", "F0CC79" } }, -- lilac
		},
	},
	ToyStore = {
		sign = { word = "TOYS" },
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://85777751805250", chips = { "EF8D7D", "3B64A4" } }, -- coral
			{ sheet = "rbxassetid://93452911693045", chips = { "F0BED0", "7658AD" } }, -- bubblegum
			{ sheet = "rbxassetid://80872053464792", chips = { "F3DA7B", "3E927E" } }, -- lemon
		},
	},
	Gym = {
		sign = { word = "GYM", color = Color3.fromHex("2C3136") },
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://135144188431280", chips = { "2C3136", "B5E04D" } }, -- lime
			{ sheet = "rbxassetid://110554856832035", chips = { "293B56", "F6A54D" } }, -- navy
			{ sheet = "rbxassetid://101357469929240", chips = { "4D5054", "45CAA5" } }, -- iron
		},
	},
	Laundromat = {
		sign = { word = "LAUNDRY", color = Color3.fromHex("24486D") },
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://76074774969692", chips = { "A9D8D7", "3275A5" } }, -- aqua
			{ sheet = "rbxassetid://133661389170267", chips = { "D5DDE6", "635B9C" } }, -- pearl
			{ sheet = "rbxassetid://76596661618444", chips = { "E8E2C7", "4B9C7B" } }, -- fresh
		},
	},
	CarWash = {
		sign = { word = "CAR WASH", color = Color3.fromHex("263447") },
		glass = Color3.fromRGB(38, 122, 170), shine = Color3.fromRGB(86, 176, 214),
		looks = {
			{ sheet = "rbxassetid://136908273426755", chips = { "399FD0", "F4F5EE" } }, -- blue
			{ sheet = "rbxassetid://75979587286124", chips = { "42BBAF", "F4F5EE" } }, -- aqua
			{ sheet = "rbxassetid://133587441066015", chips = { "9290CB", "F4F5EE" } }, -- lilac
		},
	},
}

function CityParts.looks(name: string): { any }
	return LOOKS[name] or (KITS[name] and KITS[name].looks) or { KITS[name] }
end
local SHARED_LOOK = LOOKS.OfficeTowerGlass[1] -- concrete and metal are the same in every look
-- Which paint the loose trim outside gets.
local TRIM = { Coping = 0, Canopy = 0, Steps = 2 }

local function paint(look, number: number): Color3
	return Color3.fromHex(look.paint[number] or SHARED[number])
end

local function box(size: Vector3, frame: CFrame, color: Color3): Part
	local part = Instance.new("Part")
	part.Anchored, part.CanTouch = true, false
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part.Material = Enum.Material.SmoothPlastic
	part.Size, part.CFrame, part.Color = size, frame, color
	return part
end

local function helper(part: BasePart, parent: BasePart)
	part:SetAttribute("Helper", true)
	part:SetAttribute("Floor", parent:GetAttribute("Floor"))
	part.Parent = parent
end

-- Boxes joined into one part that keeps their colours, with its middle in the middle.
local function join(boxes: { BasePart }, fidelity: Enum.CollisionFidelity): BasePart
	local first = boxes[1]
	first.Parent = ServerStorage -- it has to be in the game to be joined
	local ok, result = pcall(function()
		return first:UnionAsync({ table.unpack(boxes, 2) }, fidelity)
	end)
	for _, part in boxes do
		part:Destroy()
	end
	if not ok then
		error(result)
	end
	result.Anchored, result.CanTouch = true, false
	return result
end

------------------------------------------------------------------------------------------
-- Walls: 14 wide, 12 high, 1 deep, with the front facing -Z
------------------------------------------------------------------------------------------

-- `left` and `right` are measured from the left edge as you look at the front, `low` and `high` from
-- the bottom, `front` and `back` from the front.
local function slice(left, right, low, high, front, back, color: Color3): Part
	return box(
		Vector3.new(right - left, high - low, back - front),
		CFrame.new(7 - (left + right) / 2, (low + high) / 2 - FLOOR / 2, (front + back) / 2 - 0.5),
		color
	)
end

-- Where the glass is.
local function opening(look, kind: string)
	if kind == "DoorL" then
		return 6.2, 13.76, 0, 9.25
	elseif kind == "DoorR" then
		return 0.24, 7.8, 0, 9.25
	elseif kind == "Lobby" then
		return look.jamb, 14 - look.jamb, 1.65, 9.25
	end
	return look.jamb, 14 - look.jamb, look.sill, look.top
end

local function frameAround(look, left, right, low, high): { Part }
	local trim = paint(look, 3)
	return {
		slice(left, left + 0.19, low, high, 0.29, 0.6, trim),
		slice(right - 0.19, right, low, high, 0.29, 0.6, trim),
		slice(left + 0.19, right - 0.19, low, low + 0.2, 0.29, 0.6, trim),
		slice(left + 0.19, right - 0.19, high - 0.2, high, 0.29, 0.6, trim),
	}
end

-- A wall without its glass. With `open`, a door wall has no door frame and no post in the middle.
local function wall(look, kind: string, open: boolean?): { BasePart }
	local left, right, low, high = opening(look, kind)
	local door = kind == "DoorL" or kind == "DoorR"
	if open then
		left, right = if kind == "DoorL" then left else 0, if kind == "DoorL" then 14 else right
	end
	local parts = {}
	local function add(l, r, b, t, front, back, color)
		if r - l > 0.01 and t - b > 0.01 then
			table.insert(parts, slice(l, r, b, t, front, back, paint(look, color)))
		end
	end
	add(0, 14, high, FLOOR, 0.09, 0.78, 0)
	add(0, 14, high, FLOOR, 0.78, 1, 7)
	add(0, 14, 11.53, FLOOR, 0, 0.09, 1)
	add(0, 14, 0, low, 0.09, 0.78, 0)
	add(0, 14, 0, low, 0.78, 1, 7)
	if not door then
		add(0, 14, 0, 0.43, 0, 0.09, 2)
	end
	for _, side in { { 0, left }, { right, 14 } } do
		add(side[1], side[2], low, high, 0.08, 0.78, 0)
		add(side[1], side[2], low, high, 0.78, 1, 7)
	end
	if door then
		local lamp = if kind == "DoorL" then 9.9 else 4.1
		add(lamp - 1.55, lamp + 1.55, 9.63, 10.24, 0.01, 0.09, 8)
	end
	if not open then
		for _, part in frameAround(look, left, right, low, high) do
			table.insert(parts, part)
		end
	end
	return parts
end

-- Glass with the painted reflection of the model's windows, straight from the texture sheet.
local function glassPane(left, right, low, high, front, back, sheet: string, tint: Color3?): Part
	local pane = slice(left, right, low, high, front, back, Color3.new(1, 1, 1))
	pane.Transparency, pane.CastShadow = 1, false
	local width, height = pane.Size.X / 0.988, pane.Size.Y / 0.738
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local texture = Instance.new("Texture")
		texture.Face = face
		texture.Texture = sheet
		texture.Color3 = tint or Color3.new(1, 1, 1)
		texture.StudsPerTileU, texture.StudsPerTileV = width, height
		texture.OffsetStudsU, texture.OffsetStudsV = 0.006 * width, 0.006 * height
		texture.Parent = pane
	end
	return pane
end

-- The same wall as in the model, with a solid frame. Made once per kind and width, then copied.
local function windowWall(look, kind: string, width: number, sheet: string): BasePart
	local new = join(wall(look, kind), Fidelity.Box)
	local narrow = Vector3.new(width / 14, 1, 1)
	new.Size *= narrow
	local left, right, low, high = opening(look, kind)
	left, right = 7 + (left - 7) * narrow.X, 7 + (right - 7) * narrow.X
	local pane = glassPane(left, right, low, high, 0.42, 0.5, sheet, look.tint)
	pane.Name = "Pane" -- falls with its wall (see CitySmash)
	pane.CanCollide, pane.CanQuery = false, false
	helper(pane, new)
	return new
end

-- A door wall you can walk through, in place of the model's own.
local function doorWall(look, kind: string, old: BasePart, sheet: string): BasePart
	local new = join(wall(look, kind, true), Fidelity.PreciseConvexDecomposition)
	new.Name, new.CFrame = old.Name, old.CFrame
	for name, value in old:GetAttributes() do
		new:SetAttribute(name, value)
	end
	-- The door: 7.8 wide, up against the other one in the middle.
	local leftHand = kind == "DoorL"
	local left, right = if leftHand then 6.2 else 0, if leftHand then 14 else 7.8
	local bars = frameAround(look, left, right, 0, 9.25)
	local handle = if leftHand then 13.1 else 0.9
	table.insert(bars, slice(handle - 0.2, handle + 0.2, 3.4, 5.9, 0.12, 0.8, paint(look, 1)))
	local frame = join(bars, Fidelity.Box)
	frame.Name = "DoorFrame"
	frame.CanCollide, frame.CanQuery = false, false
	local pane = glassPane(left, right, 0, 9.25, 0.42, 0.5, sheet, look.tint)
	pane.Name = "DoorGlass"
	for _, part in { frame, pane } do
		part.CFrame = old.CFrame * part.CFrame
		part:SetAttribute("Slide", if leftHand then 6 else -6) -- along the wall's X when it opens
		helper(part, new)
		CollectionService:AddTag(part, "CityDoor")
	end
	return new
end

------------------------------------------------------------------------------------------
-- Stairs: two flights with a landing halfway, in the back corner of every floor
------------------------------------------------------------------------------------------

local HOLE = { x = 14, width = 11, front = 12, back = 26 } -- studs, from the middle of the building
local STEPS = 8 -- per flight
local RISE = FLOOR / 2 / STEPS
local WIDE = 4.75 -- a flight
local LANDING = HOLE.front + 0.5 + STEPS

local function stairs(look): BasePart
	local concrete, trim, metal = paint(look, 6), paint(look, 10), paint(look, 4)
	local parts = {}
	local function add(x1, x2, y1, y2, z1, z2, color)
		table.insert(parts, box(Vector3.new(x2 - x1, y2 - y1, z2 - z1), CFrame.new((x1 + x2) / 2, (y1 + y2) / 2, (z1 + z2) / 2), color))
	end
	local function bar(from: Vector3, to: Vector3, thick: number)
		table.insert(parts, box(Vector3.new(thick, thick, (to - from).Magnitude), CFrame.lookAt((from + to) / 2, to), metal))
	end
	local up, down = HOLE.x + 0.25, HOLE.x - 0.25 -- the first flight is on the +X side, the second on the other
	for i = 1, STEPS do
		local z = HOLE.front + 0.5 + i - 1
		add(up, up + WIDE, math.max(i * RISE - 1.3, 0), i * RISE - 0.15, z, z + 1, trim)
		add(up, up + WIDE, i * RISE - 0.15, i * RISE, z - 0.12, z + 1, concrete)
		local top, back = FLOOR / 2 + i * RISE, LANDING - i + 1
		add(down - WIDE, down, top - 1.3, top - 0.15, back - 1, back, trim)
		add(down - WIDE, down, top - 0.15, top, back - 1, back + 0.12, concrete)
	end
	add(down - WIDE, up + WIDE, FLOOR / 2 - 0.7, FLOOR / 2 - 0.15, LANDING, HOLE.back, trim)
	add(down - WIDE, up + WIDE, FLOOR / 2 - 0.15, FLOOR / 2, LANDING, HOLE.back, concrete)
	add(down - WIDE, down, FLOOR - 0.7, FLOOR, HOLE.front, HOLE.front + 0.5, concrete)
	-- Handrails up the middle.
	local low, high = HOLE.front + 0.7, LANDING + 0.3
	for _, rail in { { up + 0.15, 0.75, FLOOR / 2 + 0.2 }, { down - 0.15, FLOOR, FLOOR / 2 + 0.55 } } do
		bar(Vector3.new(rail[1], rail[2] + 2.7, low), Vector3.new(rail[1], rail[3] + 2.7, high), 0.22)
		for _, share in { 0, 0.5, 1 } do
			local y, z = rail[2] + (rail[3] - rail[2]) * share, low + (high - low) * share
			add(rail[1] - 0.09, rail[1] + 0.09, y - 0.8, y + 2.7, z - 0.09, z + 0.09, metal)
		end
	end
	-- The edge of the hole above, and a railing round it.
	local x1, x2 = HOLE.x - HOLE.width / 2, HOLE.x + HOLE.width / 2
	for _, x in { x1, x2 } do
		local inward = if x == x1 then 0.2 else -0.2
		add(math.min(x, x + inward), math.max(x, x + inward), FLOOR - 1.02, FLOOR + 0.12, HOLE.front, HOLE.back, concrete)
		add(x + inward / 2 - 0.11, x + inward / 2 + 0.11, FLOOR + 2.6, FLOOR + 2.82, HOLE.front, HOLE.back, metal)
		add(x + inward / 2 - 0.07, x + inward / 2 + 0.07, FLOOR + 1.3, FLOOR + 1.44, HOLE.front, HOLE.back, metal)
		for _, z in { HOLE.front + 0.1, (HOLE.front + HOLE.back) / 2, HOLE.back - 0.1 } do
			add(x + inward / 2 - 0.1, x + inward / 2 + 0.1, FLOOR, FLOOR + 2.7, z - 0.1, z + 0.1, metal)
		end
	end
	add(x1, x2, FLOOR - 1.02, FLOOR + 0.12, HOLE.back - 0.2, HOLE.back, concrete)
	add(x1, x2, FLOOR + 2.6, FLOOR + 2.82, HOLE.back - 0.21, HOLE.back, metal)
	add(x1, x2, FLOOR - 1.02, FLOOR, HOLE.front, HOLE.front + 0.5, concrete)

	local whole = join(parts, Fidelity.Box)
	whole.Name = "Stairs"
	whole.CanCollide, whole.CanQuery = false, false
	return whole
end

-- What you really walk on: smooth ramps, and walls where the railings are.
local function walkways(): { Part }
	local parts = {}
	local function add(size: Vector3, frame: CFrame)
		local part = box(size, frame, Color3.new(1, 1, 1))
		part.Name, part.Transparency, part.CastShadow = "Walk", 1, false
		table.insert(parts, part)
	end
	local function ramp(x: number, from: Vector2, to: Vector2) -- from and to are (z, y)
		local a, b = Vector3.new(x, from.Y, from.X), Vector3.new(x, to.Y, to.X)
		add(Vector3.new(WIDE, 0.6, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, -0.3, 0))
	end
	local half = FLOOR / 2
	ramp(HOLE.x + 0.25 + WIDE / 2, Vector2.new(HOLE.front - 0.5, 0), Vector2.new(LANDING - 1, half))
	ramp(HOLE.x - 0.25 - WIDE / 2, Vector2.new(LANDING + 1, half), Vector2.new(HOLE.front + 1.5, FLOOR))
	add(Vector3.new(WIDE * 2 + 0.5, 0.6, HOLE.back - LANDING + 1), CFrame.new(HOLE.x, half - 0.3, (HOLE.back + LANDING - 1) / 2))
	add(Vector3.new(WIDE, 0.6, 1.6), CFrame.new(HOLE.x - 0.25 - WIDE / 2, FLOOR - 0.3, HOLE.front + 0.75))
	for _, side in { -1, 1 } do
		add(Vector3.new(0.5, 3, HOLE.back - HOLE.front), CFrame.new(HOLE.x + side * (HOLE.width / 2 - 0.1), FLOOR + 1.5, (HOLE.front + HOLE.back) / 2))
	end
	add(Vector3.new(HOLE.width, 3, 0.4), CFrame.new(HOLE.x, FLOOR + 1.5, HOLE.back - 0.1))
	-- The handrails up the middle, one along each flight.
	local function fence(x: number, from: Vector2, to: Vector2)
		local a, b = Vector3.new(x, from.Y, from.X), Vector3.new(x, to.Y, to.X)
		add(Vector3.new(0.4, 2.8, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, 1.1, 0))
	end
	fence(HOLE.x + 0.4, Vector2.new(HOLE.front + 0.5, 0.75), Vector2.new(LANDING + 0.3, half + 0.4))
	fence(HOLE.x - 0.4, Vector2.new(LANDING + 0.3, half + 0.4), Vector2.new(HOLE.front + 0.5, FLOOR + 0.2))
	return parts
end

------------------------------------------------------------------------------------------
-- Rubble
------------------------------------------------------------------------------------------

export type Bit = { part: BasePart, frame: CFrame }
local broken: { [string]: { Bit } } = {}
local rng = Random.new(7)

-- Points spread over a box, a bit untidy. Each becomes one bit.
local function sites(size: Vector3, across: number, up: number, deep: number): { Vector3 }
	local list = {}
	for x = 1, across do
		for y = 1, up do
			for z = 1, deep do
				table.insert(list, Vector3.new(
					((x - 0.5) / across - 0.5 + (if across > 1 then rng:NextNumber(-0.3, 0.3) / across else 0)) * size.X,
					((y - 0.5) / up - 0.5 + (if up > 1 then rng:NextNumber(-0.3, 0.3) / up else 0)) * size.Y,
					((z - 0.5) / deep - 0.5 + (if deep > 1 then rng:NextNumber(-0.3, 0.3) / deep else 0)) * size.Z
				))
			end
		end
	end
	return list
end

-- Breaks `whole` (standing in the piece's own space) and adds the bits to `list`.
local function shatter(list: { Bit }, whole: BasePart, points: { Vector3 }, transparency: number?)
	local frame = whole.CFrame
	for i, point in points do
		points[i] = whole.CFrame * point
	end
	-- One bit per point: the few slivers that aren't connected stay with it.
	local bits = GeometryService:FragmentAsync(whole, points, { CollisionFidelity = Fidelity.Box, SplitApart = false })
	for _, item in bits do
		local part = item.Instance :: BasePart
		part.Name = "Rubble"
		part.Material = Enum.Material.SmoothPlastic
		part.Transparency = transparency or 0
		table.insert(list, { part = part, frame = part.CFrame })
	end
	whole:Destroy()
	return frame
end

-- Breaks a pane of glass with its painted reflection.
local function breakGlass(list: { Bit }, look, pane: Part)
	-- The bright stripe runs from the bottom left to the top right.
	local width, height = pane.Size.X, pane.Size.Y
	local along = Vector2.new(0.71 * width, height)
	local stripe = box(Vector3.new(0.23 * width * height / along.Magnitude, 40, 0.1), pane.CFrame * CFrame.new(-0.03 * width + 0.1, 0, 0) * CFrame.Angles(0, 0, math.atan2(along.X, along.Y)), look.shine)
	local keep = box(Vector3.new(width, height, 1), pane.CFrame, look.shine)
	local inside = GeometryService:IntersectAsync(stripe, { keep }, { SplitApart = false })
	local glass: BasePart = pane
	if inside[1] then
		glass = GeometryService:UnionAsync(pane, inside, { SplitApart = false })[1]
	end
	shatter(list, glass, sites(Vector3.new(width, height, 0), 3, 2, 1), 0.35)
end

local function breakWall(look, kind: string): { Bit }
	local list = {}
	local frame = join(wall(look, kind), Fidelity.Box)
	shatter(list, frame, sites(Vector3.new(14, 12, 1), 4, 3, 1))
	local left, right, low, high = opening(look, kind)
	local pane = slice(left, right, low, high, 0.45, 0.53, look.glass)
	breakGlass(list, look, pane)
	return list
end

-- The bits of a piece, with their places in its own space. Nil until they're ready.
function CityParts.bits(piece: BasePart): { Bit }?
	local key = piece:GetAttribute("Breaks")
	return key and broken[key]
end

local function run(name: string, jobs: { [string]: () -> { Bit } })
	for kind, job in jobs do
		local ok, result = pcall(job)
		if ok then
			broken[name .. "/" .. kind] = result
		else
			warn(`No rubble for {name} {kind}: {result}`)
		end
		task.wait()
	end
end

-- The walls of one look.
local function prepareWalls(name: string, look: Look)
	local jobs = {}
	for _, kind in { "Window", "Lobby", "DoorL", "DoorR" } do
		jobs[kind] = function()
			return breakWall(look, kind)
		end
	end
	run(name, jobs)
end

-- What every tower has.
local function prepareShared(stair: BasePart)
	run("Shared", {
		Column = function()
			local list = {}
			shatter(list, box(Vector3.new(2.4, 11, 2.4), CFrame.identity, paint(SHARED_LOOK, 6)), sites(Vector3.new(2.4, 11, 2.4), 1, 4, 1))
			return list
		end,
		Slab = function()
			local list = {}
			shatter(list, box(Vector3.new(27, 1, 27), CFrame.identity, paint(SHARED_LOOK, 10)), sites(Vector3.new(27, 1, 27), 3, 1, 2))
			return list
		end,
		Stairs = function()
			local list, copy = {}, stair:Clone()
			copy:ClearAllChildren()
			copy.CFrame = CFrame.identity
			shatter(list, copy, sites(copy.Size, 2, 2, 2))
			return list
		end,
	})
end

------------------------------------------------------------------------------------------

local flightOfStairs: BasePart? = nil -- made once, then copied
local cutSlabs: { [string]: BasePart } = {}

-- Puts stairs on every floor up to `last`, and cuts the holes for them. `shift` moves them from HOLE.
local function addStairs(model: Model, shift: Vector3, last: number)
	local middle = Vector3.new(HOLE.x, 0, (HOLE.front + HOLE.back) / 2) + shift
	local ok, problem = pcall(function()
		if not flightOfStairs then
			flightOfStairs = stairs(SHARED_LOOK)
			task.spawn(prepareShared, flightOfStairs)
		end
		for _, slab in model.Pieces:GetDescendants() do
			if not slab:IsA("BasePart") or slab:GetAttribute("Kind") ~= "Slab" or slab:GetAttribute("Helper") then
				continue
			end
			local floor = slab:GetAttribute("Floor")
			local at = middle - slab.Position
			if floor > last or math.abs(at.X) > slab.Size.X / 2 or math.abs(at.Z) > slab.Size.Z / 2 then
				continue
			end
			local key = `{model.Name} {slab.Size} {slab.Position.X} {slab.Position.Z}`
			if not cutSlabs[key] then
				local hole = box(Vector3.new(HOLE.width, 4, HOLE.back - HOLE.front), CFrame.new(middle.X, slab.Position.Y, middle.Z), Color3.new())
				cutSlabs[key] = GeometryService:SubtractAsync(slab, { hole }, { SplitApart = false, CollisionFidelity = Fidelity.PreciseConvexDecomposition })[1]
			end
			local lift = Vector3.yAxis * (floor - 1) * FLOOR + shift
			local new = cutSlabs[key]:Clone()
			new.Name, new.CFrame = slab.Name, slab.CFrame
			new.Anchored, new.CanTouch = true, false
			for name, value in slab:GetAttributes() do
				new:SetAttribute(name, value)
			end
			new.Parent = slab.Parent
			local flight = (flightOfStairs :: BasePart):Clone()
			flight.CFrame += lift
			flight:SetAttribute("Floor", floor)
			flight:SetAttribute("Kind", "Stairs")
			flight:SetAttribute("Material", "Concrete")
			flight:SetAttribute("Breaks", "Shared/Stairs")
			for _, part in walkways() do
				part.CFrame += lift
				helper(part, flight)
			end
			flight.Parent = slab.Parent
			slab:Destroy()
		end
	end)
	if not ok then
		warn(`{model.Name} has no stairs: {problem}`)
	end
end

-- Puts a word on both sides of a roof sign, or on the front of a sign on a wall. With `down` it has a
-- word for each floor, written from top to bottom. That one can have
-- a color, and `low` says how far down the middle of the word is (0 is the top, 1 the bottom).
local function write(board: BasePart, sign: any)
	local wall = type(sign) == "table"
	for _, face in if wall then { Enum.NormalId.Front } else { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face, gui.SizingMode, gui.PixelsPerStud = face, Enum.SurfaceGuiSizingMode.PixelsPerStud, 28
		gui.LightInfluence, gui.MaxDistance = 1, 1000 -- or it's only there up close
		gui.Parent = board
		local text = Instance.new("TextLabel")
		text.BackgroundTransparency, text.Size = 1, UDim2.fromScale(1, 1)
		text.Font, text.TextSize, text.TextColor3 = Enum.Font.FredokaOne, 95, Color3.fromRGB(255, 244, 222)
		local down = wall and sign.down and sign.down[board:GetAttribute("Floor")]
		text.Text = if down then table.concat(string.split(down, ""), "\n") elseif wall then sign.word else sign
		if down then
			text.TextSize = 53 -- five letters down the board, with a gap between the two words
		elseif wall then -- as big as fits
			local low = sign.low or 0.5
			text.AnchorPoint, text.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, low)
			text.Size, text.TextScaled = UDim2.fromScale(0.86, 1.5 * (1 - low)), true
			text.TextColor3 = sign.color or text.TextColor3
		end
		text.Parent = gui
	end
end

-- What's showing at the movies: a different poster in every frame. A rebuilt theater gets new ones.
-- They're drawn from a shuffled pile, so every movie shows up about as often.
local pile: { string } = {}
function CityParts.hangPosters(model: Model)
	local kit = KITS[model.Name]
	local last = nil
	for _, frame in if kit and kit.posters then model.Decor:GetChildren() else {} do
		if not frame.Name:find("^Poster_") then
			continue
		end
		if #pile < 2 then
			for _, picture in kit.posters do
				table.insert(pile, math.random(#pile + 1), picture)
			end
		end
		last = table.remove(pile, if pile[1] == last then 2 else 1)
		-- On the back too, for when the frame lands on its face.
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local gui = Instance.new("SurfaceGui")
			gui.Face, gui.SizingMode, gui.PixelsPerStud = face, Enum.SurfaceGuiSizingMode.PixelsPerStud, 80
			gui.LightInfluence, gui.MaxDistance = 1, 500
			local picture = Instance.new("ImageLabel")
			picture.BackgroundTransparency = 1
			picture.AnchorPoint, picture.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
			picture.Size = UDim2.fromScale(0.848, 0.872) -- inside the gold edge
			picture.Image = last :: string
			picture.Parent = gui
			gui.Parent = frame
		end
	end
end

-- For the buildings in KITS. Their rubble is cut from their own meshes, so the bricks stay bricks.
-- `number` is which of its looks this is, for the ones that have more than one.
function CityParts.addToKit(model: Model, number: number?)
	local kit = KITS[model.Name]
	local name = model.Name .. (number or "")
	local look = number and kit.looks and kit.looks[number]
	if look then
		for _, part in model:GetDescendants() do
			if part:IsA("MeshPart") and part.TextureID ~= "" then
				part.TextureID = look.sheet
			end
		end
	end
	local jobs = {}
	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") then
			continue
		end
		if part:FindFirstAncestor("Decor") then
			-- Meshes only get a plain box here: a fire escape's would be a big invisible block.
			-- So would trim that goes round a corner, but a sloping roof has its own shape.
			if (not (part:GetAttribute("FixedTo") or part:GetAttribute("Corner")) or part:GetAttribute("Sloped")) and not part.Name:find("^Marking") and not part.Name:find("^Platform") and not part.Name:find("^Stairs") then
				part.CanCollide = true
			end
			if kit.sign and part.Name:find("^Sign_") then
				write(part, kit.sign)
			end
			continue
		end
		if part:GetAttribute("Helper") then
			if part:GetAttribute("Slide") then
				CollectionService:AddTag(part, "CityDoor")
			end
			continue
		end
		local size = part.Size
		local kind = `{part.Name:match("^%a+")} {math.round(size.X * 10)} {math.round(size.Z * 10)}`
		part:SetAttribute("Breaks", name .. "/" .. kind)
		if jobs[kind] then
			continue
		end
		local whole = part:Clone()
		jobs[kind] = function()
			local list, panes = {}, {}
			local home = whole.CFrame
			for _, child in whole:GetChildren() do
				if child.Name == "Pane" and child:IsA("BasePart") then
					local pane = box(child.Size, home:ToObjectSpace(child.CFrame), kit.glass)
					table.insert(panes, pane)
				end
			end
			whole:ClearAllChildren()
			whole.CFrame = CFrame.identity
			shatter(list, whole, sites(size, math.clamp(math.round(size.X / 4), 1, 4), math.clamp(math.round(size.Y / 4), 1, 4), math.clamp(math.round(size.Z / 9), 1, 4)))
			for _, pane in panes do
				breakGlass(list, kit, pane)
			end
			return list
		end
	end
	if kit.stairs then
		addStairs(model, kit.stairs, kit.last)
	end
	task.spawn(run, name, jobs)
end

-- Adds the doors, stairs and holes to a building's model, which stands at the origin.
-- `sheets` has every building's texture sheet by name.
function CityParts.addTo(model: Model, floors: number, look: Look, sheets: { [string]: string })
	local sheet = sheets[look.sheet or model.Name] or ""
	local name = model.Name .. "/" .. look.name
	local walls: { [string]: BasePart } = {}
	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") or part:GetAttribute("Helper") then
			continue
		end
		local kind = part.Name:match("^(%a+)_") or ""
		if part:FindFirstAncestor("Decor") then
			if TRIM[kind] and not look.own then
				part.TextureID = ""
				part.Material = Enum.Material.SmoothPlastic
				part.Color = paint(look, TRIM[kind])
			end
			if kind == "Steps" then
				-- One low step, so you don't climb over it into the lobby.
				part.Size *= Vector3.new(1, 0.25, 1)
				part.Position *= Vector3.new(1, 0.25, 1)
				part.CanCollide = true
			elseif part.Position.Y > floors * FLOOR then
				part.CanCollide = true -- you can get up here now
			end
			continue
		end
		local what = if kind == "" then part:GetAttribute("Kind") else kind
		part:SetAttribute("Breaks", (if what == "Column" or what == "Slab" then "Shared/" else name .. "/") .. what)
		if kind == "DoorL" or kind == "DoorR" then
			local ok, new = pcall(doorWall, look, kind, part, sheet)
			if ok then
				new.Parent = part.Parent
				part:Destroy()
			else
				warn(`{model.Name} keeps its closed door: {new}`)
			end
		elseif kind == "Window" or kind == "Lobby" then
			local key = kind .. part.Size.X
			local ok, problem = pcall(function()
				walls[key] = walls[key] or windowWall(look, kind, part.Size.X, sheet)
			end)
			if not ok then
				warn(`{model.Name} keeps a see-through {kind}: {problem}`)
				continue
			end
			local new = walls[key]:Clone()
			new.Name = part.Name
			new.CFrame = part.CFrame
			for name, value in part:GetAttributes() do
				new:SetAttribute(name, value)
			end
			for _, pane in new:GetChildren() do
				pane.CFrame = part.CFrame * pane.CFrame
				pane:SetAttribute("Floor", part:GetAttribute("Floor"))
			end
			new.Parent = part.Parent
			part:Destroy()
		elseif kind == "Column" and part:GetAttribute("Floor") == 1 and math.abs(part.Position.X) < 1 and part.Position.Z < -20 then
			-- This one stood right behind the front doors: one on each side of them instead.
			for _, x in { -DOOR_COLUMN, DOOR_COLUMN } do
				local new = part:Clone()
				new.Position = Vector3.new(x, part.Position.Y, part.Position.Z)
				new.Parent = part.Parent
			end
			part:Destroy()
		end
	end

	addStairs(model, Vector3.zero, floors)
	task.spawn(prepareWalls, name, look)
end

-- Colours for the crumbs that fly off a wall.
function CityParts.chips(name: string, number: number): { Color3 }?
	local kit = KITS[name]
	if kit then
		local chips = if kit.looks then kit.looks[number].chips else kit.chips
		return { Color3.fromHex(chips[1]), Color3.fromHex(chips[2]), kit.glass, kit.shine }
	end
	local look = LOOKS[name] and LOOKS[name][number]
	return look and { paint(look, 0), paint(look, 1), look.glass, look.shine }
end

return CityParts
