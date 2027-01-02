-- The tenant you see walking about. What each one wears is in shared/NPCLooks.
-- Each one lives on its own: it strolls round its home, goes inside, stops for a while, or goes
-- for a walk on its owner's plot. CHANCES says how often it picks each.
-- Couples and families are several people, each going their own way (see `people` in TenantCatalog).
local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local HiringCatalog = require(ReplicatedStorage.Shared.HiringCatalog)
local NPCLooks = require(ReplicatedStorage.Shared.NPCLooks)
local TenantCatalog = require(ReplicatedStorage.Shared.TenantCatalog)
local CollisionGroups = require(script.Parent.CollisionGroups)
local HouseDoor = require(script.Parent.HouseDoor)
local WorkerGear = require(script.Parent.WorkerGear)

local TenantNPC = {}

local WALK_SPEED = 7
local CHANCES = { home = 0.3, inside = 0.2, stop = 0.2, plot = 0.3 } -- adds up to 1
local STOP_TIME = { 4, 10 } -- seconds
local HOME_RANGE = { 3, 11 } -- studs from the walls
local PLOT_RANGE = 90 -- how far from home a walk goes
local EDGE = 5 -- stay this far inside the plot
local FADE_TIME = 0.6

local rng = Random.new()

local YELLOW, BLUE, GREEN = Color3.fromRGB(245, 205, 48), Color3.fromRGB(13, 105, 172), Color3.fromRGB(75, 151, 75)

-- Every NPC is dressed once, then copied: here for tenants and the shop's vendor, and on the client
-- for the menu pictures.
local folder = Instance.new("Folder")
folder.Name = "NPCs"
folder.Parent = ReplicatedStorage

local function dress(look): Model
	local wearing = Instance.new("HumanoidDescription")
	local skin = look and look.skin
	wearing.HeadColor, wearing.LeftArmColor, wearing.RightArmColor = skin or YELLOW, skin or YELLOW, skin or YELLOW
	wearing.TorsoColor = skin or BLUE
	wearing.LeftLegColor, wearing.RightLegColor = skin or GREEN, skin or GREEN
	local uniform = look and look.uniform
	if uniform then
		wearing.TorsoColor, wearing.LeftArmColor, wearing.RightArmColor = uniform.top, uniform.top, uniform.top
		wearing.LeftLegColor, wearing.RightLegColor = uniform.legs, uniform.legs
	end
	for what, id in look or {} do
		if what == "shirt" then
			wearing.Shirt = id
		elseif what == "pants" then
			wearing.Pants = id
		elseif what ~= "skin" and what ~= "face" and what ~= "size" and what ~= "uniform" and what ~= "gear" then
			(wearing :: any)[what .. "Accessory"] = string.format("%d", id)
		end
	end
	local body = Players:CreateHumanoidModelFromDescriptionAsync(wearing, Enum.HumanoidRigType.R6)
	local picture = look and NPCLooks.FACES[look.face]
	local head = body:FindFirstChild("Head")
	local face = head and head:FindFirstChildOfClass("Decal")
	if picture and face then
		face.Texture = "rbxassetid://" .. picture
	end
	return body
end

local function make(key: string, look): Model
	local ok, body = pcall(dress, look)
	if not ok then
		warn(`Couldn't dress {key}, using a noob: {body}`)
		body = dress(nil)
	end
	body.Name = key
	-- Keep the walk and idle animations; the script itself only runs for players.
	local animate = body:FindFirstChild("Animate")
	if animate then
		for name, source in { Walk = "walk", Idle = "idle" } do
			local value = animate:FindFirstChild(source)
			local animation = value and value:FindFirstChildOfClass("Animation")
			if animation then
				local copy = Instance.new("Animation")
				copy.Name, copy.AnimationId = name, animation.AnimationId
				copy.Parent = body
			end
		end
		animate:Destroy()
	end
	local humanoid = body:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.WalkSpeed = WALK_SPEED
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.NameDisplayDistance = 45
	humanoid.BreakJointsOnDeath = false
	humanoid.UseJumpPower, humanoid.JumpHeight = false, 2.5 -- a hop, low enough for doorways
	for _, part in body:GetDescendants() do
		if part:IsA("BasePart") then
			part.CollisionGroup = CollisionGroups.TENANTS
			if part.Parent and part.Parent:IsA("Accessory") then
				part.CanCollide, part.CanTouch, part.CanQuery = false, false, false -- just for show
			end
		end
	end
	if look and look.gear then
		WorkerGear[look.gear](body)
	end
	if look and look.size then
		body:ScaleTo(look.size)
	end
	return body
end

-- The dressed model to copy. kind is "Vendor", or a tenant's kind with their name.
local making: { [string]: boolean } = {}
function TenantNPC.template(kind: string, name: string?): Model
	local key = NPCLooks.key(kind, name)
	while making[key] do
		task.wait() -- someone else asked first
	end
	local ready = folder:FindFirstChild(key)
	if not ready then
		making[key] = true
		local looks = NPCLooks[kind]
		local ok, body = pcall(make, key, if name then looks and looks[name] else looks)
		making[key] = nil
		if not ok then
			error(body)
		end
		body.Parent = folder
		ready = body
	end
	return ready :: Model
end

-- Dresses everyone ahead of time, so nobody has to wait for clothes to load.
function TenantNPC.prepare()
	task.spawn(TenantNPC.template, "Vendor")
	task.spawn(TenantNPC.template, "HiringManager")
	task.spawn(TenantNPC.template, "PaintSeller")
	for id, job in HiringCatalog.JOBS do
		task.spawn(function()
			for _, name in job.names do
				TenantNPC.template(id, name)
			end
		end)
	end
	for _, kind in TenantCatalog.kinds do
		task.spawn(function()
			for _, name in kind.names do
				for _, person in TenantCatalog.peopleOf(kind.id, name) do
					TenantNPC.template(kind.id, person)
				end
			end
		end)
	end
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Where each person in a household stands indoors, so they aren't all in one place.
local INDOORS = { Vector3.new(-2.5, 0, 1), Vector3.new(2.5, 0, 1), Vector3.new(-2.5, 0, 4), Vector3.new(2.5, 0, 4) }

-- One person. `index` is which of the household's `count` people this is.
local function newPerson(kind: string, name: string, home, index: number, count: number)
	local ground = home.plot.Ground :: BasePart
	local top = ground.Position.Y + ground.Size.Y / 2
	local boxCFrame, boxSize = home.model:GetBoundingBox()
	local half = boxSize / 2

	local body = TenantNPC.template(kind, name):Clone()
	body.Name = name
	local humanoid = body:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = body:FindFirstChild("HumanoidRootPart") :: BasePart
	humanoid.DisplayName = name
	-- Steps out beside the mailbox. A household lines up.
	local place = (index - (count + 1) / 2) * 2.8
	body:PivotTo(CFrame.new(flat((home.spot * CFrame.new(place, 0, -3)).Position) + Vector3.new(0, top + 3, 0)) * home.spot.Rotation)
	local tenants = home.plot:FindFirstChild("Tenants")
	if not tenants then
		tenants = Instance.new("Folder")
		tenants.Name = "Tenants"
		tenants.Parent = home.plot
	end
	body.Parent = tenants
	root:SetNetworkOwner(nil)

	local animator = humanoid:FindFirstChildOfClass("Animator") :: Animator
	local walk = animator:LoadAnimation(body:FindFirstChild("Walk") :: Animation)
	local idle = animator:LoadAnimation(body:FindFirstChild("Idle") :: Animation)
	walk.Priority, idle.Priority = Enum.AnimationPriority.Movement, Enum.AnimationPriority.Idle
	walk.Looped, idle.Looped = true, true
	idle:Play()
	humanoid.Running:Connect(function(speed)
		if speed > 0.6 then
			if not walk.IsPlaying then
				walk:Play(0.15)
			end
			walk:AdjustSpeed(speed / 14)
		else
			walk:Stop(0.2)
		end
	end)

	local npc = { body = body }
	local living = true

	-- The way in, if this building has a door: a point outside it and one inside.
	local outside: Vector3?, inside: Vector3? = nil, nil
	for _, part in home.model:GetDescendants() do
		if part:GetAttribute("Kind") == "Header" or part:GetAttribute("Kind") == "DoorFrame" then
			local door = boxCFrame:PointToObjectSpace(part.Position)
			outside = boxCFrame:PointToWorldSpace(Vector3.new(door.X, -half.Y, -half.Z - 3))
			inside = boxCFrame:PointToWorldSpace(Vector3.new(door.X, -half.Y, door.Z + 4.5))
			break
		end
	end

	-- Straight there, hopping up steps. For the doorway, which paths can't get through.
	local function straightTo(point: Vector3): boolean
		local giveUp = os.clock() + flat(point - root.Position).Magnitude / WALK_SPEED + 3
		local last, stuckAt = root.Position, os.clock()
		while flat(point - root.Position).Magnitude > 1 do
			if not living or not body.Parent or os.clock() > giveUp then
				return false
			end
			humanoid:MoveTo(point)
			if flat(root.Position - last).Magnitude > 0.5 then
				last, stuckAt = root.Position, os.clock()
			elseif os.clock() - stuckAt > 0.3 then
				humanoid.Jump = true
				stuckAt = os.clock()
			end
			task.wait(0.1)
		end
		return true
	end

	-- The way from one point to another, or nil. Paths don't notice a house's thin walls and cut
	-- through it; those don't count.
	local function route(from: Vector3, to: Vector3): { PathWaypoint }?
		local path = PathfindingService:CreatePath({ AgentRadius = 1.6, AgentHeight = 5, AgentCanJump = true })
		local ok = pcall(path.ComputeAsync, path, from, to)
		if not ok or path.Status ~= Enum.PathStatus.Success then
			return nil
		end
		local waypoints = path:GetWaypoints()
		for _, waypoint in waypoints do
			local at = boxCFrame:PointToObjectSpace(waypoint.Position)
			if math.abs(at.X) < half.X - 2.5 and math.abs(at.Z) < half.Z - 2.5 then
				return nil
			end
		end
		return waypoints
	end

	-- The same, past the corners on one side of the home.
	local function around(from: Vector3, to: Vector3): { PathWaypoint }?
		local start, finish = boxCFrame:PointToObjectSpace(from), boxCFrame:PointToObjectSpace(to)
		local near = if start.X + finish.X >= 0 then 1 else -1 -- the shorter side first
		for _, side in { near, -near } do
			local stops = { from }
			for _, z in if start.Z > finish.Z then { 1, -1 } else { -1, 1 } do
				local out = if z < 0 then 7 else 3 -- wide of the mailbox out front
				local corner = boxCFrame:PointToWorldSpace(Vector3.new(side * (half.X + 3), 0, z * (half.Z + out)))
				table.insert(stops, Vector3.new(corner.X, top, corner.Z))
			end
			table.insert(stops, to)
			local all = {}
			for i = 2, #stops do
				local leg = route(stops[i - 1], stops[i])
				if not leg then
					break
				end
				table.move(leg, 1, #leg, #all + 1, all)
				if i == #stops then
					return all
				end
			end
		end
		return nil
	end

	-- Walks there along a path round trees and buildings. False if it can't, or gives up.
	local function goTo(point: Vector3): boolean
		local waypoints = route(root.Position, point) or around(root.Position, point)
		if not waypoints then
			return false
		end
		for i, waypoint in waypoints do
			if i == 1 then
				continue
			end
			if waypoint.Action == Enum.PathWaypointAction.Jump then
				humanoid.Jump = true
			end
			local distance = flat(waypoint.Position - root.Position).Magnitude
			local giveUp = os.clock() + distance / WALK_SPEED + 1.5
			humanoid:MoveTo(waypoint.Position)
			while flat(waypoint.Position - root.Position).Magnitude > 1.2 do
				if not living or not body.Parent then
					return false
				end
				if os.clock() > giveUp then
					humanoid:MoveTo(root.Position) -- something's in the way
					return false
				end
				task.wait(0.1)
			end
		end
		return true
	end

	local function onPlot(point: Vector3): Vector3?
		local spot = ground.CFrame:PointToObjectSpace(point)
		if math.abs(spot.X) > ground.Size.X / 2 - EDGE or math.abs(spot.Z) > ground.Size.Z / 2 - EDGE then
			return nil
		end
		return Vector3.new(point.X, top, point.Z)
	end

	-- A point a few studs from one of the four walls.
	local function nearHome(): Vector3?
		local out = rng:NextNumber(HOME_RANGE[1], HOME_RANGE[2])
		local along, side = rng:NextNumber(-1, 1), if rng:NextNumber() < 0.5 then 1 else -1
		local offset = if rng:NextNumber() < 0.5
			then Vector3.new(along * (half.X + out), 0, side * (half.Z + out))
			else Vector3.new(side * (half.X + out), 0, along * (half.Z + out))
		return onPlot(boxCFrame:PointToWorldSpace(offset))
	end

	local function onAWalk(): Vector3?
		local angle, distance = rng:NextNumber(0, 2 * math.pi), rng:NextNumber(20, PLOT_RANGE)
		return onPlot(boxCFrame.Position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * distance)
	end

	local function stop()
		body:SetAttribute("Doing", "stop")
		local wakeAt = os.clock() + rng:NextNumber(STOP_TIME[1], STOP_TIME[2])
		while living and os.clock() < wakeAt do
			task.wait(0.2)
		end
	end

	local function visit()
		if not outside or not inside then
			return stop()
		end
		body:SetAttribute("Doing", "inside")
		if not goTo(Vector3.new(outside.X, top, outside.Z)) then
			return
		end
		HouseDoor.hold(home.model)
		local entered = straightTo(inside)
		HouseDoor.release(home.model) -- shuts behind them
		if entered then
			if count > 1 then
				straightTo(inside + boxCFrame:VectorToWorldSpace(INDOORS[(index - 1) % #INDOORS + 1]))
			end
			stop()
			if count > 1 and living then
				straightTo(inside) -- back to the door
			end
		end
		if living and body.Parent then
			HouseDoor.hold(home.model)
			if not straightTo(outside) and living then
				body:PivotTo(CFrame.new(outside.X, top + 3, outside.Z)) -- never trapped in there
			end
			HouseDoor.release(home.model)
		end
	end

	local function stroll(doing: string, pick: () -> Vector3?)
		-- The first spot can be under a rock or walled in by trees, so try a few.
		for _ = 1, 6 do
			local point = pick()
			if point and living then
				body:SetAttribute("Doing", doing)
				if goTo(point) then
					return
				end
			end
			task.wait(0.1)
		end
		stop() -- nowhere to go right now
	end

	task.spawn(function()
		task.wait(1)
		while living and body.Parent do
			if root.Position.Y < top - 15 then
				body:PivotTo(home.spot * CFrame.new(0, 3, -3)) -- fell off the world
			end
			local roll = rng:NextNumber()
			if roll < CHANCES.home then
				stroll("home", nearHome)
			elseif roll < CHANCES.home + CHANCES.plot then
				stroll("plot", onAWalk)
			elseif roll < CHANCES.home + CHANCES.plot + CHANCES.inside then
				visit()
			else
				stop()
			end
			task.wait(rng:NextNumber(0.3, 1.5))
		end
	end)

	-- Walks off for a moment, then fades away.
	function npc.leave()
		if not living then
			return
		end
		living = false
		task.spawn(function()
			task.wait(0.15)
			if not body.Parent then
				return
			end
			local away = flat(root.Position - boxCFrame.Position)
			away = if away.Magnitude > 0.1 then away.Unit else Vector3.zAxis
			humanoid:MoveTo(root.Position + away * 14)
			task.wait(1.6)
			for _, thing in body:GetDescendants() do
				if (thing:IsA("BasePart") and thing.Name ~= "HumanoidRootPart") or thing:IsA("Decal") then
					TweenService:Create(thing, TweenInfo.new(FADE_TIME), { Transparency = 1 }):Play()
				end
			end
			task.wait(FADE_TIME)
			body:Destroy()
		end)
	end

	function npc.remove()
		living = false
		body:Destroy()
	end

	return npc
end

-- home: { model, plot, spot (CFrame at the sign or mailbox) }.
-- Returns everyone in the household, who come and go together.
function TenantNPC.new(tenant, home)
	local names = TenantCatalog.peopleOf(tenant.kind, tenant.name)
	local people = {}
	for i, name in names do
		people[i] = newPerson(tenant.kind, name, home, i, #names)
	end
	return {
		leave = function()
			for _, person in people do
				person.leave()
			end
		end,
		remove = function()
			for _, person in people do
				person.remove()
			end
		end,
	}
end

return TenantNPC
