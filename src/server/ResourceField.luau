-- Covers a plot in trees, stone and ore when a player claims it, and clears it when they leave.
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

-- Puts one resource on the ground at `groundCFrame` (a point on top of the plot).
function ResourceField.spawn(folder: Instance, kindName: string, groundCFrame: CFrame, rng: Random): Model
	local kind = ResourceCatalog.kinds[kindName]
	local choices = ReplicatedStorage.Shared[kind.folder]:GetChildren()
	local model = choices[rng:NextInteger(1, #choices)]:Clone() :: Model
	if kindName == "Tree" then
		local foot = model.Log1
		foot.PivotOffset = CFrame.new(0,-foot.Size.Y/2,0)
		model.PrimaryPart = foot
	else
		-- Blender exports each mineral chunk relative to the ground under the deposit.
		model.WorldPivot = CFrame.identity
	end
	model:ScaleTo(model:GetScale() * rng:NextNumber(kind.scale[1], kind.scale[2]))
	-- Every template's pivot is the bottom centre of its trunk/base, so this sits it flat.
	model:PivotTo(groundCFrame * CFrame.Angles(0, rng:NextNumber(0, 2 * math.pi), 0))
	model:SetAttribute("Kind", kindName)
	model:SetAttribute("Health", kind.health)
	model:SetAttribute("MaxHealth", kind.health)
	model.Parent = folder
	return model
end

-- Fills the whole plot. Returns how many resources were placed.
function ResourceField.fill(plot: Model): number
	Hitboxes.wait() -- a moment, only just after the server starts
	local folder = folderOf(plot, "Resources")
	folder:ClearAllChildren()
	local ground = plot:FindFirstChild("Ground") :: BasePart
	local corner = PlotGrid.corner(ground)
	local rng = Random.new()
	local patchSeed = rng:NextNumber(0, 10000) -- a different layout every time
	local cellsX = math.floor((ground.Size.X - 2 * FIELD.EDGE) / FIELD.CELL)
	local cellsZ = math.floor((ground.Size.Z - 2 * FIELD.EDGE) / FIELD.CELL)
	local count = 0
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
				kind = if rng:NextNumber() < FIELD.ORE_IN_PATCH then "Ore" else "Rock"
			else
				kind = if rng:NextNumber() < FIELD.ROCK_IN_FOREST then "Rock" else "Tree"
			end
			ResourceField.spawn(folder, kind, corner * CFrame.new(x, 0, z), rng)
			count += 1
			if count % BATCH == 0 then
				task.wait()
				if folder.Parent ~= plot then
					return count -- the plot was cleared while filling
				end
			end
		end
	end
	return count
end

function ResourceField.clear(plot: Model)
	folderOf(plot, "Resources"):ClearAllChildren()
	folderOf(plot, "Drops"):ClearAllChildren()
end

return ResourceField
