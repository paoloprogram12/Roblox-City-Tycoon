-- How power tools move (ToolSwing uses this). Instead of swinging, you hold them in both hands and
-- they shake, kick or push for as long as you keep going. Which tool does what is `move` in
-- shared/ToolCatalog:
--   Nail    kicks back with every nail        Drill   pushes into it, shaking
--   Saw     rocks and sweeps from side to side    Jack    bounces up and down
--   Throw   (dynamite) is thrown overarm, with one hand
--
-- Same trick as ToolSwing: it sets the joints' Transform every frame, right after Roblox's animator.
local RunService = game:GetService("RunService")

local ToolWork = {}

local EASE_IN = 0.07 -- seconds to get into the pose
local LINGER = 0.3 -- and how long you stay in it after the last hit, so it doesn't drop between hits
local EASE_OUT = 0.18

local JOINTS = {
	Shoulder = { "RightUpperArm", "RightShoulder" }, Elbow = { "RightLowerArm", "RightElbow" }, Wrist = { "RightHand", "RightWrist" },
	OtherShoulder = { "LeftUpperArm", "LeftShoulder" }, OtherElbow = { "LeftLowerArm", "LeftElbow" },
	Waist = { "UpperTorso", "Waist" },
}

-- What to do at a point in the hit (0 to 1) and in time (seconds), in degrees:
--   arm      how far the upper arm is lifted      forearm  the same for the lower arm (90 is level)
--   tool     how far the tool points up           side     how far your body turns
--   lean     how far you lean forward             other    where the other arm goes: { arm, forearm, in }
type Pose = { arm: number, forearm: number, tool: number, side: number, lean: number, other: { number }? }
local INWARD = 20 -- with both hands, the tool is more in front of you
local HIT = 0.52 -- when in the hit it lands (ToolSwing.impact)

local function shake(now: number, size: number): number
	return (math.sin(now * 127) + math.sin(now * 89 + 1.3) * 0.6) * size
end

-- Shoots up when the hit lands and settles again.
local function kick(p: number): number
	if p < HIT then
		return 0
	end
	local after = (p - HIT) / (1 - HIT)
	return if after < 0.2 then after / 0.2 else (1 - (after - 0.2) / 0.8) ^ 2
end

local moves: { [string]: (number, number) -> Pose } = {}

function moves.Nail(p, _now)
	local k = kick(p)
	local arm, forearm = 36 - 14 * k, 88 + 14 * k
	return { arm = arm, forearm = forearm, tool = 13 * k, side = 0, lean = 4 - 5 * k, other = { 82 - 4 * k, 92 + 5 * k, 41 } }
end

function moves.Drill(p, now)
	local push = math.sin(math.pi * p) ^ 2
	local rattle = shake(now, 1.3)
	local arm = 32 + 14 * push
	return { arm = arm, forearm = 88 + rattle, tool = rattle, side = 0, lean = 4 + 5 * push, other = { 80 + 8 * push, 91 + rattle, 41 } }
end

function moves.Saw(p, now)
	local rock = math.sin(2 * math.pi * p)
	local rattle = shake(now, 0.9)
	local arm = 46 + 8 * math.sin(math.pi * p) ^ 2
	return { arm = arm, forearm = 100 + rattle, tool = -4 + 7 * rock + rattle, side = 9 * rock, lean = 5, other = { arm, 84 + rattle, 46 } }
end

function moves.Jack(p, now)
	local bounce = math.abs(math.sin(2 * math.pi * p))
	local rattle = shake(now, 0.7)
	local arm = 62 + 13 * bounce
	-- Tipped, so the point is a bit in front of you.
	return { arm = arm, forearm = arm + 14 + rattle, tool = 14 + rattle, side = 0, lean = 7 - 3 * bounce, other = { 2 + 5 * bounce, 82 + 13 * bounce + rattle, 68 } }
end

function moves.Throw(p, _now)
	local back = math.clamp(p / 0.36, 0, 1)
	local forward = math.clamp((p - 0.36) / (HIT - 0.36), 0, 1)
	local rest = math.clamp((p - 0.62) / 0.38, 0, 1)
	back, rest = back * back * (3 - 2 * back), rest * rest * (3 - 2 * rest)
	-- Back over your shoulder, down in front of you, and up again to where you hold it.
	local arm = 90 + 75 * back - 110 * forward + 35 * rest
	local bend = 60 * back * (1 - forward)
	return { arm = arm, forearm = arm + bend, tool = arm + bend - 90, side = -14 * back + 24 * forward - 10 * rest, lean = -7 * back + 17 * forward - 10 * rest }
end

local function turn(x: number, y: number): CFrame
	return CFrame.Angles(0, math.rad(y), 0) * CFrame.Angles(math.rad(x), 0, 0)
end

local function posed(pose: Pose): { [string]: CFrame }
	-- The hand makes up for how the arm is turned: `tool` 0 is level and straight ahead.
	local inward = if pose.other then INWARD else 0
	local list = {
		Shoulder = turn(pose.arm, inward),
		Elbow = turn(pose.forearm - pose.arm, 0),
		Wrist = turn(-pose.forearm, 0) * turn(90 + pose.tool, -inward),
		Waist = turn(-pose.lean, pose.side),
	}
	local other = pose.other
	if other then
		list.OtherShoulder = turn(other[1], -other[3])
		list.OtherElbow = turn(other[2] - other[1], 0)
	end
	return list
end

type Work = { move: string, start: number, length: number, began: number, last: number, once: boolean }
local working: { [Model]: Work } = {}

-- Is this character busy with a power tool, or only just done? Then its arms are in our hands.
function ToolWork.busy(character: Model): boolean
	return working[character] ~= nil
end

-- One hit, `length` seconds long. `steady` gives where a joint rests in first person (or nil).
-- Returns false when the character can't do it (the old kind with 6 parts).
function ToolWork.play(character: Model, move: string, length: number, steady: (string) -> CFrame?): boolean
	local joints: { [string]: any } = {}
	for name, path in JOINTS do
		local part = character:FindFirstChild(path[1])
		local joint = part and part:FindFirstChild(path[2])
		if not joint then
			return false
		end
		joints[name] = joint
	end
	local now = os.clock()
	local old = working[character]
	if old and old.move == move then
		old.start, old.last, old.length = now, now + length, length
		return true
	end
	local tool = character:FindFirstChildOfClass("Tool")
	local work: Work = { move = move, start = now, length = length, began = now, last = now + length, once = move == "Throw" }
	working[character] = work

	local rest: { [string]: CFrame }, written: { [string]: CFrame } = {}, {}
	local connection
	local function finish()
		connection:Disconnect()
		if working[character] == work then
			working[character] = nil
			for name, joint in joints do
				if joint.Parent and rest[name] then
					joint.Transform = rest[name] -- in case nothing is animating it
				end
			end
		end
	end
	connection = RunService.PreSimulation:Connect(function()
		local time = os.clock()
		local over = time - work.last - (if work.once then 0 else LINGER)
		local gone = not tool or tool.Parent ~= character -- put away
		if working[character] ~= work or over > EASE_OUT or gone or not joints.Shoulder.Parent then
			finish()
			return
		end
		local weight = math.min((time - work.began) / EASE_IN, 1) * (1 - math.clamp(over / EASE_OUT, 0, 1))
		weight = weight * weight * (3 - 2 * weight)
		-- Between hits it keeps running, without pushing.
		local ok = pcall(function()
			local pose = moves[work.move](math.min((time - work.start) / work.length, 1), time)
			for name, target in posed(pose) do
				local joint = joints[name]
				if not joint.Parent then
					continue
				end
				-- If nothing is animating the joint it still has what we wrote: don't build on that.
				local current = joint.Transform
				if not written[name] or not current:FuzzyEq(written[name]) then
					rest[name] = current
				end
				written[name] = (steady(name) or rest[name]):Lerp(target, weight)
				joint.Transform = written[name]
			end
		end)
		if not ok then
			finish() -- never leave a broken pose running
		end
	end)
	return true
end

return ToolWork
