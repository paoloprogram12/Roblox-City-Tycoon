-- The people behind a counter: the vendor in your shop and the manager in your hiring office. They
-- turn up when it's finished and run off when you start tearing it down. Press E at the counter to
-- open the menu.
-- The menu, his greetings and turning to face you are in client/ShopUI; the tabs are in
-- shared/ShopCatalog. The hiring office's menu is client/HiringUI, and the workers are server/Workers.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local BuildingCatalog = require(ReplicatedStorage.Shared.BuildingCatalog)
local CollisionGroups = require(script.Parent.CollisionGroups)
local TenantNPC = require(script.Parent.TenantNPC)

local plots = workspace:WaitForChild("Plots")

local SETTLE_TIME = 1.8 -- wait for the construction props to pop away first
local RUN_SPEED = 20
local TURN_TIME, RUN_TIME = 0.2, 2
local FADE_TIME = 0.5

-- By what the building has in BuildingCatalog. Places are from the middle of the building, on the
-- ground; the front is -Z.
--   behind   the middle of the person      counter   where you press E
-- Both have a way out right behind them, to run away through.
local COUNTERS = {
	shop = { npc = "Vendor", name = "Vendor", action = "Shop", prompt = "ShopPrompt", spot = "ShopSpot", folder = "Shop", behind = CFrame.new(0, 3, 0.2), counter = CFrame.new(0, 3.5, -2.6) },
	hiring = { npc = "HiringManager", name = "Hiring manager", action = "Hire workers", prompt = "HiringPrompt", spot = "HiringSpot", folder = "Hiring", behind = CFrame.new(3.3, 3.4, 2.9), counter = CFrame.new(3.3, 3.5, 0) },
}

local shops: { [Model]: boolean } = {}

-- Turns round and dashes out the open back. He's moved directly (still anchored), so
-- falling boards can't trip him.
local function runAway(body: Model, behind: CFrame)
	CollectionService:RemoveTag(body, "Vendor") -- stop turning to face people
	local humanoid = body:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = body:FindFirstChild("HumanoidRootPart") :: BasePart
	local animator = humanoid:FindFirstChildOfClass("Animator") :: Animator
	local walk = animator:LoadAnimation(body:FindFirstChild("Walk") :: Animation)
	walk.Priority, walk.Looped = Enum.AnimationPriority.Movement, true
	walk:Play(0.1, 1, RUN_SPEED / 14)
	local landing = behind * CFrame.Angles(0, math.pi, 0) * CFrame.new(0, 0, -2.8) -- facing out the back
	TweenService:Create(root, TweenInfo.new(TURN_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = landing }):Play()
	task.wait(TURN_TIME)
	TweenService:Create(root, TweenInfo.new(RUN_TIME, Enum.EasingStyle.Linear), { CFrame = landing * CFrame.new(0, 0, -RUN_SPEED * RUN_TIME) }):Play()
	task.wait(RUN_TIME - FADE_TIME)
	for _, thing in body:GetDescendants() do
		if (thing:IsA("BasePart") and thing.Name ~= "HumanoidRootPart") or thing:IsA("Decal") then
			TweenService:Create(thing, TweenInfo.new(FADE_TIME), { Transparency = 1 }):Play()
		end
	end
	task.wait(FADE_TIME)
	body:Destroy()
end

-- The signs hanging on the walls fall off as soon as it's hit.
local function dropSigns(model: Model)
	local decor = model:FindFirstChild("Decor")
	for _, part in if decor then decor:GetChildren() else {} do
		if part:GetAttribute("Hangs") then
			part.CollisionGroup = CollisionGroups.RUBBLE
			part.Anchored, part.CanCollide = false, true
			Debris:AddItem(part, 6)
		end
	end
end

local function open(model: Model, plot: Instance)
	local entry = BuildingCatalog.byId[model:GetAttribute("BuildingId")]
	local kind = entry and (if entry.shop then "shop" elseif entry.hiring then "hiring" else nil)
	if shops[model] or not kind then
		return
	end
	local counter = COUNTERS[kind]
	shops[model] = true
	task.wait(SETTLE_TIME)
	local body = TenantNPC.template(counter.npc):Clone()
	if not model.Parent or (model:GetAttribute("Demolished") or 0) > 0 then
		shops[model] = nil
		body:Destroy()
		dropSigns(model)
		return
	end
	-- The middle of the building, on the ground. (Not its pivot: Studio doesn't always sync that.)
	local box, size = model:GetBoundingBox()
	local stand = box * CFrame.new(0, -size.Y / 2, 0)
	local floor = model.Pieces:FindFirstChild("Floor")
	if floor then -- something sticks out at the front, so go by the floor
		local middle = Vector3.zero
		for _, part in floor:GetChildren() do
			middle += part.Position / #floor:GetChildren()
		end
		stand = CFrame.new(middle.X, stand.Y, middle.Z) * box.Rotation
	end
	local folder = Instance.new("Folder")
	folder.Name = counter.folder

	body.Name = counter.npc
	body:SetAttribute("Greets", kind)
	local humanoid = body:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayName = counter.name
	local root = body:FindFirstChild("HumanoidRootPart") :: BasePart
	root.Anchored = true
	-- An NPC's pivot is its head, so work out where that goes from where the body goes.
	body:PivotTo(stand * counter.behind * root.CFrame:ToObjectSpace(body:GetPivot()))
	body.Parent = folder

	local spot = Instance.new("Part")
	spot.Name = counter.spot
	spot.Anchored, spot.CanCollide, spot.CanTouch, spot.CanQuery = true, false, false, false
	spot.Transparency = 1
	spot.Size = Vector3.one
	spot.CFrame = stand * counter.counter
	spot:SetAttribute("OwnerUserId", plot:GetAttribute("OwnerUserId"))
	spot:SetAttribute("Office", stand) -- the middle of the building
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = counter.prompt
	prompt.ObjectText, prompt.ActionText = counter.name, counter.action
	prompt.KeyboardKeyCode, prompt.GamepadKeyCode = Enum.KeyCode.E, Enum.KeyCode.ButtonX
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = spot
	spot.Parent = folder
	folder.Parent = plot
	CollectionService:AddTag(body, "Vendor")
	CollectionService:AddTag(spot, counter.spot)

	local idle = (humanoid:FindFirstChildOfClass("Animator") :: Animator):LoadAnimation(body:FindFirstChild("Idle") :: Animation)
	idle.Priority, idle.Looped = Enum.AnimationPriority.Idle, true
	idle:Play()

	local closed = false
	local function close(run: boolean)
		if closed then
			return
		end
		closed = true
		shops[model] = nil
		spot:Destroy()
		if run then
			dropSigns(model)
			runAway(body, stand * counter.behind)
		end
		folder:Destroy()
	end
	model:GetAttributeChangedSignal("Demolished"):Connect(function()
		if (model:GetAttribute("Demolished") or 0) > 0 then
			close(true)
		end
	end)
	model.Destroying:Connect(function()
		close(false)
	end)
end

local function watchPlot(plot: Instance)
	local buildings = plot:WaitForChild("Buildings")
	local function watch(model: Instance)
		if not model:IsA("Model") then
			return
		end
		if model:GetAttribute("Finished") then
			task.spawn(open, model, plot)
		else
			model:GetAttributeChangedSignal("Finished"):Once(function()
				open(model, plot)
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
