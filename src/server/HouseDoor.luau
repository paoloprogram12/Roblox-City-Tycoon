-- Front doors of houses, cabins and offices that stand on a plot. The template and menu preview stay closed.
-- Press E to open one and E again to close it. It's solid, open or closed, so you have to use it.
-- Tenants open it for themselves and it shuts behind them, unless a player left it open (hold, release).
local HouseDoor = {}

local OPEN_ANGLE = 90
local SWING = 10 -- degrees each step, 30 steps a second
local PROMPT_DISTANCE = 8

-- Doorknobs, measured from the middle of the door. -Z is outside. The house's door already has one
-- on the outside.
local KNOBS = {
	Cabin_Openings_02_Door = {
		size = 0.46, color = Color3.fromRGB(222, 178, 82),
		at = { Vector3.new(-1.5, -0.7, -0.33), Vector3.new(-1.5, -0.7, 0.33) },
	},
	House_Front_Door_01 = {
		size = 0.5, color = Color3.fromRGB(247, 233, 205),
		at = { Vector3.new(-1.36, -0.8, 0.5) },
	},
}

KNOBS.House2_Front_Door_01 = KNOBS.House_Front_Door_01

type State = { wanted: boolean, holds: number, angle: number }
local doors: { [Model]: State } = setmetatable({}, { __mode = "k" }) :: any

-- Keeps the door open for a tenant. Returns once it's out of the way.
function HouseDoor.hold(model: Model)
	local state = doors[model]
	if not state then
		return
	end
	state.holds += 1
	local giveUp = os.clock() + 1.5
	while state.angle ~= OPEN_ANGLE and doors[model] == state and os.clock() < giveUp do
		task.wait()
	end
end

function HouseDoor.release(model: Model)
	local state = doors[model]
	if state then
		state.holds = math.max(state.holds - 1, 0)
	end
end

local function addKnobs(door: MeshPart)
	local look = KNOBS[door.Name]
	for _, at in if look then look.at else {} do
		local knob = Instance.new("Part")
		knob.Name = "Knob" -- Demolition skips these: they belong to the door
		knob.Shape = Enum.PartType.Ball
		knob.Size, knob.Color = Vector3.one * look.size, look.color
		knob.Material = Enum.Material.SmoothPlastic
		knob.TopSurface, knob.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		knob.CanCollide, knob.CanTouch, knob.CanQuery, knob.Massless = false, false, false, true
		knob.CFrame = door.CFrame * CFrame.new(at)
		local weld = Instance.new("Weld") -- follows the door as it swings
		weld.Part0, weld.Part1, weld.C0 = door, knob, CFrame.new(at)
		weld.Parent = knob
		knob.Parent = door
	end
end

-- An office's door has a pane of its own, a copy of the ones in the windows. It's welded on like a
-- knob, and has the same name so Demolition treats it the same.
local function addGlass(door: MeshPart, window: BasePart?)
	local size, at = door:GetAttribute("GlassSize"), door:GetAttribute("GlassAt")
	if not window or not size then return end
	local pane = window:Clone()
	pane.Name = "Knob"
	for name in pane:GetAttributes() do
		pane:SetAttribute(name, nil)
	end
	pane.CanCollide, pane.CanTouch, pane.CanQuery, pane.Massless = false, false, false, true
	pane.Size, pane.CFrame = size, door.CFrame * CFrame.new(at)
	local weld = Instance.new("Weld")
	weld.Part0, weld.Part1, weld.C0 = door, pane, CFrame.new(at)
	weld.Parent = pane
	pane.Anchored = false
	pane.Parent = door
end

-- A building can have two doors side by side. They open together. An office's doors have the
-- attribute Hinge: 1 if they turn on their +X side, -1 for the other.
function HouseDoor.attach(model: Model)
	local list, window = {}, nil
	for _, part in model:GetDescendants() do
		if part:IsA("MeshPart") and part:GetAttribute("Kind") == "Door" then
			local closed, side = part.CFrame, part:GetAttribute("Hinge")
			local hinge = if side then closed * CFrame.new(side * part.Size.X / 2, 0, 0) else part:GetPivot()
			-- Demolition measures the door in its closed position, even mid-swing.
			part:SetAttribute("ClosedFrame", closed)
			table.insert(list, { part = part, hinge = hinge, offset = hinge:ToObjectSpace(closed), turn = side or 1 })
		elseif part:IsA("MeshPart") and part:GetAttribute("Kind") == "Glass" and not window then
			window = part:Clone() -- before it turns into a blueprint
		end
	end
	if #list == 0 then return end
	task.defer(function()
		local function up(door: BasePart): boolean
			return door:IsDescendantOf(model) and model:IsDescendantOf(workspace) and door.Anchored
		end
		local function standing(): boolean
			for _, door in list do
				if up(door.part) then return true end
			end
			return false
		end
		-- They work once they're in and fastened.
		while standing() and not (list[1].part:GetAttribute("Fastened") or model:GetAttribute("Finished")) do
			task.wait(0.2)
		end
		if not standing() then return end

		local state: State = { wanted = false, holds = 0, angle = 0 }
		doors[model] = state
		local prompts = {}
		for _, door in list do
			addKnobs(door.part)
			addGlass(door.part, window)
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "DoorPrompt"
			prompt.ObjectText, prompt.ActionText = "Door", "Open"
			prompt.KeyboardKeyCode, prompt.GamepadKeyCode = Enum.KeyCode.E, Enum.KeyCode.ButtonX
			prompt.MaxActivationDistance = PROMPT_DISTANCE
			prompt.RequiresLineOfSight = false -- it works from both sides
			prompt.Parent = door.part
			prompt.Triggered:Connect(function()
				state.wanted = state.angle == 0 -- whatever it isn't now
			end)
			table.insert(prompts, prompt)
		end

		-- Someone standing in the way when it stops: it turns solid once they've moved.
		local query = OverlapParams.new()
		query.FilterDescendantsInstances = { model }
		local function inTheWay(door: BasePart): boolean
			for _, part in workspace:GetPartsInPart(door, query) do
				local body = part:FindFirstAncestorOfClass("Model")
				if body and body:FindFirstChildOfClass("Humanoid") then return true end
			end
			return false
		end

		while standing() do
			local goal = if state.wanted or state.holds > 0 then OPEN_ANGLE else 0
			if state.angle ~= goal then
				state.angle += math.clamp(goal - state.angle, -SWING, SWING)
				for _, door in list do
					if up(door.part) then
						door.part.CanCollide = false -- so it doesn't shove anyone while it swings
						door.part.CFrame = door.hinge * CFrame.Angles(0, -math.rad(state.angle) * door.turn, 0) * door.offset
					end
				end
				for _, prompt in prompts do
					prompt.ActionText = if state.angle == 0 then "Open" else "Close"
				end
				task.wait(1 / 30)
			else
				for _, door in list do
					if up(door.part) and not door.part.CanCollide and not inTheWay(door.part) then
						door.part.CanCollide = true
					end
				end
				task.wait(0.05)
			end
		end
		doors[model] = nil
		for _, prompt in prompts do
			prompt:Destroy()
		end
	end)
end

return HouseDoor
