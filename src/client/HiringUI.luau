-- The hiring office's menu: three people to choose from, and whoever works for you now. An office
-- with room for more than one worker has a tab for each place.
-- The server decides everything; see server/Workers. Prices and tiers are in shared/HiringCatalog.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Style = require(ReplicatedStorage.Shared.UIStyle)
local HiringCatalog = require(ReplicatedStorage.Shared.HiringCatalog)
local NPCLooks = require(ReplicatedStorage.Shared.NPCLooks)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local Art = require(script.Parent.Artwork)
local HUD = require(script.Parent.HUD)
local Panel = require(script.Parent.Panel)

local player = Players.LocalPlayer
local create, colors = Style.create, Style.Colors

local HiringUI = {}

local CLOSE_DISTANCE = 18 -- walk away and the menu closes
local GREEN, RED, GREY = "6FBF2A", "C9402E", "6E625B"
local SKY = "9CC9D6"
local INK, SOFT = Color3.fromHex("482718"), Color3.fromHex("815030")
local RED_TEXT = Color3.fromHex("FFB9A3")

local action: RemoteFunction
local holder, box, tray, hint, tabs
local SIZE, TAB_ROOM = Vector2.new(640, 436), 50 -- the menu, and how much taller the tabs make it
local chosen = 1 -- which place in the office you're looking at
local team = -1 -- how many workers there were last time
local openSpot: BasePart? = nil
local page = "" -- what the tray shows now, to know when to draw it again
local live = nil -- the texts that change while a worker's page is open
local asking = false

local function label(parent, text, x, y, w, h, size, color, align)
	return Style.text({
		Text = text, TextSize = size, TextColor3 = color or colors.White, TextWrapped = true,
		TextXAlignment = align or Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), Parent = parent,
	})
end

local function ink(parent, text, x, y, w, h, size, color)
	return Style.text({
		Text = text, TextSize = size, Stroke = 0, TextColor3 = color or INK,
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), Parent = parent,
	})
end

local function inset(parent, name, x, y, w, h, radius, hex, stroke)
	local frame = create("Frame", {
		Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = Color3.fromHex(hex), BorderSizePixel = 0, Parent = parent,
	}, { Style.corner(radius) })
	if stroke then
		Style.outline(stroke).Parent = frame
	end
	return frame
end

local function button(parent, name, text, x, y, w, h, hex, onClick)
	local face = create("TextButton", {
		Name = name, Text = "", AutoButtonColor = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x + w / 2, y + h / 2), Size = UDim2.fromOffset(w, h), Parent = parent,
	}, { Style.corner(10), Style.outline(3) })
	Art.fill(face, hex)
	Style.pressable(face)
	local caption = Style.text({ Name = "Caption", Text = text, TextSize = 19, Size = UDim2.fromScale(1, 1), Parent = face })
	face.Activated:Connect(onClick)
	return face, caption
end

local function money(amount: number): string
	return Style.formatMoney(amount)
end

local function pace(speed: number): string
	return if speed < 10 then "Slow" elseif speed < 14 then "Steady" elseif speed < 19 then "Fast" else "Super fast"
end

-- Who they are: a picture, their pay, their name and how good they are.
local function profile(card, person, height: number)
	local tier = HiringCatalog.tierById[person.tier]
	local photo = inset(card, "Portrait", 8, 8, 162, height, 9, SKY, 2)
	inset(photo, "Cloud", 8, 24, 37, 8, 4, "FFF2DA")
	inset(photo, "Cloud", 17, 18, 18, 12, 6, "FFF2DA")
	inset(photo, "Cloud", 122, 39, 31, 7, 4, "FFF2DA")
	local view = create("ViewportFrame", {
		Name = "Avatar", BackgroundTransparency = 1, Size = UDim2.fromOffset(162, height),
		Ambient = Color3.fromRGB(190, 185, 180), LightColor = Color3.fromRGB(255, 244, 224),
		LightDirection = Vector3.new(-1, -1.5, 1.2), Parent = photo,
	})
	local people = ReplicatedStorage:FindFirstChild("NPCs") -- made by server/TenantNPC
	local source = people and people:FindFirstChild(NPCLooks.key(person.job, person.name))
	if source then
		local body = source:Clone()
		body:PivotTo(CFrame.new())
		body.Parent = create("WorldModel", { Parent = view })
		local at = body.Head.Position - Vector3.yAxis * (if height > 110 then 0.75 else 0.4)
		local angle = (string.byte(person.name) % 5 - 2) * 0.16
		view.CurrentCamera = create("Camera", {
			FieldOfView = 30, Parent = view,
			CFrame = CFrame.lookAt(at + Vector3.new(math.sin(angle), 0.09, -math.cos(angle)) * (if height > 110 then 7.4 else 6.6), at),
		})
	end
	local rate = inset(card, "Pay", 23, height - 9, 132, 31, 15, "5A2A22", 2)
	label(rate, money(person.pay) .. "/min", 0, 0, 132, 30, 21, RED_TEXT)
	ink(card, person.name, 0, height + 23, 178, 27, 24)
	local badge = inset(card, "Tier", 9, height + 52, 160, 23, 11, tier.color, 2)
	label(badge, tier.id .. " " .. HiringCatalog.JOBS[person.job].title, 0, 0, 160, 22, 15)
end

-- One line about what you get.
local function brief(person): string
	local tier = HiringCatalog.tierById[person.tier]
	if person.job == "Builder" then
		return "Tool: " .. ToolCatalog.lineById.Build.entries[tier.tool].name
	end
	return if tier.boxes == math.huge then "Every mailbox" else "Up to " .. tier.boxes .. " mailboxes"
end

local ask, draw

local function offerCard(slot: number, offer)
	local card = inset(tray, "Offer" .. slot, 15 + (slot - 1) * 192, 12, 178, 268, 14, if offer.name then "FFE8BB" else "543B30", 3)
	if not offer.name then
		Art.icon(card, "Wrench", UDim2.fromOffset(89, 70), 54)
		label(card, "Next person", 0, 106, 178, 26, 20, colors.Cream)
		local countdown = label(card, "", 0, 134, 178, 42, 34, colors.Gold)
		task.spawn(function()
			while card.Parent do
				local left = offer.readyAt - workspace:GetServerTimeNow()
				if left <= -0.2 then
					ask("look")
					return
				end
				local whole = math.max(math.ceil(left), 0)
				countdown.Text = string.format("%d:%02d", whole // 60, whole % 60)
				task.wait(0.25)
			end
		end)
		return
	end
	local tier = HiringCatalog.tierById[offer.tier]
	profile(card, offer, 98)
	ink(card, brief(offer), 0, 178, 178, 19, 16, SOFT)
	ink(card, pace(offer.speed) .. (if tier.breakEvery then ", takes breaks" else ""), 0, 196, 178, 19, 14, SOFT)
	local stats = player:FindFirstChild("leaderstats")
	local cash = stats and stats:FindFirstChild("Cash") and stats.Cash.Value or 0
	button(card, "Hire", "Hire " .. money(offer.hire), 9, 223, 106, 36, if cash < offer.hire then GREY else GREEN, function()
		ask("hire", slot)
	end)
	button(card, "Pass", "Pass", 121, 223, 48, 36, RED, function()
		ask("pass", slot)
	end)
end

local function workerPage(worker, number: number)
	local tier = HiringCatalog.tierById[worker.tier]
	local left, right = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
	local card = inset(tray, "Worker", 15, 12, 178, 268, 14, "FFE8BB", 3)
	profile(card, worker, 162)
	local function row(name: string, y: number, color)
		label(tray, name, 214, y, 170, 26, 20, colors.White, left)
		return label(tray, "", 340, y, 236, 26, 20, color or colors.Cream, right)
	end
	local doing = inset(tray, "Doing", 209, 14, 368, 42, 12, "FFE8BB", 2)
	live = {
		doing = ink(doing, "", 5, 0, 358, 42, 21),
		facts = {},
		pay = row("Next pay", 132, RED_TEXT),
	}
	for i, fact in worker.facts do
		live.facts[i] = row(fact[1], 68 + (i - 1) * 32, if fact[3] then Color3.fromHex("B1F52E") else nil)
	end
	row("Speed", 164).Text = pace(worker.speed)
	label(tray, HiringCatalog.JOBS[worker.job].note, 214, 196, 362, 24, 16, colors.Cream, left)
	-- Asks twice, so nobody is sent away by a stray click.
	local sureUntil = 0
	local _, caption
	_, caption = button(tray, "Fire", "Let them go", 390, 232, 186, 40, RED, function()
		if os.clock() < sureUntil then
			ask("fire", number)
			return
		end
		sureUntil = os.clock() + 3
		caption.Text = "Are you sure?"
		task.delay(3, function()
			if caption.Parent and os.clock() >= sureUntil then
				caption.Text = "Let them go"
			end
		end)
	end)
end

local function refreshWorker(worker)
	live.doing.Text = worker.doing
	for i, fact in worker.facts do
		live.facts[i].Text = fact[2]
	end
	live.pay.Text = `{money(worker.pay)} in 0:{string.format("%02d", math.min(math.ceil(worker.left), 59))}`
end

-- One for every place: a worker's name, or "Hire" if it's free.
local drawTabs
function drawTabs(view, count: number)
	local key = tostring(chosen)
	for i = 1, count do
		local worker = view.workers[i]
		key ..= if worker then ` {worker.name} {worker.tier}` else " -"
	end
	if tabs:GetAttribute("Shows") == key then
		return
	end
	tabs:SetAttribute("Shows", key)
	tabs:ClearAllChildren()
	local width = (592 - (count - 1) * 8) / count
	for i = 1, count do
		local worker = view.workers[i]
		local hex = if worker then HiringCatalog.tierById[worker.tier].color else GREEN
		local face, caption = button(tabs, "Place" .. i, if worker then worker.name else "+ Hire", (i - 1) * (width + 8), 0, width, 40, if i == chosen then hex else "504139", function()
			chosen = i
			drawTabs(view, count)
			draw(view)
		end)
		face.AutoButtonColor = false
		caption.TextColor3 = if i == chosen then colors.White else colors.Cream
	end
end

function draw(view)
	if #view.workers > team and team >= 0 then
		chosen = #view.workers -- whoever you just hired
	end
	team = #view.workers
	local count = math.max(view.slots, #view.workers)
	chosen = math.min(chosen, count)
	local extra = if count > 1 then TAB_ROOM else 0
	holder.Size = UDim2.fromOffset(SIZE.X, SIZE.Y + extra)
	tray.Position, hint.Position = UDim2.fromOffset(24, 88 + extra), UDim2.fromOffset(34, 388 + extra)
	tabs.Visible = count > 1
	if count > 1 then
		drawTabs(view, count)
	end
	local worker = view.workers[chosen]
	local key = if worker then `worker {chosen} {worker.name}` else "offers"
	if not worker then
		for _, offer in view.offers do
			key ..= " " .. (offer.name or "-")
		end
	end
	local stats = player:FindFirstChild("leaderstats")
	if not worker and stats then
		for _, offer in view.offers do -- a button's color depends on your cash
			key ..= if offer.name and stats.Cash.Value >= offer.hire then "y" else "n"
		end
	end
	if key ~= page then
		page, live = key, nil
		for _, child in tray:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		if worker then
			workerPage(worker, chosen)
			hint.Text = if view.slots == 1 then "This office has room for 1 worker" else `{#view.workers} of {view.slots} places taken`
		else
			for slot, offer in view.offers do
				offerCard(slot, offer)
			end
			hint.Text = "Pay to hire them, then every minute they work"
		end
	end
	if worker then
		refreshWorker(worker)
	end
end

function ask(what: string, number: number?)
	local spot = openSpot
	if not spot or (asking and what == "look") then
		return
	end
	asking = true
	local ok, view, message = pcall(action.InvokeServer, action, what, number)
	asking = false
	if ok and message then
		HUD.toast(message)
	end
	if openSpot ~= spot then
		return -- closed while waiting
	end
	if ok and view then
		draw(view)
	else
		HiringUI.close()
	end
end

function HiringUI.close()
	if openSpot then
		openSpot = nil
		page, live = "", nil
		chosen, team = 1, -1
		holder.Visible = false
		ProximityPromptService.Enabled = true
	end
end

-- `onOpen` closes the game's other menus.
function HiringUI.start(onOpen: () -> ())
	action = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("HiringAction") :: RemoteFunction
	local body
	holder, box, body = Panel.create("HiringMenu", "WORKERS", HiringUI.close, "Wrench", nil, SIZE)
	tray = create("Frame", {
		Name = "Tray", Position = UDim2.fromOffset(24, 88), Size = UDim2.fromOffset(592, 292), Parent = body,
	}, { Style.corner(16), Style.outline(3) })
	Art.fill(tray, "3B2C26")
	tabs = create("Frame", {
		Name = "Places", BackgroundTransparency = 1, Visible = false,
		Position = UDim2.fromOffset(24, 86), Size = UDim2.fromOffset(592, 40), Parent = body,
	})
	hint = label(body, "", 34, 388, 572, 34, 20, colors.Cream)

	local function watchSpot(spot: Instance)
		local prompt = spot:WaitForChild("HiringPrompt", 10) :: ProximityPrompt?
		if not prompt then
			return
		end
		-- Only your own office offers to be opened.
		if spot:GetAttribute("OwnerUserId") ~= player.UserId then
			prompt.Enabled = false
			return
		end
		prompt.Triggered:Connect(function()
			onOpen()
			openSpot = spot :: BasePart
			ProximityPromptService.Enabled = false -- no "press E" over the menu
			ask("look")
			if openSpot == spot then
				Panel.show(holder, box)
			end
		end)
	end
	CollectionService:GetInstanceAddedSignal("HiringSpot"):Connect(watchSpot)
	for _, spot in CollectionService:GetTagged("HiringSpot") do
		task.spawn(watchSpot, spot)
	end

	while true do
		task.wait(0.5)
		if openSpot then
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not openSpot.Parent or not root or (root.Position - openSpot.Position).Magnitude > CLOSE_DISTANCE then
				HiringUI.close()
			else
				ask("look")
			end
		end
	end
end

return HiringUI
