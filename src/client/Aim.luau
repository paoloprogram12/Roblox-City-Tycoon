-- What you're aiming at: whatever the dot in the middle of the screen is on (first person and
-- shift lock), or whatever the mouse is pointing at (regular third person). See CameraView.
-- While `Aim.active`, building, demolishing, chopping and mining only work on this.
-- Otherwise (touch screens) you tap the thing itself and the nearest target is picked for you.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer

local Aim = {}
Aim.active = false
Aim.cursor = false -- aim with the mouse cursor instead of the dot

local RANGE = 60

-- The line you aim along: where it starts and which way it goes.
function Aim.line(character: Model): (Vector3, Vector3)
	local camera = workspace.CurrentCamera
	local origin, look = camera.CFrame.Position, camera.CFrame.LookVector
	if Aim.cursor then
		local mouse = UserInputService:GetMouseLocation()
		look = camera:ViewportPointToRay(mouse.X, mouse.Y).Direction.Unit
	end
	-- In third person the camera is behind you: skip whatever is between it and you.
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
	local origin, look = Aim.line(character)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	local hit = workspace:Raycast(origin, look * RANGE, params)
	if hit then
		return hit.Instance :: BasePart, hit.Distance
	end
	return nil, RANGE
end

-- The first of `parts` that line goes through, seeing through everything else.
function Aim.among(parts: { Instance }): (BasePart?, number)
	local character = player.Character
	if not character or #parts == 0 then
		return nil, RANGE
	end
	local origin, look = Aim.line(character)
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
