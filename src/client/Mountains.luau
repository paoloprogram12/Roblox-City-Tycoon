-- The green mountains round the map, with a dark tunnel wherever a road runs into them.
--
-- They're made here on every player's own computer, not on the server: Roblox unloads things that
-- are far away, and you should always see the mountains. They're only for looks; the server puts an
-- invisible wall at their foot (Map.server). The random numbers are fixed, so everyone gets the same.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapLayout = require(ReplicatedStorage.Shared.MapLayout)

local START = MapLayout.EDGE + MapLayout.VERGE -- where the slopes begin, from the centre of the map
local ACROSS = 32 -- how many squares fit along one side of the map
local SQUARE = START * 2 / ACROSS
-- How high it is at the foot, and one, two, three and four squares further out: { least, most }.
local HEIGHTS = { { 0, 0 }, { 40, 100 }, { 95, 210 }, { 150, 330 }, { 170, 400 } }
local JITTER = 0.28 -- how far points move from their place, in squares, so it doesn't look like a grid
local AT_TUNNEL = 78 -- behind a tunnel it's at least this high, so the slope swallows it
local THICK = 1
local GREENS = { Color3.fromRGB(60, 118, 42), Color3.fromRGB(76, 140, 50), Color3.fromRGB(96, 160, 60), Color3.fromRGB(122, 178, 78) }
local TREES = 220
local TREE_SCALE = { 1.5, 2.6 }
local AT_ONCE = 150 -- parts per frame

local STONE, TRIM = Color3.fromRGB(126, 122, 116), Color3.fromRGB(188, 180, 164)
local OPENING, HIGH, CUT = 30, 18, 7 -- the tunnel's hole: wide, high, and its slanted top corners
local FACE, TALL = 48, 27 -- the wall round it

local rng = Random.new(23)
local Mountains = {}

local folder = Instance.new("Folder")
folder.Name = "Mountains"

local made = 0
local function add(part: BasePart, parent: Instance?)
	part.Anchored, part.CanTouch, part.CastShadow = true, false, false
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part.Parent = parent or folder
	made += 1
	if made % AT_ONCE == 0 then
		task.wait()
	end
end

------------------------------------------------------------------------------------------
-- Slopes
------------------------------------------------------------------------------------------

-- Any triangle is two wedges back to back.
local function triangle(a: Vector3, b: Vector3, c: Vector3, color: Color3)
	local ab, ac, bc = b - a, c - a, c - b
	-- Turn it so b to c is the longest side.
	if ab.Magnitude > ac.Magnitude and ab.Magnitude > bc.Magnitude then
		a, c = c, a
	elseif ac.Magnitude > ab.Magnitude and ac.Magnitude > bc.Magnitude then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local right = ac:Cross(ab).Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local height = math.abs(ab:Dot(up))
	for _, half in {
		{ long = math.abs(ab:Dot(back)), frame = CFrame.fromMatrix((a + b) / 2, right, up, back) },
		{ long = math.abs(ac:Dot(back)), frame = CFrame.fromMatrix((a + c) / 2, -right, up, -back) },
	} do
		local wedge = Instance.new("WedgePart")
		wedge.Name = "Slope"
		wedge.Size, wedge.CFrame = Vector3.new(THICK, height, half.long), half.frame
		wedge.Color, wedge.Material = color, Enum.Material.Grass
		wedge.CanCollide, wedge.CanQuery = false, false
		add(wedge)
	end
end

-- Points are counted from the middle of the map. This is how many squares one is out from the foot.
local function outward(i: number, j: number): number
	return math.max(math.abs(i), math.abs(j)) - ACROSS / 2
end

local function nearTunnel(x: number, z: number): boolean
	for _, tunnel in MapLayout.tunnels do
		if (tunnel.Position - Vector3.new(x, 0, z)).Magnitude < SQUARE * 1.9 then
			return true
		end
	end
	return false
end

local function makePoints()
	local points: { [number]: Vector3 } = {}
	local last = ACROSS / 2 + #HEIGHTS - 1
	for i = -last, last do
		for j = -last, last do
			local out = outward(i, j)
			if out < 0 then
				continue
			end
			local range = HEIGHTS[out + 1]
			-- Smooth noise makes peaks and valleys, a little chance keeps it rough.
			local wave = math.clamp(math.noise(i * 0.31, j * 0.31, 4.7) * 0.9 + 0.5 + rng:NextNumber(-0.18, 0.18), 0, 1)
			local y = range[1] + (range[2] - range[1]) * wave
			local x, z = i * SQUARE, j * SQUARE
			if out == 1 and nearTunnel(x, z) then
				y = math.max(y, AT_TUNNEL)
			elseif out > 0 then
				x += rng:NextNumber(-JITTER, JITTER) * SQUARE
				z += rng:NextNumber(-JITTER, JITTER) * SQUARE
			end
			points[(j + 100) * 1000 + i + 100] = Vector3.new(x, y, z)
		end
	end
	return points, last
end

-- Returns the lower triangles, to put trees on.
local function makeSlopes()
	local points, last = makePoints()
	local low = {}
	local function point(i: number, j: number): Vector3
		return points[(j + 100) * 1000 + i + 100]
	end
	for i = -last, last - 1 do
		for j = -last, last - 1 do
			local a, b, c, d = point(i, j), point(i + 1, j), point(i + 1, j + 1), point(i, j + 1)
			if not (a and b and c and d) or math.max(outward(i, j), outward(i + 1, j), outward(i + 1, j + 1), outward(i, j + 1)) == 0 then
				continue
			end
			for _, corners in if (i + j) % 2 == 0 then { { a, b, c }, { a, c, d } } else { { a, b, d }, { b, c, d } } do
				local height = (corners[1].Y + corners[2].Y + corners[3].Y) / 3
				-- Lighter towards the top, with a bit of a mix.
				local shade = math.clamp(height / 300 + rng:NextNumber(-0.14, 0.14), 0, 1) * (#GREENS - 1) + 1
				local lower = math.min(math.floor(shade), #GREENS - 1)
				triangle(corners[1], corners[2], corners[3], GREENS[lower]:Lerp(GREENS[lower + 1], shade - lower))
				if height < 110 then
					table.insert(low, corners)
				end
			end
		end
	end
	return low
end

local function plantTrees(slopes)
	local oaks = ReplicatedStorage.Shared:WaitForChild("Oaks"):GetChildren()
	for _ = 1, TREES do
		local corners = slopes[rng:NextInteger(1, #slopes)]
		-- A random place on the triangle.
		local u, v = rng:NextNumber(), rng:NextNumber()
		if u + v > 1 then
			u, v = 1 - u, 1 - v
		end
		local at = corners[1] + (corners[2] - corners[1]) * u + (corners[3] - corners[1]) * v
		local kind, scale, turn = rng:NextInteger(1, #oaks), rng:NextNumber(TREE_SCALE[1], TREE_SCALE[2]), rng:NextNumber(0, 2 * math.pi)
		local close = false
		for _, tunnel in MapLayout.tunnels do
			close = close or (tunnel.Position - at * Vector3.new(1, 0, 1)).Magnitude < 75
		end
		if close then
			continue
		end
		local tree = oaks[kind]:Clone() :: any
		local foot = tree.Log1
		foot.PivotOffset = CFrame.new(0, -foot.Size.Y / 2, 0)
		tree.PrimaryPart = foot
		tree:ScaleTo(tree:GetScale() * scale)
		tree:PivotTo(CFrame.new(at - Vector3.yAxis * 2) * CFrame.Angles(0, turn, 0)) -- the roots in the slope
		for _, part in tree:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
			end
		end
		tree.Parent = folder
		task.wait()
	end
end

------------------------------------------------------------------------------------------
-- Tunnels
------------------------------------------------------------------------------------------

-- `mouth` is on the road at the front of the tunnel, looking back at the city.
local function makeTunnel(mouth: CFrame)
	local tunnel = Instance.new("Model")
	tunnel.Name = "Tunnel"
	local function piece(name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?, class: string?): BasePart
		local part = Instance.new(class or "Part") :: BasePart
		part.Name = name
		part.Size, part.CFrame = size, mouth * at
		part.Color, part.Material = color, material or Enum.Material.Concrete
		add(part, tunnel)
		return part
	end
	-- A triangle standing in the opening's plane. Its right angle is at (x, y); one side runs along
	-- `across` (-1 or 1), the other along `rise` (-1 or 1).
	local function corner(name: string, x: number, y: number, z: number, across: number, wide: number, rise: number, high: number, deep: number, color: Color3)
		local a, b = Vector3.new(across, 0, 0), Vector3.new(0, rise, 0)
		local at = Vector3.new(x + across * wide / 2, y + rise * high / 2, z)
		piece(name, Vector3.new(deep, wide, high), CFrame.fromMatrix(at, a:Cross(-b), a, -b), color, nil, "WedgePart")
	end

	-- Pure black, whatever the light.
	piece("Dark", Vector3.new(OPENING, HIGH, 0.5), CFrame.new(0, HIGH / 2, 1.5), Color3.new(), Enum.Material.Neon)
	local pier = (FACE - OPENING) / 2
	for _, side in { -1, 1 } do
		piece("Pier", Vector3.new(pier, TALL, 6), CFrame.new(side * (OPENING + pier) / 2, TALL / 2, 3), STONE)
		corner("Arch", side * OPENING / 2, HIGH, 1.2, -side, CUT, -1, CUT, 2.4, STONE)
		-- Walls that hold back the hill, getting lower further out.
		corner("Wing", side * FACE / 2, 0, 4, side, 22, 1, TALL - 5, 4, STONE)
		-- The lighter stone round the opening.
		local straight = HIGH - CUT
		piece("Trim", Vector3.new(2, straight + 0.4, 1), CFrame.new(side * (OPENING / 2 + 1), straight / 2, -0.4), TRIM)
		piece("Trim", Vector3.new(CUT * math.sqrt(2) + 1.6, 2, 1), CFrame.new(side * (OPENING / 2 - CUT / 2 + 0.7), HIGH - CUT / 2 + 0.7, -0.4) * CFrame.Angles(0, 0, -side * math.pi / 4), TRIM)
		local lamp = piece("Lamp", Vector3.new(1.6, 2.2, 1.2), CFrame.new(side * (OPENING / 2 + 5), 15, -0.6), Color3.fromRGB(255, 214, 140), Enum.Material.Neon)
		piece("LampHood", Vector3.new(2.4, 0.5, 2), CFrame.new(side * (OPENING / 2 + 5), 16.3, -0.8), Color3.fromRGB(48, 50, 54), Enum.Material.Metal)
		lamp.CanCollide = false
	end
	piece("Lintel", Vector3.new(OPENING, TALL - HIGH, 6), CFrame.new(0, (TALL + HIGH) / 2, 3), STONE)
	piece("Trim", Vector3.new(OPENING - CUT * 2 + 1.2, 2, 1), CFrame.new(0, HIGH + 1, -0.4), TRIM)
	piece("Keystone", Vector3.new(3, 4, 1.4), CFrame.new(0, HIGH + 1.8, -0.5), TRIM)
	piece("Ledge", Vector3.new(FACE + 2, 2, 8), CFrame.new(0, TALL + 1, 3), TRIM)
	-- The rest of it, disappearing into the hill, with grass on top.
	piece("Body", Vector3.new(FACE - 2, TALL - 1, 60), CFrame.new(0, (TALL - 1) / 2, 36), STONE)
	piece("Lawn", Vector3.new(FACE - 2, 2, 60), CFrame.new(0, TALL, 36), GREENS[2], Enum.Material.Grass)
	tunnel.Parent = folder
end

function Mountains.start()
	folder.Parent = workspace
	for _, mouth in MapLayout.tunnels do
		makeTunnel(mouth)
	end
	plantTrees(makeSlopes())
end

return Mountains
