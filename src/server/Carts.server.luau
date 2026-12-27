-- What moves your pieces from Strength 5 up. Everyone has at most one; it comes with the level.
--   push    levels 5-9: grab it with E, push it, park it with E
--   drive   level 10: the same, but you ride on it
--   follow  levels 11-15: floats along behind you by itself
-- Next to the crate or pile of something you're building it fills up by itself. R takes pieces out,
-- as many as your arms hold, and then it goes on like when you take them from the crate.
-- These are stand-ins made of blocks. The hints and keys are in client/CartUI.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local Construction = require(script.Parent.Construction)

local GRAB_REACH = 12 -- studs from its middle
local TAKE_REACH = 16
local FILL_REACH = 13 -- from a crate
local SITE_REACH = 90 -- how far the building you take pieces for can be
local FILL_TIME = 1.2 -- seconds from empty to full

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local remote = Instance.new("RemoteEvent")
remote.Name = "Cart" -- to the server: "grab", "take" or "call". Back: a message
remote.Parent = remotes
local folder = Instance.new("Folder")
folder.Name = "Carts"
folder.Parent = workspace

------------------------------------------------------------------------------------------
-- What they look like
------------------------------------------------------------------------------------------

local WOOD, LIGHT, DARK, STEEL, SHINE = "C9772B", "E2A35A", "3C3844", "A9A6B8", "DCD9E4"
local RED, BLUE, ORANGE, YELLOW, WHITE = "D8412F", "3E7CB8", "F27730", "F7C531", "F1F1F6"

-- Every piece: { width, height, length, x, y, z, color, shape }. The front is -Z, the ground is y 0.
-- `bed` is where the pieces lie: width, length and height off the ground.
local function barrow(color: string, s: number): any
	local list: any = {
		{ 3 * s, 0.25, 3.2 * s, 0, 1.6 * s, 0, color }, { 0.25, 1.1 * s, 3.2 * s, 1.5 * s, 2.1 * s, 0, color }, { 0.25, 1.1 * s, 3.2 * s, -1.5 * s, 2.1 * s, 0, color },
		{ 3 * s, 1.1 * s, 0.25, 0, 2.1 * s, -1.6 * s, color }, { 3 * s, 0.7 * s, 0.25, 0, 1.9 * s, 1.6 * s, color },
		{ 0.5 * s, 1.7 * s, 1.7 * s, 0, 0.85 * s, -1.9 * s, DARK, "Wheel" }, { 0.6 * s, 0.7 * s, 0.7 * s, 0, 0.85 * s, -1.9 * s, SHINE, "Wheel" },
		{ 0.25, 1.4 * s, 0.25, 1.1 * s, 0.7 * s, 1.1 * s, DARK }, { 0.25, 1.4 * s, 0.25, -1.1 * s, 0.7 * s, 1.1 * s, DARK },
	}
	local reach = 1.6 * s + 1.6
	for _, x in { -1.05, 1.05 } do
		table.insert(list, { 0.28, 0.28, reach + 1.2 * s, x, 1.75, reach / 2 - 0.3, WOOD })
		table.insert(list, { 0.36, 0.36, 0.7, x, 1.75, reach + 0.1, DARK })
	end
	return { parts = list, bed = { 2.5 * s, 2.9 * s, 1.75 * s }, hold = reach + 0.9 }
end

local function cart(width: number, length: number, floors: number): any
	local list: any = {}
	for floor = 1, floors do
		table.insert(list, { width, 0.35, length, 0, 1.35 + (floor - 1) * 2.4, 0, WOOD })
	end
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			table.insert(list, { 0.4, 1.2, 1.2, x * (width / 2 - 0.1), 0.6, z * (length / 2 - 0.9), DARK, "Wheel" })
			if floors > 1 then
				table.insert(list, { 0.25, 2.4 * floors, 0.25, x * (width / 2 - 0.2), 1.3 + 1.2 * floors - 1.2, z * (length / 2 - 0.2), DARK })
			end
		end
		table.insert(list, { 0.25, 2, 0.25, x * (width / 2 - 0.3), 2.3, length / 2 - 0.15, STEEL })
	end
	table.insert(list, { width - 0.3, 0.3, 0.3, 0, 3.2, length / 2 + 0.1, ORANGE })
	return { parts = list, bed = { width - 0.6, length - 0.8, 1.55 }, hold = length / 2 + 1.5 }
end

local LOOKS = {
	[5] = barrow(RED, 1),
	[6] = barrow(BLUE, 1.2),
	[7] = cart(4, 6, 1),
	[8] = barrow(ORANGE, 1.6),
	[9] = cart(4.5, 6.5, 2),
	[10] = {
		-- You stand on the step at the back.
		parts = {
			{ 4.4, 0.6, 6, 0, 1.4, -1.4, RED }, { 4.4, 0.35, 2.8, 0, 0.8, 3, DARK }, { 0.35, 3.4, 0.35, 0, 2.6, 1.6, STEEL }, { 2.4, 0.3, 0.3, 0, 4.2, 1.7, DARK },
			{ 3, 0.8, 0.7, 0, 1.5, -4.6, STEEL }, { 0.7, 0.5, 0.2, 1.3, 1.6, -5, "*FFE95A" }, { 0.7, 0.5, 0.2, -1.3, 1.6, -5, "*FFE95A" },
			{ 0.6, 1.6, 1.6, 2.3, 0.8, -3, DARK, "Wheel" }, { 0.6, 1.6, 1.6, -2.3, 0.8, -3, DARK, "Wheel" }, { 0.6, 1.6, 1.6, 2.3, 0.8, 2.4, DARK, "Wheel" }, { 0.6, 1.6, 1.6, -2.3, 0.8, 2.4, DARK, "Wheel" },
		},
		bed = { 3.8, 5.4, 1.75 }, hold = 3, step = 1,
	},
	[11] = { parts = { { 4, 0.5, 6, 0, 1.8, 0, WHITE }, { 4.3, 0.2, 6.3, 0, 1.7, 0, STEEL }, { 1.4, 0.4, 1.4, 1.1, 1.4, 1.8, "*39D5FF" }, { 1.4, 0.4, 1.4, -1.1, 1.4, 1.8, "*39D5FF" }, { 1.4, 0.4, 1.4, 1.1, 1.4, -1.8, "*39D5FF" }, { 1.4, 0.4, 1.4, -1.1, 1.4, -1.8, "*39D5FF" } }, bed = { 3.4, 5.4, 2.05 } },
	[12] = { parts = { { 4.4, 0.5, 6, 0, 2.6, 0, DARK }, { 4.8, 0.2, 6.4, 0, 2.6, 0, SHINE }, { 0.3, 2.4, 0.3, 1.8, 1.2, 2.4, "*FF3B4E" }, { 0.3, 2.4, 0.3, -1.8, 1.2, 2.4, "*FF3B4E" }, { 0.3, 2.4, 0.3, 1.8, 1.2, -2.4, "*FF3B4E" }, { 0.3, 2.4, 0.3, -1.8, 1.2, -2.4, "*FF3B4E" } }, bed = { 3.8, 5.4, 2.85 } },
	[13] = { parts = {
		{ 2.4, 2.4, 1.8, 0, 2.2, 1.6, SHINE }, { 1.9, 1.4, 1.5, 0, 4.2, 1.6, STEEL }, { 0.4, 0.5, 0.1, 0.45, 4.3, 0.83, "*39D5FF" }, { 0.4, 0.5, 0.1, -0.45, 4.3, 0.83, "*39D5FF" }, { 0.2, 0.7, 0.2, 0, 5.2, 1.6, ORANGE },
		{ 0.6, 0.6, 3, 1.6, 2, 0.2, ORANGE }, { 0.6, 0.6, 3, -1.6, 2, 0.2, ORANGE }, { 3.8, 0.3, 4.6, 0, 1.6, -2, DARK }, { 2.6, 0.6, 2, 0, 0.6, 1.6, DARK }, { 1.6, 0.25, 1.4, 0, 0.25, 1.6, "*39D5FF" },
	}, bed = { 3.3, 4.2, 1.75 } },
	[14] = { parts = {
		{ 2, 0.8, 2, 0, 0.8, 0, "3A2A5E" }, { 1.5, 1.5, 1.5, 0, 1.4, 0, "*9B5CFF", "Ball" }, { 0.5, 1.2, 0.5, 1, 1.6, 1, "6B3FD1" }, { 0.5, 1.2, 0.5, -1, 1.6, 1, "6B3FD1" }, { 0.5, 1.2, 0.5, 1, 1.6, -1, "6B3FD1" }, { 0.5, 1.2, 0.5, -1, 1.6, -1, "6B3FD1" },
	}, bed = { 4, 5, 3 } },
	[15] = { parts = {
		{ 1.4, 1.5, 1.6, 1.6, 1.4, 0, YELLOW }, { 1.4, 1.5, 1.6, -1.6, 1.4, 0, YELLOW }, { 1.4, 0.4, 1.7, 1.6, 0.5, 0, "E3A21C" }, { 1.4, 0.4, 1.7, -1.6, 0.5, 0, "E3A21C" },
		{ 1.4, 0.4, 1.4, 1.6, 2.3, -0.5, "FFE07A" }, { 1.4, 0.4, 1.4, -1.6, 2.3, -0.5, "FFE07A" }, { 0.4, 1, 0.5, 0.8, 1.9, 0.3, "FFE07A" }, { 0.4, 1, 0.5, -0.8, 1.9, 0.3, "FFE07A" },
	}, bed = { 4.4, 6, 2.6 } },
} :: { [number]: any }

-- How fast you walk with it when it's full: a share of your usual speed. The motor cart has its own.
local SPEED = { [5] = 0.8, [6] = 0.8, [7] = 0.85, [8] = 0.85, [9] = 0.9 }
local DRIVE_SPEED = 46
local STACK = 12 -- planks you see when it's full

local function build(level: number): Model
	local look = LOOKS[level]
	local model = Instance.new("Model")
	model.Name = "Cart"
	local base = Instance.new("Part")
	base.Name, base.Size, base.Transparency = "Base", Vector3.one * 0.2, 1
	base.Anchored, base.CanCollide, base.CanTouch, base.CanQuery, base.Massless = true, false, false, false, true
	base.Parent = model
	model.PrimaryPart = base
	local function add(name: string, size: Vector3, frame: CFrame, color: string, shape: string?): BasePart
		local part = Instance.new("Part")
		part.Name = name
		part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		part.Material = if string.sub(color, 1, 1) == "*" then Enum.Material.Neon else Enum.Material.SmoothPlastic
		part.Color = Color3.fromHex((string.gsub(color, "*", "")))
		part.Size, part.CFrame = size, frame
		if shape == "Wheel" then
			part.Shape = Enum.PartType.Cylinder
		elseif shape == "Ball" then
			part.Shape = Enum.PartType.Ball
		end
		part.CanCollide, part.CanTouch, part.Massless = false, false, true
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = base, part
		weld.Parent = part
		part.Parent = model
		return part
	end
	for _, piece in look.parts do
		add("Piece", Vector3.new(piece[1], piece[2], piece[3]), CFrame.new(piece[4], piece[5], piece[6]), piece[7], piece[8])
	end
	local wide, long, high = look.bed[1], look.bed[2], look.bed[3]
	local middle = if level == 10 then -1.4 elseif level == 13 then -2 else 0
	for i = 1, STACK do
		local across, up = (i - 1) % 3, (i - 1) // 3
		local plank = add("Stack", Vector3.new(wide / 3 - 0.08, 0.3, long * 0.94), CFrame.new((across - 1) * wide / 3, high + 0.17 + up * 0.32, middle), if (across + up) % 2 == 0 then LIGHT else WOOD)
		plank:SetAttribute("Number", i)
		plank.Transparency, plank.CanQuery = 1, false
	end
	return model
end

------------------------------------------------------------------------------------------
-- Everyone's cart
------------------------------------------------------------------------------------------

type Cart = { model: Model, level: number, kind: string, capacity: number, load: number, held: boolean, weld: Weld?, connections: { RBXScriptConnection }, hip: number? }
local carts: { [Player]: Cart } = {}

local function body(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and humanoid.Health > 0 then
		return root, humanoid
	end
	return nil, nil
end

local function setLoad(cart: Cart, load: number)
	cart.load = load
	cart.model:SetAttribute("Load", load)
	local shown = math.ceil(load / cart.capacity * STACK)
	for _, part in cart.model:GetChildren() do
		local number = part:GetAttribute("Number")
		if number then
			(part :: BasePart).Transparency = if number <= shown then 0 else 1
		end
	end
end

-- The ground under a spot, turned the way `facing` looks.
local function ground(at: Vector3, facing: Vector3): CFrame
	local skip: { Instance } = { folder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(skip, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = skip
	local hit = workspace:Raycast(at + Vector3.new(0, 4, 0), Vector3.new(0, -60, 0), params)
	local spot = if hit then hit.Position else at
	local flat = facing * Vector3.new(1, 0, 1)
	flat = if flat.Magnitude > 0.05 then flat.Unit else -Vector3.zAxis
	return CFrame.lookAt(spot, spot + flat)
end

local function anchor(cart: Cart, anchored: boolean)
	for _, part in cart.model:GetChildren() do
		if part:IsA("BasePart") then
			part.Anchored = anchored
			part.CanQuery = anchored and part.Name == "Piece" -- so you can look at it when it's parked
		end
	end
end

local function park(player: Player, cart: Cart)
	if not cart.held then
		return
	end
	cart.held = false
	for _, connection in cart.connections do
		connection:Disconnect()
	end
	cart.connections = {}
	local where, facing = cart.model:GetPivot().Position, cart.model:GetPivot().LookVector
	if cart.weld then
		cart.weld:Destroy()
		cart.weld = nil
	end
	anchor(cart, true)
	cart.model:PivotTo(ground(where, facing))
	cart.model:SetAttribute("Held", nil)
	player:SetAttribute("Pushing", nil)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and cart.hip then
		humanoid.HipHeight = cart.hip
	end
	cart.hip = nil
end

local function pushSpeed(cart: Cart): number
	return if cart.kind == "drive" then DRIVE_SPEED else 1 - (1 - (SPEED[cart.level] or 1)) * cart.load / cart.capacity
end

local function grab(player: Player, cart: Cart)
	local root, humanoid = body(player)
	if not root or not humanoid or cart.held or cart.kind == "follow" then
		return
	end
	if player:GetAttribute("Carrying") then
		remote:FireClient(player, "Put down what you're carrying first")
		return
	end
	if (cart.model:GetPivot().Position - root.Position).Magnitude > GRAB_REACH then
		remote:FireClient(player, "Move closer")
		return
	end
	humanoid:UnequipTools()
	cart.held = true
	local look = LOOKS[cart.level]
	if look.step then
		cart.hip = humanoid.HipHeight
		humanoid.HipHeight += look.step -- you stand on the step
	end
	anchor(cart, false)
	local base = cart.model.PrimaryPart :: BasePart
	local below = root.Size.Y / 2 + humanoid.HipHeight - 0.05
	local weld = Instance.new("Weld")
	weld.Part0, weld.Part1 = root, base
	weld.C0 = CFrame.new(0, -below, -look.hold)
	weld.Parent = base
	cart.weld = weld
	cart.model:SetAttribute("Held", true)
	player:SetAttribute("Pushing", pushSpeed(cart))
	table.insert(cart.connections, humanoid.Died:Connect(function()
		park(player, cart)
	end))
	table.insert(cart.connections, (root.Parent :: Instance).ChildAdded:Connect(function(child)
		if child:IsA("Tool") then
			task.defer(humanoid.UnequipTools, humanoid)
		end
	end))
end

-- Next to its owner, on the ground.
local function call(player: Player, cart: Cart)
	local root = body(player)
	if root and not cart.held and cart.kind ~= "follow" then
		cart.model:PivotTo(ground(root.Position + root.CFrame.RightVector * 6, root.CFrame.LookVector))
	end
end

local function follow(player: Player, cart: Cart)
	local root = body(player)
	local base = cart.model.PrimaryPart :: BasePart
	if not root then
		return
	end
	cart.model:PivotTo(root.CFrame * CFrame.new(5, -3, 4))
	local mine, theirs = Instance.new("Attachment"), Instance.new("Attachment")
	theirs.Name = "CartSpot"
	theirs.Position = Vector3.new(5.5, -2.6, 5)
	mine.Parent, theirs.Parent = base, root
	local move, turn = Instance.new("AlignPosition"), Instance.new("AlignOrientation")
	for _, align in { move, turn } :: { any } do
		align.Attachment0, align.Attachment1 = mine, theirs
		align.Responsiveness = 9
		align.Parent = base
	end
	move.MaxForce, move.ApplyAtCenterOfMass = math.huge, true
	turn.MaxTorque = math.huge
	anchor(cart, false)
	base:SetNetworkOwner(player)
	cart.model.Destroying:Once(function()
		theirs:Destroy()
	end)
end

local function remove(player: Player)
	local cart = carts[player]
	if cart then
		park(player, cart)
		carts[player] = nil
		cart.model:Destroy()
	end
end

-- Gives the player the cart of their level. What was in the old one goes along.
local function sync(player: Player)
	local level = ToolCatalog.levelOf(player, "Carry")
	local old = carts[player]
	local load = if old then old.load else 0
	remove(player)
	if not LOOKS[level] or not body(player) then
		return
	end
	local entry = ToolCatalog.lineById.Carry.entries[level]
	local cart: Cart = {
		model = build(level), level = level, capacity = entry.stat, load = 0, held = false, connections = {},
		kind = if level >= 11 then "follow" elseif level == 10 then "drive" else "push",
	}
	carts[player] = cart
	cart.model.Name = "Cart" .. player.UserId
	cart.model:SetAttribute("Kind", cart.kind)
	cart.model:SetAttribute("Title", entry.name)
	cart.model:SetAttribute("Capacity", cart.capacity)
	setLoad(cart, math.min(load, cart.capacity))
	cart.model.Parent = folder
	if cart.kind == "follow" then
		follow(player, cart)
	else
		anchor(cart, true)
		call(player, cart)
	end
end

local function watch(player: Player)
	player:GetAttributeChangedSignal(ToolCatalog.attribute("Carry")):Connect(function()
		sync(player)
	end)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("HumanoidRootPart", 10)
		task.wait(0.5)
		sync(player)
	end)
	sync(player)
end
Players.PlayerAdded:Connect(watch)
for _, player in Players:GetPlayers() do
	task.spawn(watch, player)
end
Players.PlayerRemoving:Connect(remove)

------------------------------------------------------------------------------------------
-- Keys, and filling up
------------------------------------------------------------------------------------------

local function take(player: Player, cart: Cart)
	local root = body(player)
	if not root or cart.held or player:GetAttribute("Carrying") then
		return
	end
	if (cart.model:GetPivot().Position - root.Position).Magnitude > TAKE_REACH then
		remote:FireClient(player, "Move closer")
		return
	elseif cart.load <= 0 then
		remote:FireClient(player, "It's empty. Bring it to the crate to fill it")
		return
	end
	local best, near = nil, SITE_REACH
	for _, supply in Construction.supplies(player) do
		local far = (supply.position - root.Position).Magnitude
		if far < near then
			best, near = supply.site, far
		end
	end
	if not best then
		remote:FireClient(player, "There's nothing to build here")
		return
	end
	local count, why = Construction.takeFrom(player, best, cart.load)
	if count > 0 then
		setLoad(cart, cart.load - count)
	elseif why then
		remote:FireClient(player, why)
	end
end

local last: { [Player]: number } = {}
remote.OnServerEvent:Connect(function(player: Player, what: any)
	local cart = carts[player]
	local now = os.clock()
	if not cart or now < (last[player] or 0) then
		return
	end
	last[player] = now + 0.2
	if what == "grab" then
		if cart.held then
			park(player, cart)
		else
			grab(player, cart)
		end
	elseif what == "take" then
		take(player, cart)
	elseif what == "call" then
		call(player, cart)
	end
end)
Players.PlayerRemoving:Connect(function(player)
	last[player] = nil
end)

while true do
	task.wait(FILL_TIME / 10)
	for player, cart in carts do
		if cart.load < cart.capacity then
			local at = cart.model:GetPivot().Position
			for _, supply in Construction.supplies(player) do
				if (supply.position - at).Magnitude < FILL_REACH then
					setLoad(cart, math.min(cart.load + math.ceil(cart.capacity / 10), cart.capacity))
					break
				end
			end
		end
		if cart.held then
			player:SetAttribute("Pushing", pushSpeed(cart))
		end
	end
end
