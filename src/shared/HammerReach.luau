-- Can this player hammer this section right now? Shared so the client can show the
-- same hint the server enforces ("Move closer" / "Face the section").
--
-- Rules: some part of the section must be within REACH studs along the ground (height
-- doesn't count much, so roofs can be hammered from beside the walls), and the player
-- must be facing it (within FACING_ANGLE degrees). Standing on top of / right under a
-- piece always counts as facing it.
local HammerReach = {}

HammerReach.REACH = 6 -- studs, measured along the ground
HammerReach.MAX_HEIGHT = 16 -- how far above/below the player a piece can be (roofs)
HammerReach.FACING_ANGLE = 70 -- degrees either side of straight ahead

local facingDot = math.cos(math.rad(HammerReach.FACING_ANGLE))

-- Returns ok, plus a short message when not ok.
function HammerReach.check(root: BasePart, parts: { Instance }): (boolean, string?)
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0 then look.Unit else Vector3.new(0, 0, -1)
	local inReach = false
	for _, part in parts do
		if not part:IsA("BasePart") then
			continue
		end
		-- The point on this piece closest to the player.
		local localPoint = part.CFrame:PointToObjectSpace(root.Position)
		local half = part.Size / 2
		local nearest = part.CFrame:PointToWorldSpace(localPoint:Max(-half):Min(half))
		local offset = nearest - root.Position
		local flat = Vector3.new(offset.X, 0, offset.Z)
		if math.abs(offset.Y) > HammerReach.MAX_HEIGHT or flat.Magnitude > HammerReach.REACH then
			continue
		end
		inReach = true
		if flat.Magnitude < 1 or look:Dot(flat.Unit) >= facingDot then
			return true
		end
	end
	return false, if inReach then "Face the section to hammer it" else "Move closer to hammer"
end

return HammerReach
