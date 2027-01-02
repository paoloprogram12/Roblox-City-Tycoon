-- The shop: the menu with its tabs, and the vendor turning to you and saying hello.
-- What each tab sells is in shared/ShopCatalog. The vendor himself is in server/Shop.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Style = require(ReplicatedStorage.Shared.UIStyle)
local HiringCatalog = require(ReplicatedStorage.Shared.HiringCatalog)
local PaintCatalog = require(ReplicatedStorage.Shared.PaintCatalog)
local ShopCatalog = require(ReplicatedStorage.Shared.ShopCatalog)
local Art = require(script.Parent.Artwork)
local Panel = require(script.Parent.Panel)
local EffectKit = require(script.Parent.EffectKit)
local HUD = require(script.Parent.HUD)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)

local player = Players.LocalPlayer
local create, colors = Style.create, Style.Colors

local ShopUI = {}

local CLOSE_DISTANCE = 16 -- walk away and the menu closes
local NOTICE_DISTANCE = 16 -- the vendor turns to you
local GREET_DISTANCE = 12 -- and says something
local GREET_TIME, GREET_WAIT = 3, 180 -- how long he talks, and how long until he'd say hello again (seconds)
local MAX_TURN = math.rad(75) -- he stays facing the counter side

local BUY_SOUND = { id = "rbxassetid://9114756156", volume = 0.6, length = 0.3, speed = 1.6 }
local holder, box
local tabs = {}
local openSpot: BasePart? = nil

local function rootPosition(): Vector3?
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root and root.Position
end

------------------------------------------------------------------------------------------
-- The menu
------------------------------------------------------------------------------------------

local function block(parent, name, x, y, w, h, radius, hex, border)
	local part = create("Frame", {
		Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		BorderSizePixel = 0, BackgroundColor3 = Color3.fromHex(hex), Parent = parent,
	}, { Style.corner(radius) })
	if border then Style.outline(border).Parent = part end
	return part
end

local function nail(parent, x, y)
	local head = block(parent, "Nail", x - 4, y - 4, 8, 8, 4, "907368", 1.5)
	block(head, "Glint", 1, 1, 5, 3, 2, "DCC7B2")
end

local function storefront(body)
	-- Rounded painted board ends echo the stand's red and cream roof.
	local awning = block(body, "Awning", -6, -6, 652, 70, 15, "582619", 3)
	for i = 0, 11 do
		local red = i % 2 == 0
		local board = block(awning, "Stripe", 2 + i*54, 1, 54, 67, 12, red and "A6291F" or "D69F61")
		block(board, "Paint", 0, 0, 54, 59, 11, red and "E25036" or "FFE1A4")
		block(board, "Highlight", 7, 5, 40, 4, 2, red and "F97750" or "FFF0CB")
	end
	local sign = block(body, "ShopSign", 199, 8, 242, 60, 10, "643219", 3)
	block(sign, "Plank", 3, 3, 236, 49, 7, "A65B2A")
	block(sign, "Bevel", 9, 4, 224, 4, 2, "DB8945")
	for _, x in { 12, 230 } do
		nail(sign, x, 14)
		nail(sign, x, 43)
	end
	Art.icon(sign, "Hammer", UDim2.fromOffset(49, 29), 45)
	Style.text({ Text = "SHOP", TextSize = 38, Stroke = 3, TextColor3 = colors.Cream,
		Position = UDim2.fromOffset(77, 0), Size = UDim2.fromOffset(134, 54), Parent = sign })
end

local function makePortrait(parent)
	local sky = block(parent, "Window", 12, 12, 193, 188, 12, "7CC7D9", 3)
	for _, x in { 9, 135 } do
		local y = if x == 9 then 28 else 47
		block(sky, "Cloud", x, y, 48, 9, 5, "FFF5D9")
		block(sky, "Cloud", x+12, y-7, 23, 12, 6, "FFF5D9")
	end
	block(sky, "Hill", 0, 110, 193, 70, 30, "80AB58")
	local view = create("ViewportFrame", {
		Name = "VendorPortrait", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(195, 183, 174), LightColor = Color3.fromRGB(255, 240, 212),
		LightDirection = Vector3.new(-1, -1.5, 1.2), Parent = sky,
	})
	local counter = block(sky, "Counter", -1, 151, 195, 38, 8, "8C4924", 2)
	block(counter, "Top", -2, -3, 199, 11, 5, "E59744", 2)
	nail(counter, 12, 23)
	nail(counter, 183, 23)
	Style.text({ Text = "Vendor", TextSize = 19, TextColor3 = colors.Cream,
		Position = UDim2.fromOffset(0, 9), Size = UDim2.fromOffset(195, 26), Parent = counter })
	Art.icon(sky, "Lantern", UDim2.fromOffset(24, 126), 47)

	-- Templates are prepared asynchronously. Only clone the untagged display rig.
	task.spawn(function()
		local source = ReplicatedStorage:WaitForChild("NPCs"):WaitForChild("Vendor")
		local vendor = source:Clone()
		vendor:PivotTo(CFrame.identity)
		vendor.Parent = create("WorldModel", { Parent = view })
		local focus = vendor.Head.Position - Vector3.yAxis * .85
		view.CurrentCamera = create("Camera", {
			FieldOfView = 30, CFrame = CFrame.lookAt(focus + Vector3.new(-1.6, .45, -7.6), focus),
			Parent = view,
		})
	end)
end

local function cash(): number
	local stats = player:FindFirstChild("leaderstats")
	return stats and stats:FindFirstChild("Cash") and stats.Cash.Value or 0
end

local buying = false
local function purchase(what: string, id: string, number: number)
	if buying then
		return
	end
	buying = true
	local ok, worked, text = pcall(function()
		return ReplicatedStorage.Remotes.Buy:InvokeServer(what, id, number)
	end)
	buying = false
	HUD.toast(if ok then text or "" else "Something went wrong")
	if ok and worked and holder then
		EffectKit.play(BUY_SOUND, workspace.CurrentCamera.CFrame.Position + workspace.CurrentCamera.CFrame.LookVector * 5, 1)
	end
end

-- A green button with a price. Grey when you can't pay for it yet.
local function priceButton(parent, x, y, width, height, label, price, onClick)
	local rich = cash() >= price
	local button = create("TextButton", {
		Name = "Buy", Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x + width / 2, y + height / 2), Size = UDim2.fromOffset(width, height), Parent = parent,
	}, { Style.corner(10), Style.outline(2.5) })
	Art.fill(button, if rich then "6CC234" else "7D6A5E")
	Style.pressable(button)
	Style.text({ Text = label, TextSize = 18, Stroke = 2, TextColor3 = if rich then colors.White else colors.Cream,
		Size = UDim2.fromScale(1, 1), Parent = button })
	button.Activated:Connect(onClick)
end

-- One line: what the next level is, what it does and what it costs.
local function lineRow(parent, y: number, lineId: string)
	local line = ToolCatalog.lineById[lineId]
	local now, nextUp = ToolCatalog.current(player, lineId)
	local row = block(parent, lineId, 6, y, 348, 84, 10, "FFE8BB", 2)
	local tile = block(row, "Tile", 8, 9, 66, 66, 10, "704027", 2)
	Art.icon(tile, (nextUp or now).id, UDim2.fromOffset(33, 33), 50)
	local ink = Color3.fromHex("572E19")
	local function text(words, y, size, color)
		Style.text({ Text = words, TextSize = size, Stroke = 0, TextColor3 = color or ink, TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(84, y), Size = UDim2.fromOffset(170, size + 4), TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
	end
	text((nextUp or now).name, 7, 20)
	text(if nextUp then `{now.stat} > {nextUp.stat} {line.unit}` else `{now.stat} {line.unit}`, 32, 16, Color3.fromHex("8A4B22"))
	local step = math.min(19, 168 / #line.entries)
	for level in line.entries do
		block(row, "Level", 84 + (level - 1) * step, 60, step - 3, 9, 3, if level <= now.level then "F27730" else "CDA878", 1.5)
	end
	if nextUp then
		priceButton(row, 256, 20, 84, 44, Style.shortMoney(nextUp.price), nextUp.price, function()
			purchase("Level", lineId, nextUp.level)
		end)
	else
		Style.text({ Text = "BEST!", TextSize = 22, Stroke = 2, TextColor3 = colors.Gold,
			Position = UDim2.fromOffset(256, 20), Size = UDim2.fromOffset(84, 44), Parent = row })
	end
end

-- Every level of a line side by side. The ones you don't have yet are dimmed.
local function levelStrip(parent, y: number, lineId: string)
	local line = ToolCatalog.lineById[lineId]
	local have = ToolCatalog.levelOf(player, lineId)
	-- Two rows when there are a lot of them.
	local count = #line.entries
	local long = count > 8
	local size, gap, across = if long then 35 else 42, 7, if long then 8 else count
	for level, entry in line.entries do
		local place, down = (level - 1) % across, (level - 1) // across
		local inRow = math.min(count - down * across, across)
		local left = (360 - inRow * (size + gap) + gap) / 2
		local tile = block(parent, "Step" .. level, left + place * (size + gap), y - (if long then 6 else 0) + down * (size + 5), size, size, 9, if level == have then "F27730" else "5B3220", 2)
		Art.icon(tile, entry.id, UDim2.fromOffset(size / 2, size / 2), size * 0.72)
		if level > have then
			block(tile, "Shade", 0, 0, size, size, 9, "2B1810").BackgroundTransparency = 0.45
		end
	end
	if not long then
		Style.text({ Text = `Level {have} of {count}`, TextSize = 17, Stroke = 2, TextColor3 = colors.Cream,
			Position = UDim2.fromOffset(0, y + size + 6), Size = UDim2.fromOffset(360, 20), Parent = parent })
	end
end

local function packs(parent)
	for i, material in { "Wood", "Stone", "Metal" } do
		local card = block(parent, material, 6 + (i - 1) * 118, 8, 112, 172, 10, "FFE8BB", 2)
		Art.icon(card, material, UDim2.fromOffset(56, 36), 50)
		Style.text({ Text = material, TextSize = 18, Stroke = 0, TextColor3 = Color3.fromHex("572E19"),
			Position = UDim2.fromOffset(0, 64), Size = UDim2.fromOffset(112, 20), Parent = card })
		for number, pack in ToolCatalog.packs do
			priceButton(card, 6, 48 + number * 41, 100, 35, `{pack.amount}: {Style.formatMoney(pack[material])}`, pack[material], function()
				purchase("Pack", material, number)
			end)
		end
	end
end

local function makeDisplay(parent)
	local display = block(parent, "Display", 220, 12, 360, 188, 12, "704027", 3)
	for i = 0, 5 do
		block(display, "Board", 2, 2 + i*31, 356, 29, 6, if i % 2 == 1 then "96552D" else "844726")
	end
	local goods = create("Frame", { Name = "Goods", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = display })
	return function(tab)
		goods:ClearAllChildren()
		if tab.packs then
			packs(goods)
			return
		end
		for i, lineId in tab.lines do
			lineRow(goods, 7 + (i - 1) * 91, lineId)
		end
		if #tab.lines == 1 then
			levelStrip(goods, 107, tab.lines[1])
		end
	end
end

local updateDisplay
local shown = ShopCatalog.TABS[1].id
local function showTab(id: string)
	shown = id
	for _, tab in ShopCatalog.TABS do
		local face = tabs[tab.id]
		local picked = tab.id == id
		face.BackgroundColor3 = if picked then colors.Orange else Color3.fromHex("683022")
		face.Caption.TextColor3 = if picked then colors.White else colors.Cream
		face.UIStroke.Color = if picked then colors.Gold else colors.Outline
		face.Selection.Visible = picked
		if picked then updateDisplay(tab) end
	end
end

local function build()
	local body
	holder, box, body = Panel.create("ShopMenu", "SHOP", ShopUI.close, nil, storefront)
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
		block(face, "Selection", 10, 3, width-20, 4, 2, "FFBF56")
		Style.pressable(face)
		Art.icon(face, tab.icon, UDim2.new(0.5, 0, 0, 22), 32)
		Style.text({
			Name = "Caption", Text = tab.id, TextSize = 18,
			Position = UDim2.fromOffset(0, 37), Size = UDim2.new(1, 0, 0, 20), Parent = face,
		})
		face.Activated:Connect(function()
			showTab(tab.id)
		end)
		tabs[tab.id] = face
	end
	local tray = block(body, "Tray", 24, 158, 592, 212, 16, "3B2C26", 3)
	makePortrait(tray)
	updateDisplay = makeDisplay(tray)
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
	showTab(shown)
	Panel.show(holder, box)
end

------------------------------------------------------------------------------------------
-- The vendor
------------------------------------------------------------------------------------------

local GREETINGS = { hiring = HiringCatalog.GREETINGS, paint = PaintCatalog.GREETINGS }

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
				local lines = GREETINGS[body:GetAttribute("Greets")] or ShopCatalog.GREETINGS
				bubble = say(head, lines[math.random(#lines)])
			end
		end
	end)
end

-- `onOpen` closes the game's other menus.
function ShopUI.start(onOpen: () -> ())
	build()
	-- Buying something, or getting rent, changes what's on the shelf.
	local function refresh()
		if openSpot then
			showTab(shown)
		end
	end
	for _, line in ToolCatalog.lines do
		player:GetAttributeChangedSignal(ToolCatalog.attribute(line.id)):Connect(refresh)
	end
	player:WaitForChild("leaderstats"):WaitForChild("Cash").Changed:Connect(refresh)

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
