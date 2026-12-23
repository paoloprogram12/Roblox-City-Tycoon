-- Tenants: NPCs who live in finished buildings and pay rent. An empty building earns nothing.
--
--   vacant  a Vacant sign stands out front. Press E for three NPCs who'd live there.
--   taken   one moved in and a mailbox replaces the sign. Every minute they put their rent in it
--           and the flag goes up. Tap E to collect it, hold E to open the mailbox's menu (the
--           timer, who lives there, ask them to leave). A full mailbox stops filling.
--   closed  the player took the sign down. Press E at the same spot to put it back.
--
-- The menus are in client/TenantUI, the NPC itself in TenantNPC, and who pays what in
-- shared/TenantCatalog. The client only asks; everything is decided here.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local BuildingCatalog = require(ReplicatedStorage.Shared.BuildingCatalog)
local TenantCatalog = require(ReplicatedStorage.Shared.TenantCatalog)
local CollisionGroups = require(script.Parent.CollisionGroups)
local TenantNPC = require(script.Parent.TenantNPC)

local templates = ReplicatedStorage:WaitForChild("Buildings")
local plots = workspace:WaitForChild("Plots")
local remotes = ReplicatedStorage:WaitForChild("Remotes")

-- Server to client: open a menu, refresh it, or show a message.
local menu = Instance.new("RemoteEvent")
menu.Name = "TenantMenu"
menu.Parent = remotes
-- Client to server: "look", "pick", "refuse", "signDown", "signUp", "collect", "leave".
local action = Instance.new("RemoteFunction")
action.Name = "TenantAction"
action.Parent = remotes

local SETTLE_TIME = 1.5 -- wait for the construction props to pop away before the sign goes up
local REACH = 22 -- how close you have to be to use the menus
-- Which sign and mailbox each kind of home gets.
local PROPS = { Shack = { vacant = "ShackSign", taken = "ShackMailbox" } }

local rng = Random.new()
local homes: { [Model]: any } = {}
local lastAction: { [Player]: number } = {}

------------------------------------------------------------------------------------------
-- The sign and the mailbox
------------------------------------------------------------------------------------------

local function curbside(plot: Model): Folder
	local folder = plot:FindFirstChild("Curbside")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Curbside" -- PlotGrid keeps new buildings off these
		folder.Parent = plot
	end
	return folder :: Folder
end

-- A free spot beside the building, facing the same way: out front if possible, else round the side.
local function findSpot(model: Model, plot: Model): CFrame
	local ground = plot:FindFirstChild("Ground") :: BasePart
	local top = ground.Position.Y + ground.Size.Y / 2
	local box, size = model:GetBoundingBox()
	local half = size / 2
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { plot:FindFirstChild("Buildings") :: Instance, plot:FindFirstChild("Resources") :: Instance, curbside(plot) }
	local first
	for _, offset in {
		-- The front is -Z. The door is on the -X side of it, so try the other side first.
		Vector3.new(half.X - 1.5, 0, -half.Z - 2.2), Vector3.new(-half.X + 0.5, 0, -half.Z - 2.2),
		Vector3.new(half.X + 2.8, 0, -half.Z + 1), Vector3.new(-half.X - 2.8, 0, -half.Z + 1),
		Vector3.new(half.X + 2.8, 0, half.Z - 1), Vector3.new(-half.X - 2.8, 0, half.Z - 1),
		Vector3.new(half.X - 1.5, 0, half.Z + 2.2), Vector3.new(-half.X + 1.5, 0, half.Z + 2.2),
	} do
		local point = box:PointToWorldSpace(offset)
		local spot = CFrame.new(point.X, top, point.Z) * box.Rotation
		first = first or spot
		local onPlot = ground.CFrame:PointToObjectSpace(spot.Position)
		if math.abs(onPlot.X) > ground.Size.X / 2 - 2 or math.abs(onPlot.Z) > ground.Size.Z / 2 - 2 then
			continue
		end
		local free = true
		for _, hit in workspace:GetPartBoundsInBox(spot * CFrame.new(0, 3, 0), Vector3.new(4.2, 5, 2), params) do
			if hit.CanCollide and not hit:IsDescendantOf(model) then
				free = false
				break
			end
		end
		if free then
			return spot
		end
	end
	return first
end

-- Copies the home's rent onto the spot, where the owner's menu reads the timer from,
-- and puts the mailbox flag up when there's something inside.
local function showRent(home)
	local spot = home.anchor
	spot:SetAttribute("Mail", home.mail)
	spot:SetAttribute("Payments", home.payments)
	spot:SetAttribute("NextRent", home.nextRent) -- nil while the mailbox is full or nobody lives here
	if home.state == "taken" then
		home.prompt.ActionText = if home.mail > 0 then "Collect $" .. home.mail else "No rent yet"
	end
	local up = home.mail > 0
	if home.flag and home.flagUp ~= up then
		home.flagUp = up
		-- Down means folded back against the mailbox, turning on the bottom of its stick.
		local hinge = home.flagRest * CFrame.new(0, -home.flag.Size.Y / 2 + 0.1, 0)
		local target = if up then home.flagRest else hinge * CFrame.Angles(math.rad(82), 0, 0) * hinge:ToObjectSpace(home.flagRest)
		TweenService:Create(home.flag, TweenInfo.new(0.35, Enum.EasingStyle.Back), { CFrame = target }):Play()
	end
end

local HOLD_TIME = 0.5 -- seconds to hold E to open a mailbox; anything shorter is a tap
local PROMPTS = {
	vacant = { "Vacant", "Choose a tenant" },
	taken = { "Mailbox", "No rent yet" },
	closed = { "No sign", "Put up the Vacant sign" },
}

-- Swaps in the right prop and prompt for the home's state.
local function dress(home)
	if home.prop then
		home.prop:Destroy()
		home.prop, home.flag, home.flagUp = nil, nil, nil
	end
	local folder = curbside(home.plot)
	local names = PROPS[home.entry.home]
	local template = names and names[home.state] and templates:FindFirstChild(names[home.state])
	if template then
		local prop = template:Clone()
		prop.WorldPivot = CFrame.identity -- the template stands on the origin
		prop:PivotTo(home.spot)
		for _, part in prop:GetDescendants() do
			if part:IsA("BasePart") then
				part.CanCollide = false
				part.CanTouch = false
				if part:GetAttribute("Kind") == "Flag" then
					home.flag, home.flagRest = part, part.CFrame
				end
			end
		end
		-- One plain post to bump into, instead of every board.
		local post = Instance.new("Part")
		post.Name = "PostCollider"
		post.Anchored, post.CanTouch, post.CastShadow = true, false, false
		post.Transparency = 1
		post.Size = Vector3.new(1, 5, 1)
		post.CFrame = home.spot * CFrame.new(0, 2.5, 0)
		post.CollisionGroup = CollisionGroups.SITE_BLOCKERS
		post.Parent = prop
		prop.Parent = folder
		home.prop = prop
	end
	local text = PROMPTS[home.state]
	home.prompt.ObjectText = if home.state == "taken" then home.tenant.name .. "'s mailbox (hold to open)" else text[1]
	home.prompt.HoldDuration = if home.state == "taken" then HOLD_TIME else 0
	home.prompt.ActionText = text[2]
	home.model:SetAttribute("Tenancy", home.state)
	showRent(home)
end

------------------------------------------------------------------------------------------
-- What the menus show
------------------------------------------------------------------------------------------

-- Fills empty spots whose wait is over.
local function refreshOffers(home)
	local now = workspace:GetServerTimeNow()
	local taken = {}
	for _, offer in home.offers do
		if offer.name then
			taken[offer.name] = true
		end
	end
	if home.tenant then
		taken[home.tenant.name] = true
	end
	for i = 1, TenantCatalog.OFFERS do
		local offer = home.offers[i]
		if not offer or (offer.readyAt and now >= offer.readyAt) then
			local fresh = TenantCatalog.roll(home.entry.home, home.entry.level, taken, rng)
			if fresh then
				taken[fresh.name] = true
				home.offers[i] = fresh
			end
		end
	end
end

local function empty(home, slot: number)
	home.offers[slot] = { readyAt = workspace:GetServerTimeNow() + TenantCatalog.REFILL_TIME }
end

local function view(home)
	if home.state == "vacant" then
		refreshOffers(home)
	end
	return {
		state = home.state,
		building = home.entry.name,
		offers = if home.state == "vacant" then home.offers else nil,
		tenant = home.tenant,
		earned = home.earned,
		spot = home.spot.Position,
		anchor = home.anchor, -- its attributes keep the timer up to date
	}
end

------------------------------------------------------------------------------------------
-- Moving in and out
------------------------------------------------------------------------------------------

-- Empties the mailbox into the player's cash. Returns how much was in it.
local function collect(home): number
	local amount = home.mail
	local stats = home.player:FindFirstChild("leaderstats")
	local cash = stats and stats:FindFirstChild("Cash")
	if amount <= 0 or not cash then
		return 0
	end
	cash.Value += amount
	home.mail, home.payments = 0, 0
	if home.tenant and not home.nextRent then
		home.nextRent = workspace:GetServerTimeNow() + TenantCatalog.RENT_TIME -- it was full
	end
	return amount
end

local function collectMessage(home): string?
	local amount = collect(home)
	showRent(home)
	return if amount > 0 then "Collected $" .. amount .. " rent" else nil
end

-- Tenants leave what they owe: anything still in the mailbox goes to the player.
local function moveOut(home, state: string)
	collect(home)
	if home.npc then
		home.npc.leave()
		home.npc = nil
	end
	home.tenant, home.nextRent = nil, nil
	home.state = state
	dress(home)
end

local function moveIn(home, slot: number)
	home.tenant = home.offers[slot]
	home.earned, home.mail, home.payments = 0, 0, 0
	home.nextRent = workspace:GetServerTimeNow() + TenantCatalog.RENT_TIME
	home.state = "taken"
	empty(home, slot)
	dress(home)
	home.npc = TenantNPC.new(home.tenant, home)
end

local actions = {
	look = function() end,
	pick = function(home, slot)
		local offer = typeof(slot) == "number" and home.offers[slot]
		if home.state == "vacant" and offer and offer.name then
			moveIn(home, slot)
			return offer.name .. " moved in!"
		end
		return "They're not available anymore"
	end,
	refuse = function(home, slot)
		local offer = typeof(slot) == "number" and home.offers[slot]
		if home.state == "vacant" and offer and offer.name then
			empty(home, slot)
		end
		return nil
	end,
	signDown = function(home)
		if home.state == "vacant" then
			home.state = "closed"
			dress(home)
			return "Sign taken down"
		end
		return nil
	end,
	signUp = function(home)
		if home.state == "closed" then
			home.state = "vacant"
			dress(home)
			return "Vacant sign is up"
		end
		return nil
	end,
	collect = function(home)
		return if home.state == "taken" then collectMessage(home) else nil
	end,
	leave = function(home)
		if home.state == "taken" then
			local name = home.tenant.name
			moveOut(home, "vacant")
			return name .. " moved out"
		end
		return nil
	end,
}

local function nearby(player: Player, home): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root ~= nil and (root.Position - home.spot.Position).Magnitude <= REACH
end

-- Returns what the menu should show now, plus a message. nil means close the menu.
action.OnServerInvoke = function(player: Player, model: any, what: any, slot: any)
	local home = typeof(model) == "Instance" and homes[model]
	local run = typeof(what) == "string" and actions[what]
	if not home or not run or home.player ~= player or not nearby(player, home) then
		return nil
	end
	if what ~= "look" then
		local now = os.clock()
		if now < (lastAction[player] or 0) then
			return view(home)
		end
		lastAction[player] = now + 0.15
	end
	local message = run(home, slot)
	return view(home), message
end

------------------------------------------------------------------------------------------
-- Finished buildings
------------------------------------------------------------------------------------------

local function setUp(model: Model, plot: Model)
	local entry = BuildingCatalog.byId[model:GetAttribute("BuildingId")]
	local player = Players:GetPlayerByUserId(plot:GetAttribute("OwnerUserId"))
	if homes[model] or not entry or not entry.home or not player then
		return
	end
	task.wait(SETTLE_TIME)
	if not model.Parent or homes[model] or (model:GetAttribute("Demolished") or 0) > 0 then
		return
	end
	local spot = findSpot(model, plot)
	local anchor = Instance.new("Part")
	anchor.Name = "TenantSpot"
	anchor.Anchored, anchor.CanCollide, anchor.CanTouch, anchor.CanQuery = true, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.CFrame = spot * CFrame.new(0, 3, 0)
	anchor:SetAttribute("OwnerUserId", player.UserId)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TenantPrompt"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = anchor
	anchor.Parent = curbside(plot)

	local home = {
		model = model, plot = plot, player = player, entry = entry,
		spot = spot, anchor = anchor, prompt = prompt, offers = {}, state = "vacant",
		earned = 0, mail = 0, payments = 0,
	}
	homes[model] = home
	dress(home)

	prompt.Triggered:Connect(function(who)
		if who ~= player then
			return
		end
		home.held = true
		if home.state == "closed" then
			menu:FireClient(player, "message", actions.signUp(home))
		else
			menu:FireClient(player, "open", model, view(home))
		end
	end)
	-- Letting go of E before the hold is done is a tap: collect the rent.
	prompt.PromptButtonHoldBegan:Connect(function(who)
		if who == player then
			home.held = false
		end
	end)
	prompt.PromptButtonHoldEnded:Connect(function(who)
		if who ~= player then
			return
		end
		task.wait(0.1) -- a finished hold also ends, just before Triggered says it was one
		if homes[model] ~= home or home.held or home.state ~= "taken" then
			return
		end
		home.held = true
		local message = collectMessage(home)
		if not message then
			local left = math.ceil(math.max(home.nextRent - workspace:GetServerTimeNow(), 0))
			message = "Next rent in " .. left .. (if left == 1 then " second" else " seconds")
		end
		menu:FireClient(player, "message", message)
	end)
	local function close()
		if homes[model] ~= home then
			return
		end
		homes[model] = nil
		collect(home)
		if home.npc then
			home.npc.leave()
		end
		if home.prop then
			home.prop:Destroy()
		end
		anchor:Destroy()
		if player.Parent then
			menu:FireClient(player, "close", model)
		end
	end
	-- Nobody lives in a building that's being torn down.
	model:GetAttributeChangedSignal("Demolished"):Connect(function()
		if homes[model] == home and (model:GetAttribute("Demolished") or 0) > 0 then
			local tenant = home.tenant
			close()
			if tenant then
				menu:FireClient(player, "message", tenant.name .. " moved out!")
			end
		end
	end)
	model.Destroying:Connect(close)
end

local function watchPlot(plot: Instance)
	local buildings = plot:WaitForChild("Buildings")
	local function watch(model: Instance)
		if not model:IsA("Model") then
			return
		end
		if model:GetAttribute("Finished") then
			task.spawn(setUp, model, plot)
		else
			model:GetAttributeChangedSignal("Finished"):Once(function()
				setUp(model, plot :: Model)
			end)
		end
	end
	buildings.ChildAdded:Connect(watch)
	for _, model in buildings:GetChildren() do
		watch(model)
	end
end
plots.ChildAdded:Connect(watchPlot)
for _, plot in plots:GetChildren() do
	task.spawn(watchPlot, plot)
end

Players.PlayerRemoving:Connect(function(player)
	lastAction[player] = nil
	for _, home in homes do
		if home.player == player and home.npc then
			home.npc.remove() -- their buildings are cleared by PlotSetup
			home.npc = nil
		end
	end
end)

TenantNPC.template() -- ready before the first menu opens

------------------------------------------------------------------------------------------
-- Rent, once a minute into each mailbox
------------------------------------------------------------------------------------------

while true do
	task.wait(0.25)
	local now = workspace:GetServerTimeNow()
	local perMinute: { [Player]: number } = {}
	for _, home in homes do
		if not home.tenant then
			continue
		end
		if home.nextRent and now >= home.nextRent then
			home.mail += home.tenant.rent
			home.earned += home.tenant.rent
			home.payments += 1
			-- Counted from when it was due, so the minutes never drift.
			home.nextRent = if home.payments < TenantCatalog.MAILBOX_HOLDS then home.nextRent + TenantCatalog.RENT_TIME else nil
			home.anchor:SetAttribute("Earned", home.earned)
			showRent(home)
		end
		perMinute[home.player] = (perMinute[home.player] or 0) + home.tenant.rent * 60 / TenantCatalog.RENT_TIME
	end
	for _, player in Players:GetPlayers() do
		local stats = player:FindFirstChild("leaderstats")
		local income = stats and stats:FindFirstChild("Income")
		if income then
			income.Value = perMinute[player] or 0
		end
	end
end
