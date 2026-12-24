-- What stands on the roofs of the city's towers. The tank, the air conditioners and the mast come
-- from the tower models; the rest is made here. Every roof gets one plan from each list.
local ServerStorage = game:GetService("ServerStorage")

local CityRoofs = {}

-- Where things go: x and z from the middle of the roof. The stairs come up at x 8 to 20, z 12 to 26.
CityRoofs.FRONT = {
	{ { "AC", 2, -10 }, { "AC", 16, -10 }, { "Mast", -15, -7 } },
	{ { "Tank", -13, -8 }, { "AC", 14, -10 } },
	{ { "Mast", 16, -12 }, { "AC", -14, -12 } },
	{ { "Tank", 13, -9 } },
	{ { "AC", -16, -10 }, { "AC", -2, -10 } },
}
CityRoofs.BACK = {
	{},
	{ { "Helipad", -12, 13 } },
	{ { "Solar", -12, 13 } },
	{ { "Garden", -12, 13 } },
}

local kit: { [string]: { BasePart } } = {}

local function box(size: Vector3, frame: CFrame, color: string): Part
	local part = Instance.new("Part")
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part.Material = Enum.Material.SmoothPlastic
	part.Size, part.CFrame, part.Color = size, frame, Color3.fromHex(color)
	return part
end

local function disc(radius: number, height: number, color: string): Part
	local part = box(Vector3.new(height, radius * 2, radius * 2), CFrame.new(0, height / 2, 0) * CFrame.Angles(0, 0, math.pi / 2), color)
	part.Shape = Enum.PartType.Cylinder
	return part
end

local function ball(size: number, at: Vector3, color: string): Part
	local part = box(Vector3.one * size, CFrame.new(at), color)
	part.Shape = Enum.PartType.Ball
	return part
end

local MAKE = {
	Helipad = function()
		return {
			disc(10.5, 0.4, "FFCA62"), disc(9.7, 0.45, "46494C"),
			box(Vector3.new(1.5, 0.5, 9), CFrame.new(-3, 0.25, 0), "EDF0E8"),
			box(Vector3.new(1.5, 0.5, 9), CFrame.new(3, 0.25, 0), "EDF0E8"),
			box(Vector3.new(4.6, 0.5, 1.5), CFrame.new(0, 0.25, 0), "EDF0E8"),
		}
	end,
	Solar = function()
		local parts = {}
		for row = -1, 1 do
			local tilt = CFrame.new(0, 1.9, row * 7) * CFrame.Angles(math.rad(-24), 0, 0)
			table.insert(parts, box(Vector3.new(21, 0.3, 5), tilt, "C6CCD2"))
			for i = -1, 1 do
				table.insert(parts, box(Vector3.new(6.4, 0.3, 4.4), tilt * CFrame.new(i * 6.9, 0.06, 0), "24406B"))
				table.insert(parts, box(Vector3.new(6.4, 0.32, 0.12), tilt * CFrame.new(i * 6.9, 0.07, 0), "5F83B5"))
			end
			for _, x in { -9, 9 } do
				table.insert(parts, box(Vector3.new(0.4, 2.6, 0.4), CFrame.new(x, 1.3, row * 7 + 1.4), "6D747B"))
				table.insert(parts, box(Vector3.new(0.4, 1.2, 0.4), CFrame.new(x, 0.6, row * 7 - 1.6), "6D747B"))
			end
		end
		return parts
	end,
	Garden = function()
		local parts = { box(Vector3.new(21, 0.2, 21), CFrame.new(0, 0.1, 0), "B88763") }
		for i, side in { -1, 1 } do
			table.insert(parts, box(Vector3.new(19, 1.7, 3.6), CFrame.new(0, 0.95, side * 8), "94705B"))
			table.insert(parts, box(Vector3.new(18.2, 0.3, 2.8), CFrame.new(0, 1.8, side * 8), "4B3427"))
			for bush = 1, 5 do
				local size = if (bush + i) % 2 == 0 then 3.4 else 2.7
				table.insert(parts, ball(size, Vector3.new((bush - 3) * 3.6, 2.5, side * 8), if bush % 2 == 0 then "5E9440" else "4C8037"))
			end
		end
		table.insert(parts, box(Vector3.new(6, 0.4, 2), CFrame.new(0, 1.5, 0), "D9A974"))
		for _, x in { -2.4, 2.4 } do
			table.insert(parts, box(Vector3.new(0.5, 1.4, 1.7), CFrame.new(x, 0.75, 0), "543D34"))
		end
		return parts
	end,
}

-- Takes the roof things off a tower's model (which stands at the origin) and keeps one of each.
function CityRoofs.collect(model: Model, floors: number)
	local roof = floors * 12
	for _, part in model.Decor:GetChildren() do
		local kind = part.Name:match("^(%a+)_")
		if kind == "Tank" or kind == "AC" or kind == "Mast" then
			if not kit[kind] then
				local copy = part:Clone()
				copy.CanCollide = true
				copy.CFrame = CFrame.new(0, part.Position.Y - roof, 0) * part.CFrame.Rotation
				kit[kind] = { copy }
			end
			part:Destroy()
		end
	end
end

local function get(kind: string): { BasePart }
	if not kit[kind] and MAKE[kind] then
		local parts = MAKE[kind]()
		parts[1].Parent = ServerStorage -- it has to be in the game to be joined
		local ok, whole = pcall(function()
			return parts[1]:UnionAsync({ table.unpack(parts, 2) }, Enum.CollisionFidelity.PreciseConvexDecomposition)
		end)
		for _, part in parts do
			part:Destroy()
		end
		if ok then
			whole.Name = kind
			whole.Anchored, whole.CanTouch = true, false
			kit[kind] = { whole }
		else
			warn(`No {kind} on the roofs: {whole}`)
			kit[kind] = {}
		end
	end
	return kit[kind] or {}
end

-- Puts a plan on a building that stands at the origin.
function CityRoofs.add(model: Model, floors: number, front: number, back: number)
	for _, plan in { CityRoofs.FRONT[front] or {}, CityRoofs.BACK[back] or {} } do
		for _, item in plan do
			for _, part in get(item[1]) do
				local new = part:Clone()
				new.CFrame += Vector3.new(item[2], floors * 12, item[3])
				new.Parent = model.Decor
			end
		end
	end
end

for kind in MAKE do
	get(kind)
end

return CityRoofs
