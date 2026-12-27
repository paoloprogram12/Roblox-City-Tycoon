-- Your wheelbarrow (or whatever your Strength level gives you): the hint above it and its keys.
--   E  grab it, and park it again       R  take pieces out       T  call it when it's far away
-- What they do is in server/Carts. ConstructionUI and HouseWork ask CartUI.wantsE() first, so E never
-- does two things at once.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Style = require(ReplicatedStorage.Shared.UIStyle)
local Aim = require(script.Parent.Aim)
local BuildMode = require(script.Parent.BuildMode)
local EffectKit = require(script.Parent.EffectKit)
local HUD = require(script.Parent.HUD)

local player = Players.LocalPlayer
local create = Style.create

local NEAR = 9 -- studs to use it
local LOST = 70 -- farther than this you can call it
local FILL_SOUND = { id = "rbxassetid://9114756156", volume = 0.35, length = 0.2, speed = 1.3 }

local CartUI = {}
local cart: Model? = nil
local near = false -- close enough, and looking at it

local function held(): boolean
	return cart ~= nil and cart:GetAttribute("Held") == true
end

-- Is E for the cart right now?
function CartUI.wantsE(): boolean
	return held() or (near and cart ~= nil and cart:GetAttribute("Kind") ~= "follow" and not player:GetAttribute("Carrying"))
end

local function find()
	local folder = workspace:FindFirstChild("Carts")
	cart = folder and folder:FindFirstChild("Cart" .. player.UserId) :: Model?
end

local function button(parent: Instance, name: string, order: number, color: string): TextButton
	return create("TextButton", {
		Name = name, LayoutOrder = order, Text = "", AutoButtonColor = false, Visible = false,
		Size = UDim2.fromOffset(150, 34), Parent = parent, BackgroundColor3 = Color3.fromHex(color),
	}, { Style.corner(10), Style.outline(2.5), Style.text({ Name = "Label", TextSize = 17, Stroke = 2, Size = UDim2.fromScale(1, 1) }) })
end

function CartUI.start()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Cart") :: RemoteEvent
	remote.OnClientEvent:Connect(HUD.toast)
	local screen = Style.screen("CartHint", 3)
	-- Floats over the cart: placed again every frame.
	local gui = create("Frame", {
		Name = "Hint", Size = UDim2.fromOffset(170, 116), AnchorPoint = Vector2.new(0.5, 1), BackgroundTransparency = 1, Visible = false, Parent = screen,
	}, { create("UIListLayout", { HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Bottom, Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }) })
	Style.autoScale(gui)
	local count = Style.text({ Name = "Count", LayoutOrder = 1, TextSize = 21, Stroke = 2.5, TextColor3 = Style.Colors.Gold, Size = UDim2.fromOffset(170, 24), Parent = gui })
	local grab, take = button(gui, "Grab", 2, "F27730"), button(gui, "Take", 3, "6CC234")
	local call = button(screen, "Call", 1, "8B5A2B")
	call.AnchorPoint, call.Position = Vector2.new(1, 1), UDim2.new(1, -24, 1, -24)

	local function fire(what: string)
		if not BuildMode.isActive() then
			remote:FireServer(what)
		end
	end
	grab.Activated:Connect(function() fire("grab") end)
	take.Activated:Connect(function() fire("take") end)
	call.Activated:Connect(function() fire("call") end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not cart then
			return
		end
		if input.KeyCode == Enum.KeyCode.E and CartUI.wantsE() then
			fire("grab")
		elseif input.KeyCode == Enum.KeyCode.R and take.Visible then
			fire("take")
		elseif input.KeyCode == Enum.KeyCode.T and call.Visible then
			fire("call")
		end
	end)

	local lastLoad = 0
	local since = 0
	RunService.Heartbeat:Connect(function(deltaTime)
		if cart and cart.Parent and gui.Visible then
			local spot, seen = workspace.CurrentCamera:WorldToScreenPoint(cart:GetPivot().Position + Vector3.new(0, 4.6, 0))
			gui.Position = if seen then UDim2.fromOffset(spot.X, math.max(spot.Y, 190)) else UDim2.fromScale(0.5, 0.45)
		end
		since += deltaTime
		if since < 0.08 then
			return
		end
		since = 0
		find()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not cart or not cart.PrimaryPart or not root or BuildMode.isActive() then
			gui.Visible, call.Visible, near = false, false, false
			return
		end
		local kind, load, room = cart:GetAttribute("Kind"), cart:GetAttribute("Load") or 0, cart:GetAttribute("Capacity") or 1
		local far = (cart:GetPivot().Position - root.Position).Magnitude
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		local follows = kind == "follow"
		near = far < (if follows then 16 else NEAR)
		if near and Aim.active and not follows and not held() then
			local part = Aim.part()
			near = part ~= nil and part:IsDescendantOf(cart)
		end
		local pushing, carrying = held(), player:GetAttribute("Carrying") ~= nil
		local function key(letter: string): string
			return if touch then "" else `[{letter}]  `
		end
		grab.Visible = not follows and not carrying and (pushing or near)
		grab.Label.Text = key("E") .. (if pushing then "Park it" elseif kind == "drive" then "Drive it" else "Push it")
		take.Visible = near and not pushing and not carrying and load > 0
		take.Label.Text = key("R") .. "Take pieces"
		count.Text = `{load} / {room}`
		gui.Visible = pushing or near
		call.Visible = not follows and not pushing and far > LOST
		call.Label.Text = key("T") .. "Call cart"
		if load > lastLoad and lastLoad >= 0 and far < 40 then
			EffectKit.play(FILL_SOUND, cart:GetPivot().Position, 0.9 + 0.5 * load / room)
		end
		lastLoad = load
	end)
end

return CartUI
