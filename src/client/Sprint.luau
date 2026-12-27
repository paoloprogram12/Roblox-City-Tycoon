-- Hold Shift to sprint. On a controller, press the left stick (it stops when you stop moving).
-- On a phone there's a Sprint button that turns it on and off.
-- (Roblox's own shift lock uses Shift too, so server/ShiftLockOff turns that off.)
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterPlayer = game:GetService("StarterPlayer")
local UserInputService = game:GetService("UserInputService")

local ToolCatalog = require(game:GetService("ReplicatedStorage").Shared.ToolCatalog)
local BuildMode = require(script.Parent.BuildMode)

local WALK = StarterPlayer.CharacterWalkSpeed
local VIEW, SPRINT_VIEW = 70, 78 -- the camera widens a little, so it feels fast
local EASE = 8 -- how quickly the camera widens and goes back
local ACTION = "Sprint"

local player = Players.LocalPlayer

local Sprint = {}

function Sprint.start()
	local held, toggled = false, false
	ContextActionService:BindAction(ACTION, function(_, state, input)
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
			held = state == Enum.UserInputState.Begin
		elseif state == Enum.UserInputState.Begin then
			toggled = not toggled
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift, Enum.KeyCode.ButtonL3)
	ContextActionService:SetTitle(ACTION, "Sprint")
	ContextActionService:SetPosition(ACTION, UDim2.new(1, -170, 1, -90)) -- left of the jump button

	RunService.Heartbeat:Connect(function(deltaTime)
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not humanoid or BuildMode.isActive() then
			return -- build mode holds you still
		end
		local moving = humanoid.MoveDirection.Magnitude > 0.1
		if toggled and not moving and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			toggled = false
		end
		local sprinting = held or toggled
		local speed = if sprinting then ToolCatalog.current(player, "Shoes").stat else WALK -- 28 at first; walking is 16
		local push = player:GetAttribute("Pushing") -- a cart: a share of your speed, or the speed of what you drive
		if typeof(push) == "number" then -- it's just true while you push up a wall
			speed = if push > 2 then push else speed * push
		end
		if humanoid.WalkSpeed ~= speed then
			humanoid.WalkSpeed = speed
		end
		local camera = workspace.CurrentCamera
		local view = if sprinting and moving then SPRINT_VIEW else VIEW
		if camera.FieldOfView ~= view then
			local now = camera.FieldOfView + (view - camera.FieldOfView) * math.min(deltaTime * EASE, 1)
			camera.FieldOfView = if math.abs(now - view) < 0.05 then view else now
		end
	end)
end

return Sprint
