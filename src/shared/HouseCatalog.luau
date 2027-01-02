-- The steps of building a house by hand, in order. Shared, so the hints on screen match what the
-- server (HouseBuild) expects.
--
-- `kind` is what you do:
--   Pour   carry `goal` buckets from the mixer and empty them into the mold
--   Sweep  hold the button and move over everything (smoothing, shingles, paint)
--   Walls  nail walls together lying down and push them up (WallRaise)
--   Place  carry pieces to their spots and hit each one `hits` times
--   Fit    set it in its opening and hold it level until it locks
-- `load` is how much of it you can do before you need to get more.
-- `rate` is how many patches a second a sweep does, and `radius` how far around the dot it reaches.
-- Those, `load`, `hits` and `goal` are what better tools would improve later.
local HouseCatalog = {}

local STEPS = {
	{ id = "Pour", name = "Concrete", kind = "Pour", item = "Bucket", goal = 12, take = "Fill a bucket", act = "pour", look = "Look inside the mold" },
	{ id = "Smooth", name = "Smooth it", kind = "Sweep", item = "Trowel", rate = 14, radius = 2.6, take = "Take the trowel", act = "smooth", look = "Look at a bumpy spot" },
	{ id = "Walls", name = "Walls", kind = "Walls", item = "Stud", take = "Take a wall board", act = "lay it down", look = "Look at a blue board on the floor" },
	{ id = "Boards", name = "Wooden boards", kind = "Place", item = "Board", hits = 4, take = "Take a wall piece", act = "put it up", look = "Look at a blue spot on the wall" },
	{ id = "Trusses", name = "Roof frame", kind = "Place", item = "Truss", hits = 2, take = "Take a roof piece", act = "lift it up", look = "Look at a blue piece on top" },
	{ id = "Shingles", name = "Roofing", kind = "Sweep", item = "Shingles", load = 10, rate = 5, radius = 2.4, take = "Take a bundle of shingles", act = "lay shingles", look = "Climb the ladder, start at the bottom edge", empty = "Out of shingles! Get another bundle" },
	{ id = "Fit", name = "Windows and door", kind = "Fit", item = "Window", take = "Take a window", act = "set it in", look = "Look at a blue opening" },
	{ id = "Drywall", name = "Drywall", kind = "Place", item = "Panel", hits = 4, take = "Take a drywall panel", act = "put it up", look = "Go inside and look at a blue spot" },
	{ id = "Floor", name = "Wood floor", kind = "Sweep", item = "Planks", load = 7, rate = 4, radius = 2.6, take = "Take a bundle of planks", act = "lay planks", look = "Go inside, start at the back wall", empty = "Out of planks! Get another bundle" },
}
-- Only for a house with a porch. It comes after the house itself.
local PORCH = {
	{ id = "PorchPour", name = "Porch floor", kind = "Pour", item = "Bucket", goal = 6, take = "Fill a bucket", act = "pour", look = "Look inside the mold in front of the door" },
	{ id = "PorchFrame", name = "Porch posts", kind = "Place", item = "Post", hits = 2, take = "Take a porch piece", act = "put it up", look = "Look at a blue spot on the porch" },
	{ id = "PorchRoof", name = "Porch roof", kind = "Sweep", item = "Shingles", load = 10, rate = 5, radius = 2.4, take = "Take a bundle of shingles", act = "lay shingles", look = "Climb the ladder in front, start at the bottom edge", empty = "Out of shingles! Get another bundle" },
}
-- The house is finished by then. Painting it is up to the player.
local PAINT = { id = "Paint", name = "Paint", kind = "Sweep", optional = true, item = "Roller", load = 20, rate = 18, radius = 2.3, take = "Take the paint roller", act = "paint", look = "Look at a wall, outside or inside", empty = "Out of paint! Fill the roller again" }
local BIG_POUR = 20 -- buckets for the floor of the bigger house

-- What it takes to build a house: all its steps, and how many of them it needs to be finished.
local function plan(porch: boolean)
	local steps = table.clone(STEPS)
	if porch then
		steps[1] = table.clone(steps[1])
		steps[1].goal = BIG_POUR
		table.move(PORCH, 1, #PORCH, #steps + 1, steps)
	end
	table.insert(steps, PAINT)
	return { steps = steps, needed = #steps - 1 }
end
local PLANS = { [false] = plan(false), [true] = plan(true) }

-- For a HouseSite (or the house itself), by its attribute Porch.
function HouseCatalog.plan(site: Instance)
	return PLANS[site:GetAttribute("Porch") == true]
end

HouseCatalog.COLORS = {
	Color3.fromRGB(236, 226, 204), -- cream
	Color3.fromRGB(122, 170, 206), -- sky
	Color3.fromRGB(134, 176, 128), -- sage
	Color3.fromRGB(232, 190, 92), -- butter
	Color3.fromRGB(206, 100, 84), -- brick
	Color3.fromRGB(222, 156, 176), -- pink
	Color3.fromRGB(92, 104, 128), -- slate
	Color3.fromRGB(250, 250, 250), -- white
}

HouseCatalog.TAG = "HouseSite"
HouseCatalog.LEVEL = 2 -- degrees off that still count as level
HouseCatalog.LEVEL_TIME = 0.9 -- how long it has to stay level
HouseCatalog.REACH = 13 -- to place or hit something, along the ground
HouseCatalog.HEIGHT = 18
HouseCatalog.SWEEP_REACH = 20
HouseCatalog.SUPPLY_REACH = 9

-- From you to the nearest point of a part: along the ground, and up or down.
function HouseCatalog.distance(from: Vector3, part: BasePart): (number, number)
	local at, half = part.CFrame:PointToObjectSpace(from), part.Size / 2
	local offset = part.CFrame:PointToWorldSpace(at:Max(-half):Min(half)) - from
	return (offset * Vector3.new(1, 0, 1)).Magnitude, math.abs(offset.Y)
end

function HouseCatalog.inReach(from: Vector3, part: BasePart): boolean
	-- The drywall can only go up from inside the house.
	local room = part:GetAttribute("Room") :: CFrame?
	if room then
		local at, half = room:PointToObjectSpace(from), part:GetAttribute("RoomSize") / 2
		if math.abs(at.X) > half.X or math.abs(at.Z) > half.Z then
			return false
		end
	end
	local along, up = HouseCatalog.distance(from, part)
	return along <= HouseCatalog.REACH and up <= HouseCatalog.HEIGHT
end

return HouseCatalog
