-- Laying stone: the sizes and rules that the server (StoneWall) and the hints (StoneWork) share.
local StoneCatalog = {}

StoneCatalog.TAG = "StoneSite"
StoneCatalog.BLOCK = Vector3.new(3, 1.5, 1.6)
StoneCatalog.MORTAR = 0.15 -- how thick it's spread
StoneCatalog.TAP = 0.13 -- how far one tap knocks a corner down
StoneCatalog.RATE = 7 -- patches of mortar a second
StoneCatalog.RADIUS = 1.5
StoneCatalog.REACH = 11
StoneCatalog.SUPPLY_REACH = 8

-- How a block sits: `left` and `right` are how many taps each side still needs.
function StoneCatalog.seat(size: Vector3, left: number, right: number): CFrame
	local low, high = left * StoneCatalog.TAP, right * StoneCatalog.TAP
	return CFrame.new(0, (low + high) / 2, 0) * CFrame.Angles(0, 0, math.atan2(high - low, size.X))
end

function StoneCatalog.near(from: Vector3, part: BasePart, reach: number): boolean
	local at, half = part.CFrame:PointToObjectSpace(from), part.Size / 2
	local offset = part.CFrame:PointToWorldSpace(at:Max(-half):Min(half)) - from
	return (offset * Vector3.new(1, 0, 1)).Magnitude <= reach and math.abs(offset.Y) < 14
end

return StoneCatalog
