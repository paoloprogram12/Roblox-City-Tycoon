-- The Menu button above BUILD, and the buttons that pop out next to it: back to the hub, or to
-- your own plot. M does the same. The server does the actual moving (server/Travel).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Style = require(ReplicatedStorage.Shared.UIStyle)
local Art = require(script.Parent.Artwork)
local HUD = require(script.Parent.HUD)
local Panel = require(script.Parent.Panel)
local create, colors = Style.create, Style.Colors

-- `id` is what the server knows the place by.
local PLACES = {
	{ id = "Hub", name = "Hub", icon = "City", color = "8A63D2" },
	{ id = "Plot", name = "My plot", icon = "Buildings", color = "6FBF2A" },
}
local ROW, GAP, MARGIN, WIDTH = 60, 10, 12, 204

local MainMenu = {}
local list: Frame

function MainMenu.close()
	if list then
		list.Visible = false
	end
end

-- Turns the camera the way you're facing once you've arrived at `spot`.
local function lookAhead(spot: CFrame)
	local giveUp = os.clock() + 2
	while os.clock() < giveUp do
		local character = Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and (root.Position - spot.Position).Magnitude < 10 then
			local camera = workspace.CurrentCamera
			local distance = (camera.CFrame.Position - camera.Focus.Position).Magnitude -- as far out as it was
			local target = root.Position + Vector3.yAxis * 1.5
			local eye = target - spot.LookVector * math.max(distance, 0.5) * 0.95 + Vector3.yAxis * distance * 0.3
			camera.CFrame = CFrame.lookAt(eye, target)
			return
		end
		task.wait()
	end
end

-- `holder` is the BUILD button's frame, so the two always scale and hide together.
-- `onOpen` closes whatever else is open.
function MainMenu.start(holder: Frame, onOpen: () -> ())
	local travel = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Travel") :: RemoteFunction
	local face = create("TextButton", {
		Name = "MenuButton", Text = "", AutoButtonColor = false,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, -56), Size = UDim2.fromOffset(112, 52),
		Parent = holder,
	}, { Style.corner(16), Style.outline(4) })
	Art.fill(face, "8B5A2B")
	Style.pressable(face)
	Art.icon(face, "Menu", UDim2.fromOffset(24, 26), 30)
	Style.text({ Text = "MENU", TextSize = 22, Stroke = 2.5, Position = UDim2.fromOffset(38, 0), Size = UDim2.new(1, -42, 1, 0), Parent = face })
	local tag = create("Frame", {
		Name = "Key", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -6, 0, 2), Size = UDim2.fromOffset(28, 24),
		Visible = UserInputService.KeyboardEnabled, Parent = face,
	}, { Style.corner(8), Style.outline(3) })
	Art.fill(tag, "FAC170")
	Style.text({ Text = "M", TextSize = 18, TextColor3 = colors.Outline, Stroke = 0, Size = UDim2.fromScale(1, 1), Parent = tag })

	list = create("Frame", {
		Name = "Places", Visible = false, Active = true,
		Position = UDim2.new(1, 22, 0, -82), Size = UDim2.fromOffset(WIDTH, #PLACES * (ROW + GAP) - GAP + MARGIN * 2),
		Parent = holder,
	}, { Style.corner(18), Style.outline(4), create("UIScale", { Name = "PopScale" }) })
	Art.fill(list, "4F2E21")
	Panel.track(list)

	local going = false
	for i, place in PLACES do
		local button = create("TextButton", {
			Name = place.id, Text = "", AutoButtonColor = false,
			Modal = true, -- frees the mouse in first person while the menu is open
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, MARGIN + (i - 1) * (ROW + GAP) + ROW / 2),
			Size = UDim2.fromOffset(WIDTH - MARGIN * 2, ROW), Parent = list,
		}, { Style.corner(14), Style.outline(3) })
		Art.fill(button, place.color)
		Style.pressable(button)
		Art.icon(button, place.icon, UDim2.fromOffset(34, ROW / 2), 42)
		Style.text({
			Text = place.name, TextSize = 26, Stroke = 2.5, TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(66, 0), Size = UDim2.new(1, -72, 1, 0), Parent = button,
		})
		button.Activated:Connect(function()
			if going then
				return
			end
			going = true
			MainMenu.close()
			local ok, message, spot = pcall(travel.InvokeServer, travel, place.id)
			going = false
			if not ok then
				HUD.toast("Couldn't reach the server")
			elseif message then
				HUD.toast(message)
			elseif spot then
				lookAhead(spot)
			end
		end)
	end

	local function toggle()
		if list.Visible then
			MainMenu.close()
			return
		end
		onOpen()
		list.Visible = true
		local pop = list:FindFirstChild("PopScale") :: UIScale
		pop.Scale = 0.9
		TweenService:Create(pop, TweenInfo.new(0.15, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end
	face.Activated:Connect(toggle)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.M and holder.Visible then
			toggle()
		end
	end)
	-- Build mode hides the buttons, and then the menu shouldn't count as open.
	holder:GetPropertyChangedSignal("Visible"):Connect(MainMenu.close)
end

return MainMenu
