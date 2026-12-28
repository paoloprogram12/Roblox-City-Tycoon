-- Idle HUD: cash + income at the top, the Build button on the left, and pop-up messages.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local UIStyle = require(ReplicatedStorage.Shared.UIStyle)
local Art = require(script.Parent.Artwork)
local Colors = UIStyle.Colors
local create = UIStyle.create

local player = Players.LocalPlayer

local HUD = {}

local toastFrame: Frame? = nil
local toastLabel: TextLabel? = nil
local toastCount = 0

-- Shows a short message under the cash display, e.g. HUD.toast("Shack built!")
function HUD.toast(message: string)
	if not toastFrame or not toastLabel then
		return
	end
	toastCount += 1
	local thisToast = toastCount
	toastLabel.Text = message
	toastFrame.Visible = true
	local pop = toastFrame:FindFirstChild("PopScale") :: UIScale
	pop.Scale = 0.6
	TweenService:Create(pop, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	task.delay(2, function()
		if toastCount == thisToast and toastFrame then
			toastFrame.Visible = false
		end
	end)
end

-- "+$50" text that floats up from the cash display and fades away.
local function floatText(parent: GuiObject, text: string, color: Color3)
	local label = UIStyle.text({
		Text = text,
		TextSize = 26,
		TextColor3 = color,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0.5, 128, 0, 30),
		Size = UDim2.fromOffset(120, 30),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = parent,
	})
	local info = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(label, info, { Position = UDim2.new(0.5, 128, 0, 0), TextTransparency = 1 }):Play()
	TweenService:Create(label:FindFirstChildOfClass("UIStroke") :: UIStroke, info, { Transparency = 1 }):Play()
	task.delay(1, function()
		label:Destroy()
	end)
end

local function buildCashPill(parent: GuiObject)
	local pill = create("Frame", {
		Name = "CashPill",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(246, 62),
		BackgroundColor3 = Colors.Panel,
		Parent = parent,
	}, { UIStyle.corner(18), UIStyle.outline(4), create("UIScale", { Name = "PopScale" }) })

	Art.fill(pill, "533729")
	-- Gold coin hanging off the left edge
	local coin = create("Frame", {
		Name = "Coin",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.5, 0),
		Size = UDim2.fromOffset(54, 54),
		BackgroundColor3 = Colors.Gold,
		Parent = pill,
	}, { UIStyle.corner(31), UIStyle.outline(3) })
	create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(44, 44),
		BackgroundColor3 = Color3.fromHex("FFD95A"),
		Parent = coin,
	}, { UIStyle.corner(22), UIStyle.outline(2.5, Color3.fromHex("C98A12")) })
	Art.fill(coin, "F7C531")
	UIStyle.text({ Text = "$", TextSize = 34, TextColor3 = Color3.fromHex("FFF489"), Stroke = 1.5, Size = UDim2.fromScale(1, 1), Parent = coin })

	local amount = UIStyle.text({
		Name = "Amount",
		Text = "$0",
		TextScaled = true,
		Stroke = 3,
		Position = UDim2.fromOffset(74, 3),
		Size = UDim2.new(1, -84, 0, 52),
		Parent = pill,
	})
	create("UITextSizeConstraint", { MaxTextSize = 44, Parent = amount })
	local incomeLabel = UIStyle.text({
		Name = "Income",
		Text = "+$0/min",
		TextSize = 20,
		TextColor3 = Colors.Green,
		Stroke = 2,
		Position = UDim2.fromOffset(68, 49),
		Size = UDim2.new(1, -136, 0, 30),
		Parent = pill,
	})

	incomeLabel.BackgroundTransparency = 0
	incomeLabel.BackgroundColor3 = Color3.fromHex("321E16")
	UIStyle.corner(14).Parent = incomeLabel
	incomeLabel.TextColor3 = Color3.fromHex("B1F52E")
	local leaderstats = player:WaitForChild("leaderstats")
	local cash = leaderstats:WaitForChild("Cash") :: IntValue
	local income = leaderstats:WaitForChild("Income") :: IntValue

	-- The number on screen counts up to the real value instead of jumping.
	local shown = create("NumberValue", { Value = cash.Value })
	local function render()
		amount.Text = UIStyle.formatMoney(shown.Value)
	end
	shown.Changed:Connect(render)
	render()

	local lastCash = cash.Value
	cash.Changed:Connect(function(newCash)
		local difference = newCash - lastCash
		lastCash = newCash
		TweenService:Create(shown, TweenInfo.new(0.4, Enum.EasingStyle.Quad), { Value = newCash }):Play()
		local pop = pill.PopScale :: UIScale
		pop.Scale = 1.08
		TweenService:Create(pop, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		if difference > 0 then
			floatText(parent, "+" .. UIStyle.formatMoney(difference), Colors.Green)
		elseif difference < 0 then
			floatText(parent, "-" .. UIStyle.formatMoney(difference), Colors.Red)
		end
	end)

	local LOSING = Color3.fromHex("FF7A66") -- the workers cost more than the rent
	local function renderIncome()
		incomeLabel.TextColor3 = if income.Value < 0 then LOSING else Color3.fromHex("B1F52E")
		incomeLabel.Text = (if income.Value < 0 then "-" else "+") .. UIStyle.formatMoney(income.Value) .. "/min"
	end
	income.Changed:Connect(renderIncome)
	renderIncome()
end

local function buildToast(parent: GuiObject)
	local frame = create("Frame", {
		Name = "Toast",
		Visible = false,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 96),
		Size = UDim2.fromOffset(0, 46),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Colors.Panel,
		Parent = parent,
	}, {
		UIStyle.corner(16),
		UIStyle.outline(4),
		create("UIPadding", { PaddingLeft = UDim.new(0, 22), PaddingRight = UDim.new(0, 22) }),
		create("UIScale", { Name = "PopScale" }),
	})
	Art.fill(frame, "884D26")
	toastLabel = UIStyle.text({
		Text = "",
		TextSize = 28,
		Stroke = 3,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		Parent = frame,
	})
	UIStyle.sparkles(UDim2.new(0, -40, 0.5, 0), -90).Parent = frame
	UIStyle.sparkles(UDim2.new(1, 40, 0.5, 0), 90).Parent = frame
	toastFrame = frame
end

local function buildBuildButton(screen: ScreenGui, onBuild: () -> ()): Frame
	local holder = create("Frame", {
		Name = "BuildButton",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 20, 0.5, 0),
		Size = UDim2.fromOffset(112, 120),
		Parent = screen,
	})
	UIStyle.autoScale(holder)

	-- A darker copy peeking out underneath makes the button look chunky and 3D.
	create("Frame", {
		Name = "Shadow",
		Position = UDim2.fromOffset(0, 8),
		Size = UDim2.new(1, 0, 1, -8),
		BackgroundColor3 = Color3.fromHex("A9461A"),
		Parent = holder,
	}, { UIStyle.corner(26), UIStyle.outline(4) })
	local face = create("TextButton", {
		Name = "Face",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.new(1, 0, 1, -8),
		BackgroundColor3 = Colors.Orange,
		Parent = holder,
	}, { UIStyle.corner(26), UIStyle.outline(4) })
	UIStyle.pressable(face)

	Art.fill(face, "F27730")
	Art.icon(face, "HammerAndNails", UDim2.fromOffset(56, 28), 88)
	UIStyle.text({ Text = "BUILD", TextSize = 31, Stroke = 3, Position = UDim2.new(0, 0, 1, -40), Size = UDim2.new(1, 0, 0, 30), Parent = face })

	-- F does the same, since the mouse can't reach the button in first person.
	local tag = create("Frame", {
		Name = "Key",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -8, 0, 10),
		Size = UDim2.fromOffset(32, 28),
		Visible = UserInputService.KeyboardEnabled,
		Parent = face,
	}, { UIStyle.corner(8), UIStyle.outline(3) })
	Art.fill(tag, "FAC170")
	UIStyle.text({ Text = "F", TextSize = 21, TextColor3 = Colors.Outline, Stroke = 0, Size = UDim2.fromScale(1, 1), Parent = tag })

	face.Activated:Connect(onBuild)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.F and holder.Visible then
			onBuild()
		end
	end)
	return holder
end

-- Returns the frame around the BUILD button.
function HUD.start(onBuild: () -> ()): Frame
	local screen = UIStyle.screen("HUD", 1)

	-- Cash and messages share one column at the top center. Messages go over the menus, or a menu
	-- would hide what it just told you.
	local function column(parent: ScreenGui): Frame
		local top = create("Frame", {
			Name = "TopCenter",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 6),
			Size = UDim2.fromOffset(320, 140),
			Parent = parent,
		})
		UIStyle.autoScale(top)
		return top
	end
	local top = column(screen)
	buildToast(column(UIStyle.screen("Messages", 15)))
	local buildButton = buildBuildButton(screen, onBuild)
	task.spawn(buildCashPill, top) -- waits for leaderstats, so run it on its own
	return buildButton
end

return HUD
