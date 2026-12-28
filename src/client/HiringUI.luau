-- The hiring office's menu, a cork board with two pages.
--   HIRE      pick a job on the left, then one of the three people who do it.
--   MY TEAM   everyone who works for you, and what the one you pick is up to.
-- It looks like the pictures in blender/references (WorkersHire, WorkersTeam, WorkersEmpty).
-- The server decides everything; see server/Workers. Prices and tiers are in shared/HiringCatalog.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Style = require(ReplicatedStorage.Shared.UIStyle)
local HiringCatalog = require(ReplicatedStorage.Shared.HiringCatalog)
local NPCLooks = require(ReplicatedStorage.Shared.NPCLooks)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local AreaMode = require(script.Parent.AreaMode)
local Art = require(script.Parent.Artwork)
local HUD = require(script.Parent.HUD)
local Panel = require(script.Parent.Panel)

local player = Players.LocalPlayer
local create, colors = Style.create, Style.Colors

local HiringUI = {}

local CLOSE_DISTANCE = 18 -- walk away and the menu closes
local SIZE = Vector2.new(770, 478)
local YELLOW, CORK, PURPLE, PAPER = "FFD008", "E3A063", "4A2348", "FFF3DC"
local GREEN, RED, GREY, BROWN, DARK = "8FD60F", "E5433F", "85858A", "80533A", "5C5C60"
local SKY = "8FD6FA"
local INK = Color3.fromHex("33140D")
local GAIN, COST = Color3.fromHex("2F9E1F"), Color3.fromHex("B3202A")

local action: RemoteFunction
local holder, box, board
local tab, job, chosen = "hire", "RentCollector", 1 -- which page, which job, and whose badge is picked
local team = -1 -- how many workers there were last time
local openSpot: BasePart? = nil
local page = "" -- what the board shows now, to know when to draw it again
local live = nil -- the texts that change while a worker's card is open
local asking = false
local last = nil -- the newest thing the server told us

local ask, draw, pickArea

------------------------------------------------------------------------------------------
-- Bits and pieces
------------------------------------------------------------------------------------------

-- White letters with a dark edge.
local function label(parent, text, x, y, w, h, size, stroke, align)
	return Style.text({
		Text = text, TextSize = size, Stroke = stroke or 2.5, LineHeight = 0.9,
		TextXAlignment = align or Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), Parent = parent,
	})
end

-- Dark letters on paper.
local function ink(parent, text, x, y, w, h, size, color, align)
	return Style.text({
		Text = text, TextSize = size, Stroke = 0, TextColor3 = color or INK,
		TextXAlignment = align or Enum.TextXAlignment.Center,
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

local function button(parent, name, text, x, y, w, h, hex, size, onClick)
	local face = create("TextButton", {
		Name = name, Text = "", AutoButtonColor = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x + w / 2, y + h / 2), Size = UDim2.fromOffset(w, h), Parent = parent,
	}, { Style.corner(math.min(h / 4, 13)), Style.outline(3) })
	Art.fill(face, hex)
	if onClick then
		Style.pressable(face)
		face.Activated:Connect(onClick)
	end
	local caption = if text ~= "" then label(face, text, 0, 0, w, h, size) else nil
	return face, caption
end

local function pin(parent, x, y)
	local head = inset(parent, "Pin", x - 12, y - 12, 24, 24, 12, "E5333B", 3)
	inset(head, "Shine", 5, 4, 9, 7, 4, "FF7A78")
end

-- A sheet of paper pinned to the board.
local function paper(name, x, y, w, h, radius)
	local sheet = inset(board, name, x, y, w, h, radius or 15, PAPER, 3.5)
	pin(sheet, w / 2, 0)
	return sheet
end

local function badge(parent, tierId: string, x, y, w, h, size)
	local tier = HiringCatalog.tierById[tierId]
	label(inset(parent, "Tier", x, y, w, h, h / 2, tier.color), string.upper(tier.id), 0, 0, w, h - 1, size, 2)
end

-- Their picture, or a grey shape for nobody.
local function portrait(parent, person, x, y, w, h)
	local photo = inset(parent, "Portrait", x, y, w, h, 9, SKY, 3)
	photo.ClipsDescendants = true
	if not person then
		inset(photo, "Head", w / 2 - h * 0.23, h * 0.2, h * 0.46, h * 0.46, h * 0.23, "858585")
		inset(photo, "Body", w / 2 - h * 0.38, h * 0.63, h * 0.76, h * 0.8, h * 0.34, "858585")
		return
	end
	local view = create("ViewportFrame", {
		Name = "Avatar", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1),
		Ambient = Color3.fromRGB(190, 185, 180), LightColor = Color3.fromRGB(255, 244, 224),
		LightDirection = Vector3.new(-1, -1.5, 1.2), Parent = photo,
	}, { Style.corner(9) })
	local people = ReplicatedStorage:FindFirstChild("NPCs") -- made by server/TenantNPC
	local source = people and people:FindFirstChild(NPCLooks.key(person.job, person.name))
	if source then
		local body = source:Clone()
		body:PivotTo(CFrame.new())
		body.Parent = create("WorldModel", { Parent = view })
		local at = body.Head.Position - Vector3.yAxis * 0.35
		local angle = (string.byte(person.name) % 5 - 2) * 0.16
		view.CurrentCamera = create("Camera", {
			FieldOfView = 30, Parent = view,
			CFrame = CFrame.lookAt(at + Vector3.new(math.sin(angle), 0.09, -math.cos(angle)) * 6.4, at),
		})
	end
end

local function money(amount: number): string
	return Style.formatMoney(amount)
end

local function cash(): number
	local stats = player:FindFirstChild("leaderstats")
	local value = stats and stats:FindFirstChild("Cash")
	return if value then value.Value else 0
end

local function pace(speed: number): string
	return if speed < 10 then "Slow" elseif speed < 14 then "Steady" elseif speed < 19 then "Fast" else "Super fast"
end

-- One line about what you get.
local function brief(person): string
	local tier = HiringCatalog.tierById[person.tier]
	local line = HiringCatalog.JOBS[person.job].line
	if line then
		return "Tool: " .. ToolCatalog.lineById[line].entries[tier.tool].name
	end
	return if tier.boxes == math.huge then "Every mailbox" else `Up to {tier.boxes} mailboxes`
end

local function go(to: string)
	tab = to
	if last then
		draw(last)
	end
end

------------------------------------------------------------------------------------------
-- Hire
------------------------------------------------------------------------------------------

local function jobList()
	local list = inset(board, "Jobs", 31, 145, 191, 307, 15, PAPER, 3.5)
	for i, entry in HiringCatalog.LIST do
		local ready = HiringCatalog.isReady(entry.id)
		local hex = if not ready then DARK elseif entry.id == job then YELLOW else BROWN
		local face = button(list, entry.id, "", 8, 11 + (i - 1) * 58, 175, 50, hex, 0, if ready then function()
			job = entry.id
			go("hire")
		end else nil)
		Art.icon(face, entry.icon, UDim2.fromOffset(30, 25), 37)
		if ready then
			label(face, entry.label, 54, 0, 118, 49, if entry.label:find("\n") then 18 elseif #entry.label > 9 then 18 else 22)
		else
			label(face, entry.label, 54, 2, 118, 24, if #entry.label > 10 then 14 else 17)
			local soon = inset(face, "Soon", 73, 26, 80, 20, 10, "3B3433")
			Art.icon(soon, "Lock", UDim2.fromOffset(13, 9), 19)
			label(soon, "SOON", 22, 0, 54, 19, 14, 1.5)
		end
	end
end

-- Nobody here for now: a clock, and how long until the next person walks in.
local function waitCard(card, offer)
	local face = inset(card, "Clock", 23.5, 34, 111, 111, 56, YELLOW, 3.5)
	local dial = inset(face, "Dial", 11, 11, 89, 89, 45, "FFF9F0", 3)
	for i = 0, 3 do
		local angle = i * math.pi / 2
		local tick = inset(dial, "Tick", 42 + math.sin(angle) * 34, 39.5 - math.cos(angle) * 34, 5, 10, 2, "33140D")
		tick.Rotation = i * 90
	end
	-- An empty frame in the middle that turns, with the hand in its top half.
	local arm = create("Frame", {
		Name = "Arm", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(6, 60), Parent = dial,
	})
	inset(arm, "Hand", 0, 0, 6, 32, 3, "33140D")
	inset(dial, "Middle", 38.5, 38.5, 12, 12, 6, "33140D")
	ink(card, "NEXT\nPERSON", 0, 156, 158, 58, 27)
	local countdown = ink(card, "", 0, 220, 158, 56, 50)
	task.spawn(function()
		while card.Parent do
			local left = offer.readyAt - workspace:GetServerTimeNow()
			if left <= -0.2 then
				ask("look")
				return
			end
			local whole = math.max(math.ceil(left), 0)
			countdown.Text = string.format("%d:%02d", whole // 60, whole % 60)
			arm.Rotation = -whole * 6
			task.wait(0.25)
		end
	end)
end

local function offerCard(slot: number, offer, full: boolean)
	local card = paper("Offer" .. slot, 234 + (slot - 1) * 170, 145, 158, 307)
	if not offer or not offer.name then
		if offer and offer.readyAt then
			waitCard(card, offer)
		else
			ink(card, "Nobody\nright now", 0, 110, 158, 80, 24)
		end
		return
	end
	local tier = HiringCatalog.tierById[offer.tier]
	portrait(card, offer, 33.5, 17, 91, 72)
	ink(card, offer.name, 0, 91, 158, 28, 27)
	badge(card, offer.tier, 20.5, 120, 117, 22, 16)
	inset(card, "Line", 11, 148, 136, 2, 1, "D9B79A")
	ink(card, brief(offer), 0, 153, 158, 18, 16)
	ink(card, pace(offer.speed) .. (if tier.breakEvery then ", takes breaks" else ""), 0, 172, 158, 18, 16)
	ink(card, money(offer.pay) .. "/min", 0, 190, 158, 28, 26, COST)
	button(card, "Hire", "HIRE " .. money(offer.hire), 9, 222, 140, 37, if full or cash() < offer.hire then GREY else GREEN, 21, function()
		ask("hire", slot, offer.job)
	end)
	button(card, "Pass", "PASS", 30, 268, 98, 28, RED, 19, function()
		ask("pass", slot, offer.job)
	end)
end

local function hirePage(view)
	jobList()
	for slot = 1, HiringCatalog.OFFERS do
		offerCard(slot, view.offers[job] and view.offers[job][slot], #view.workers >= view.slots)
	end
end

------------------------------------------------------------------------------------------
-- My team
------------------------------------------------------------------------------------------

local function emptyPage()
	local card = paper("Nobody", 308, 149, 155, 163)
	portrait(card, nil, 35, 24, 85, 85)
	ink(card, "+ HIRE", 0, 116, 155, 38, 28)
	ink(board, "Nobody works here yet", 0, 322, SIZE.X, 42, 38)
	button(board, "Find", "FIND SOMEONE", 206, 374, 358, 62, GREEN, 33, function()
		go("hire")
	end)
end

local function smallBadge(i: number, x: number, worker)
	local face = create("TextButton", {
		Name = "Place" .. i, Text = "", AutoButtonColor = false, BorderSizePixel = 0,
		BackgroundColor3 = Color3.fromHex(PAPER),
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x + 62, 183), Size = UDim2.fromOffset(120, 92), Parent = board,
	}, { Style.corner(13), Style.outline(3.5) })
	if worker and i == chosen then
		-- A bright edge, inside its own dark one.
		create("Frame", {
			Name = "Picked", BackgroundTransparency = 1, Position = UDim2.fromOffset(5, 5), Size = UDim2.new(1, -10, 1, -10), Parent = face,
		}, { Style.corner(9), Style.outline(5, Color3.fromHex("FFE01A")) })
	end
	Style.pressable(face)
	if worker then
		portrait(face, worker, 31, 10, 58, 51)
		ink(face, worker.name, 0, 63, 120, 24, 20)
	else
		ink(face, "+ HIRE", 0, 0, 120, 90, 23)
	end
	face.Activated:Connect(function()
		if worker then
			chosen = i
			go("team")
		else
			go("hire")
		end
	end)
end

local function workerCard(worker, number: number)
	local left, right = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
	local card = paper("Worker", 33, 244, 704, 174)
	portrait(card, worker, 22, 22, 114, 130)
	ink(card, worker.name, 152, 12, 170, 38, 35, nil, left)
	for _, entry in HiringCatalog.LIST do
		if entry.id == worker.job then
			Art.icon(card, entry.icon, UDim2.fromOffset(168, 68), 32)
		end
	end
	local title = HiringCatalog.JOBS[worker.job].title
	ink(card, string.upper(title:sub(1, 1)) .. title:sub(2), 191, 56, 134, 25, 19, nil, left)
	badge(card, worker.tier, 158, 89, 152, 27, 19)
	-- Asks twice, so nobody is sent away by a stray click.
	local sureUntil = 0
	local _, caption
	_, caption = button(card, "Fire", "LET GO", 158, 124, 152, 36, RED, 21, function()
		if os.clock() < sureUntil then
			ask("fire", number)
			return
		end
		sureUntil = os.clock() + 3
		caption.Text = "SURE?"
		task.delay(3, function()
			if caption.Parent and os.clock() >= sureUntil then
				caption.Text = "LET GO"
			end
		end)
	end)
	inset(card, "Line", 327, 18, 2, 140, 1, "C99F80")

	local tail = inset(card, "Tail", 345, 22, 16, 16, 3, "FFFFFF", 3)
	tail.Rotation = 45
	local bubble = inset(card, "Doing", 352, 13, 338, 34, 16, "FFFFFF", 3)
	inset(card, "Join", 349, 22.5, 12, 15, 1, "FFFFFF") -- hides the edge between the two
	local function row(name: string, y: number, color, line: boolean?)
		ink(card, name, 346, y, 160, 25, 19, nil, left)
		if line then
			inset(card, "Line", 344, y + 26, 340, 1.5, 0, "C99F80")
		end
		return ink(card, "", 440, y, 242, 25, 19, color, right)
	end
	local pick = HiringCatalog.JOBS[worker.job].area
	local every = if pick then 26 else 28 -- a bit closer together, to fit the button
	live = { doing = ink(bubble, "", 6, 0, 326, 33, 19), facts = {} }
	for i, fact in worker.facts do
		live.facts[i] = row(fact[1], (if pick then 56 else 59) + (i - 1) * every, if fact[3] then GAIN else nil, true)
	end
	live.pay = row("Next pay", if pick then 108 else 115, COST, not pick)
	if pick then
		local stopping = pick.building and worker.area
		button(card, "Area", if stopping then "STOP" elseif pick.building then "PICK A BUILDING" elseif not worker.area then "PICK AN AREA" elseif worker.area.done then "PICK A NEW AREA" else "CHANGE AREA", 346, 139, 336, 28, if worker.area and not worker.area.done then BROWN else GREEN, 18, function()
			if stopping then
				ask("area", number, "stop")
			else
				pickArea(number)
			end
		end)
	else
		row("Speed", 142).Text = pace(worker.speed)
	end
end

local function teamPage(view)
	local count = math.max(view.slots, #view.workers)
	local x = (SIZE.X - (count * 132 - 8)) / 2
	for i = 1, count do
		smallBadge(i, x + (i - 1) * 132, view.workers[i])
	end
	workerCard(view.workers[chosen], chosen)
	local total = 0
	for i, worker in view.workers do
		total += if i <= view.slots then worker.pay else 0
	end
	local line = ink(board, `Total pay: <font color="#{COST:ToHex()}">{money(total)}/min</font>`, 0, 424, SIZE.X, 32, 27)
	line.RichText = true
end

------------------------------------------------------------------------------------------
-- Drawing and asking
------------------------------------------------------------------------------------------

function draw(view)
	last = view
	local count = #view.workers
	if count > team and team >= 0 then
		chosen = count -- whoever you just hired
		if count >= view.slots or HiringCatalog.JOBS[view.workers[count].job].area then
			tab = "team"
		end
	end
	team = count
	chosen = math.clamp(chosen, 1, math.max(count, 1))

	-- Only draws everything again when something on the page is different.
	local key = `{tab} {count}/{view.slots}`
	if tab == "hire" then
		key ..= " " .. job
		for _, offer in view.offers[job] or {} do
			key ..= if offer.name then ` {offer.name} {offer.hire} {cash() >= offer.hire}` else " -"
		end
	else
		key ..= " " .. chosen
		for _, worker in view.workers do
			key ..= ` {worker.name} {worker.tier} {worker.area ~= nil} {worker.area ~= nil and worker.area.done}`
		end
	end
	if key ~= page then
		page, live = key, nil
		board:ClearAllChildren()
		for i, each in { { "hire", "HIRE" }, { "team", `MY TEAM {count}/{view.slots}` } } do
			button(board, "Tab_" .. each[1], each[2], if i == 1 then 115 else 391, 67, 264, 59, if tab == each[1] then YELLOW else BROWN, if i == 1 then 32 else 27, function()
				go(each[1])
			end)
		end
		if tab == "hire" then
			hirePage(view)
		elseif count == 0 then
			emptyPage()
		else
			teamPage(view)
		end
	end
	local worker = view.workers[chosen]
	if live and worker then
		live.doing.Text = worker.doing
		for i, fact in worker.facts do
			live.facts[i].Text = fact[2]
		end
		live.pay.Text = `{money(worker.pay)} in 0:{string.format("%02d", math.min(math.ceil(worker.left), 59))}`
	end
end

-- `more` is the job when hiring, or the area.
function ask(what: string, number: number?, more: any?)
	local spot = openSpot
	if not spot or (asking and what == "look") then
		return
	end
	asking = true
	local ok, view, message = pcall(action.InvokeServer, action, what, number, more)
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

local function open(spot: BasePart)
	openSpot = spot
	ProximityPromptService.Enabled = false -- no "press E" over the menu
	tab = "team"
	ask("look")
	if team == 0 then
		go("hire")
	end
	if openSpot == spot then
		Panel.show(holder, box)
	end
end

-- Closes the menu to choose what a worker clears, and comes back to it.
function pickArea(number: number)
	local spot, view = openSpot, last
	local plot = spot and spot.Parent and spot.Parent.Parent
	if not spot or not view or not plot then
		return
	end
	local others = table.clone(view.workers)
	table.remove(others, number)
	HiringUI.close()
	AreaMode.start(plot, view.workers[number], others, function(area)
		if not spot.Parent then
			return
		end
		chosen = number
		openSpot = spot
		if area then
			ask("area", number, area)
		end
		if openSpot == spot then
			open(spot)
		end
	end)
end

function HiringUI.close()
	if openSpot then
		openSpot = nil
		page, live, last = "", nil, nil
		chosen, team = 1, -1
		holder.Visible = false
		ProximityPromptService.Enabled = true
	end
end

-- `onOpen` closes the game's other menus.
function HiringUI.start(onOpen: () -> ())
	action = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("HiringAction") :: RemoteFunction
	local body
	holder, box, body = Panel.create("HiringMenu", "", HiringUI.close, nil, function(case)
		-- A yellow frame round a cork board, and a purple sign on top.
		Art.fill(case, YELLOW)
		case:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, 28)
		local cork = inset(case, "Cork", 22, 22, SIZE.X - 44, SIZE.Y - 40, 14, CORK, 3.5)
		for _, dot in { { 26, 35 }, { 53, 26 }, { 40, 43 }, { 28, 97 }, { 701, 68 }, { 685, 80 }, { 698, 92 } } do
			inset(cork, "Dot", dot[1], dot[2], 5, 5, 3, "8A4F30")
		end
		local sign = inset(case, "Sign", 211, -11, 348, 67, 16, PURPLE, 4)
		inset(sign, "Bolt", 18, 25, 17, 17, 9, YELLOW, 3)
		inset(sign, "Bolt", 313, 25, 17, 17, 9, YELLOW, 3)
		label(sign, "WORKERS", 0, 0, 348, 65, 45, 4)
	end, SIZE, true)
	board = create("Frame", { Name = "Board", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = body })
	body.Close.Position, body.Close.Size = UDim2.new(1, -46, 0, 24), UDim2.fromOffset(64, 64)
	body.Close:FindFirstChildOfClass("TextLabel").TextSize = 44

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
			open(spot :: BasePart)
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
