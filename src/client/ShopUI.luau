-- The shop: the menu with its tabs, and the vendor turning to you and saying hello.
-- What each tab sells is in shared/ShopCatalog. The vendor himself is in server/Shop.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Style = require(ReplicatedStorage.Shared.UIStyle)
local ShopCatalog = require(ReplicatedStorage.Shared.ShopCatalog)
local Art = require(script.Parent.Artwork)
local Panel = require(script.Parent.Panel)

local player = Players.LocalPlayer
local create, colors = Style.create, Style.Colors

local ShopUI = {}

local CLOSE_DISTANCE = 16 -- walk away and the menu closes
local NOTICE_DISTANCE = 16 -- the vendor turns to you
local GREET_DISTANCE = 12 -- and says something
local GREET_TIME, GREET_WAIT = 3, 180 -- how long he talks, and how long until he'd say hello again (seconds)
local MAX_TURN = math.rad(75) -- he stays facing the counter side

local holder, box, tray
local tabs = {}
local openSpot: BasePart? = nil

local function rootPosition(): Vector3?
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root and root.Position
end

------------------------------------------------------------------------------------------
-- The menu
------------------------------------------------------------------------------------------

local function showTab(id: string)
	tray:ClearAllChildren()
	Style.corner(16).Parent = tray
	Style.outline(3).Parent = tray
	Art.fill(tray, "3B2C26")
	for _, tab in ShopCatalog.TABS do
		local face = tabs[tab.id]
		local picked = tab.id == id
		face.UIGradient:Destroy()
		Art.fill(face, if picked then "F27730" else "6B2A1D")
		face.Caption.TextColor3 = if picked then colors.White else colors.Cream
		if picked then
			Art.icon(tray, tab.icon, UDim2.new(0.5, 0, 0, 68), 84)
			Style.text({
				Text = "Coming soon", TextSize = 32, Stroke = 3, TextColor3 = colors.Gold,
				Position = UDim2.fromOffset(0, 120), Size = UDim2.new(1, 0, 0, 38), Parent = tray,
			})
			Style.text({
				Text = tab.soon, TextSize = 21, TextColor3 = colors.Cream,
				Position = UDim2.fromOffset(0, 160), Size = UDim2.new(1, 0, 0, 28), Parent = tray,
			})
		end
	end
end

local function build()
	local body
	holder, box, body = Panel.create("ShopMenu", "SHOP", ShopUI.close, "Hammer")
	local row = create("Frame", {
		Name = "Tabs", BackgroundTransparency = 1,
		Position = UDim2.fromOffset(24, 86), Size = UDim2.fromOffset(592, 62), Parent = body,
	})
	local count, gap = #ShopCatalog.TABS, 8
	local width = (592 - gap * (count - 1)) / count
	for index, tab in ShopCatalog.TABS do
		local face = create("TextButton", {
			Name = tab.id, Text = "", AutoButtonColor = false,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset((index - 1) * (width + gap) + width / 2, 31),
			Size = UDim2.fromOffset(width, 60), Parent = row,
		}, { Style.corner(12), Style.outline(3) })
		Art.fill(face, "6B2A1D")
		Style.pressable(face)
		Art.icon(face, tab.icon, UDim2.new(0.5, 0, 0, 21), 32)
		Style.text({
			Name = "Caption", Text = tab.id, TextSize = 18,
			Position = UDim2.fromOffset(0, 37), Size = UDim2.new(1, 0, 0, 20), Parent = face,
		})
		face.Activated:Connect(function()
			showTab(tab.id)
		end)
		tabs[tab.id] = face
	end
	tray = create("Frame", {
		Name = "Tray", Position = UDim2.fromOffset(24, 158), Size = UDim2.fromOffset(592, 212), Parent = body,
	})
end

function ShopUI.close()
	if openSpot then
		openSpot = nil
		holder.Visible = false
		ProximityPromptService.Enabled = true
	end
end

local function open(spot: BasePart)
	openSpot = spot
	ProximityPromptService.Enabled = false -- no "press E" over the menu
	showTab(ShopCatalog.TABS[1].id)
	Panel.show(holder, box)
end

------------------------------------------------------------------------------------------
-- The vendor
------------------------------------------------------------------------------------------

local function say(head: BasePart, text: string)
	local bubble = create("BillboardGui", {
		Name = "VendorBubble", Adornee = head, Size = UDim2.fromOffset(196, 32),
		StudsOffsetWorldSpace = Vector3.new(0, 1.7, 0), AlwaysOnTop = true, -- not behind the stand's posts
		LightInfluence = 0, MaxDistance = 40, Parent = player:WaitForChild("PlayerGui"),
	}, {
		create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, -6, 1, -6), BackgroundColor3 = Color3.fromHex("FFE8BB"),
		}, {
			Style.corner(10), Style.outline(2),
			Style.text({ Text = text, TextSize = 13, Stroke = 0, TextColor3 = Color3.fromHex("482718"), Size = UDim2.fromScale(1, 1) }),
		}),
	})
	task.delay(GREET_TIME, bubble.Destroy, bubble)
	return bubble
end

local function watchVendor(body: Model)
	local root = body:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	local head = body:WaitForChild("Head", 10) :: BasePart?
	if not root or not head then
		return
	end
	local home = root.CFrame
	local near, nextGreeting, turn = false, 0, 0
	local bubble
	local connection
	connection = RunService.Heartbeat:Connect(function(deltaTime)
		if not body.Parent or not CollectionService:HasTag(body, "Vendor") then
			connection:Disconnect()
			if bubble then
				bubble:Destroy()
			end
			return
		end
		local at = rootPosition()
		local offset = at and home:PointToObjectSpace(at)
		local distance = if offset then offset.Magnitude else math.huge
		local goal = if offset and distance < NOTICE_DISTANCE
			then math.clamp(math.atan2(-offset.X, -offset.Z), -MAX_TURN, MAX_TURN)
			else 0
		if math.abs(goal - turn) > 0.005 then
			turn += (goal - turn) * math.min(deltaTime * 6, 1)
			root.CFrame = home * CFrame.Angles(0, turn, 0) -- only on your screen: he faces everyone
		end
		if distance > GREET_DISTANCE + 3 then
			near = false
		elseif distance < GREET_DISTANCE and not near then
			near = true
			if os.clock() >= nextGreeting then
				nextGreeting = os.clock() + GREET_WAIT
				bubble = say(head, ShopCatalog.GREETINGS[math.random(#ShopCatalog.GREETINGS)])
			end
		end
	end)
end

-- `onOpen` closes the game's other menus.
function ShopUI.start(onOpen: () -> ())
	build()

	local function watchSpot(spot: Instance)
		local prompt = spot:WaitForChild("ShopPrompt", 10) :: ProximityPrompt?
		if not prompt then
			return
		end
		-- Only your own shop offers to be opened.
		if spot:GetAttribute("OwnerUserId") ~= player.UserId then
			prompt.Enabled = false
			return
		end
		prompt.Triggered:Connect(function()
			onOpen()
			open(spot :: BasePart)
		end)
	end
	CollectionService:GetInstanceAddedSignal("ShopSpot"):Connect(watchSpot)
	for _, spot in CollectionService:GetTagged("ShopSpot") do
		task.spawn(watchSpot, spot)
	end
	CollectionService:GetInstanceAddedSignal("Vendor"):Connect(watchVendor)
	for _, body in CollectionService:GetTagged("Vendor") do
		task.spawn(watchVendor, body)
	end

	while true do
		task.wait(0.3)
		if openSpot then
			local at = rootPosition()
			if not openSpot.Parent or not at or (at - openSpot.Position).Magnitude > CLOSE_DISTANCE then
				ShopUI.close()
			end
		end
	end
end

return ShopUI
