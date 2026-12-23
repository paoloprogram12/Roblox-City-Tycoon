-- Placement controls share the toolbox's painted case and the belt's leather trim.
local Input = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Style = require(game:GetService("ReplicatedStorage").Shared.UIStyle)
local BuildingCatalog = require(game:GetService("ReplicatedStorage").Shared.BuildingCatalog)
local player = game:GetService("Players").LocalPlayer
local Art = require(script.Parent.Artwork)
local create, colors = Style.create, Style.Colors

local PlacementBar = {}
local screen, holder, title, detail, place, caption, pop
local shortcuts = {}
local footprint, price
local PlotGrid = require(game:GetService("ReplicatedStorage").Shared.PlotGrid)
local current -- the building being placed

local function panel(parent, name, x, y, w, h, color, radius, stroke)
	local frame = create("Frame", {
		Name = name,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		Parent = parent,
	}, { Style.corner(radius), Style.outline(stroke) })
	return Art.fill(frame, color)
end

local function label(parent, text, size, color)
	return Style.text({
		Text = text, TextSize = size, TextColor3 = color or colors.White,
		Size = UDim2.fromScale(1, 1), Parent = parent,
	})
end

local function action(parent, name, x, width, color, key, callback)
	local button = create("TextButton", {
		Name = name, Text = "", AutoButtonColor = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x + width / 2, 48),
		Size = UDim2.fromOffset(width, 56),
		BackgroundColor3 = Color3.fromHex(color), Parent = parent,
	}, { Style.corner(13), Style.outline(3) })
	-- Multiplicative shading lets the purchase button change color with validity.
	create("UIGradient", {
		Rotation = 90, Color = ColorSequence.new(colors.White, Color3.fromHex("EBEBEB")),
		Parent = button,
	})
	local text = label(button, name, 23)
	if key then
		local badge = panel(button, "Shortcut", 10, 13, 30, 30, "FFDA91", 7, 2)
		Style.text({
			Text = key, Stroke = 0, TextSize = 19, TextColor3 = colors.Outline,
			Size = UDim2.fromScale(1, 1), Parent = badge,
		})
		table.insert(shortcuts, { badge = badge, text = text })
	end
	Style.pressable(button)
	button.Activated:Connect(callback)
	return button, text
end

function PlacementBar.init(rotate, tryPlace, cancel)
	screen = Style.screen("BuildModeUI", 5)
	screen.Enabled = false
	holder = create("Frame", {
		Name = "Bar", BackgroundTransparency = 1, Active = true,
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16),
		Size = UDim2.fromOffset(774, 134), Parent = screen,
	})
	Style.autoScale(holder)
	local tray = create("Frame", {
		Name = "Controls", BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromScale(1, 1), Parent = holder,
	})
	pop = create("UIScale", { Parent = tray })
	local guide = panel(tray, "Guide", 160, 0, 594, 51, "47291C", 15, 3)
	local sizeBadge = panel(tray, "Footprint", 18, 0, 132, 51, "8B502B", 14, 3)
	footprint = label(sizeBadge, "", 17, colors.Gold)
	footprint.Size = UDim2.new(1, 0, 0, 36)
	local hint = label(guide, "", 17, colors.Cream)
	hint.Size = UDim2.new(1, 0, 0, 36)
	local function updateHints()
		local touch = Input.PreferredInput == Enum.PreferredInput.Touch
		hint.Text = if touch then "Drag to move   •   Pinch to zoom   •   Tap Place to build"
			else "WASD move   •   Scroll zoom   •   Right-drag turn   •   Click to place"
		for _, shortcut in shortcuts do
			shortcut.badge.Visible = not touch
			shortcut.text.Position = UDim2.fromOffset(if touch then 0 else 17, 0)
		end
	end
	local body = panel(tray, "Case", 0, 38, 774, 96, "CB3523", 21, 4)
	panel(body, "Inset", 9, 9, 756, 78, "4F2E21", 15, 3)
	panel(body, "Tool", 20, 19, 58, 58, "995227", 12, 2)
	Art.icon(body, "Buildings", UDim2.fromOffset(49, 46), 53)
	title = label(body, "", 26)
	detail = label(body, "", 17, colors.Cream)
	for _, item in {title, detail} do
		item.TextXAlignment = Enum.TextXAlignment.Left
		item.Size = UDim2.fromOffset(211, 29)
	end
	detail.TextScaled = true
	create("UITextSizeConstraint", {MaxTextSize = 17, Parent = detail})
	title.Position = UDim2.fromOffset(91, 21)
	detail.Position = UDim2.fromOffset(91, 48)
	action(body, "Rotate", 309, 132, "F5802D", "R", rotate)
	place, caption = action(body, "Place", 453, 154, "75CF31", nil, tryPlace)
	action(body, "Cancel", 619, 132, "E84332", "Q", cancel)
	Input:GetPropertyChangedSignal("PreferredInput"):Connect(updateHints)
	updateHints()
end

function PlacementBar.show(building)
	title.Text = building.name .. (if building.level then "  Lv " .. building.level else "")
	current = building
	price = BuildingCatalog.costText(building)
	screen.Enabled = true
	pop.Scale = 0.92
	TweenService:Create(pop, TweenInfo.new(0.18, Enum.EasingStyle.Back), { Scale = 1 }):Play()
end

function PlacementBar.update(valid, affordable, pending, width, depth)
	footprint.Text = width * PlotGrid.CELL .. " × " .. depth * PlotGrid.CELL .. " studs"
	local ready = valid and affordable and not pending
	place.Interactable = ready
	place.BackgroundColor3 = Color3.fromHex(if ready then "75CF31" else "806E62")
	caption.Text = if pending then "Placing..." else "Place"
	detail.TextColor3 = if ready or pending then colors.Cream else Color3.fromHex("FFAA87")
	detail.Text = if not affordable then "Need " .. BuildingCatalog.costText(current, BuildingCatalog.missing(current, player:FindFirstChild("Materials")))
		elseif not valid then "Spot blocked"
		else price
end

function PlacementBar.hide()
	screen.Enabled = false
end

function PlacementBar.contains(point)
	local offset = point - holder.AbsolutePosition
	return offset.X >= 0 and offset.Y >= 0
		and offset.X <= holder.AbsoluteSize.X and offset.Y <= holder.AbsoluteSize.Y
end

return PlacementBar
