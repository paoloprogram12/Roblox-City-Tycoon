-- Shared metal case for the toolbox and build menu.
local TweenService = game:GetService("TweenService")
local UIStyle = require(game:GetService("ReplicatedStorage").Shared.UIStyle)
local Art = require(script.Parent.Artwork)
local Colors = UIStyle.Colors
local create = UIStyle.create
local Panel = {}
local panels: { GuiObject } = {}

-- Counts another frame as an open menu while it's visible.
function Panel.track(frame: GuiObject)
	table.insert(panels, frame)
end

-- Is the toolbox or another menu open right now?
function Panel.isOpen(): boolean
	for _, panel in panels do
		if panel.Visible then
			return true
		end
	end
	return false
end

local function bolt(parent: GuiObject, position: UDim2)
	create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = Colors.Tin,
		Parent = parent,
	}, { UIStyle.corner(7), UIStyle.outline(2) })
end

-- `size` is the case in pixels, if it should be something else than the usual. With `bare` there's no
-- red metal case: `header` draws the whole thing.
function Panel.create(name: string, title: string, onClose: () -> (), emblem: string?, header: ((Frame) -> ())?, size: Vector2?, bare: boolean?)
	local case = size or Vector2.new(640, 396)
	local screen = UIStyle.screen(name, 10)
	local outer = create("Frame", {
		Name = name,
		Visible = false,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 10),
		Size = UDim2.fromOffset(case.X, case.Y),
		Parent = screen,
	})
	table.insert(panels, outer)
	UIStyle.autoScale(outer)
	local inner = create("Frame", {
		Name = "Box",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = outer,
	}, { create("UIScale", { Name = "PopScale" }) })

	-- Metal carry handle (behind the body)
	local handle = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.fromOffset(150, 34),
		BackgroundColor3 = Colors.Tin,
		Parent = inner,
	}, { UIStyle.corner(10), UIStyle.outline(3) })
	create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.fromOffset(110, 10),
		BackgroundColor3 = Colors.Dark,
		Parent = handle,
	}, { UIStyle.corner(5) })

	-- Red body, with the darker open lid across the top
	local body = create("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Colors.Red,
		Parent = inner,
	}, { UIStyle.corner(20), UIStyle.outline(4) })
	if not bare then
		create("Frame", {
			Name = "Lid",
			Size = UDim2.new(1, 0, 0, 76),
			BackgroundColor3 = Colors.RedDark,
			Parent = body,
		}, { UIStyle.corner(20) })
		create("Frame", {
			Position = UDim2.fromOffset(0, 56),
			Size = UDim2.new(1, 0, 0, 20),
			BackgroundColor3 = Colors.RedDark,
			BorderSizePixel = 0,
			Parent = body,
		})
		for _, position in {
			UDim2.fromOffset(18, 18),
			UDim2.new(1, -18, 0, 18),
			UDim2.new(0, 18, 1, -18),
			UDim2.new(1, -18, 1, -18),
		} do
			bolt(body, position)
		end
	end

	Art.fill(handle, "B7B5BF")
	if not bare then
		Art.fill(body, "D93B2B")
		Art.fill(body.Lid, "A82518")
	end
	if header then
		handle.Visible = false
		header(body)
	else
		-- Title plate
		local plate = create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0, 36),
			Size = UDim2.fromOffset(300, 56),
			BackgroundColor3 = Color3.fromHex("8E1F14"),
			Parent = body,
		}, { UIStyle.corner(16), UIStyle.outline(3) })
		Art.fill(plate, "BB2E1E")
		Art.icon(plate, emblem or "Wrench", UDim2.fromOffset(32,28), 36).Rotation = -45
		UIStyle.text({ Text = title, TextSize = 36, Stroke = 3, Size = UDim2.fromScale(1, 1), Parent = plate })
		Art.icon(plate, emblem or "Wrench", UDim2.fromOffset(268,28), 36).Rotation = 45
	end

	-- Close button in the top-right corner
	local close = create("TextButton", {
		Name = "Close",
		Text = "",
		Modal = true, -- frees the mouse in first person while the panel is open
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -18, 0, 18),
		Size = UDim2.fromOffset(54, 54),
		BackgroundColor3 = Colors.Red,
		ZIndex = 3,
		Parent = body,
	}, { UIStyle.corner(14), UIStyle.outline(4, Colors.Outline) })
	Art.fill(close, "E63F2B")
	UIStyle.pressable(close)
	UIStyle.text({ Text = "X", TextSize = 34, Stroke = 3, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = close })
	close.Activated:Connect(onClose)
	return outer, inner, body
end

function Panel.show(holder: Frame, box: Frame)
	holder.Visible = true
	local pop = box:FindFirstChild("PopScale") :: UIScale
	pop.Scale = 0.9
	TweenService:Create(pop, TweenInfo.new(0.15, Enum.EasingStyle.Back), { Scale = 1 }):Play()
end

return Panel
