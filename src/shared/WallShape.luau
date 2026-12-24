-- The sizes and angles of a wall that's nailed together lying down and then pushed upright.
-- Shared, so the server and everyone's screen agree on where it is.
--
-- Every wall has a hinge: the inside bottom edge, where it meets the floor. X runs along the wall,
-- Y is up, and Z points into the house, which is where the wall lies before it's raised.
-- `angle` is 0 when it lies flat and 90 when it stands.
local WallShape = {}

WallShape.HEIGHT = 10
WallShape.THICK = 0.8
WallShape.TAG = "WallSite"
-- For nailing (see Reach). The boards lie around your feet, so you can hit them whichever way
-- you're turned: looking at one is enough.
WallShape.NAIL = { reach = 6, height = 8, angle = 179.9, far = "Move closer to hammer", turn = "" }

local HANDS = 4.4 -- how high up you push once it's steep enough
local ARMS = 1.7 -- from your hands back to the middle of your body

function WallShape.turn(angle: number): CFrame
	return CFrame.Angles(math.rad(90 - angle), 0, 0)
end

-- Where you hold it: how far in from the hinge, and how high. You start by lifting the far end,
-- and walk in under it as it goes up.
function WallShape.grip(angle: number): (number, number)
	local radians = math.rad(angle)
	local topHeight = WallShape.HEIGHT * math.sin(radians)
	if topHeight <= HANDS then
		return WallShape.HEIGHT * math.cos(radians), topHeight
	end
	return HANDS / math.tan(radians), HANDS
end

-- How far in from the hinge you stand.
function WallShape.stand(angle: number): number
	return WallShape.grip(angle) + ARMS
end

-- Are you standing where you can push? `at` is your position seen from the hinge.
function WallShape.canPush(at: Vector3, length: number, angle: number, slack: number): boolean
	return math.abs(at.X) <= length / 2 + 1 and math.abs(at.Z - WallShape.stand(angle)) <= slack and math.abs(at.Y) < 9
end

return WallShape
