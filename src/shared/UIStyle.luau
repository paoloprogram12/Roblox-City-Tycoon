-- Shared look for all game UI: colors, font and small helpers.
-- Matches the "Starter Shack UI Concept Sheet" (design doc, "UI design" section).
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local UIStyle = {}

UIStyle.Colors = {
	Orange = Color3.fromHex("F27730"), -- buttons, selection, highlights
	Rust = Color3.fromHex("E26628"), -- pressed / strong accents
	Wood = Color3.fromHex("8B5A2B"), -- belt leather, cards
	Panel = Color3.fromHex("5A3720"), -- dark wood text containers (cash, messages)
	Outline = Color3.fromHex("2E1B0E"), -- thick outlines around everything
	Tin = Color3.fromHex("CCCCD1"), -- metal handles, bolts
	Dark = Color3.fromHex("3A3A3A"), -- toolbox trays
	Gold = Color3.fromHex("F7C531"), -- coin, buckle, sparkles
	Green = Color3.fromHex("5DBB2F"), -- money gained, price tags
	Cream = Color3.fromHex("F6E3B8"), -- small header labels
	Red = Color3.fromHex("D93B2B"), -- toolbox body
	RedDark = Color3.fromHex("A82518"), -- toolbox lid
	White = Color3.new(1, 1, 1),
}

UIStyle.Font = Enum.Font.FredokaOne

-- Creates an Instance, sets its properties and parents its children in one go.
-- Parent is set last so the object is fully built before it appears.
function UIStyle.create(className: string, props: { [string]: any }?, children: { Instance }?): any
	local instance = Instance.new(className)
	local parent = nil
	for key, value in props or {} do
		if key == "Parent" then
			parent = value
		else
			(instance :: any)[key] = value
		end
	end
	for _, child in children or {} do
		child.Parent = instance
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end
local create = UIStyle.create

function UIStyle.corner(radius: number): UICorner
	return create("UICorner", { CornerRadius = UDim.new(0, radius) })
end

-- Thick dark outline around a frame or button.
function UIStyle.outline(thickness: number?, color: Color3?): UIStroke
	return create("UIStroke", {
		Thickness = thickness or 3,
		Color = color or UIStyle.Colors.Outline,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round,
	})
end

-- A text label in the game font. `Stroke` = outline thickness around the letters (0 for emoji icons).
function UIStyle.text(props: { [string]: any }): TextLabel
	local strokeThickness = props.Stroke
	local parent = props.Parent
	local label = create("TextLabel", {
		BackgroundTransparency = 1,
		Font = UIStyle.Font,
		TextColor3 = UIStyle.Colors.White,
		TextSize = 24,
	})
	for key, value in props do
		if key ~= "Stroke" and key ~= "Parent" then
			(label :: any)[key] = value
		end
	end
	if strokeThickness ~= 0 then
		create("UIStroke", {
			Thickness = strokeThickness or 2,
			Color = UIStyle.Colors.Outline,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
			Parent = label,
		})
	end
	label.Parent = parent
	return label
end

-- A ScreenGui that survives respawning.
function UIStyle.screen(name: string, displayOrder: number): ScreenGui
	return create("ScreenGui", {
		Name = name,
		DisplayOrder = displayOrder,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
end

-- Scales a piece of UI with the screen height so it fits phones and big monitors.
function UIStyle.autoScale(gui: GuiObject): UIScale
	local uiScale = create("UIScale", { Name = "AutoScale", Parent = gui })
	local camera = workspace.CurrentCamera
	local function update()
		local viewport = camera.ViewportSize
		local scale = math.clamp(viewport.Y / 800, 0.65, 1.25)
		if gui.Name == "Toolbox" or gui.Name:match("Menu$") then
			scale = math.min(scale, (viewport.Y - 72) / 500)
		end
		uiScale.Scale = math.max(0.1, math.min(scale, (viewport.X - 32) / gui.Size.X.Offset))
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	update()
	return uiScale
end

-- Buttons shrink a little while pressed and bounce back on release.
function UIStyle.pressable(button: GuiButton)
	local scale = create("UIScale", { Name = "PressScale", Parent = button })
	local downInfo = TweenInfo.new(0.08, Enum.EasingStyle.Quad)
	local upInfo = TweenInfo.new(0.2, Enum.EasingStyle.Back)
	button.MouseButton1Down:Connect(function()
		TweenService:Create(scale, downInfo, { Scale = 0.9 }):Play()
	end)
	local function release()
		TweenService:Create(scale, upInfo, { Scale = 1 }):Play()
	end
	button.MouseButton1Up:Connect(release)
	button.MouseLeave:Connect(release)
end

-- Three short gold lines fanning out from `position`.
-- `angle` is where they point: 0 = up, 90 = right, -90 = left.
function UIStyle.sparkles(position: UDim2, angle: number?): Frame
	local group = create("Frame", {
		Name = "Sparkles",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 0),
		Position = position,
	})
	for _, spread in { -35, 0, 35 } do
		local radians = math.rad((angle or 0) + spread)
		create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(5, 14),
			Position = UDim2.fromOffset(math.sin(radians) * 16, -math.cos(radians) * 16),
			Rotation = math.deg(radians),
			BackgroundColor3 = UIStyle.Colors.Gold,
			Parent = group,
		}, { UIStyle.corner(3), UIStyle.outline(1.5) })
	end
	return group
end

-- Dashed square outline built from small frames (Roblox outlines can't be dashed).
-- `size` is the square's width in pixels.
function UIStyle.dashedBox(parent: GuiObject, size: number, color: Color3): Frame
	local dash, gap, thickness = 7, 5, 3
	local box = create("Frame", {
		Name = "Dashes",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		Parent = parent,
	})
	local count = math.floor((size + gap) / (dash + gap))
	local step = (size - dash) / math.max(count - 1, 1)
	for i = 0, count - 1 do
		local p = i * step
		local pieces = {
			{ UDim2.fromOffset(p, 0), UDim2.fromOffset(dash, thickness) },
			{ UDim2.fromOffset(p, size - thickness), UDim2.fromOffset(dash, thickness) },
			{ UDim2.fromOffset(0, p), UDim2.fromOffset(thickness, dash) },
			{ UDim2.fromOffset(size - thickness, p), UDim2.fromOffset(thickness, dash) },
		}
		for _, piece in pieces do
			create("Frame", {
				Position = piece[1],
				Size = piece[2],
				BackgroundColor3 = color,
				BorderSizePixel = 0,
				Parent = box,
			})
		end
	end
	return box
end

-- 1250 -> "$1,250"
function UIStyle.formatMoney(amount: number): string
	local digits = tostring(math.floor(math.abs(amount) + 0.5))
	local withCommas = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if withCommas:sub(1, 1) == "," then
		withCommas = withCommas:sub(2)
	end
	return "$" .. withCommas
end

-- Big prices in a small space: $30K, $1.5M.
function UIStyle.shortMoney(amount: number): string
	if amount >= 1000000 then
		return "$" .. string.gsub(string.format("%.1f", amount / 1000000), "%.0$", "") .. "M"
	elseif amount >= 10000 then
		return "$" .. string.gsub(string.format("%.1f", amount / 1000), "%.0$", "") .. "K"
	end
	return UIStyle.formatMoney(amount)
end

return UIStyle
