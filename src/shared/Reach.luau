-- Is the player close enough to something, and facing it, to interact with it?
-- Used for hammering a section, placing a piece in a slot, taking from the crate, and
-- chopping trees / mining rocks.
-- Shared so the client can show the same hint the server enforces.
--
-- Rules: some part of the target must be within `reach` studs along the ground (height
-- counts separately, up to `height`, so roofs can be worked on from beside the walls),
-- and the player must be facing it (within `angle` degrees of straight ahead).
-- Standing on top of / right under the target always counts as facing it.
local Reach = {}

export type Rule = { reach: number, height: number, angle: number, far: string, turn: string }

Reach.HAMMER = {
	reach = 6, height = 16, angle = 70,
	far = "Move closer to fasten it", turn = "Face the section to fasten it",
} :: Rule
Reach.PLACE = {
	reach = 10, height = 16, angle = 70, -- far enough to reach the ridge from beside the walls
	far = "Move closer to place it", turn = "Face the slot to place it",
} :: Rule
Reach.HARVEST = {
	reach = 6.5, height = 14, angle = 75,
	far = "Move closer", turn = "Face it to swing",
} :: Rule
Reach.DEMOLISH = {
	reach = 7.5, height = 16, angle = 75,
	far = "Move closer to demolish", turn = "Face it to swing",
} :: Rule
Reach.CRATE = {
	reach = 6, height = 8, angle = 85,
	far = "Move closer to the crate", turn = "Face the crate",
} :: Rule

-- Returns ok, plus a short message when not ok. `parts` can be one part or a list.
function Reach.check(root: BasePart, parts: { Instance } | BasePart, rule: Rule): (boolean, string?)
	local list = if typeof(parts) == "Instance" then { parts } else parts
	local facingDot = math.cos(math.rad(rule.angle))
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0 then look.Unit else Vector3.new(0, 0, -1)
	local inReach = false
	for _, part in list do
		if not part:IsA("BasePart") then
			continue
		end
		-- The point on this part closest to the player.
		local localPoint = part.CFrame:PointToObjectSpace(root.Position)
		local half = part.Size / 2
		local nearest = part.CFrame:PointToWorldSpace(localPoint:Max(-half):Min(half))
		local offset = nearest - root.Position
		local flat = Vector3.new(offset.X, 0, offset.Z)
		if math.abs(offset.Y) > rule.height or flat.Magnitude > rule.reach then
			continue
		end
		inReach = true
		if flat.Magnitude < 1 or look:Dot(flat.Unit) >= facingDot then
			return true
		end
	end
	return false, if inReach then rule.turn else rule.far
end

return Reach
