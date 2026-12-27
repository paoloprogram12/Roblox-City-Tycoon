-- Installed on placed houses and cabins only. The template and menu preview stay closed.
local HouseDoor = {}

function HouseDoor.attach(model: Model)
	local door
	for _, part in model:GetDescendants() do
		if part:IsA("MeshPart") and part:GetAttribute("Kind") == "Door" then door = part end
	end
	if not door then return end
	local closed = door.CFrame
	local hinge = door:GetPivot()
	local offset = hinge:ToObjectSpace(closed)
	local query = OverlapParams.new()
	query.FilterDescendantsInstances = {model}
	query.FilterType = Enum.RaycastFilterType.Exclude
	local function nearby()
		for _, part in workspace:GetPartBoundsInBox(closed, Vector3.new(6, 8, 13), query) do
			local body = part.Parent
			if body and body:FindFirstChildOfClass("Humanoid") then return true end
		end
		return false
	end
	-- Demolition measures the door in its closed position, even mid-swing.
	door:SetAttribute("ClosedFrame", closed)
	task.defer(function()
		local angle = 0
		while door:IsDescendantOf(model) and model:IsDescendantOf(workspace) and door.Anchored do
			if door:GetAttribute("Fastened") or model:GetAttribute("Finished") then
				local goal = if nearby() then 90 else 0
				while angle ~= goal do
					if not door:IsDescendantOf(model) or not door.Anchored then return end
					angle += math.clamp(goal - angle, -10, 10)
					door.CanCollide = angle == 0
					door.CFrame = hinge * CFrame.Angles(0, -math.rad(angle), 0) * offset
					task.wait(1/30)
				end
			end
			task.wait(.2)
		end
	end)
end

return HouseDoor
