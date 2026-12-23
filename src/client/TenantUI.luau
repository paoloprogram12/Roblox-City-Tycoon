-- The Vacant sign's menu (three NPCs to choose from), the mailbox's (who lives
-- here, the timer to their next rent, and what's waiting to be collected).
-- Basic look for now. The server decides everything; see server/Tenants.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Style = require(ReplicatedStorage.Shared.UIStyle)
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

local function noob(parent, x, y, w, h)
	local view = create("ViewportFrame", {
		Name = "Avatar", BackgroundTransparency = 1,
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		Ambient = Color3.fromRGB(190, 185, 180), LightColor = Color3.fromRGB(255, 244, 224),
		LightDirection = Vector3.new(-1, -1.5, 1.2), Parent = parent,
	})
	local source = ReplicatedStorage:FindFirstChild("Noob")
	if source then
		local body = source:Clone()
		body:PivotTo(CFrame.new())
		body.Parent = create("WorldModel", { Parent = view })
		local at = body:GetBoundingBox().Position
		view.CurrentCamera = create("Camera", {
			FieldOfView = 30, CFrame = CFrame.lookAt(at + Vector3.new(-2.8, 0.9, -10.6), at), Parent = view,
		})
	end
	return view
end

function TenantUI.close()
	open = nil
	for _, one in menus do
		one.holder.Visible = false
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

local function offerCard(tray, slot: number, offer)
	local card = create("Frame", {
		Name = "Offer" .. slot, Position = UDim2.fromOffset(15 + (slot - 1) * 192, 12),
		Size = UDim2.fromOffset(178, 220), Parent = tray,
	}, { Style.corner(14), Style.outline(3, if offer.name then colors.Orange else Color3.fromHex("A78C78")) })
	Art.fill(card, if offer.name then "73432A" else "443531")
	if not offer.name then
		label(card, "Turned away", 0, 62, 178, 28, 22, colors.Cream)
		local wait = label(card, "", 9, 96, 160, 50, 18, colors.Cream)
		task.spawn(function()
			while card.Parent do
				local left = math.ceil(offer.readyAt - workspace:GetServerTimeNow())
				if left <= 0 then
					ask("look")
					return
				end
				wait.Text = "Someone new in " .. left .. "s"
				task.wait(0.25)
			end
		end)
		return
	end
	label(card, offer.name, 0, 5, 178, 28, 25)
	label(card, offer.title, 0, 32, 178, 20, 17, colors.Cream)
	noob(card, 34, 50, 110, 92)
	label(card, money(offer.rent), 0, 142, 178, 28, 25, Color3.fromHex("B1F52E"))
	button(card, "MoveIn", "Move in", 10, 174, 112, 36, GREEN, function()
		ask("pick", slot)
	end)
	button(card, "TurnAway", "X", 130, 174, 38, 36, RED, function()
		ask("refuse", slot)
	end)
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
	local tenant = view.tenant
	local card = create("Frame", {
		Name = "Tenant", Position = UDim2.fromOffset(15, 12), Size = UDim2.fromOffset(200, 220), Parent = tray,
	}, { Style.corner(14), Style.outline(3, colors.Orange) })
	Art.fill(card, "73432A")
	noob(card, 10, 10, 180, 200)
	local left, right = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
	local spot = view.anchor
	label(tray, tenant.name, 236, 8, 200, 38, 34, colors.White, left)
	label(tray, money(tenant.rent), 416, 10, 158, 34, 27, Color3.fromHex("B1F52E"), right)
	label(tray, tenant.title, 236, 46, 338, 22, 19, colors.Cream, left)
	label(tray, "“" .. tenant.line .. "”", 236, 68, 338, 24, 18, colors.White, left)

	label(tray, "Next rent", 236, 100, 170, 24, 20, colors.White, left)
	local timer = label(tray, "", 404, 100, 170, 24, 20, colors.White, right)
	local setTimer = meter(tray, 238, 126, 336, 20, "F7C531")

	label(tray, "In the mailbox", 236, 156, 170, 24, 20, colors.White, left)
	local inside = label(tray, "", 404, 156, 170, 24, 20, Color3.fromHex("B1F52E"), right)
	local setInside = meter(tray, 238, 182, 336, 20, "6FBF2A")
	local paid = label(tray, "", 236, 212, 338, 22, 17, colors.Cream, left)

	local collect = menus.taken.collect
	task.spawn(function()
		while paid.Parent and spot.Parent do
			local wait, progress = untilRent(spot)
			local mail, payments = spot:GetAttribute("Mail") or 0, spot:GetAttribute("Payments") or 0
			timer.Text = if wait then clock(wait) else "Mailbox full!"
			setTimer(progress)
			inside.Text = Style.formatMoney(mail) .. " of " .. Style.formatMoney(tenant.rent * TenantCatalog.MAILBOX_HOLDS)
			setInside(payments / TenantCatalog.MAILBOX_HOLDS)
			paid.Text = "Paid " .. Style.formatMoney(math.max(view.earned, spot:GetAttribute("Earned") or 0)) .. " since moving in"
			collect.caption.Text = if mail > 0 then "Collect " .. Style.formatMoney(mail) else "Nothing yet"
			collect.dim.Visible = mail <= 0
			task.wait(0.1)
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
	end
	for _, child in menu.tray:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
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
	local holder, box, body = Panel.create(name, title, TenantUI.close)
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

	button(build("vacant", "VacantMenu", "VACANT"), "SignDown", "Take down sign", 220, 344, 200, 38, BROWN, function()
		ask("signDown")
	end)
	-- Asks twice, so nobody is sent away by a stray click.
	local sure = 0
	local _, caption
	local mailbox = build("taken", "MailboxMenu", "MAILBOX")
	_, caption = button(mailbox, "Leave", "Ask to leave", 60, 344, 190, 38, RED, function()
		if os.clock() < sure then
			sure = 0
			caption.Text = "Ask to leave"
			ask("leave")
			return
		end
		sure = os.clock() + 3
		caption.Text = "Are you sure?"
		task.delay(3, function()
			if os.clock() >= sure then
				caption.Text = "Ask to leave"
			end
		end)
	end)

	local face, collectCaption = button(mailbox, "Collect", "Collect", 270, 344, 310, 38, GREEN, function()
		ask("collect")
	end)
	menus.taken.collect = {
		caption = collectCaption,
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
	for _, thing in plots:GetDescendants() do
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
