-- What the dot in the middle of the screen is on.
-- While `Aim.active` (first person, or the over-the-shoulder camera you get with something in
-- your hands; see CameraView), building, demolishing, chopping and mining only work on this.
-- Otherwise (touch screens) you tap the thing itself and the nearest target is picked for you.
local Players = game:GetService("Players")

local player = Players.LocalPlayer

local Aim = {}
Aim.active = false

local RANGE = 60

-- Returns the part and the exact spot on it.
function Aim.part(): (BasePart?, Vector3?)
	local character = player.Character
	if not character then
		return nil, nil
	end
	local camera = workspace.CurrentCamera
	local origin, look = camera.CFrame.Position, camera.CFrame.LookVector
	-- Over the shoulder the camera is behind you: skip whatever is between it and you.
	local head = character:FindFirstChild("Head") :: BasePart?
	if head then
		origin += look * math.max((head.Position - origin):Dot(look), 0)
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	local hit = workspace:Raycast(origin, look * RANGE, params)
	if not hit then
		return nil, nil
	end
	return hit.Instance :: BasePart, hit.Position
end

return Aim
