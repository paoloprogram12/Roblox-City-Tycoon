-- What the dot in the middle of the screen is on.
-- While `Aim.active` (first person, or the over-the-shoulder camera you get with something in
-- your hands; see CameraView), building, demolishing, chopping and mining only work on this.
-- Otherwise (touch screens) you tap the thing itself and the nearest target is picked for you.
local Players = game:GetService("Players")

local player = Players.LocalPlayer

local Aim = {}
Aim.active = false

local RANGE = 60

-- The dot's line: where it starts and which way it goes.
local function line(character: Model): (Vector3, Vector3)
	local camera = workspace.CurrentCamera
	local origin, look = camera.CFrame.Position, camera.CFrame.LookVector
	-- Over the shoulder the camera is behind you: skip whatever is between it and you.
	local head = character:FindFirstChild("Head") :: BasePart?
	if head then
		origin += look * math.max((head.Position - origin):Dot(look), 0)
	end
	return origin, look
end

-- Returns the part and how far along the line it is.
function Aim.part(): (BasePart?, number)
	local character = player.Character
	if not character then
		return nil, RANGE
	end
	local origin, look = line(character)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	local hit = workspace:Raycast(origin, look * RANGE, params)
	if hit then
		return hit.Instance :: BasePart, hit.Distance
	end
	return nil, RANGE
end

-- The first of `parts` the dot's line goes through, seeing through everything else.
function Aim.among(parts: { Instance }): (BasePart?, number)
	local character = player.Character
	if not character or #parts == 0 then
		return nil, RANGE
	end
	local origin, look = line(character)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = parts
	local hit = workspace:Raycast(origin, look * RANGE, params)
	if hit then
		return hit.Instance :: BasePart, hit.Distance
	end
	return nil, RANGE
end

return Aim
