-- Steel frames and the crane: sizes, speeds and rules that the server (SteelFrame) and the player's
-- side (SteelWork) share.
--
-- The crane is three numbers: `Turn` (degrees), `Out` (how far along the arm the hook is) and `Hook`
-- (how high the hook hangs). Everything else follows from those.
local SteelCatalog = {}

SteelCatalog.TAG = "SteelSite"

SteelCatalog.MAST = 30 -- how high the arm is
SteelCatalog.OUT_MIN, SteelCatalog.OUT_MAX = 6, 32
SteelCatalog.HOOK_MIN, SteelCatalog.HOOK_MAX = 2, 26
SteelCatalog.TURN_SPEED = 26 -- degrees a second
SteelCatalog.OUT_SPEED = 9
SteelCatalog.HOOK_SPEED = 9
SteelCatalog.CHAIN = 1.6 -- from the hook to the top of what hangs on it

SteelCatalog.GRAB = 3.2 -- how close the hook has to be to a piece to pick it up
SteelCatalog.LAND = 1.8 -- how far off you can be, sideways, to set it down
SteelCatalog.LAND_HIGH = 2.5 -- and how far above
SteelCatalog.CONTROLS = 7 -- how close to the controls you have to be

SteelCatalog.LINED_UP = 1.6 -- degrees off that still count
SteelCatalog.LINE_TIME = 0.8 -- how long it has to stay there
SteelCatalog.REACH, SteelCatalog.HEIGHT = 12, 16 -- to line up and bolt

-- Tightening a bolt: hold until the needle is in the green, then let go.
SteelCatalog.TIGHTEN = 1.1 -- seconds from loose to too tight
SteelCatalog.GREEN_FROM, SteelCatalog.GREEN_TO = 0.66, 0.9

-- Where the hook hangs. `base` is the bottom of the mast.
function SteelCatalog.hook(base: CFrame, turn: number, out: number, hook: number): Vector3
	local angle = math.rad(turn)
	return base * Vector3.new(math.cos(angle) * out, hook, math.sin(angle) * out)
end

function SteelCatalog.near(from: Vector3, at: Vector3, half: Vector3?): boolean
	local offset = at - from
	return (offset * Vector3.new(1, 0, 1)).Magnitude <= SteelCatalog.REACH + (if half then half.X else 0) and math.abs(offset.Y) <= SteelCatalog.HEIGHT
end

return SteelCatalog
