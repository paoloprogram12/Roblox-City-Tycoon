-- Covers a plot in trees, stone and ore for a new player, and remembers what's left for their save.
-- The look of the field (spacing, stone patches...) is set in ResourceCatalog.FIELD.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ResourceCatalog = require(ReplicatedStorage.Shared.ResourceCatalog)
local PlotGrid = require(ReplicatedStorage.Shared.PlotGrid)
local Hitboxes = require(script.Parent.Hitboxes)

local FIELD = ResourceCatalog.FIELD
local BATCH = 60 -- models spawned per frame, so filling a plot never freezes the server

local ResourceField = {}

local function folderOf(plot: Model, name: string): Folder
	local folder = plot:FindFirstChild(name)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = plot
	end
	return folder :: Folder
end

------------------------------------------------------------------------------------------
-- Every tree, rock and ore is a code of 7 letters, so a whole plot fits in a save: what it is, which
-- shape, where it stands, how big it is and which way it's turned.
------------------------------------------------------------------------------------------

local ABC = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local LETTERS = 7
local KINDS = { "Tree", "Rock", "Ore" } -- never change the order, saves count on it
-- { how many different values }, multiplied together this has to stay under 64 ^ LETTERS.
local SHAPES, SPOTS, SIZES, TURNS = 16, 4096, 32, 128
local STEP = 0.25 -- studs between spots

local filling: { [Model]: number } = {} -- goes up when a plot is cleared or filled again

local function encode(kind: number, shape: number, x: number, z: number, size: number, turn: number): string
	local value = kind - 1
	value = value * SHAPES + shape - 1
	value = value * SPOTS + math.clamp(math.round(x / STEP), 0, SPOTS - 1)
	value = value * SPOTS + math.clamp(math.round(z / STEP), 0, SPOTS - 1)
	value = value * SIZES + size
	value = value * TURNS + turn
	local letters = {}
	for i = LETTERS, 1, -1 do
		local digit = value % 64
		letters[i] = string.sub(ABC, digit + 1, digit + 1)
		value = (value - digit) / 64
	end
	return table.concat(letters)
end

local shapesOf: { [string]: { Model } } = {}
local function shapes(kindName: string): { Model }
	if not shapesOf[kindName] then
		local list = ReplicatedStorage.Shared[ResourceCatalog.kinds[kindName].folder]:GetChildren()
		table.sort(list, function(a, b)
			return a.Name < b.Name
		end)
		shapesOf[kindName] = list :: any
	end
	return shapesOf[kindName]
end

-- Puts one resource on the ground at `groundCFrame` (a point on top of the plot).
function ResourceField.spawn(folder: Instance, kindName: string, groundCFrame: CFrame, rng: Random): Model
	local kind = ResourceCatalog.kinds[kindName]
	local size, turn = rng:NextNumber(kind.scale[1], kind.scale[2]), rng:NextNumber(0, 2 * math.pi)
	return ResourceField.put(folder, kindName, rng:NextInteger(1, #shapes(kindName)), groundCFrame, size, turn)
end

function ResourceField.put(folder: Instance, kindName: string, shape: number, groundCFrame: CFrame, size: number, turn: number): Model
	local kind = ResourceCatalog.kinds[kindName]
	local choices = shapes(kindName)
	local model = choices[(shape - 1) % #choices + 1]:Clone() :: Model
	if kindName == "Tree" then
		local foot = model.Log1
		foot.PivotOffset = CFrame.new(0,-foot.Size.Y/2,0)
		model.PrimaryPart = foot
	else
		-- Blender exports each mineral chunk relative to the ground under the deposit.
		model.WorldPivot = CFrame.identity
	end
	model:ScaleTo(model:GetScale() * size)
	-- Every template's pivot is the bottom centre of its trunk/base, so this sits it flat.
	model:PivotTo(groundCFrame * CFrame.Angles(0, turn, 0))
	model:SetAttribute("Kind", kindName)
	model:SetAttribute("Health", kind.health)
	model:SetAttribute("MaxHealth", kind.health)
	model.Parent = folder
	return model
end

-- Puts back everything in a save, or in a new layout. Takes a moment.
function ResourceField.load(plot: Model, field: string)
	Hitboxes.wait() -- a moment, only just after the server starts
	local folder = folderOf(plot, "Resources")
	folder:ClearAllChildren()
	local turnNow = (filling[plot] or 0) + 1
	filling[plot] = turnNow
	local corner = PlotGrid.corner(plot:FindFirstChild("Ground") :: BasePart)
	for i = 1, #field // LETTERS do
		local code = string.sub(field, (i - 1) * LETTERS + 1, i * LETTERS)
		local value = 0
		for letter = 1, LETTERS do
			value = value * 64 + ((string.find(ABC, string.sub(code, letter, letter), 1, true) or 1) - 1)
		end
		local function take(count: number): number
			local part = value % count
			value = (value - part) / count
			return part
		end
		local turn, size, z, x, shape = take(TURNS), take(SIZES), take(SPOTS), take(SPOTS), take(SHAPES)
		local kindName = KINDS[value + 1]
		if kindName then
			local scale = ResourceCatalog.kinds[kindName].scale
			local model = ResourceField.put(
				folder, kindName, shape + 1, corner * CFrame.new(x * STEP, 0, z * STEP),
				scale[1] + (scale[2] - scale[1]) * size / (SIZES - 1), turn / TURNS * 2 * math.pi
			)
			model:SetAttribute("Code", code)
		end
		if i % BATCH == 0 then
			task.wait()
			if filling[plot] ~= turnNow then
				return -- the plot was cleared while filling
			end
		end
	end
end

-- What's left on the plot, for a save.
function ResourceField.save(plot: Model): string
	local list = {}
	for _, model in folderOf(plot, "Resources"):GetChildren() do
		local code = model:GetAttribute("Code")
		if code and not model:GetAttribute("Broken") then
			table.insert(list, code)
		end
	end
	return table.concat(list)
end

-- Covers the whole plot in a new layout.
function ResourceField.fill(plot: Model)
	local ground = plot:FindFirstChild("Ground") :: BasePart
	local rng = Random.new()
	local patchSeed = rng:NextNumber(0, 10000) -- a different layout every time
	local cellsX = math.floor((ground.Size.X - 2 * FIELD.EDGE) / FIELD.CELL)
	local cellsZ = math.floor((ground.Size.Z - 2 * FIELD.EDGE) / FIELD.CELL)
	local list = {}
	for ix = 0, cellsX - 1 do
		for iz = 0, cellsZ - 1 do
			if rng:NextNumber() > FIELD.FILL then
				continue
			end
			local x = FIELD.EDGE + (ix + 0.5) * FIELD.CELL + rng:NextNumber(-FIELD.JITTER, FIELD.JITTER)
			local z = FIELD.EDGE + (iz + 0.5) * FIELD.CELL + rng:NextNumber(-FIELD.JITTER, FIELD.JITTER)
			-- Smooth noise decides where the stone patches are, so rocks and ore come in clusters.
			local patch = math.noise(x / FIELD.PATCH_SIZE, z / FIELD.PATCH_SIZE, patchSeed)
			local kind
			if patch > FIELD.PATCH_LEVEL then
				kind = if rng:NextNumber() < FIELD.ORE_IN_PATCH then 3 else 2
			else
				kind = if rng:NextNumber() < FIELD.ROCK_IN_FOREST then 2 else 1
			end
			table.insert(list, encode(kind, rng:NextInteger(1, math.min(#shapes(KINDS[kind]), SHAPES)), x, z, rng:NextInteger(0, SIZES - 1), rng:NextInteger(0, TURNS - 1)))
		end
	end
	ResourceField.load(plot, table.concat(list))
end

function ResourceField.clear(plot: Model)
	filling[plot] = (filling[plot] or 0) + 1
	folderOf(plot, "Resources"):ClearAllChildren()
	folderOf(plot, "Drops"):ClearAllChildren()
end

return ResourceField
