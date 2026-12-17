-- Hammer swing animation, made by adding an extra rotation to the character's right
-- shoulder joint every frame (no uploaded animation asset needed).
--
-- Works with both kinds of Roblox joints: classic Motor6D and the newer
-- AnimationConstraint. Both have a `Transform` that Roblox's animator sets each frame;
-- we add our swing on top of it during PreSimulation, right after the animator runs.
-- (Changing C0 or the shoulder attachment doesn't work with AnimationConstraint.)
--
-- ToolSwing.play() swings for the local player and tells the server, which relays it
-- so other players see the swing too. ToolSwing.IMPACT is when the hammer comes down,
-- which is when a hit should count.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

local ToolSwing = {}

-- Keyframes: { time in seconds, extra shoulder angle in degrees }. Positive raises the arm.
local KEYS = {
	{ 0, 0 },
	{ 0.15, 80 }, -- wind up above the head
	{ 0.22, -35 }, -- fast strike down
	{ 0.42, 0 }, -- recover to the normal holding pose
}
ToolSwing.IMPACT = 0.22
ToolSwing.DURATION = KEYS[#KEYS][1]

local swinging: { [Model]: boolean } = {}

local function shoulderOf(character: Model): Instance?
	local upperArm = character:FindFirstChild("RightUpperArm") -- R15
	if upperArm then
		return upperArm:FindFirstChild("RightShoulder")
	end
	local torso = character:FindFirstChild("Torso") -- R6
	return torso and torso:FindFirstChild("Right Shoulder")
end

local function smooth(alpha: number): number
	return alpha * alpha * (3 - 2 * alpha)
end

local function angleAt(t: number): number
	for i = 2, #KEYS do
		local from, to = KEYS[i - 1], KEYS[i]
		if t <= to[1] then
			local alpha = smooth((t - from[1]) / (to[1] - from[1]))
			return from[2] + (to[2] - from[2]) * alpha
		end
	end
	return 0
end

-- Plays the swing on any character. Returns false if it's already mid-swing.
function ToolSwing.animate(character: Model?): boolean
	if not character or swinging[character] then
		return false
	end
	local joint = shoulderOf(character) :: any
	if not joint then
		return false
	end
	swinging[character] = true
	-- R15 shoulders lift the arm around X; R6 shoulders around Z.
	local isR6 = joint.Name == "Right Shoulder"

	local start = os.clock()
	local animatorValue: CFrame? = nil
	local lastWritten: CFrame? = nil
	local connection
	local function finish()
		connection:Disconnect()
		swinging[character] = nil
		-- Put back what the animator had set, in case nothing is animating this joint.
		if animatorValue and joint.Parent then
			pcall(function()
				joint.Transform = animatorValue
			end)
		end
	end
	connection = RunService.PreSimulation:Connect(function()
		local t = os.clock() - start
		if t >= ToolSwing.DURATION or not joint.Parent then
			finish()
			return
		end
		local ok = pcall(function()
			-- The animator normally resets Transform every frame. If it didn't (no
			-- animation playing), reuse its last value so the swing doesn't stack up.
			local current = joint.Transform
			if not lastWritten or not current:FuzzyEq(lastWritten) then
				animatorValue = current
			end
			local angle = math.rad(angleAt(t))
			local extra = if isR6 then CFrame.Angles(0, 0, angle) else CFrame.Angles(angle, 0, 0)
			lastWritten = (animatorValue :: CFrame) * extra
			joint.Transform = lastWritten
		end)
		if not ok then
			finish() -- never leave a broken swing running
		end
	end)
	return true
end

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ToolSwing") :: RemoteEvent

-- Swing for the local player. Returns false while a swing is still playing.
function ToolSwing.play(): boolean
	if not ToolSwing.animate(player.Character) then
		return false
	end
	remote:FireServer()
	return true
end

-- Show other players' swings.
remote.OnClientEvent:Connect(function(swinger: Player)
	if swinger ~= player then
		ToolSwing.animate(swinger.Character)
	end
end)

return ToolSwing
