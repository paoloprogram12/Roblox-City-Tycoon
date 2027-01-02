-- Every player's city: gives them a plot when they join, puts their save back on it, saves it now
-- and then and when they leave.
--
-- What's in a save (all places are counted from the plot's own corner, so it fits any plot):
--   cash, materials   drops still lying on the ground count as picked up
--   tools             your level in each tool line (ToolCatalog)
--   workers           who you hired (HiringCatalog)
--   built             whether you've finished a shack before: the first one is quicker
--   field             the trees, rocks and ore that are left (ResourceField)
--   buildings         each with its place, and: b  how far it's built, if it isn't finished
--                                               d  which boards are missing, if you smashed some
--                                               t  the tenant, the mailbox and the sign
--                                               p  the paint on its walls, packed like the roads
--   roads             the painted squares, packed as a letter and how many in a row
-- Rent goes on while you're away, until the mailbox is full.
-- To save something new, add it to `pack` and `unpack`. Old saves won't have it, so allow for nil.
--
-- Developers get four pads on the sidewalk in front of their plot (see DEVELOPERS).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BuildingCatalog = require(ReplicatedStorage.Shared.BuildingCatalog)
local HiringCatalog = require(ReplicatedStorage.Shared.HiringCatalog)
local MapLayout = require(ReplicatedStorage.Shared.MapLayout)
local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
local RoadGrid = require(ReplicatedStorage.Shared.RoadGrid)
local TenantCatalog = require(ReplicatedStorage.Shared.TenantCatalog)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local Buildings = require(script.Parent.Buildings)
local CityState = require(script.Parent.CityState)
local Construction = require(script.Parent.Construction)
local Painting = require(script.Parent.Painting)
local PlayerSaves = require(script.Parent.PlayerSaves)
local ResourceField = require(script.Parent.ResourceField)
local StepPad = require(script.Parent.StepPad)

local VERSION = 1
local STARTING_CASH = 50
local SAVE_EVERY = 90 -- seconds
local CLOSE_TIME = 25 -- the longest a closing server waits for saves
-- Who gets the pads in the real game, besides the game's owner: user ids. In Studio everyone does.
local DEVELOPERS = {}
local SURE_TIME = 6 -- seconds to step on the reset pad again

local templates = ReplicatedStorage:WaitForChild("Buildings")
local plots = workspace:WaitForChild("Plots")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
-- A message for one player.
local notice = Instance.new("RemoteEvent")
notice.Name = "Notice"
notice.Parent = remotes

type Session = {
	player: Player, plot: Model,
	city: any, -- the last save that's complete, in case they leave while things are being put back
	locked: boolean, -- the save was read, so it's ours to write
	ready: boolean, -- everything is back on the plot, so it can be saved
	busy: boolean, -- being reset or reloaded
	strange: { any }, -- saved buildings this version doesn't know: kept for later
	pads: { Model },
	left: boolean,
}
local sessions: { [Player]: Session } = {}
local writing = 0 -- saves on their way

------------------------------------------------------------------------------------------
-- City -> save
------------------------------------------------------------------------------------------

local function values(player: Player): (IntValue, Folder)
	return player:WaitForChild("leaderstats"):WaitForChild("Cash") :: IntValue, player:WaitForChild("Materials") :: Folder
end

local function squeeze(cells: string): string
	local parts, i = {}, 1
	while i <= #cells do
		local letter = string.sub(cells, i, i)
		local last = i
		while string.sub(cells, last + 1, last + 1) == letter do
			last += 1
		end
		table.insert(parts, letter .. (last - i + 1))
		i = last + 1
	end
	return table.concat(parts)
end

local function unsqueeze(packed: string): string
	local parts = {}
	for letter, count in string.gmatch(packed, "([%.%a])(%d+)") do
		table.insert(parts, string.rep(letter, tonumber(count) :: number))
	end
	return table.concat(parts)
end

-- Never yields: the plot is cleared right after it when someone leaves.
local function pack(session: Session)
	local cash, materials = values(session.player)
	local plot = session.plot
	local city = {
		version = VERSION, cash = cash.Value, materials = {},
		tools = {}, built = session.player:GetAttribute("HasBuilt") or false,
		field = ResourceField.save(plot), buildings = table.clone(session.strange), roads = {},
	}
	for _, value in materials:GetChildren() do
		city.materials[value.Name] = (value :: IntValue).Value
	end
	city.workers = {}
	for i, worker in CityState.workers[session.player] or {} do
		city.workers[i] = table.clone(worker)
	end
	for _, line in ToolCatalog.lines do
		city.tools[line.id] = ToolCatalog.levelOf(session.player, line.id)
	end
	local drops = plot:FindFirstChild("Drops")
	for _, part in if drops then drops:GetChildren() else {} do
		local material = part:GetAttribute("Material")
		if city.materials[material] and not part:GetAttribute("Taken") then
			city.materials[material] += 1
		end
	end
	for _, model in plot.Buildings:GetChildren() do
		local id = model:GetAttribute("BuildingId")
		if not id then
			continue
		end
		local entry: any = { id = id, x = model:GetAttribute("CellX"), z = model:GetAttribute("CellZ"), r = model:GetAttribute("Rotation") }
		if model:GetAttribute("Finished") then
			entry.d = (CityState.damageOf :: any)(model)
			if entry.d == "gone" then
				continue -- it's coming down right now
			elseif not entry.d then
				entry.t = (CityState.tenancyOf :: any)(model)
			end
			local building = BuildingCatalog.byId[id]
			local template = building and templates:FindFirstChild(building.model)
			local paint = template and Painting.pack(model, template)
			entry.p = paint and squeeze(paint)
		else
			entry.b = Construction.progress(model)
		end
		table.insert(city.buildings, entry)
	end
	local roads = plot:FindFirstChild("Roads")
	for _, patch in if roads then roads:GetChildren() else {} do
		local cells = patch:GetAttribute("Cells")
		if cells and cells ~= RoadGrid.EMPTY then
			table.insert(city.roads, { n = patch.Name, c = squeeze(cells), h = patch:GetAttribute("Hits") })
		end
	end
	return city
end

------------------------------------------------------------------------------------------
-- Save -> city
------------------------------------------------------------------------------------------

-- The rent that came in while the player was away. Returns how much.
local function catchUp(tenancy, now: number): number
	local gained = 0
	while tenancy.tenant and tenancy.next and now >= tenancy.next do
		tenancy.mail += tenancy.tenant.rent
		tenancy.earned += tenancy.tenant.rent
		tenancy.payments += 1
		gained += tenancy.tenant.rent
		tenancy.next = if tenancy.payments < TenantCatalog.MAILBOX_HOLDS then tenancy.next + TenantCatalog.RENT_TIME else nil
	end
	return gained
end

local function putBack(session: Session, entry): boolean
	local building = BuildingCatalog.byId[entry.id]
	local template = building and templates:FindFirstChild(building.model)
	if not template then
		return false
	end
	local model = Buildings.make(session.plot, session.player, building, template, entry.x, entry.z, entry.r)
	local ok, problem = pcall(function()
		if entry.b then
			model.Parent = session.plot.Buildings
			Construction.start(session.player, session.plot, model, building, entry.x, entry.z, model:GetAttribute("CellsWide"), model:GetAttribute("CellsDeep"))
			Construction.resume(model, entry.b)
		else
			CityState.tenancy[model] = entry.t
			model:SetAttribute("Finished", true)
			if entry.p then
				Painting.unpack(model, template, unsqueeze(entry.p))
			end
			if entry.d then
				model:SetAttribute("Demolished", 0.01) -- nobody moves into a broken building
			end
			model.Parent = session.plot.Buildings
			if entry.d then
				(CityState.damage :: any)(model, session.player, entry.d)
			end
		end
	end)
	if not ok then
		warn(`Couldn't put back {entry.id}: {problem}`)
		CityState.tenancy[model] = nil
		model:Destroy()
	end
	return ok
end

-- `city` is nil for a new player.
local function unpack(session: Session, city: any)
	local player, plot = session.player, session.plot
	CityState.wait()
	while not templates:GetAttribute("Ready") do
		task.wait() -- Placement is still loading the meshes
	end
	local cash, materials = values(player)
	cash.Value = if city then city.cash else STARTING_CASH
	for _, value in materials:GetChildren() do
		(value :: IntValue).Value = if city then city.materials[value.Name] or 0 else 0
	end
	for _, line in ToolCatalog.lines do
		local level = city and city.tools and city.tools[line.id] or 1
		player:SetAttribute(ToolCatalog.attribute(line.id), math.clamp(level, 1, #line.entries))
	end
	local built = city ~= nil and city.built == true
	for _, entry in if city then city.buildings or {} else {} do
		built = built or (entry.id == "Shack" and not entry.b) -- saves from before this was kept
	end
	player:SetAttribute("HasBuilt", built)
	local workers = {}
	for _, worker in if city then city.workers or {} else {} do
		if HiringCatalog.tierById[worker.tier] and HiringCatalog.JOBS[worker.job] then
			table.insert(workers, table.clone(worker))
		end
	end
	CityState.workers[player] = workers
	session.strange = {}
	local rent, now = 0, workspace:GetServerTimeNow()
	for i, entry in if city then city.buildings or {} else {} do
		if entry.t then
			rent += catchUp(entry.t, now)
		end
		if not putBack(session, entry) then
			table.insert(session.strange, entry)
		end
		if i % 3 == 0 then
			task.wait()
		end
		if session.left then
			return
		end
	end
	if city and city.field then
		ResourceField.load(plot, city.field)
	else
		ResourceField.fill(plot)
	end
	if session.left then
		return
	end
	local roads = {}
	for _, patch in if city then city.roads or {} else {} do
		local parts = {}
		for letter, count in string.gmatch(patch.c, "([%.%a])(%d+)") do
			local known = letter == "." or pcall(RoadCatalog.read, letter)
			table.insert(parts, string.rep(if known then letter else ".", tonumber(count) :: number))
		end
		local cells = table.concat(parts)
		if #cells == #RoadGrid.EMPTY then
			table.insert(roads, { name = patch.n, cells = cells, hits = patch.h })
		end
	end
	if #roads > 0 then
		(CityState.loadRoads :: any)(plot, roads)
	end
	if rent > 0 then
		notice:FireClient(player, `Welcome back! ${rent} rent came in while you were away`)
	end
end

------------------------------------------------------------------------------------------
-- Coming and going
------------------------------------------------------------------------------------------

local function clear(plot: Model)
	plot.Buildings:ClearAllChildren()
	local roads = plot:FindFirstChild("Roads")
	if roads then
		roads:ClearAllChildren()
	end
	ResourceField.clear(plot)
end

local function write(session: Session, city: any, done: boolean): boolean
	writing += 1
	local ok = PlayerSaves.save(session.player.UserId, city, done)
	writing -= 1
	return ok
end

-- Takes the city off the plot and builds up another one, without leaving.
local function rebuild(session: Session, city: any)
	session.ready = false
	session.city = city
	session.plot:SetAttribute("Loading", true)
	clear(session.plot)
	task.wait(0.3) -- the old tenants still empty their mailboxes into your cash
	unpack(session, city)
	if session.left then
		return
	end
	session.plot:SetAttribute("Loading", nil)
	session.ready = true
end

local function reset(session: Session)
	if session.busy or not session.ready then
		return
	end
	session.busy = true
	rebuild(session, nil)
	if not session.left then
		local ok = write(session, pack(session), false)
		notice:FireClient(session.player, if ok then "Save reset! You're starting fresh" else "Reset, but it couldn't be saved")
	end
	session.busy = false
end

-- What leaving and coming back does, to test saving.
local function reload(session: Session)
	if session.busy or not session.ready then
		return
	end
	session.busy = true
	local ok = write(session, pack(session), false)
	local read, city = false, nil
	if ok then
		read, city = PlayerSaves.load(session.player)
	end
	if read and not session.left then
		rebuild(session, city)
		notice:FireClient(session.player, "Saved and loaded")
	else
		notice:FireClient(session.player, "Couldn't save")
	end
	session.busy = false
end

local function isDeveloper(player: Player): boolean
	return RunService:IsStudio()
		or (game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId)
		or table.find(DEVELOPERS, player.UserId) ~= nil
end

local function addPads(session: Session)
	local spot = MapLayout.plots[session.plot:GetAttribute("Number")].cframe
	local function pad(name: string, x: number, label: string, color: string, onStep: () -> ())
		local above = spot * Vector3.new(x, 12, -MapLayout.PLOT / 2 - 2.5)
		local hit = workspace:Raycast(above, Vector3.new(0, -30, 0))
		local made = StepPad.new(name, if hit then hit.Position else above - Vector3.yAxis * 12, label, color, function(player)
			if player == session.player then
				onStep()
			end
		end)
		table.insert(session.pads, made)
		return made:FindFirstChildWhichIsA("TextLabel", true) :: TextLabel
	end
	local sureUntil = 0
	local label: TextLabel
	label = pad("ResetSave", 14, "DEV: RESET SAVE", "D8412F", function()
		if os.clock() < sureUntil then
			sureUntil = 0
			label.Text = "DEV: RESET SAVE"
			reset(session)
			return
		end
		local mine = os.clock() + SURE_TIME
		sureUntil = mine
		label.Text = "STEP AGAIN TO ERASE EVERYTHING"
		task.delay(SURE_TIME, function()
			if sureUntil == mine then
				label.Text = "DEV: RESET SAVE"
			end
		end)
	end)
	pad("ReloadSave", 24, "DEV: SAVE + RELOAD", "3FA7E0", function()
		reload(session)
	end)
	-- To try every tool: each step gives you the next level of everything, and after the last it starts over.
	pad("NextTools", 34, "DEV: ALL TOOLS +1 LEVEL", "F7C531", function()
		local player = session.player
		local level = ToolCatalog.levelOf(player, "Build") % #ToolCatalog.lineById.Build.entries + 1
		for _, line in ToolCatalog.lines do
			player:SetAttribute(ToolCatalog.attribute(line.id), math.min(level, #line.entries))
		end
		notice:FireClient(player, `All tools: level {level}`)
	end)
	pad("MoreCash", 44, "DEV: +$10,000", "5DBB2F", function()
		values(session.player).Value += 10000
	end)
end

local taken: { [Model]: boolean } = {}

local function freePlot(): Model?
	-- In order, so players spread out round the city.
	for number in MapLayout.plots do
		local plot = plots:WaitForChild("Plot" .. number) :: Model
		if not taken[plot] then
			return plot
		end
	end
	return nil
end

local function join(player: Player)
	if sessions[player] then
		return
	end
	local plot = freePlot()
	if not plot then
		notice:FireClient(player, "Every plot is taken, so nothing you do here is saved")
		return
	end
	taken[plot] = true
	local session: Session = { player = player, plot = plot, city = nil, locked = false, ready = false, busy = false, strange = {}, pads = {}, left = false }
	sessions[player] = session
	plot:SetAttribute("Loading", true)
	local ok, city = PlayerSaves.load(player)
	session.city, session.locked = city, ok
	if session.left then
		if ok then
			write(session, city, true)
		end
		return
	end
	if not ok or (city and city.version > VERSION) then
		-- Playing on would mean losing whatever they do, or losing the save.
		sessions[player] = nil
		taken[plot] = nil
		player:Kick("Your city couldn't be loaded. Nothing is lost! Please join again in a minute.")
		return
	end
	plot:SetAttribute("OwnerUserId", player.UserId)
	unpack(session, city)
	if session.left then
		return
	end
	plot:SetAttribute("Loading", nil)
	session.ready = true
	if isDeveloper(player) then
		addPads(session)
	end
end

local function leave(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	session.left = true
	-- If it was still loading, what was read goes back unchanged.
	local city = session.city
	if session.ready then
		local ok, packed = pcall(pack, session)
		if ok then
			city = packed
		else
			warn(`Couldn't pack the city of {player.Name}: {packed}`)
		end
	end
	for _, pad in session.pads do
		pad:Destroy()
	end
	CityState.workers[player] = nil
	clear(session.plot)
	session.plot:SetAttribute("OwnerUserId", 0)
	session.plot:SetAttribute("Loading", nil)
	taken[session.plot] = nil
	if session.locked then
		write(session, city, true)
	end
end

Players.PlayerAdded:Connect(join)
for _, player in Players:GetPlayers() do
	task.spawn(join, player)
end
Players.PlayerRemoving:Connect(leave)

game:BindToClose(function()
	for player in table.clone(sessions) do
		task.spawn(leave, player)
	end
	local giveUp = os.clock() + CLOSE_TIME
	repeat
		task.wait()
	until writing == 0 or os.clock() > giveUp
end)

while true do
	task.wait(SAVE_EVERY)
	for player, session in table.clone(sessions) do
		if session.ready and not session.busy and not session.left then
			local ok, city = pcall(pack, session)
			if ok then
				session.city = city
				write(session, city, false)
			else
				warn(`Couldn't pack the city of {player.Name}: {city}`)
			end
			task.wait(1)
		end
	end
end
