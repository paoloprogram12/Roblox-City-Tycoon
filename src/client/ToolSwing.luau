-- Tool swing animations, made by adding an extra rotation to the character's right
-- shoulder joint every frame (no uploaded animation asset needed).
--
-- Works with both kinds of Roblox joints: classic Motor6D and the newer
-- AnimationConstraint. Both have a `Transform` that Roblox's animator sets each frame;
-- we add our swing on top of it during PreSimulation, right after the animator runs.
-- (Changing C0 or the shoulder attachment doesn't work with AnimationConstraint.)
--
-- ToolSwing.play() swings for the local player and tells the server, which relays it
-- so other players see the swing too. ToolSwing.impact() is when the hammer comes down,
-- which is when a hit should count. ToolSwing.play("Pry") hooks in and yanks back instead
-- (the crowbar). Tools marked "Fast" (ToolCatalog) swing twice as fast. Power tools don't swing:
-- ToolWork moves them.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local ToolWork = require(script.Parent.ToolWork)

local player = Players.LocalPlayer

local ToolSwing = {}

-- Keyframes: { time in seconds, extra shoulder angle in degrees }. Positive raises the arm.
local KEYS = {
	{ 0, 0 },
	{ 0.15, 80 }, -- wind up above the head
	{ 0.22, -35 }, -- fast strike down
	{ 0.42, 0 }, -- recover to the normal holding pose
}
local IMPACT = 0.22

local PRY_KEYS = {
	{ 0, 0 },
	{ 0.1, 45 }, -- short lift
	{ 0.18, -30 }, -- claw goes in
	{ 0.27, -38 }, -- strain against the nails
	{ 0.36, 50 }, -- yank
	{ 0.52, 0 },
}
local PRY_IMPACT = 0.31
local FAST = 2

local swinging: { [Model]: boolean } = {}

local function speedOf(character: Model?): number
	local tool = character and character:FindFirstChildOfClass("Tool")
	return if tool and tool:GetAttribute("Fast") then FAST else 1
end

-- Seconds from the start of your swing until it hits.
function ToolSwing.impact(style: string?): number
	return (if style == "Pry" then PRY_IMPACT else IMPACT) / speedOf(player.Character)
end

-- Is a tool in your hand that keeps going while you hold the button?
function ToolSwing.keepsGoing(): boolean
	local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
	return tool ~= nil and tool:GetAttribute("Auto") == true
end

-- In first person the arm rests here instead of following the walk animation (CameraView).
ToolSwing.steady = nil :: CFrame?
function ToolSwing.isSwinging(character: Model): boolean
	return swinging[character] == true
end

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

local function angleAt(keys, t: number): number
	for i = 2, #keys do
		local from, to = keys[i - 1], keys[i]
		if t <= to[1] then
			local alpha = smooth((t - from[1]) / (to[1] - from[1]))
			return from[2] + (to[2] - from[2]) * alpha
		end
	end
	return 0
end

-- Plays the swing on any character. Returns false if it's already mid-swing.
function ToolSwing.animate(character: Model?, style: string?): boolean
	if not character or swinging[character] then
		return false
	end
	local joint = shoulderOf(character) :: any
	if not joint then
		return false
	end
	local keys = if style == "Pry" then PRY_KEYS else KEYS
	local duration, speed = keys[#keys][1], speedOf(character)
	local tool = character:FindFirstChildOfClass("Tool")
	local entry = tool and ToolCatalog.byId[tool:GetAttribute("ToolId") or ""]
	if entry and entry.move and ToolWork.play(character, entry.move, duration / speed, function(name)
		if not ToolSwing.steady or character ~= player.Character or string.find(name, "Other") then
			return nil
		end
		return if name == "Shoulder" then ToolSwing.steady else CFrame.identity
	end) then
		swinging[character] = true
		task.delay(duration / speed, function()
			swinging[character] = nil
		end)
		return true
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
		local t = (os.clock() - start) * speed
		if t >= duration or not joint.Parent then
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
			if ToolSwing.steady and character == player.Character then
				animatorValue = ToolSwing.steady
			end
			local angle = math.rad(angleAt(keys, t))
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
function ToolSwing.play(style: string?): boolean
	if not ToolSwing.animate(player.Character, style) then
		return false
	end
	remote:FireServer(style)
	return true
end

-- Show other players' swings.
remote.OnClientEvent:Connect(function(swinger: Instance?, style: string?)
	if swinger and swinger:IsA("Model") then
		ToolSwing.animate(swinger, style) -- a hired builder
	elseif swinger and swinger ~= player then
		ToolSwing.animate((swinger :: Player).Character, style)
	end
end)

return ToolSwing
