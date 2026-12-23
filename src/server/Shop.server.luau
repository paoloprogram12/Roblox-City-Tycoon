-- The vendor behind your shop's counter. He turns up when the shop is finished and runs off when
-- you start tearing it down. Press E at the counter to open the shop.
-- The menu, his greetings and turning to face you are in client/ShopUI; the tabs are in
-- shared/ShopCatalog.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local BuildingCatalog = require(ReplicatedStorage.Shared.BuildingCatalog)
local TenantNPC = require(script.Parent.TenantNPC)

local plots = workspace:WaitForChild("Plots")

local SETTLE_TIME = 1.8 -- wait for the construction props to pop away first
local BEHIND_COUNTER = CFrame.new(0, 3, 0.2) -- his middle, from the middle of the stand; the front is -Z
local COUNTER = CFrame.new(0, 3.5, -2.6)
local RUN_SPEED = 20
local TURN_TIME, RUN_TIME = 0.2, 2
local FADE_TIME = 0.5

local shops: { [Model]: boolean } = {}

-- Turns round and dashes out the open back. He's moved directly (still anchored), so
-- falling boards can't trip him.
local function runAway(body: Model, stand: CFrame)
	CollectionService:RemoveTag(body, "Vendor") -- stop turning to face people
	local humanoid = body:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = body:FindFirstChild("HumanoidRootPart") :: BasePart
	local animator = humanoid:FindFirstChildOfClass("Animator") :: Animator
	local walk = animator:LoadAnimation(body:FindFirstChild("Walk") :: Animation)
	walk.Priority, walk.Looped = Enum.AnimationPriority.Movement, true
	walk:Play(0.1, 1, RUN_SPEED / 14)
	local around = stand * CFrame.Angles(0, math.pi, 0) -- facing out the back
	local landing = around * CFrame.new(0, 3, -3)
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

local function open(model: Model, plot: Instance)
	local entry = BuildingCatalog.byId[model:GetAttribute("BuildingId")]
	if shops[model] or not entry or not entry.shop then
		return
	end
	shops[model] = true
	task.wait(SETTLE_TIME)
	local body = TenantNPC.template("Vendor"):Clone()
	if not model.Parent or (model:GetAttribute("Demolished") or 0) > 0 then
		shops[model] = nil
		body:Destroy()
		return
	end
	local stand = model:GetPivot()
	local folder = Instance.new("Folder")
	folder.Name = "Shop"

	body.Name = "Vendor"
	local humanoid = body:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayName = "Vendor"
	local root = body:FindFirstChild("HumanoidRootPart") :: BasePart
	root.Anchored = true
	-- An NPC's pivot is its head, so work out where that goes from where the body goes.
	body:PivotTo(stand * BEHIND_COUNTER * root.CFrame:ToObjectSpace(body:GetPivot()))
	body.Parent = folder

	local spot = Instance.new("Part")
	spot.Name = "ShopSpot"
	spot.Anchored, spot.CanCollide, spot.CanTouch, spot.CanQuery = true, false, false, false
	spot.Transparency = 1
	spot.Size = Vector3.one
	spot.CFrame = stand * COUNTER
	spot:SetAttribute("OwnerUserId", plot:GetAttribute("OwnerUserId"))
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ShopPrompt"
	prompt.ObjectText, prompt.ActionText = "Vendor", "Shop"
	prompt.KeyboardKeyCode, prompt.GamepadKeyCode = Enum.KeyCode.E, Enum.KeyCode.ButtonX
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = spot
	spot.Parent = folder
	folder.Parent = plot
	CollectionService:AddTag(body, "Vendor")
	CollectionService:AddTag(spot, "ShopSpot")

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
			runAway(body, stand)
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
