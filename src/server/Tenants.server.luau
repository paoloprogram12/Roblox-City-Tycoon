-- Tenants: NPCs who live in finished buildings and pay rent. An empty building earns nothing.
--
--   vacant  a Vacant sign stands out front. Press E for three NPCs who'd live there.
--   taken   one moved in: a mailbox replaces the sign and rent comes in every second.
--           Press E on it to see them or ask them to leave.
--   closed  the player took the sign down. Press E at the same spot to put it back.
--
-- The menus are in client/TenantUI, the NPC itself in TenantNPC, and who pays what in
-- shared/TenantCatalog. The client only asks; everything is decided here.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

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
-- Client to server: "look", "pick", "refuse", "signDown", "signUp", "leave".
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

local PROMPTS = {
	vacant = { "Vacant", "Choose a tenant" },
	taken = { "Mailbox", "See your tenant" },
	closed = { "No sign", "Put up the Vacant sign" },
}

-- Swaps in the right prop and prompt for the home's state.
local function dress(home)
	if home.prop then
		home.prop:Destroy()
		home.prop = nil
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
	home.prompt.ObjectText = if home.state == "taken" then home.tenant.name .. "'s mailbox" else text[1]
	home.prompt.ActionText = text[2]
	home.model:SetAttribute("Tenancy", home.state)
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
	}
end

------------------------------------------------------------------------------------------
-- Moving in and out
------------------------------------------------------------------------------------------

local function moveOut(home, state: string)
	if home.npc then
		home.npc.leave()
		home.npc = nil
	end
	home.tenant = nil
	home.state = state
	dress(home)
end

local function moveIn(home, slot: number)
	home.tenant = home.offers[slot]
	home.earned = 0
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
		spot = spot, prompt = prompt, offers = {}, state = "vacant", earned = 0,
	}
	homes[model] = home
	dress(home)

	prompt.Triggered:Connect(function(who)
		if who ~= player then
			return
		end
		if home.state == "closed" then
			menu:FireClient(player, "message", actions.signUp(home))
		else
			menu:FireClient(player, "open", model, view(home))
		end
	end)
	local function close()
		if homes[model] ~= home then
			return
		end
		homes[model] = nil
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
-- Rent, once a second
------------------------------------------------------------------------------------------

while true do
	task.wait(1)
	local total: { [Player]: number } = {}
	for _, home in homes do
		if home.tenant then
			home.earned += home.tenant.rent
			total[home.player] = (total[home.player] or 0) + home.tenant.rent
		end
	end
	for _, player in Players:GetPlayers() do
		local stats = player:FindFirstChild("leaderstats")
		local cash, income = stats and stats:FindFirstChild("Cash"), stats and stats:FindFirstChild("Income")
		if cash and income then
			local rent = total[player] or 0
			income.Value = rent
			if rent > 0 then
				cash.Value += rent
			end
		end
	end
end
