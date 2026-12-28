-- Chopping trees and mining stone and ore, and the materials they drop.
--
--   1. The client swings an axe or pickaxe and, at the moment of impact, sends
--      Remotes.Harvest(model). The server checks it's your plot, the right tool, and that
--      you're close enough and facing it (Reach.HARVEST), then counts the hit.
--   2. Fallen trunks separate into real log pickups. Rocks and ore burst into drops.
--   3. Walk up to a dropped item and press E to pick it up: it's added to Materials.
--
-- Clients are told about hits/breaks through Remotes.HarvestFX, and broken things are kept
-- (no longer solid or hittable) for a moment before they're removed: a removal can reach a
-- client before the message does, and the client needs the model to copy for its animation.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPack = game:GetService("StarterPack")

local ResourceCatalog = require(ReplicatedStorage.Shared.ResourceCatalog)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local Reach = require(ReplicatedStorage.Shared.Reach)
local CityState = require(script.Parent.CityState)
local CollisionGroups = require(script.Parent.CollisionGroups)

local Blast = require(script.Parent.Blast)
local TreeFall = require(script.Parent.TreeFall)

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local harvest = Instance.new("RemoteEvent")
harvest.Name = "Harvest"
harvest.Parent = remotes
local fx = Instance.new("RemoteEvent")
fx.Name = "HarvestFX"
fx.Parent = remotes

local plotsFolder = workspace:WaitForChild("Plots")

local AREA, AREA_EACH = 16, 1.6 -- how far a level 8+ tool reaches: studs, and more for each thing it can hit
local SWING_COOLDOWN = 0.3 -- seconds between hits that count (the swing itself is ~0.42s)
local DROP_LIMIT = 60 -- per player; past this the oldest drop is picked up automatically
local SETTLE_TIME = 8 -- drops stop simulating physics after this long
local PICKUP_RANGE = 14
local REMOVE_DELAY = 1 -- how long a broken resource / picked-up drop lingers for clients to copy

-- Takes something out of play now and removes it a moment later (see REMOVE_DELAY).
local function retire(instance: Instance)
	-- Everything inside too: a drop's prompt has to go, or it keeps answering the E key.
	local parts = instance:GetDescendants()
	table.insert(parts, instance)
	for _, part in parts do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		elseif part:IsA("ProximityPrompt") then
			part.Enabled = false
		end
	end
	task.delay(REMOVE_DELAY, function()
		instance:Destroy()
	end)
end

local lastHit: { [Player]: number } = {}
local dropsOf: { [Player]: { BasePart } } = {}

------------------------------------------------------------------------------------------
-- Attach any extra parts on multipart tools. The axe and pickaxe each use a single mesh.
------------------------------------------------------------------------------------------

local function weldTool(tool: Instance)
	if not tool:IsA("Tool") or tool:GetAttribute("Welded") then
		return
	end
	local handle = tool:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") then
		return
	end
	for _, part in tool:GetDescendants() do
		if part:IsA("BasePart") and part ~= handle then
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = handle, part
			weld.Parent = part
			part.Anchored = false
			part.Massless = true
		end
	end
	tool:SetAttribute("Welded", true)
end

for _, tool in StarterPack:GetChildren() do
	weldTool(tool)
end
-- In case a player got their tools before this script ran.
local function watchBackpack(player: Player)
	local function onBackpack(backpack: Instance)
		if backpack:IsA("Backpack") then
			for _, tool in backpack:GetChildren() do
				weldTool(tool)
			end
			backpack.ChildAdded:Connect(weldTool)
		end
	end
	for _, child in player:GetChildren() do
		onBackpack(child)
	end
	player.ChildAdded:Connect(onBackpack)
end

------------------------------------------------------------------------------------------
-- Drops
------------------------------------------------------------------------------------------

local function credit(player: Player, material: string, amount: number)
	local materials = player:FindFirstChild("Materials")
	local value = materials and materials:FindFirstChild(material)
	if value then
		value.Value += amount
	end
end

local function removeFromList(player: Player, part: BasePart)
	local list = dropsOf[player]
	if list then
		local index = table.find(list, part)
		if index then
			table.remove(list, index)
		end
	end
end

-- `by` is whoever it flies to, if that's not the player: the body of a hired worker.
local function pickUp(player: Player, part: BasePart, by: Model?)
	if part:GetAttribute("Taken") or not part.Parent then
		return
	end
	part:SetAttribute("Taken", true)
	removeFromList(player, part)
	local material = part:GetAttribute("Material") :: string
	credit(player, material, 1)
	fx:FireAllClients("pickup", part, by or player, material) -- clients fly a copy to the player
	retire(part)
end

-- Register an existing part without moving it or replacing its orientation.
local function drop(owner: Player, plot: Model, kindName: string, part: BasePart, velocity: Vector3, spin: Vector3)
	local kind = ResourceCatalog.kinds[kindName]
	part.Anchored = false
	part.CanQuery, part.CanCollide, part.CanTouch = true,true,false
	if kindName == "Tree" then
		part.PivotOffset = CFrame.identity
		part.CollisionGroup = CollisionGroups.LOGS
		part.CustomPhysicalProperties = PhysicalProperties.new(.65,.85,.08)
	else
		part.CollisionGroup = CollisionGroups.DROPS
	end
	part.Name = kind.material .. "Drop"
	part:SetAttribute("Material", kind.material)
	part:SetAttribute("OwnerUserId", owner.UserId)

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Pick up"
	prompt.ObjectText = kind.material
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	prompt.Triggered:Connect(function(player)
		if player.UserId ~= owner.UserId then
			return
		end
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and (root.Position - part.Position).Magnitude <= PICKUP_RANGE then
			pickUp(player, part)
		end
	end)

	local folder = plot:FindFirstChild("Drops") or plot
	part.Parent = folder
	part.AssemblyLinearVelocity = velocity
	part.AssemblyAngularVelocity = spin
	part:SetNetworkOwner(nil)

	-- Once it has landed, stop simulating it (lots of loose items add up).
	task.delay(SETTLE_TIME, function()
		if part.Parent then
			if part.Position.Y < -50 then
				pickUp(owner, part) -- fell off the world: give it to them anyway
			else
				part.Anchored = true
			end
		end
	end)

	local list = dropsOf[owner] or {}
	dropsOf[owner] = list
	table.insert(list, part)
	if #list > DROP_LIMIT then
		pickUp(owner, list[1])
	end
end

-- Detach the actual meshes. Only the ore host stays for the client debris effect.
local function releaseMinerals(player: Player, plot: Model, target: Model, kindName: string)
	local base = target:GetPivot().Position
	local stone = kindName == "Rock"
	local attribute = if stone then "StonePart" else "OrePart"
	local material = ResourceCatalog.kinds[kindName].material
	for _, part in target:GetChildren() do
		if part:IsA("BasePart") then
			part.CanCollide = false
		end
	end
	for _, part in target:GetChildren() do
		if part:IsA("BasePart") and part:GetAttribute(attribute) == material then
			local offset = (part.Position - base) * Vector3.new(1, 0, 1)
			local out = if offset.Magnitude > .05 then offset.Unit else Vector3.zAxis
			if stone then
				-- Keep the original pickup scale and clear adjacent fracture faces before physics starts.
				local size = part.Size
				part.Size = size * (1.6 / math.max(size.X, size.Y, size.Z))
			end
			local velocity = out * 5 + Vector3.yAxis * 9
			drop(player, plot, kindName, part, velocity, Vector3.yAxis:Cross(out) * 3)
		end
	end
end

------------------------------------------------------------------------------------------
-- Hitting things
------------------------------------------------------------------------------------------

-- The plot a resource model belongs to, if it's a real resource.
local function plotOf(model: Instance): Model?
	local folder = model.Parent
	if folder and folder.Name == "Resources" and folder.Parent and folder.Parent.Parent == plotsFolder then
		return folder.Parent :: Model
	end
	return nil
end

-- The solid parts (trunk, rock), which is what you have to be next to.
local function solidParts(model: Model): { BasePart }
	local list = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.CanCollide then
			table.insert(list, part)
		end
	end
	if #list == 0 then
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				table.insert(list, part)
			end
		end
	end
	return list
end

-- One hit on a tree, rock or ore. `worker` is the body of who does it, if it's not the player.
local function strike(player: Player, plot: Model, target: Model, power: number, from: Vector3, worker: Model?)
	if target:GetAttribute("Broken") then
		return
	end
	local by = worker or player
	local kindName = target:GetAttribute("Kind")
	local kind = ResourceCatalog.kinds[kindName]
	local maxHealth = target:GetAttribute("MaxHealth") or kind.health
	local health = (target:GetAttribute("Health") or kind.health) - power
	if health > 0.001 then
		target:SetAttribute("Health", health)
		fx:FireAllClients("hit", target, by, health, maxHealth)
		return
	end

	-- Mark it broken before releasing its parts so a second swing cannot double the yield.
	target:SetAttribute("Health", 0)
	target:SetAttribute("Broken", true)
	if kindName == "Tree" then
		TreeFall.start(target,plot,player,from,fx,function(part,velocity,spin)
			drop(player,plot,kindName,part,velocity,spin)
		end,by)
		return
	end
	local box = target:GetBoundingBox()
	releaseMinerals(player, plot, target, kindName)
	fx:FireAllClients("break", target, by, box.Position)
	retire(target)
end

CityState.harvest = {
	strike = function(owner: Player, plot: Model, target: Model, power: number, body: Model)
		strike(owner, plot, target, power, body:GetPivot().Position, body)
	end,
	pickUp = pickUp,
}

harvest.OnServerEvent:Connect(function(player: Player, target: any)
	if typeof(target) ~= "Instance" or not target:IsA("Model") or target:GetAttribute("Broken") then
		return
	end
	local plot = plotOf(target)
	if not plot then
		return
	end
	if plot:GetAttribute("OwnerUserId") ~= player.UserId then
		harvest:FireClient(player, "That's not your plot")
		return
	end
	local kindName = target:GetAttribute("Kind")
	local kind = ResourceCatalog.kinds[kindName]
	if not kind then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return
	end
	local tool = character:FindFirstChildOfClass("Tool")
	local entry = tool and ToolCatalog.byId[tool:GetAttribute("ToolId")]
	if not entry or not entry.gathers or not entry.gathers[kindName] then
		harvest:FireClient(player, "Equip your " .. kind.tool)
		return
	end
	local now = os.clock()
	if now < (lastHit[player] or 0) then
		return
	end
	lastHit[player] = now + ToolCatalog.cooldown(entry, SWING_COOLDOWN)
	local ok, why = Reach.check(root, solidParts(target), Reach.HARVEST)
	if not ok then
		harvest:FireClient(player, why)
		return
	end

	task.spawn(strike, player, plot, target, entry.power, root.Position) -- a falling tree takes a while
	if entry.count <= 1 then
		return
	end
	-- From level 8 the closest others are hit too, one right after the other.
	local at = target:GetPivot().Position
	local reach = AREA + entry.count * AREA_EACH
	local others = {}
	for _, other in plot.Resources:GetChildren() do
		if other ~= target and entry.gathers[other:GetAttribute("Kind")] and not other:GetAttribute("Broken") then
			local far = (other:GetPivot().Position - at).Magnitude
			if far <= reach then
				table.insert(others, { model = other, far = far })
			end
		end
	end
	table.sort(others, function(a, b)
		return a.far < b.far
	end)
	Blast.ring(at, if others[1] then others[math.min(entry.count - 1, #others)].far + 4 else 6, entry)
	local from = root.Position
	for i = 1, math.min(entry.count - 1, #others) do
		local other = others[i].model
		if other.Parent and not other:GetAttribute("Broken") then
			task.spawn(strike, player, plot, other, entry.power, from)
		end
		if i % 2 == 0 then
			task.wait()
		end
	end
end)

Players.PlayerAdded:Connect(watchBackpack)
for _, player in Players:GetPlayers() do
	watchBackpack(player)
end

Players.PlayerRemoving:Connect(function(player)
	lastHit[player] = nil
	dropsOf[player] = nil -- the plot's Drops folder is cleared with the plot
end)
