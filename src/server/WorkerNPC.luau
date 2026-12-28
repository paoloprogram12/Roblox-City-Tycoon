-- A worker's body: walks where it's told, round trees and buildings. What it does is up to
-- server/Workers. If it really can't get somewhere it's put there, so a worker is never stuck.
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local PlotGrid = require(ReplicatedStorage.Shared.PlotGrid)
local CityState = require(script.Parent.CityState)
local TenantNPC = require(script.Parent.TenantNPC)

local WorkerNPC = {}

local TRIES = 3 -- ways it looks for before it's put there; the last one may go through a building
local CLOSE = 1.5
local FADE_TIME = 0.6
local HOLD = "rbxassetid://182393478" -- Roblox's own pose for holding a tool

-- The ground a building takes up, whether it's finished or not: its middle and its size.
function WorkerNPC.footprint(plot: Instance, model: Model): (CFrame, Vector3)
	local x, z = model:GetAttribute("CellX"), model:GetAttribute("CellZ")
	local wide, deep = model:GetAttribute("CellsWide"), model:GetAttribute("CellsDeep")
	return PlotGrid.center(plot:FindFirstChild("Ground") :: BasePart, x, z, wide, deep), Vector3.new(wide, 0, deep) * PlotGrid.CELL
end

-- Paths don't notice thin walls and cut right through a house. This marks every building on the plot
-- as somewhere workers don't walk.
function WorkerNPC.markBuildings(plot: Instance, folder: Instance)
	local buildings = plot:WaitForChild("Buildings")
	local function mark(model: Instance)
		if not model:IsA("Model") then
			return
		end
		task.wait() -- until it's in place
		local box, size = WorkerNPC.footprint(plot, model)
		local area = Instance.new("Part")
		area.Name = "BuildingArea"
		area.Anchored, area.CanCollide, area.CanTouch, area.CanQuery = true, false, false, false
		area.Transparency = 1
		-- Wider while it's being built, to stay clear of the posts with the tape.
		local function fit()
			local more = if model:GetAttribute("Finished") then -1.5 else 4
			area.Size = Vector3.new(size.X + more, 14, size.Z + more)
		end
		fit()
		model:GetAttributeChangedSignal("Finished"):Connect(fit)
		area.CFrame = box * CFrame.new(0, 7, 0)
		local modifier = Instance.new("PathfindingModifier")
		modifier.Label = "Building"
		modifier.Parent = area
		area.Parent = folder
		model.Destroying:Once(function()
			area:Destroy()
		end)
	end
	buildings.ChildAdded:Connect(mark)
	for _, model in buildings:GetChildren() do
		task.spawn(mark, model)
	end
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- `at` is the ground it starts on, facing the way it should stand.
function WorkerNPC.new(worker, title: string, at: CFrame, folder: Instance)
	local body = TenantNPC.template(worker.job, worker.name):Clone()
	body.Name = worker.name
	local humanoid = body:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = body:FindFirstChild("HumanoidRootPart") :: BasePart
	humanoid.DisplayName = worker.name .. ", " .. title
	humanoid.WalkSpeed = worker.speed
	local fromRoot = root.CFrame:ToObjectSpace(body:GetPivot()) -- an NPC's pivot is its head
	local function put(ground: CFrame)
		body:PivotTo(ground * CFrame.new(0, 3, 0) * fromRoot)
	end
	put(at)
	body.Parent = folder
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

	local npc = { body = body, alive = true }

	local function follow(point: Vector3, keepGoing: () -> boolean, anyWay: boolean): boolean
		local path = PathfindingService:CreatePath({
			AgentRadius = 1.6, AgentHeight = 5, AgentCanJump = true,
			Costs = if anyWay then nil else { Building = math.huge },
		})
		local ok = pcall(path.ComputeAsync, path, root.Position, point)
		if not ok or path.Status ~= Enum.PathStatus.Success then
			return false
		end
		for i, waypoint in path:GetWaypoints() do
			if i == 1 then
				continue
			end
			if waypoint.Action == Enum.PathWaypointAction.Jump then
				humanoid.Jump = true
			end
			local giveUp = os.clock() + flat(waypoint.Position - root.Position).Magnitude / worker.speed + 1.5
			humanoid:MoveTo(waypoint.Position)
			while flat(waypoint.Position - root.Position).Magnitude > CLOSE do
				if not npc.alive or not body.Parent or not keepGoing() or os.clock() > giveUp then
					humanoid:MoveTo(root.Position)
					return false
				end
				task.wait(0.05)
			end
		end
		return true
	end

	-- Straight from one point to the next, without looking for a way. False if something's in the way.
	function npc.walk(points: { Vector3 }, keepGoing: () -> boolean): boolean
		for _, point in points do
			local giveUp = os.clock() + flat(point - root.Position).Magnitude / worker.speed + 1
			while flat(point - root.Position).Magnitude > CLOSE do
				if not npc.alive or not body.Parent or not keepGoing() or os.clock() > giveUp then
					humanoid:MoveTo(root.Position)
					return false
				end
				humanoid:MoveTo(point)
				task.wait(0.05)
			end
		end
		return true
	end

	-- Goes there and faces the same way as `spot`. False if it was stopped on the way.
	function npc.goTo(spot: CFrame, keepGoing: () -> boolean): boolean
		for try = 1, TRIES do
			if follow(spot.Position, keepGoing, try == TRIES) then
				break
			end
			if not npc.alive or not body.Parent or not keepGoing() then
				return false
			end
		end
		if flat(spot.Position - root.Position).Magnitude > CLOSE + 1 or math.abs(root.Position.Y - spot.Position.Y) > 8 then
			put(spot)
		else
			humanoid:MoveTo(root.Position)
			root.CFrame = CFrame.new(root.Position) * spot.Rotation
		end
		return true
	end

	function npc.near(spot: CFrame): boolean
		return flat(spot.Position - root.Position).Magnitude < 4
	end

	-- Takes this tool out, or puts it away (nil).
	local pose, held
	function npc.hold(id: string?)
		if held == id then
			return
		end
		held = id
		local old = body:FindFirstChildOfClass("Tool")
		if old then
			old:Destroy()
		end
		if pose then
			pose:Stop(0.1)
			pose = nil
		end
		if id then
			humanoid:EquipTool((CityState.toolModel :: any)(id))
			local animation = Instance.new("Animation")
			animation.AnimationId = HOLD
			pose = animator:LoadAnimation(animation)
			pose.Priority, pose.Looped = Enum.AnimationPriority.Action, true
			pose:Play(0.1)
		end
	end

	-- Everyone's screen plays the swing (client/ToolSwing).
	function npc.swing(style: string?)
		local remote = ReplicatedStorage.Remotes:FindFirstChild("ToolSwing") :: RemoteEvent?
		if remote then
			remote:FireAllClients(body, style)
		end
	end

	function npc.face(point: Vector3)
		local toward = flat(point - root.Position)
		if toward.Magnitude > 0.3 then
			root.CFrame = CFrame.lookAt(root.Position, root.Position + toward)
		end
	end

	function npc.position(): Vector3
		return root.Position
	end

	-- Walks off for a moment, then fades away.
	function npc.leave()
		if not npc.alive then
			return
		end
		npc.alive = false
		task.spawn(function()
			humanoid:MoveTo(root.Position + root.CFrame.LookVector * 14)
			task.wait(1.4)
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
		npc.alive = false
		body:Destroy()
	end

	return npc
end

return WorkerNPC
