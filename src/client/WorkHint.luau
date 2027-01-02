-- The card at the bottom of the screen that says what to do next while you build something by hand:
-- the step, what to press, and how far you are. Used by StoneWork, SteelWork and PaintWork.
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Style = require(ReplicatedStorage.Shared.UIStyle)
local Art = require(script.Parent.Artwork)

local WorkHint = {}

function WorkHint.isTouch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

-- `pressed` and `released` are for holding the card itself, on a touch screen.
function WorkHint.new(name: string, pressed: () -> (), released: () -> ())
	local gui = Style.screen(name, 3)
	local card = Style.create("TextButton", {
		Name = "Hint", Text = "", AutoButtonColor = false, Visible = false,
		AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(500, 76), Parent = gui,
	}, { Style.corner(16), Style.outline(3) })
	local scale = Style.autoScale(card)
	Art.fill(card, "553020")
	local step = Style.text({ TextSize = 16, TextColor3 = Style.Colors.Gold, Position = UDim2.fromOffset(16, 3), Size = UDim2.fromOffset(468, 20), Parent = card })
	local title = Style.text({ TextSize = 20, TextColor3 = Style.Colors.Cream, Position = UDim2.fromOffset(16, 22), Size = UDim2.fromOffset(468, 28), Parent = card })
	local back = Style.create("Frame", {
		Position = UDim2.fromOffset(24, 56), Size = UDim2.fromOffset(452, 10),
		BackgroundColor3 = Style.Colors.Outline, Parent = card,
	}, { Style.corner(5), Style.outline(2) })
	local fill = Style.create("Frame", { BackgroundColor3 = Style.Colors.Gold, BorderSizePixel = 0, Parent = back }, { Style.corner(5) })
	card.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			pressed()
		end
	end)
	card.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			released()
		end
	end)

	-- A bubble level that sits on top of the card. `at` goes from -1 to 1.
	local tube = Style.create("Frame", {
		Name = "Level", Visible = false, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -12), Size = UDim2.fromOffset(300, 40),
		BackgroundColor3 = Color3.fromRGB(190, 224, 80), Parent = card,
	}, { Style.corner(20), Style.outline(4) })
	local lines = {}
	for i = 1, 2 do
		lines[i] = Style.create("Frame", { AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = Style.Colors.Outline, BorderSizePixel = 0, Parent = tube })
	end
	local bubble = Style.create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(34, 26), BackgroundColor3 = Color3.fromRGB(245, 255, 214), Parent = tube }, { Style.corner(13), Style.outline(2, Color3.fromRGB(130, 160, 40)) })

	-- A gauge that fills up: let go while it's in the green.
	local gauge = Style.create("Frame", {
		Name = "Gauge", Visible = false, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -12), Size = UDim2.fromOffset(320, 34),
		BackgroundColor3 = Color3.fromRGB(70, 60, 54), Parent = card,
	}, { Style.corner(10), Style.outline(4) })
	local green = Style.create("Frame", { BackgroundColor3 = Color3.fromRGB(110, 200, 70), BorderSizePixel = 0, Parent = gauge })
	local needle = Style.create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(0, 8, 1, 12), BackgroundColor3 = Style.Colors.Cream, Parent = gauge }, { Style.corner(4), Style.outline(2) })

	local hint = { card = card }
	function hint.show(stepText: string, text: string, alpha: number)
		card.Visible = true
		card.Position = UDim2.new(0.5, 0, 1, -18 - 108 * scale.Scale)
		step.Text, title.Text = stepText, text
		fill.Visible = alpha > 0.005
		fill.Size = UDim2.fromScale(math.clamp(alpha, 0, 1), 1)
		tube.Visible, gauge.Visible = false, false
	end
	function hint.level(at: number, zone: number)
		tube.Visible = true
		for i, side in { -1, 1 } do
			lines[i].Position = UDim2.new(0.5, side * (zone * 125 + 17), 0, 0)
		end
		bubble.Position = UDim2.new(0.5, math.clamp(at, -1, 1) * 125, 0.5, 0)
	end
	function hint.gauge(at: number, from: number, to: number)
		gauge.Visible = true
		green.Position, green.Size = UDim2.fromScale(from, 0), UDim2.fromScale(to - from, 1)
		needle.Position = UDim2.fromScale(math.clamp(at, 0, 1), 0.5)
	end
	function hint.hide()
		card.Visible = false
	end
	return hint
end

return WorkHint
