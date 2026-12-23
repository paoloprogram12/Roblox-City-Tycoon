-- The three camera views. V goes through them in this order:
--   Third  regular third person. The mouse is free, and you aim by pointing it at things;
--          with something in your hands you turn to face what you point at.
--   Shift  shift lock: over the shoulder, the mouse is locked, you turn with the camera, and
--          you aim with the dot.
--   First  first person, also aiming with the dot. Scrolling all the way in gets here too, and
--          scrolling out goes back to the view you were in before.
--
-- Roblox's own camera does the work. For first person this adds what's missing:
--   * your body and whatever you're carrying stay visible (Roblox hides all of it)
--   * your arms hold tools steady instead of swinging about as you walk
--   * the dot to aim with (see Aim)
--   * the mouse comes free while a menu is open
-- Build mode has its own overhead camera.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local UIStyle = require(ReplicatedStorage.Shared.UIStyle)
local Aim = require(script.Parent.Aim)
local BuildMode = require(script.Parent.BuildMode)
local HUD = require(script.Parent.HUD)
local Panel = require(script.Parent.Panel)
local ToolSwing = require(script.Parent.ToolSwing)

local player = Players.LocalPlayer
local gameSettings = UserSettings():GetService("UserGameSettings")

local VIEWS = { "Third", "Shift", "First" } -- the order V goes through
local START = "Third"
local SHOULDER = Vector3.new(2.2, 0.6, 0) -- camera offset in shift lock
local FACE_RANGE = 14 -- how close something has to be for you to turn to it (Third)
local THIRD_DISTANCE = 11 -- how far back V puts the camera
local KEY = Enum.KeyCode.V

-- Looking down, the camera moves forward so you see your front instead of into your chest.
local FORWARD, FORWARD_DOWN = 0.5, 0.7
local BOB = 0.3 -- how much of the walk's bounce is left while holding something
local HOLD = CFrame.Angles(math.rad(90), 0, 0) -- arm straight out, like Roblox's tool pose

-- Worn on the head or right by the camera: stays hidden in first person.
local HIDDEN = {
	[Enum.AccessoryType.Hat] = true,
	[Enum.AccessoryType.Hair] = true,
	[Enum.AccessoryType.Face] = true,
	[Enum.AccessoryType.Neck] = true,
	[Enum.AccessoryType.Shoulder] = true,
	[Enum.AccessoryType.Front] = true,
	[Enum.AccessoryType.Eyebrow] = true,
	[Enum.AccessoryType.Eyelash] = true,
	[Enum.AccessoryType.Unknown] = true,
}

local CameraView = {}

function CameraView.isFirstPerson(): boolean
	local camera = workspace.CurrentCamera
	return camera.CameraType ~= Enum.CameraType.Scriptable
		and (camera.CFrame.Position - camera.Focus.Position).Magnitude < 1
end

-- Roblox has no "set zoom", so squeeze the zoom limits for a moment and let them go again.
local closest, farthest = player.CameraMinZoomDistance, player.CameraMaxZoomDistance
local change = 0
local changing = false
local function zoom(first: boolean)
	change += 1
	local thisChange = change
	changing = true
	if first then
		player.CameraMinZoomDistance = closest
		player.CameraMaxZoomDistance = closest
	else
		player.CameraMaxZoomDistance = farthest
		player.CameraMinZoomDistance = THIRD_DISTANCE
	end
	task.delay(0.3, function()
		if change == thisChange then
			player.CameraMinZoomDistance = closest
			player.CameraMaxZoomDistance = farthest
			changing = false
		end
	end)
end

local view = START
local lastThird = if START == "First" then "Third" else START -- where scrolling out goes back to
function CameraView.set(new: string)
	view = new
	if new ~= "First" then
		lastThird = new
	end
	if (new == "First") ~= CameraView.isFirstPerson() or changing then
		zoom(new == "First")
	end
end

-- Regular third person: turn to what the mouse is on, so you can swing at it.
local function faceCursor(character: Model, humanoid: Humanoid, deltaTime: number)
	local root = humanoid.RootPart
	if not root or humanoid.MoveDirection.Magnitude > 0.1 then
		return -- walking already turns you
	end
	local part, distance = Aim.part()
	if not part or part.Name == "Ground" then
		return
	end
	local origin, look = Aim.line(character)
	local offset = (origin + look * distance - root.Position) * Vector3.new(1, 0, 1)
	if offset.Magnitude < 1 or offset.Magnitude > FACE_RANGE or root.CFrame.LookVector:Dot(offset.Unit) > 0.995 then
		return
	end
	local goal = CFrame.lookAt(root.Position, root.Position + offset)
	root.CFrame = root.CFrame:Lerp(goal, math.min(deltaTime * 14, 1))
end

-- Shows everything but the head.
local function showBody(character: Model)
	for _, child in character:GetChildren() do
		if child:IsA("BasePart") and child.Name ~= "Head" then
			child.LocalTransparencyModifier = 0
		elseif child:IsA("Accessory") and not HIDDEN[child.AccessoryType] then
			for _, part in child:GetDescendants() do
				if part:IsA("BasePart") then
					part.LocalTransparencyModifier = 0
				end
			end
		end
	end
end

local function setJoint(character: Model, partName: string, jointName: string, pose: CFrame)
	local part = character:FindFirstChild(partName)
	local joint = part and part:FindFirstChild(jointName)
	if joint and (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) then
		(joint :: any).Transform = pose
	end
end

-- The walk animation is made to be seen from outside; up close it flings the tool around.
-- So while you hold something, your chest and tool arm stay still and only your legs walk.
-- (Only on your screen: other players see the normal animation.)
local function steadyArms(character: Model)
	local tool = character:FindFirstChildOfClass("Tool")
	ToolSwing.steady = if tool and character:FindFirstChild("UpperTorso") then HOLD else nil
	if not tool and not player:GetAttribute("Carrying") then
		return
	end
	-- The hips sway the whole upper body: keep a little of the bob, none of the twist.
	local hips = character:FindFirstChild("LowerTorso")
	local rootJoint = hips and hips:FindFirstChild("Root")
	if rootJoint then
		setJoint(character, "LowerTorso", "Root", CFrame.new((rootJoint :: any).Transform.Position * BOB))
	end
	setJoint(character, "UpperTorso", "Waist", CFrame.identity)
	if ToolSwing.steady then
		if not ToolSwing.isSwinging(character) then
			setJoint(character, "RightUpperArm", "RightShoulder", HOLD)
		end
		setJoint(character, "RightLowerArm", "RightElbow", CFrame.identity)
		setJoint(character, "RightHand", "RightWrist", CFrame.identity)
	end
end

-- Something in your hands that you aim with. Touch screens tap things directly instead.
local function handsFull(character: Model): boolean
	return UserInputService.PreferredInput ~= Enum.PreferredInput.Touch
		and (character:FindFirstChildOfClass("Tool") ~= nil or player:GetAttribute("Carrying") ~= nil)
end

function CameraView.start()
	local screen = UIStyle.screen("Crosshair", 0)
	local dot = UIStyle.create("Frame", {
		Name = "Dot",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(6, 6),
		BackgroundColor3 = UIStyle.Colors.White,
		Visible = false,
		Parent = screen,
	}, { UIStyle.corner(3), UIStyle.outline(2) })
	screen.IgnoreGuiInset = true -- the exact middle, where the mouse is locked

	-- Runs just after Roblox's camera, which is what hides the body.
	local wasShoulder = false
	RunService:BindToRenderStep("CameraView", Enum.RenderPriority.Camera.Value + 5, function(deltaTime)
		local first = CameraView.isFirstPerson()
		local menu = Panel.isOpen()
		local character = player.Character
		if not changing and not BuildMode.isActive() then
			view = if first then "First" else lastThird -- scrolled in or out
		end
		local free = not first and not menu and not BuildMode.isActive() and character ~= nil
		local holding = free and handsFull(character :: Model)
		local input = UserInputService.PreferredInput
		-- A gamepad has no cursor to point with, so it aims with the dot.
		local shoulder = free and input ~= Enum.PreferredInput.Touch
			and (lastThird == "Shift" or (holding and input == Enum.PreferredInput.Gamepad))
		Aim.cursor = holding and not shoulder
		Aim.active = (first and not menu) or shoulder or Aim.cursor
		dot.Visible = Aim.active and not Aim.cursor
		UserInputService.MouseIconEnabled = not dot.Visible -- the dot replaces the cursor
		if first and menu then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default -- Roblox locks it again every frame
		end
		if shoulder then
			-- Shift lock. Set after Roblox's camera, which undoes both every frame.
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
			gameSettings.RotationType = Enum.RotationType.CameraRelative
		elseif wasShoulder then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			gameSettings.RotationType = Enum.RotationType.MovementRelative
		end
		wasShoulder = shoulder
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not character or not humanoid then
			return
		end
		if first then
			showBody(character)
			local down = math.max(-workspace.CurrentCamera.CFrame.LookVector.Y, 0)
			humanoid.CameraOffset = Vector3.new(0, 0, -(FORWARD + FORWARD_DOWN * down))
		else
			if Aim.cursor then
				faceCursor(character, humanoid, deltaTime)
			end
			local goal = if shoulder then SHOULDER else Vector3.zero
			local offset = humanoid.CameraOffset:Lerp(goal, math.min(deltaTime * 12, 1))
			humanoid.CameraOffset = if (offset - goal).Magnitude < 0.01 then goal else offset
		end
	end)

	-- Right after Roblox's animator, so this wins over the walk animation.
	RunService.PreSimulation:Connect(function()
		local character = player.Character
		if character and CameraView.isFirstPerson() then
			steadyArms(character)
		else
			ToolSwing.steady = nil
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == KEY and not BuildMode.isActive() then
			CameraView.set(VIEWS[(table.find(VIEWS, view) or 0) % #VIEWS + 1])
		end
	end)

	if not player.Character then
		player.CharacterAdded:Wait()
	end
	CameraView.set(START)
	task.delay(4, function()
		if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
			HUD.toast("Press V to change the camera")
		end
	end)
end

return CameraView
