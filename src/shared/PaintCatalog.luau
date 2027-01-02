-- Painting your buildings. Get a can at your paint store, set it down by a building, take the roller
-- and roll a color on. It's free, it's only for looks, and it never changes the rent.
-- The server side is server/Paint, your side is client/PaintWork.
local PaintCatalog = {}

PaintCatalog.LOAD = 140 -- patches of wall one roller of paint covers
PaintCatalog.RATE = 20 -- patches a second
PaintCatalog.RADIUS = 2.3 -- how far round the dot the roller reaches
PaintCatalog.PATCH = 2 -- about how wide a patch is
PaintCatalog.FULL = 0.75 -- a piece finishes itself from here, so nobody hunts for the last bit
PaintCatalog.REACH = 20 -- how far away you can paint
PaintCatalog.LEASH = 70 -- further from the can than this and you put the roller away

-- A save keeps the letter, so never change one. New colors can go anywhere in the list.
PaintCatalog.COLORS = {
	{ letter = "a", name = "White", color = Color3.fromRGB(250, 250, 250) },
	{ letter = "b", name = "Cream", color = Color3.fromRGB(236, 226, 204) },
	{ letter = "c", name = "Butter", color = Color3.fromRGB(240, 200, 92) },
	{ letter = "d", name = "Orange", color = Color3.fromRGB(232, 138, 66) },
	{ letter = "e", name = "Brick red", color = Color3.fromRGB(196, 78, 66) },
	{ letter = "f", name = "Pink", color = Color3.fromRGB(230, 156, 180) },
	{ letter = "g", name = "Lilac", color = Color3.fromRGB(168, 142, 206) },
	{ letter = "h", name = "Sky blue", color = Color3.fromRGB(122, 176, 216) },
	{ letter = "i", name = "Navy", color = Color3.fromRGB(56, 76, 122) },
	{ letter = "j", name = "Teal", color = Color3.fromRGB(74, 156, 150) },
	{ letter = "k", name = "Sage", color = Color3.fromRGB(138, 176, 128) },
	{ letter = "l", name = "Charcoal", color = Color3.fromRGB(78, 82, 92) },
	{ letter = "m", name = "No paint", bare = true }, -- back to how it was built
} :: { any }

PaintCatalog.byLetter = {}
for _, entry in PaintCatalog.COLORS do
	PaintCatalog.byLetter[entry.letter] = entry
end

PaintCatalog.GREETINGS = {
	"What color today?",
	"Fresh paint, free of charge!",
	"Every wall deserves a color!",
	"Mind the drips!",
	"Grab a can, go wild!",
}

-- The kinds of pieces that are walls. Everything else keeps its own look.
local WALLS = { Board = true, Drywall = true, Siding = true, Log = true }

function PaintCatalog.canPaint(part: Instance): boolean
	local kind = part:GetAttribute("Kind")
	if not WALLS[kind] or not part:IsA("BasePart") or part:GetAttribute("Role") == "Decor" then
		return false
	end
	return kind ~= "Drywall" or part.Size.Y > 1 -- not the ceiling
end

-- The finished building of this player's that a piece belongs to.
function PaintCatalog.buildingOf(part: Instance, userId: number): Model?
	local model = part:FindFirstAncestorOfClass("Model")
	if model and model:GetAttribute("BuildingId") and model:GetAttribute("Finished") and model:GetAttribute("OwnerUserId") == userId then
		return model
	end
	return nil
end

-- A piece is painted in patches, over its two long sides. Returns how many there are along each, and
-- the middle of patch `number` (counted from 1) if you ask for one.
function PaintCatalog.patches(part: BasePart, number: number?): (number, number, Vector3?)
	local size = part.Size
	local thin = math.min(size.X, size.Y, size.Z)
	local u, v
	if size.Z == thin then
		u, v = Vector3.xAxis, Vector3.yAxis
	elseif size.X == thin then
		u, v = Vector3.zAxis, Vector3.yAxis
	else
		u, v = Vector3.xAxis, Vector3.zAxis
	end
	local long, tall = u:Dot(size), v:Dot(size)
	local across = math.max(math.round(long / PaintCatalog.PATCH), 1)
	local up = math.max(math.round(tall / PaintCatalog.PATCH), 1)
	if not number then
		return across, up, nil
	end
	local i, j = (number - 1) % across, math.floor((number - 1) / across)
	return across, up, u * (((i + 0.5) / across - 0.5) * long) + v * (((j + 0.5) / up - 0.5) * tall)
end

-- From a point to the nearest spot on a piece.
function PaintCatalog.distance(from: Vector3, part: BasePart): number
	local at, half = part.CFrame:PointToObjectSpace(from), part.Size / 2
	return (at - at:Max(-half):Min(half)).Magnitude
end

return PaintCatalog
