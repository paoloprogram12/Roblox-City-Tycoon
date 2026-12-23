-- A round button on the ground that does something each time a player steps on it, with a label
-- floating above. For testing tools (DebugButton, TestPlot).
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local RADIUS = 2.5
local PRESS = 0.25 -- how far the button sinks

local StepPad = {}

-- Checked by position, because Touched fires many times for a single step.
local function standingOn(player: Player, ground: Vector3): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return false
	end
	local offset = root.Position - ground
	if Vector2.new(offset.X, offset.Z).Magnitude > RADIUS + 0.5 then
		return false
	end
	-- Measured from the feet, because avatars come in all sizes.
	local feet = math.huge
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") then
			feet = math.min(feet, part.Position.Y - part.Size.Y / 2)
		end
	end
	-- In the air (jumping) doesn't count, so landing again is a new step.
	return math.abs(feet - ground.Y) < 1.5
end

-- `ground` is the point on the floor in the middle of the pad.
function StepPad.new(name: string, ground: Vector3, label: string, color: string, onStep: (Player) -> ()): Model
	local model = Instance.new("Model")
	model.Name = name

	-- Cylinders lie on their side in Roblox, so both get turned upright.
	local function disc(part_name: string, radius: number, height: number, bottom: number, hex: string): Part
		local part = Instance.new("Part")
		part.Name = part_name
		part.Shape = Enum.PartType.Cylinder
		part.Size = Vector3.new(height, radius * 2, radius * 2)
		part.CFrame = CFrame.new(ground + Vector3.new(0, bottom + height / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		part.Color = Color3.fromHex(hex)
		part.Material = Enum.Material.SmoothPlastic
		part.Anchored = true
		part.Parent = model
		return part
	end
	disc("Base", RADIUS + 0.4, 0.2, 0, "3A3A3A")
	local button = disc("Button", RADIUS, 0.4, 0.1, color)
	local up = button.CFrame
	local down = up - Vector3.new(0, PRESS, 0)

	local sign = Instance.new("BillboardGui")
	sign.Size = UDim2.fromScale(7, 1.4)
	sign.StudsOffsetWorldSpace = Vector3.new(0, 7, 0)
	sign.MaxDistance = 80
	sign.Adornee = button
	sign.Parent = button
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.TextScaled = true
	text.Font = Enum.Font.FredokaOne
	text.TextColor3 = Color3.new(1, 1, 1)
	text.Text = label
	text.Parent = sign
	local outline = Instance.new("UIStroke")
	outline.Thickness = 2
	outline.Color = Color3.fromHex("2E1B0E")
	outline.Parent = text
	model.Parent = workspace

	task.spawn(function()
		local wasOn: { [Player]: boolean } = {}
		local pressed = false
		while model.Parent do
			local anyone = false
			for _, player in Players:GetPlayers() do
				local on = standingOn(player, ground)
				if on and not wasOn[player] then
					task.spawn(onStep, player)
				end
				wasOn[player] = on
				anyone = anyone or on
			end
			for player in wasOn do
				if not player.Parent then
					wasOn[player] = nil
				end
			end
			if anyone ~= pressed then
				pressed = anyone
				TweenService:Create(button, TweenInfo.new(0.1), { CFrame = if pressed then down else up }):Play()
			end
			task.wait(0.05)
		end
	end)
	return model
end

return StepPad
