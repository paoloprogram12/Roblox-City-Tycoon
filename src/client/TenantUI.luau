-- The Vacant sign's menu (three NPCs to choose from), the mailbox's (who lives
-- here, the timer to their next rent, and what's waiting to be collected).
-- The server decides everything; see server/Tenants.
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Style = require(ReplicatedStorage.Shared.UIStyle)
local NPCLooks = require(ReplicatedStorage.Shared.NPCLooks)
local TenantCatalog = require(ReplicatedStorage.Shared.TenantCatalog)
local Art = require(script.Parent.Artwork)
local HUD = require(script.Parent.HUD)
local Panel = require(script.Parent.Panel)

local player = Players.LocalPlayer
local create, colors = Style.create, Style.Colors

local TenantUI = {}

local CLOSE_DISTANCE = 20 -- walk away and the menu closes
local GREEN, RED, BROWN = "6FBF2A", "C9402E", "8B5A2B"

local menus = {} -- vacant = { holder, box, tray }, taken = ...
local open = nil -- { model, state, spot }
local action: RemoteFunction

local function label(parent, text, x, y, w, h, size, color, align)
	return Style.text({
		Text = text, TextSize = size, TextColor3 = color or colors.White, TextWrapped = true,
		TextXAlignment = align or Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), Parent = parent,
	})
end

local function button(parent, name, text, x, y, w, h, hex, onClick)
	local face = create("TextButton", {
		Name = name, Text = "", AutoButtonColor = false,
		-- Centred, so it shrinks toward its middle when pressed.
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x + w / 2, y + h / 2), Size = UDim2.fromOffset(w, h), Parent = parent,
	}, { Style.corner(10), Style.outline(3) })
	Art.fill(face, hex)
	Style.pressable(face)
	local caption = Style.text({ Name = "Caption", Text = text, TextSize = 21, Size = UDim2.fromScale(1, 1), Parent = face })
	face.Activated:Connect(onClick)
	return face, caption
end

local function portrait(parent, w, h, kind, name)
	local view = create("ViewportFrame", {
		Name = "Avatar", BackgroundTransparency = 1,
		Size = UDim2.fromOffset(w, h),
		Ambient = Color3.fromRGB(190, 185, 180), LightColor = Color3.fromRGB(255, 244, 224),
		LightDirection = Vector3.new(-1, -1.5, 1.2), Parent = parent,
	})
	local people = ReplicatedStorage:FindFirstChild("NPCs") -- made by server/TenantNPC
	local names = TenantCatalog.peopleOf(kind, name)
	if people and #names > 1 then
		-- A household: grown-ups side by side, kids in front of them.
		local world = create("WorldModel", { Parent = view })
		local adults, kids = {}, {}
		for _, each in names do
			local found = people:FindFirstChild(NPCLooks.key(kind, each))
			if found then
				table.insert(if found:GetScale() < 1 then kids else adults, found:Clone())
			end
		end
		for row, bodies in { adults, kids } do
			for i, body in bodies do
				local across = (i - (#bodies + 1) / 2) * (if row == 1 then 3 else 2.4)
				-- Everyone's feet on the same floor.
				body:PivotTo(CFrame.new(across, 3 * body:GetScale(), if row == 1 then 0 else -1.8))
				body.Parent = world
			end
		end
		-- Aimed low enough that the rent badge doesn't cover the kids.
		local at = Vector3.new(0, if #kids > 0 then 2.6 else 3.3, 0)
		view.CurrentCamera = create("Camera", {
			FieldOfView = 30, Parent = view,
			CFrame = CFrame.lookAt(at + Vector3.new(0, 0.9, -(if #kids > 0 then 9.4 else 8)), at),
		})
		return view
	end
	local source = people and people:FindFirstChild(NPCLooks.key(kind, name))
	if source then
		local body = source:Clone()
		body:PivotTo(CFrame.new())
		body.Parent = create("WorldModel", { Parent = view })
		-- Frame the face and hat above the rate badge, and vary the pose by name.
		local at = body.Head.Position - Vector3.yAxis * (if h > 110 then 0.75 else 0.4)
		local angle = (string.byte(name) % 5 - 2) * 0.16
		local eye = Vector3.new(math.sin(angle), 0.09, -math.cos(angle))
		view.CurrentCamera = create("Camera", {
			FieldOfView = 30, CFrame = CFrame.lookAt(at + eye * (if h > 110 then 7.4 else 6.6), at), Parent = view,
		})
	end
	return view
end

local function clearTray(tray)
	-- Destroying the cards also stops their countdowns.
	for _, child in tray:GetChildren() do
		if child:IsA("GuiObject") then child:Destroy() end
	end
end

function TenantUI.close()
	if open then
		local menu = menus[open.state]
		menu.holder.Visible = false
		clearTray(menu.tray)
		open = nil
	end
	ProximityPromptService.Enabled = true
end

local show

local function ask(what: string, slot: number?)
	local current = open
	if not current then
		return
	end
	local ok, view, message = pcall(action.InvokeServer, action, current.model, what, slot)
	if ok and message then
		HUD.toast(message)
	end
	if open ~= current then
		return -- closed or changed while waiting
	end
	-- Someone moved in or out, or the sign came down: that's the end of this menu.
	if not ok or not view or view.state ~= current.state then
		TenantUI.close()
	else
		show(current.model, view)
	end
end

local function money(rent: number): string
	return Style.formatMoney(rent) .. "/min"
end

-- A rounded bar. Returns a function that sets how full it is, 0 to 1.
local function meter(parent, x, y, w, h, hex)
	local back = create("Frame", {
		Name = "Meter", Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = Color3.fromHex("241915"), Parent = parent,
	}, { Style.corner(h / 2), Style.outline(2.5) })
	local fill = create("Frame", {
		Name = "Fill", Size = UDim2.fromScale(0, 1), Parent = back,
	}, { Style.corner(h / 2) })
	Art.fill(fill, hex)
	return function(amount: number)
		amount = math.clamp(amount, 0, 1)
		fill.Visible = amount > 0.01
		-- Never narrower than it is tall, so the round end keeps its shape.
		fill.Size = UDim2.new(amount, math.max(h - amount * w, 0), 1, 0)
	end
end

-- Seconds until the next rent, and how far along that is. nil when the mailbox is full.
local function untilRent(spot: Instance): (number?, number)
	local due = spot:GetAttribute("NextRent")
	if not due then
		return nil, 1
	end
	local left = math.clamp(due - workspace:GetServerTimeNow(), 0, TenantCatalog.RENT_TIME)
	return left, 1 - left / TenantCatalog.RENT_TIME
end

local function clock(seconds: number): string
	local whole = math.ceil(seconds)
	return string.format("%d:%02d", whole // 60, whole % 60)
end

local ink = Color3.fromHex("482718")
local lime = Color3.fromHex("B1F52E")
local function inset(parent, name, x, y, w, h, radius, hex, stroke)
	local frame = create("Frame", {
		Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = Color3.fromHex(hex), BorderSizePixel = 0, Parent = parent,
	}, { Style.corner(radius) })
	if stroke then Style.outline(stroke).Parent = frame end
	return frame
end

local function printLabel(parent, text, x, y, w, h, size)
	return Style.text({
		Text = text, TextSize = size, Stroke = 0, TextColor3 = ink,
		Position = UDim2.fromOffset(x,y), Size = UDim2.fromOffset(w,h), Parent = parent,
	})
end

-- Same tenant portrait on the rental offer and the signed lease.
local function profile(card, tenant, height)
	local skies = { Drifter = "73BDD2", Musician = "AD99D7", Handyman = "6BBCAB", Couple = "E8A49A", Family = "8CC27A" }
	local photo = inset(card, "Portrait", 8, 8, 162, height, 9, skies[tenant.kind] or "73BDD2", 2)
	inset(photo, "Cloud", 8, 22, 37, 8, 4, "FFF2DA")
	inset(photo, "Cloud", 17, 16, 18, 12, 6, "FFF2DA")
	inset(photo, "Cloud", 122, 37, 31, 7, 4, "FFF2DA")
	inset(photo, "Cloud", 130, 32, 14, 10, 5, "FFF2DA")
	portrait(photo, 162, height, tenant.kind, tenant.name)
	local rate = inset(card, "Rate", 23, height - 9, 132, 31, 15, "30462C", 2)
	local coin = inset(rate, "Coin", 5, 4, 23, 23, 12, "F7C531", 2)
	label(coin, "$", 0, -1, 23, 23, 17, Color3.fromHex("FFF489"))
	label(rate, money(tenant.rent), 29, 0, 98, 30, 21, lime)
	printLabel(card, tenant.name, 0, height + 24, 178, 27, 24)
	printLabel(card, tenant.title, 0, height + 50, 178, 20, 16).TextColor3 = Color3.fromHex("815030")
end

local function offerCard(tray, slot: number, offer)
	local card = inset(tray, "Offer" .. slot, 15 + (slot - 1) * 192, 12, 178, 220, 14,
		if offer.name then "FFE8BB" else "543B30", 3)
	if not offer.name then
		Art.icon(card, "Key", UDim2.fromOffset(89, 48), 54).Rotation = 35
		label(card, "Next applicant", 0, 84, 178, 26, 20, colors.Cream)
		local countdown = label(card, "", 0, 112, 178, 42, 34, colors.Gold)
		local progress = meter(card, 20, 169, 138, 12, "F7C531")
		task.spawn(function()
			while card.Parent do
				local left = offer.readyAt - workspace:GetServerTimeNow()
				if left <= 0 then
					ask("look")
					return
				end
				countdown.Text = clock(left)
				progress(1 - left / TenantCatalog.REFILL_TIME)
				task.wait(0.25)
			end
		end)
		return
	end
	profile(card, offer, 98)
	button(card, "MoveIn", "Move in", 9, 175, 96, 35, GREEN, function()
		ask("pick", slot)
	end)
	local _, pass = button(card, "TurnAway", "Pass", 112, 175, 57, 35, RED, function()
		ask("refuse", slot)
	end)
	pass.TextSize = 17
end

local function showVacant(tray, view)
	for slot = 1, TenantCatalog.OFFERS do
		local offer = view.offers[slot]
		if offer then
			offerCard(tray, slot, offer)
		end
	end
end

local function showTaken(tray, view)
	local tenant, spot = view.tenant, view.anchor
	open.confirmUntil = 0
	menus.taken.body.Leave.Caption.Text = "Ask to leave"
	local card = inset(tray, "Tenant", 15, 12, 178, 220, 14, "FFE8BB", 3)
	profile(card, tenant, 139)
	local left, right = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
	local note = inset(tray, "Note", 209, 13, 368, 42, 12, "FFE8BB", 2)
	printLabel(note, "“" .. tenant.line .. "”", 5, 0, 358, 42, 19)
	label(tray, "Next rent", 214, 65, 155, 26, 20, colors.White, left)
	local timer = label(tray, "", 372, 65, 200, 26, 21, colors.Gold, right)
	local setTimer = meter(tray, 214, 96, 358, 14, "F7C531")

	label(tray, "Mailbox", 214, 124, 154, 26, 20, colors.White, left)
	local inside = label(tray, "", 368, 124, 204, 26, 21, lime, right)
	local capacity = TenantCatalog.MAILBOX_HOLDS
	local cells = {}
	local pitch = 362 / capacity
	for i = 1, capacity do
		cells[i] = inset(tray, "Payment" .. i, 214 + (i-1)*pitch, 155, pitch-4, 20, 5, "241915", 2)
	end
	local paid = label(tray, "", 210, 190, 366, 32, 18, colors.Cream)
	local collect = menus.taken.collect
	task.spawn(function()
		while paid.Parent and spot.Parent do
			local wait, progress = untilRent(spot)
			local mail, payments = spot:GetAttribute("Mail") or 0, spot:GetAttribute("Payments") or 0
			timer.Text = if wait then clock(wait) else "Mailbox full!"
			setTimer(progress)
			inside.Text = Style.formatMoney(mail) .. " / " .. Style.formatMoney(tenant.rent * capacity)
			for i, cell in cells do
				cell.BackgroundColor3 = if i <= payments then colors.Green else Color3.fromHex("241915")
			end
			paid.Text = "Paid " .. Style.formatMoney(math.max(view.earned, spot:GetAttribute("Earned") or 0)) .. " since moving in"
			collect.caption.Text = if mail > 0 then "Collect " .. Style.formatMoney(mail) else "Nothing yet"
			collect.dim.Visible = mail <= 0
			collect.face.Interactable = mail > 0
			task.wait(0.25)
		end
	end)
end

function show(model: Model, view)
	local menu = menus[view.state]
	if not menu then
		TenantUI.close()
		return
	end
	local fresh = not open or open.model ~= model or open.state ~= view.state
	if fresh then
		TenantUI.close()
		open = { model = model, state = view.state, spot = view.spot }
		ProximityPromptService.Enabled = false -- no "press E" over the menu
	else
		clearTray(menu.tray)
	end
	if view.state == "vacant" then
		showVacant(menu.tray, view)
	else
		showTaken(menu.tray, view)
	end
	if fresh then
		Panel.show(menu.holder, menu.box)
	end
end

local function build(state: string, name: string, title: string)
	local holder, box, body = Panel.create(name, title, TenantUI.close, "Key")
	local tray = create("Frame", {
		Name = "Tray", Position = UDim2.fromOffset(24, 88), Size = UDim2.fromOffset(592, 244), Parent = body,
	}, { Style.corner(16), Style.outline(3) })
	Art.fill(tray, "3B2C26")
	menus[state] = { holder = holder, box = box, tray = tray, body = body }
	return body
end

-- `onOpen` closes the game's other menus.
function TenantUI.start(onOpen: () -> ())
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	action = remotes:WaitForChild("TenantAction") :: RemoteFunction
	local menu = remotes:WaitForChild("TenantMenu") :: RemoteEvent

	-- Load everyone's clothes ahead of time, or NPCs turn up grey for a moment.
	task.spawn(function()
		local people = ReplicatedStorage:WaitForChild("NPCs")
		people.ChildAdded:Connect(function(person)
			ContentProvider:PreloadAsync({ person })
		end)
		ContentProvider:PreloadAsync(people:GetChildren())
	end)

	local vacant = build("vacant", "VacantMenu", "RENTALS")
	label(vacant, "Choose a tenant for this home", 34, 344, 353, 38, 20, colors.Cream, Enum.TextXAlignment.Left)
	button(vacant, "SignDown", "Take down sign", 410, 344, 192, 38, BROWN, function()
		ask("signDown")
	end)
	-- Asks twice, so nobody is sent away by a stray click.
	local _, caption
	local mailbox = build("taken", "MailboxMenu", "MAILBOX")
	_, caption = button(mailbox, "Leave", "Ask to leave", 60, 344, 190, 38, RED, function()
		local current = open
		if not current or current.state ~= "taken" then return end
		if os.clock() < current.confirmUntil then
			current.confirmUntil = 0
			caption.Text = "Ask to leave"
			ask("leave")
			return
		end
		current.confirmUntil = os.clock() + 3
		caption.Text = "Are you sure?"
		task.delay(3, function()
			if open == current and os.clock() >= current.confirmUntil then
				caption.Text = "Ask to leave"
			end
		end)
	end)

	local face, collectCaption = button(mailbox, "Collect", "Collect", 270, 344, 310, 38, GREEN, function()
		ask("collect")
	end)
	menus.taken.collect = {
		face = face, caption = collectCaption,
		dim = create("Frame", { -- greys the button out while there's nothing to collect
			Name = "Dim", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromHex("2A1D18"),
			BackgroundTransparency = 0.45, Visible = false, Parent = face,
		}, { Style.corner(10) }),
	}

	menu.OnClientEvent:Connect(function(kind: string, what: any, view: any)
		if kind == "message" then
			HUD.toast(what)
		elseif kind == "open" then
			onOpen()
			show(what, view)
		elseif kind == "close" and open and open.model == what then
			TenantUI.close()
		end
	end)

	-- With a mouse, clicking is for swinging tools: only E opens the menus. On a touch screen
	-- you still tap them.
	local clickable: { [ProximityPrompt]: boolean } = {}
	local function setClickable(prompt: ProximityPrompt)
		prompt.ClickablePrompt = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		for prompt in clickable do
			setClickable(prompt)
		end
	end)
	local function watchPrompt(prompt: Instance)
		if prompt:IsA("ProximityPrompt") and (prompt.Name == "TenantPrompt" or prompt.Name == "ShopPrompt" or prompt.Name == "HiringPrompt" or prompt.Name == "DoorPrompt") then
			clickable[prompt] = true
			setClickable(prompt)
			prompt.Destroying:Connect(function()
				clickable[prompt] = nil
			end)
		end
	end

	-- Only your own signs and mailboxes offer to be opened.
	local function own(spot: Instance)
		if spot.Name == "TenantSpot" and spot:GetAttribute("OwnerUserId") ~= player.UserId then
			local prompt = spot:WaitForChild("TenantPrompt", 5)
			if prompt then
				(prompt :: ProximityPrompt).Enabled = false
			end
		end
	end
	local plots = workspace:WaitForChild("Plots")
	plots.DescendantAdded:Connect(own)
	plots.DescendantAdded:Connect(watchPrompt)
	for _, thing in plots:GetDescendants() do
		watchPrompt(thing)
		task.spawn(own, thing)
	end

	while true do
		task.wait(0.3)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if open and (not root or (root.Position - open.spot).Magnitude > CLOSE_DISTANCE) then
			TenantUI.close()
		end
	end
end

return TenantUI
