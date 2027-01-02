-- What paint does to a piece of a building, and how a save keeps it.
-- A painted piece has the attribute Paint: the letter of its color in shared/PaintCatalog. It's Wet
-- while someone is halfway through painting it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PaintCatalog = require(ReplicatedStorage.Shared.PaintCatalog)

local Painting = {}

-- How each piece looked before it was ever painted.
local before: { [BasePart]: any } = setmetatable({}, { __mode = "k" }) :: any

local function original(part: any)
	local look = before[part]
	if not look then
		look = { color = part.Color, texture = if part:IsA("MeshPart") then part.TextureID else nil, finish = part:FindFirstChildOfClass("SurfaceAppearance") }
		before[part] = look
	end
	return look
end

-- The color a piece goes to. Its own, if the paint is coming off.
function Painting.goal(part: BasePart, entry): Color3
	return if entry.bare then original(part).color else entry.color
end

-- Takes the wood grain and such off, so the paint shows.
function Painting.prime(part: any)
	local look = original(part)
	if look.texture then
		part.TextureID = ""
	end
	if look.finish then
		look.finish.Parent = nil
	end
end

function Painting.finish(part: any, entry)
	local look = original(part)
	part:SetAttribute("Wet", nil)
	if entry.bare then
		part.Color = look.color
		if look.texture then
			part.TextureID = look.texture
		end
		if look.finish then
			look.finish.Parent = part
		end
		part:SetAttribute("Paint", nil)
		return
	end
	Painting.prime(part)
	part.Color = entry.color
	part:SetAttribute("Paint", entry.letter)
end

-- The walls of a building, always in the same order.
local function walls(model: Instance): { string }
	local names = {}
	local pieces = model:FindFirstChild("Pieces")
	for _, part in if pieces then pieces:GetDescendants() else {} do
		if PaintCatalog.canPaint(part) then
			table.insert(names, part.Name)
		end
	end
	table.sort(names)
	return names
end

-- A letter for every wall of the template ("." has no paint), or nil if nothing is painted.
-- It goes by the template because some of the building's own walls can be smashed.
function Painting.pack(model: Model, template: Model): string?
	local letters, any = {}, false
	for _, part in model:GetDescendants() do
		local letter = part:GetAttribute("Paint")
		if letter then
			letters[part.Name], any = letter, true
		end
	end
	if not any then
		return nil
	end
	local list = walls(template)
	for i, name in list do
		list[i] = letters[name] or "."
	end
	return table.concat(list)
end

function Painting.unpack(model: Model, template: Model, saved: string)
	local names = walls(template)
	if #names ~= #saved then
		return -- the building was redesigned since
	end
	local entries = {}
	for i, name in names do
		entries[name] = PaintCatalog.byLetter[string.sub(saved, i, i)]
	end
	for _, part in model:GetDescendants() do
		local entry = entries[part.Name]
		if entry and PaintCatalog.canPaint(part) then
			Painting.finish(part, entry)
		end
	end
end

return Painting
