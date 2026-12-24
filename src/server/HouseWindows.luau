-- The house's windows come out of Blender as one solid piece, with the glass painted on. This swaps
-- each of them for a frame with a real, see-through pane in it. It happens once, on the template,
-- when the server starts (Placement), so every house gets them.
local GeometryService = game:GetService("GeometryService")

local WHITE = Color3.fromHex("FFFCF5")
local GLASS = Color3.fromRGB(178, 222, 240)
local CLEAR = 0.72 -- how see-through: 0 = solid, 1 = invisible

-- Seen from outside: X is across, Y is up, and -Z is out. The same sizes as the Blender one.
local BOARDS = {
	-- the cross
	{ Vector3.new(0.18, 4.1, 1.64), Vector3.zero },
	{ Vector3.new(4.1, 0.18, 1.64), Vector3.zero },
	-- the frame outside
	{ Vector3.new(4.64, 0.32, 0.17), Vector3.new(0, 2.16, -0.735) },
	{ Vector3.new(4.64, 0.32, 0.17), Vector3.new(0, -2.16, -0.735) },
	{ Vector3.new(0.32, 4.64, 0.17), Vector3.new(2.16, 0, -0.735) },
	{ Vector3.new(0.32, 4.64, 0.17), Vector3.new(-2.16, 0, -0.735) },
	-- the frame inside
	{ Vector3.new(4.36, 0.18, 0.12), Vector3.new(0, 2.09, 0.76) },
	{ Vector3.new(4.36, 0.18, 0.12), Vector3.new(0, -2.09, 0.76) },
	{ Vector3.new(0.18, 4.36, 0.12), Vector3.new(2.09, 0, 0.76) },
	{ Vector3.new(0.18, 4.36, 0.12), Vector3.new(-2.09, 0, 0.76) },
}

local function makeFrame(): PartOperation
	local parts = {}
	for _, board in BOARDS do
		local part = Instance.new("Part")
		part.Anchored, part.Color, part.Material = true, WHITE, Enum.Material.SmoothPlastic
		part.Size, part.Position = board[1], board[2]
		table.insert(parts, part)
	end
	local first = table.remove(parts, 1) :: Part
	local frame = GeometryService:UnionAsync(first, parts, { CollisionFidelity = Enum.CollisionFidelity.Box, SplitApart = false })[1]
	frame.UsePartColor = true
	frame.Anchored, frame.Color, frame.Material = true, WHITE, Enum.Material.SmoothPlastic
	return frame
end

return function(template: Model)
	local windows = {}
	for _, piece in template:GetDescendants() do
		if piece:IsA("MeshPart") and piece:GetAttribute("Kind") == "Window" then
			table.insert(windows, piece)
		end
	end
	if #windows == 0 then
		return
	end
	local ok, frame = pcall(makeFrame)
	if not ok then
		warn("The house keeps its solid windows: " .. tostring(frame))
		return
	end
	local pivot = template:GetPivot()
	for _, old in windows do
		-- Its thin side points through the wall, away from the middle of the house.
		local at = pivot:PointToObjectSpace(old.Position)
		local out = if old.Size.X < old.Size.Z then Vector3.xAxis * math.sign(at.X) else Vector3.zAxis * math.sign(at.Z)
		local place = CFrame.lookAlong(old.Position, pivot:VectorToWorldSpace(out))

		local new = frame:Clone()
		new.Name, new.CFrame = old.Name, place
		local glass = Instance.new("Part")
		glass.Name = old.Name:gsub("Window", "Glass")
		glass.TopSurface, glass.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		glass.Material, glass.Color = Enum.Material.SmoothPlastic, GLASS
		glass.Transparency, glass.Reflectance, glass.CastShadow = CLEAR, 0.08, false
		glass.Anchored, glass.Size, glass.CFrame = true, Vector3.new(3.98, 3.98, 0.09), place * CFrame.new(0, 0, -0.125)
		for name, value in old:GetAttributes() do
			new:SetAttribute(name, value)
			glass:SetAttribute(name, value)
		end
		glass:SetAttribute("Kind", "Glass")
		glass:SetAttribute("SupportKind", "Window") -- falls when its frame goes
		new.Parent, glass.Parent = old.Parent, old.Parent
		old:Destroy()
	end
	frame:Destroy()
end
