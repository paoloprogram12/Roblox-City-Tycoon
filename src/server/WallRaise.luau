-- Building walls the way real framers do: nail the frame together flat on the floor, push it
-- upright, then nail it down. One wall at a time. Used by HouseBuild.
--
-- A site is a Model tagged "WallSite" with its walls inside. Each wall has these attributes:
--   State    "Nail" -> "Raise" -> "Brace" -> "Done"
--   Angle    0 lying down, 90 standing (see WallShape). Everyone's screen moves the boards itself
--            (client/WallWork), because that's a lot smoother than sending every board from here.
--   Hinge, Length, Hits (how often the bottom has been hit), Goal
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Reach = require(ReplicatedStorage.Shared.Reach)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local WallShape = require(ReplicatedStorage.Shared.WallShape)

-- How it feels. These are the numbers to play with.
local BOARD_WORK = 3 -- hits per board with the first tool
local BRACE_WORK = 4 -- hits to nail a standing wall to the floor
local PUSH_SPEED = 48 -- degrees a second once the weight is off
local HEAVY = 0.7 -- how much slower it is at the bottom (0 = the same all the way, 1 = won't move)
local TEAMWORK = 0.8 -- two people are almost twice as fast (1 = exactly twice)
local TIPS_AT = 80 -- from here it falls into place by itself
local DROP, DROP_MAX = 30, 45 -- how it sinks back when you let go
local SWING_COOLDOWN = 0.4

local GHOST = Color3.fromRGB(80, 170, 230)

local WallRaise = {}

type Wall = { model: Model, plan: any, length: number, site: any, boards: { [BasePart]: any }, left: number, angle: number, speed: number, hits: number }

local remotes = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
remotes.Name = "Remotes"
remotes.Parent = ReplicatedStorage
local work = Instance.new("RemoteEvent")
work.Name = "WallWork" -- to the server: "hit", wall, board / "push", wall / "release". Back: a message
work.Parent = remotes
local Blast = require(script.Parent.Blast)
local fx = Instance.new("RemoteEvent")
fx.Name = "WallFX"
fx.Parent = remotes

local walls: { [Model]: Wall } = {}
local sites: { [Model]: any } = {}
local pushing: { [Player]: Wall } = {}
local lastSwing: { [Player]: number } = {}

local function body(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and humanoid.Health > 0 then
		return root :: BasePart, humanoid
	end
	return nil, nil
end

local function release(player: Player)
	if pushing[player] then
		pushing[player] = nil
		player:SetAttribute("Pushing", nil)
	end
end

local function setState(wall: Wall, state: string)
	wall.model:SetAttribute("State", state)
end

-- Puts every board where the wall's angle says, and makes it solid or not.
local function pose(wall: Wall, solid: boolean)
	local hinge = wall.model:GetAttribute("Hinge") * WallShape.turn(wall.angle)
	for part, board in wall.boards do
		part.CFrame = hinge * (if board.work < board.goal then board.loose else board.offset)
		part.CanCollide = solid and not part:GetAttribute("Missing") and not part:GetAttribute("Waiting")
	end
end

local function build(site, plan)
	local model = Instance.new("Model")
	model.Name = plan.name
	local wall: Wall = { model = model, plan = plan, length = plan.length, site = site, boards = {}, left = 0, angle = 0, speed = 0, hits = 0 }
	local hinge = site.place * plan.hinge
	local random = Random.new()
	for _, item in plan.boards do
		local part = item.part
		local goal = if item.ready or item.with then 0 else BOARD_WORK
		local offset = hinge:ToObjectSpace(item.at)
		-- Loose boards lie a little crooked and stick up.
		local crooked = CFrame.Angles(0, 0, math.rad(random:NextNumber(2, 4) * (if random:NextNumber() < 0.5 then -1 else 1)))
		local loose = CFrame.new(offset.Position + Vector3.new(random:NextNumber(-0.2, 0.2), 0, -0.15)) * crooked * offset.Rotation
		wall.boards[part] = { offset = offset, loose = loose, work = 0, goal = goal, item = item }
		part:SetAttribute("Offset", if goal > 0 then loose else offset)
		part:SetAttribute("Bottom", if item.bottom then true else nil)
		part.CastShadow, part.CanQuery = true, true
		part.Color, part.Transparency = item.color, 0
		if goal > 0 then
			-- Only an outline until someone brings the board.
			part.Color, part.Transparency, part.CastShadow = GHOST, 0.6, false
			part:SetAttribute("Missing", true)
			wall.left += 1
		elseif item.with then
			part.Transparency, part.CastShadow, part.CanQuery = 1, false, false
			part:SetAttribute("Waiting", true)
		end
		part.Parent = model
	end

	model:SetAttribute("Hinge", hinge)
	model:SetAttribute("Length", plan.length)
	model:SetAttribute("Angle", 0)
	model:SetAttribute("Hits", 0)
	model:SetAttribute("Goal", BRACE_WORK)
	setState(wall, "Nail")
	pose(wall, true)
	walls[model] = wall
	model.Destroying:Once(function()
		walls[model] = nil
		for player, held in pushing do
			if held == wall then
				release(player)
			end
		end
	end)
	model.Parent = site.model
	fx:FireAllClients("lay", model)
	return wall
end

-- Hands the boards back to whoever they came from.
local function giveBack(wall: Wall)
	for part in wall.boards do
		for _, name in { "Offset", "Bottom", "Missing", "Loose", "Waiting" } do
			part:SetAttribute(name, nil)
		end
	end
	walls[wall.model] = nil
	wall.site.done(wall.plan)
end

local function nextWall(site)
	site.number += 1
	while site.plans[site.number] and site.plans[site.number].built do
		site.number += 1
	end
	local plan = site.plans[site.number]
	site.model:SetAttribute("Wall", math.min(site.number, #site.plans))
	if plan then
		build(site, plan)
	else
		site.model:SetAttribute("Finished", true)
		fx:FireAllClients("finish", site.model)
	end
end

-- `place` is the middle of the floor. Each plan is { name, length, hinge, boards }, in the order they
-- go up; one that's `built` is skipped. A board is a part that's already in its final place:
--   part, at, color
--   ready    lies there from the start (the long boards at the top and bottom)
--   bottom   gets nailed to the floor once the wall stands
--   with     comes along with this other part, instead of being brought on its own
-- `done(plan)` is called for every wall that's up. Destroy the model to take the site away.
function WallRaise.new(parent: Instance, place: CFrame, plans: { any }, owner: Player?, done: (plan: any) -> ()): Model
	local model = Instance.new("Model")
	model.Name = "WallSite"
	model:SetAttribute("Walls", #plans)
	model:SetAttribute("Center", place.Position)
	model:SetAttribute("OwnerUserId", owner and owner.UserId)
	CollectionService:AddTag(model, WallShape.TAG)
	model.Parent = parent
	local site = { model = model, place = place, plans = plans, number = 0, owner = owner, done = done }
	sites[model] = site
	model.Destroying:Once(function()
		sites[model] = nil
	end)
	nextWall(site)
	return model
end

-- How many boards still have to be brought for the wall that's being nailed together.
function WallRaise.missing(model: Model): number
	local count = 0
	for _, wall in walls do
		if wall.site.model == model and wall.model:GetAttribute("State") == "Nail" then
			for part in wall.boards do
				count += if part:GetAttribute("Missing") then 1 else 0
			end
		end
	end
	return count
end

-- Lays a board down, loose. Returns false if this isn't an empty spot.
function WallRaise.lay(part: BasePart): boolean
	for _, wall in walls do
		if wall.boards[part] and part:GetAttribute("Missing") then
			part:SetAttribute("Missing", nil)
			part:SetAttribute("Loose", true)
			part.Color, part.Transparency, part.CanCollide = wall.boards[part].item.color:Lerp(Color3.new(1, 1, 1), 0.4), 0, true
			part.CastShadow = true
			for other, board in wall.boards do
				if board.item.with == part then
					other:SetAttribute("Waiting", nil)
					other.Transparency, other.CanCollide, other.CanQuery, other.CastShadow = 0, true, true, true
				end
			end
			return true
		end
	end
	return false
end

-- Puts up all the walls that are left. For testing.
function WallRaise.complete(model: Model)
	local site = sites[model]
	while site and not model:GetAttribute("Finished") do
		for _, wall in walls do
			if wall.site == site and wall.model:GetAttribute("State") ~= "Done" then
				setState(wall, "Done")
				giveBack(wall)
				break
			end
		end
		nextWall(site)
	end
end

----------------------------------------------------------------------------------------------------
-- Hammering
----------------------------------------------------------------------------------------------------

-- One hit on a board, by a player or a hired builder (their body).
local function land(wall: Wall, part: BasePart, entry, who: Instance)
	local state = wall.model:GetAttribute("State")
	if state == "Nail" then
		local struck = { part }
		for other, info in if entry.count > 1 then wall.boards else {} do
			if other ~= part and #struck < entry.count and info.work < info.goal and not other:GetAttribute("Missing") then
				table.insert(struck, other)
			end
		end
		if entry.count > 1 then
			Blast.ring(part.Position, 8 + entry.count, entry)
		end
		for _, each in struck do
			local info = wall.boards[each]
			info.work = math.min(info.goal, info.work + entry.power)
			local done = info.work >= info.goal
			local offset = info.loose:Lerp(info.offset, info.work / info.goal)
			each:SetAttribute("Offset", offset)
			each.CFrame = wall.model:GetAttribute("Hinge") * WallShape.turn(0) * offset
			if done then
				each:SetAttribute("Loose", nil)
				each.Color = info.item.color
				wall.left -= 1
				if wall.left == 0 then
					setState(wall, "Raise")
				end
			end
			fx:FireAllClients("nail", wall.model, each, who, done)
		end
	else
		wall.hits = math.min(BRACE_WORK, wall.hits + entry.power)
		wall.model:SetAttribute("Hits", wall.hits)
		local done = wall.hits >= BRACE_WORK
		fx:FireAllClients("nail", wall.model, part, who, done)
		if done then
			setState(wall, "Done")
			-- Everyone's screen gets a moment to stand it up straight.
			task.delay(0.5, function()
				if wall.model.Parent then
					giveBack(wall)
					if wall.site.model.Parent then
						nextWall(wall.site)
					end
				end
			end)
		end
	end
end

local function hit(player: Player, wall: Wall, part: any)
	local root = body(player)
	local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
	local entry = tool and ToolCatalog.byId[tool:GetAttribute("ToolId")]
	if not root or not entry or entry.side ~= "Build" then
		return
	end
	local now = os.clock()
	if now < (lastSwing[player] or 0) then
		return
	end
	local state = wall.model:GetAttribute("State")
	local board = if typeof(part) == "Instance" then wall.boards[part] else nil
	if not board or part:GetAttribute("Missing") or (state == "Nail" and board.work >= board.goal) or (state ~= "Nail" and state ~= "Brace") then
		return
	end
	local ok, why = Reach.check(root, part, WallShape.NAIL)
	if not ok then
		work:FireClient(player, why)
		return
	end
	lastSwing[player] = now + ToolCatalog.cooldown(entry, SWING_COOLDOWN)

	land(wall, part, entry, player)
end

-- What only needs hammering, for hired builders (see Construction.loose).
function WallRaise.loose(model: Model): { any }
	local list = {}
	for _, wall in walls do
		local state = wall.model:GetAttribute("State")
		if wall.site.model ~= model or (state ~= "Nail" and state ~= "Brace") then
			continue
		end
		for part, board in wall.boards do
			local function needed(): boolean
				if walls[wall.model] ~= wall or wall.model:GetAttribute("State") ~= state then
					return false
				end
				return state == "Brace" or (board.work < board.goal and not part:GetAttribute("Missing"))
			end
			if (state == "Nail" or part:GetAttribute("Bottom")) and needed() then
				table.insert(list, {
					parts = { part }, needed = needed,
					hit = function(entry, who)
						land(wall, part, entry, who)
					end,
				})
			end
		end
	end
	return list
end

----------------------------------------------------------------------------------------------------
-- Pushing
----------------------------------------------------------------------------------------------------

local function canPush(player: Player, wall: Wall, slack: number): boolean
	local root = body(player)
	if not root or wall.model:GetAttribute("State") ~= "Raise" then
		return false
	end
	local hinge = wall.model:GetAttribute("Hinge") :: CFrame
	return WallShape.canPush(hinge:PointToObjectSpace(root.Position), wall.length, wall.angle, slack)
end

local function push(player: Player, wall: Wall)
	if not canPush(player, wall, 6) then
		work:FireClient(player, "Stand at the far end of the wall")
		return
	end
	pushing[player] = wall
	player:SetAttribute("Pushing", true)
end

local function step(wall: Wall, deltaTime: number)
	-- A better tool or a stronger player can set "PushPower" later on.
	local power = 0
	for player, held in pushing do
		if held == wall then
			power += player:GetAttribute("PushPower") or 1
		end
	end
	if wall.angle == 0 and power == 0 then
		return
	end
	if wall.angle == 0 then
		pose(wall, false) -- so it can't shove anyone around
	end
	local weight = math.cos(math.rad(wall.angle)) -- it gets lighter as it goes up
	if wall.angle >= TIPS_AT then
		wall.speed = math.max(wall.speed, 0) + 160 * deltaTime
	elseif power > 0 then
		local speed = PUSH_SPEED * power ^ TEAMWORK * (1 - HEAVY * weight)
		wall.speed += (speed - wall.speed) * math.min(deltaTime * 6, 1)
	else
		wall.speed = math.max(wall.speed - DROP * weight * deltaTime, -DROP_MAX)
	end
	wall.angle = math.clamp(wall.angle + wall.speed * deltaTime, 0, 90)

	if wall.angle >= 90 then
		for player, held in pushing do
			if held == wall then
				release(player)
			end
		end
		wall.model:SetAttribute("Angle", 90)
		pose(wall, true)
		setState(wall, "Brace")
		fx:FireAllClients("up", wall.model)
	elseif wall.angle <= 0 then
		wall.model:SetAttribute("Angle", 0)
		pose(wall, true)
		if wall.speed < -8 then
			fx:FireAllClients("drop", wall.model)
		end
		wall.speed = 0
	end
end

local sinceSent = 0
RunService.Heartbeat:Connect(function(deltaTime)
	for player, wall in pushing do
		if not canPush(player, wall, 9) then
			release(player)
		end
	end
	sinceSent += deltaTime
	local send = sinceSent >= 1 / 20
	if send then
		sinceSent = 0
	end
	for model, wall in walls do
		if model:GetAttribute("State") == "Raise" then
			step(wall, math.min(deltaTime, 0.1))
			if send and model:GetAttribute("Angle") ~= wall.angle then
				model:SetAttribute("Angle", wall.angle)
			end
		end
	end
end)

work.OnServerEvent:Connect(function(player: Player, action: any, model: any, part: any)
	if action == "release" then
		release(player)
		return
	end
	local wall = if typeof(model) == "Instance" then walls[model] else nil
	if not wall or (wall.site.owner and wall.site.owner ~= player) then
		return
	end
	if action == "hit" then
		hit(player, wall, part)
	elseif action == "push" then
		push(player, wall)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	release(player)
	lastSwing[player] = nil
end)

return WallRaise
