-- The bar at the bottom while you paint roads: brush, box and eraser, how wide the brush is, and
-- the check and cancel buttons. Looks like PlacementBar. RoadMode does the actual painting.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local RoadGrid = require(ReplicatedStorage.Shared.RoadGrid)
local Style = require(ReplicatedStorage.Shared.UIStyle)
local Art = require(script.Parent.Artwork)
local create, colors = Style.create, Style.Colors

local WIDTH = 934
local TRACK = 152 -- how long the slider is
local ON, OFF = Color3.fromHex("F5802D"), Color3.fromHex("8A5A3C")

local RoadBar = {}

local screen, holder, pop, title, detail, widthText, knob, done, doneText
local trackFill
local tools: { [string]: TextButton } = {}
local smallest, largest = 1, 2

local function panel(parent, name, x, y, w, h, color, radius, stroke)
	return Art.fill(create("Frame", {
		Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), Parent = parent,
	}, { Style.corner(radius), Style.outline(stroke) }), color)
end

local function label(parent, text, size, color)
	return Style.text({ Text = text, TextSize = size, TextColor3 = color or colors.White, Size = UDim2.fromScale(1, 1), Parent = parent })
end

local function button(parent, name, text, x, y, w, h, color, onClick)
	local new = create("TextButton", {
		Name = name, Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x + w / 2, y + h / 2), Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = color, Parent = parent,
	}, { Style.corner(12), Style.outline(3) })
	Style.pressable(new)
	new.Activated:Connect(onClick)
	return new, label(new, text, 21)
end

-- on: { tool = (name) -> (), width = (squares) -> (), done = () -> (), cancel = () -> () }
function RoadBar.init(on, minWidth: number, maxWidth: number)
	smallest, largest = minWidth, maxWidth
	screen = Style.screen("RoadModeUI", 5)
	screen.Enabled = false
	holder = create("Frame", {
		Name = "Bar", BackgroundTransparency = 1, Active = true,
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16),
		Size = UDim2.fromOffset(WIDTH, 134), Parent = screen,
	})
	Style.autoScale(holder)
	local tray = create("Frame", { Name = "Controls", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromScale(1, 1), Parent = holder })
	pop = create("UIScale", { Parent = tray })
	local guide = panel(tray, "Guide", 199, 0, WIDTH - 219, 51, "47291C", 15, 3)
	local mode = panel(tray, "Mode", 18, 0, 171, 51, "8B502B", 14, 3)
	local modeText = label(mode, "ROAD PLAN", 18, colors.Gold)
	modeText.Size = UDim2.new(1,0,0,36)
	local hint = label(guide, "", 17, colors.Cream)
	hint.Size = UDim2.new(1, 0, 0, 36)
	local function updateHint()
		hint.Text = if UserInputService.PreferredInput == Enum.PreferredInput.Touch
			then "Drag to paint   •   Two fingers to move and zoom"
			else "Drag to paint   •   Z / X width   •   WASD move   •   Scroll zoom   •   Right-drag turn"
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updateHint)
	updateHint()

	local body = panel(tray, "Case", 0, 38, WIDTH, 96, "CB3523", 21, 4)
	panel(body, "Inset", 9, 9, WIDTH - 18, 78, "4F2E21", 15, 3)
	panel(body, "Tool", 20, 19, 54, 58, "995227", 12, 2)
	Art.icon(body, "Roads", UDim2.fromOffset(47,48), 46)
	title = label(body, "", 22)
	detail = label(body, "", 17, colors.Cream)
	for _, item in { title, detail } do
		item.TextXAlignment = Enum.TextXAlignment.Left
		item.Size = UDim2.fromOffset(126, 29)
	end
	title.Position, detail.Position = UDim2.fromOffset(85, 20), UDim2.fromOffset(85, 47)

	for i, name in { "Brush", "Box", "Erase" } do
		local face, caption = button(body, name, name, 213 + (i - 1) * 85, 16, 76, 64, OFF, function()
			on.tool(name)
		end)
		tools[name] = face
		Art.icon(face, name, UDim2.fromOffset(38,21), 35)
		caption.TextSize = 17
		caption.Position, caption.Size = UDim2.fromOffset(0,38), UDim2.fromOffset(76,24)
	end

	-- The width slider.
	widthText = label(body, "", 18, colors.Cream)
	widthText.Position, widthText.Size = UDim2.fromOffset(484, 17), UDim2.fromOffset(TRACK, 26)
	local track = create("TextButton", {
		Name = "Width", Text = "", AutoButtonColor = false, BackgroundColor3 = colors.Outline,
		Position = UDim2.fromOffset(484, 53), Size = UDim2.fromOffset(TRACK, 12), Parent = body,
	}, { Style.corner(6), Style.outline(2) })
	trackFill = create("Frame", {
		Name = "Fill", BackgroundColor3 = colors.Orange, BorderSizePixel = 0, Parent = track,
	}, {Style.corner(6)})
	knob = create("Frame", {
		Name = "Knob", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(24, 30),
		BackgroundColor3 = colors.Gold, Parent = track,
	}, { Style.corner(8), Style.outline(3) })
	local sliding = false
	local function slideTo(x: number)
		local along = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
		on.width(math.floor(along * (largest - smallest) + 0.5) + smallest)
	end
	local function press(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			sliding = true
			slideTo(input.Position.X)
		end
	end
	track.InputBegan:Connect(press)
	knob.InputBegan:Connect(press)
	UserInputService.InputChanged:Connect(function(input)
		if sliding and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			slideTo(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			sliding = false
		end
	end)

	done, doneText = button(body, "Done", "Done", 665, 20, 122, 56, Color3.fromHex("75CF31"), on.done)
	button(body, "Cancel", "Cancel", 799, 20, 112, 56, Color3.fromHex("E84332"), on.cancel)
end

function RoadBar.show(name: string)
	title.Text = name
	screen.Enabled = true
	pop.Scale = 0.92
	TweenService:Create(pop, TweenInfo.new(0.18, Enum.EasingStyle.Back), { Scale = 1 }):Play()
end

function RoadBar.hide()
	screen.Enabled = false
end

function RoadBar.update(tool: string, width: number, patches: number, changed: boolean, sending: boolean)
	for name, face in tools do
		face.UIStroke.Color = if name == tool then colors.Gold else colors.Outline
		face.BackgroundColor3 = if name == tool then ON else OFF
	end
	widthText.Text = "Width: " .. width * RoadGrid.CELL .. " studs"
	local fraction = (width - smallest) / math.max(1, largest - smallest)
	knob.Position = UDim2.fromScale(fraction, 0.5)
	trackFill.Size = UDim2.fromScale(fraction, 1)
	detail.Text = if patches == 0 then (if changed then "Edited" else "No patches") elseif patches == 1 then "1 patch" else patches .. " patches"
	done.BackgroundColor3 = Color3.fromHex(if changed and not sending then "75CF31" else "806E62")
	doneText.Text = if sending then "..." else "Done"
end

-- Is this point (in screen pixels, below the top bar) on the bar?
function RoadBar.contains(point: Vector2): boolean
	local offset = point - holder.AbsolutePosition
	return offset.X >= 0 and offset.Y >= 0 and offset.X <= holder.AbsoluteSize.X and offset.Y <= holder.AbsoluteSize.Y
end

return RoadBar
