-- "Carrying an armful" pose: both arms raised forward under the stack of pieces.
-- Applies to every character whose player is carrying construction pieces (the server
-- sets the player's "Carrying" attribute), so you see other players carrying too.
--
-- Same trick as ToolSwing: overwrite the arm joints' Transform every frame during
-- PreSimulation. That works for both classic Motor6D and newer AnimationConstraint joints.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CarryRig = require(ReplicatedStorage.Shared.CarryRig) -- the pose angles live here

type PosedJoint = { joint: any, pose: CFrame }
local posed: { [Player]: { PosedJoint } } = {}

local function jointsFor(character: Model): { PosedJoint }
	local list = {}
	local function add(partName: string, jointName: string, pose: CFrame)
		local part = character:FindFirstChild(partName)
		local joint = part and part:FindFirstChild(jointName)
		if joint and (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) then
			table.insert(list, { joint = joint, pose = pose })
		end
	end
	if character:FindFirstChild("UpperTorso") then -- R15
		add("RightUpperArm", "RightShoulder", CarryRig.shoulderPose(1))
		add("LeftUpperArm", "LeftShoulder", CarryRig.shoulderPose(-1))
		add("RightLowerArm", "RightElbow", CarryRig.elbowPose())
		add("LeftLowerArm", "LeftElbow", CarryRig.elbowPose())
	else -- R6: shoulders swing around their Z axis, mirrored left to right
		add("Torso", "Right Shoulder", CFrame.Angles(0, 0, math.rad(90)))
		add("Torso", "Left Shoulder", CFrame.Angles(0, 0, -math.rad(90)))
	end
	return list
end

local function refresh(player: Player)
	local old = posed[player]
	if old then
		posed[player] = nil
		for _, item in old do
			pcall(function()
				item.joint.Transform = CFrame.identity -- the animator takes over again
			end)
		end
	end
	if (player:GetAttribute("Carrying") or player:GetAttribute("Pushing")) and player.Character then
		posed[player] = jointsFor(player.Character)
	end
end

local function watch(player: Player)
	player:GetAttributeChangedSignal("Carrying"):Connect(function()
		refresh(player)
	end)
	-- Pushing a wheelbarrow looks the same. (The number changes with how full it is.)
	local pushing = false
	player:GetAttributeChangedSignal("Pushing"):Connect(function()
		local now = player:GetAttribute("Pushing") ~= nil
		if now ~= pushing then
			pushing = now
			refresh(player)
		end
	end)
	player.CharacterAdded:Connect(function()
		task.defer(refresh, player)
	end)
	refresh(player)
end

Players.PlayerAdded:Connect(watch)
for _, player in Players:GetPlayers() do
	watch(player)
end
Players.PlayerRemoving:Connect(function(player)
	posed[player] = nil
end)

-- Runs right after Roblox's animator each frame, so the pose wins over walk/idle arms.
RunService.PreSimulation:Connect(function()
	for _, joints in posed do
		for _, item in joints do
			if item.joint.Parent then
				pcall(function()
					item.joint.Transform = item.pose
				end)
			end
		end
	end
end)

return {}
