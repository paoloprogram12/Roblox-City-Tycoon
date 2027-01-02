-- Painting, from the can to the wall (see shared/PaintCatalog for how it works and the numbers).
--   * Press E at the counter of your paint store for a can. You carry it and set it down anywhere on
--     your plot. Everyone has one can: a new one replaces the last.
--   * At the can, E gives you the roller, or fills it up again. X puts the roller back, or picks the
--     can up to move it.
--   * The client says which patches it rolled over. When most of a piece is covered it's painted.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PaintCatalog = require(ReplicatedStorage.Shared.PaintCatalog)
local PlotGrid = require(ReplicatedStorage.Shared.PlotGrid)
local Carry = require(script.Parent.Carry)
local Painting = require(script.Parent.Painting)

local remotes = ReplicatedStorage:WaitForChild("Remotes")
-- To the server: "put" / "roll", parts, patches, letter. Back: a message, or an effect.
local work = Instance.new("RemoteEvent")
work.Name = "PaintWork"
work.Parent = remotes

local folder = Instance.new("Folder")
folder.Name = "PaintCans"
folder.Parent = workspace

local CANS = { "E88A42", "7AB0D8", "8AB080" } -- a splash of every one of these on the lid

local cans: { [Player]: Model } = {}
local progress: { [BasePart]: any } = setmetatable({}, { __mode = "k" }) :: any
local allowance: { [Player]: { left: number, at: number } } = {}
local KEY = {} -- what Carry thinks it's for

local function say(player: Player, text: string)
	work:FireClient(player, "message", text)
end

local function removeCan(player: Player)
	local can = cans[player]
	if can then
		cans[player] = nil
		can:Destroy()
	end
end

-- The can's prompts say what they'd do right now.
local function label(player: Player)
	local can = cans[player]
	local base = can and can.PrimaryPart
	if not base then
		return
	end
	local held = Carry.holding[player]
	local rolling = held ~= nil and held.item == "Roller"
	local use, move = base:FindFirstChild("UseCan") :: ProximityPrompt, base:FindFirstChild("MoveCan") :: ProximityPrompt
	use.ActionText = if rolling then "Refill the roller" else "Take the roller"
	move.ActionText = if rolling then "Put the roller back" else "Move the can"
end

local function prompt(name: string, key: Enum.KeyCode, pad: Enum.KeyCode, offset: number, parent: Instance): ProximityPrompt
	local new = Instance.new("ProximityPrompt")
	new.Name, new.ObjectText = name, "Paint can"
	new.KeyboardKeyCode, new.GamepadKeyCode = key, pad
	new.MaxActivationDistance, new.RequiresLineOfSight = 7, false
	new.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	new.UIOffset = Vector2.new(0, offset)
	new.Parent = parent
	return new
end

local function cylinder(size: Vector3, at: CFrame, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Cylinder
	part.Size, part.CFrame, part.Color = Vector3.new(size.Y, size.X, size.Z), at * CFrame.Angles(0, 0, math.pi / 2), color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored, part.CanCollide, part.CanTouch = true, false, false
	part.Parent = parent
	return part
end

local function setDown(player: Player)
	local held, root = Carry.holding[player], Carry.body(player)
	local plot = PlotGrid.plotOf(player)
	if not held or held.item ~= "PaintCan" or not root then
		return
	end
	local ground = plot and plot:FindFirstChild("Ground") :: BasePart?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { plot :: any }
	local hit = ground and workspace:Raycast((root.CFrame * CFrame.new(0, 2, -3)).Position, Vector3.new(0, -12, 0), params)
	if not hit then
		say(player, "Set it down on your own plot")
		return
	end
	removeCan(player)
	Carry.drop(player, true)
	local can = Instance.new("Model")
	can.Name = player.Name
	can:SetAttribute("OwnerUserId", player.UserId)
	local at = CFrame.new(hit.Position) * root.CFrame.Rotation
	local base = cylinder(Vector3.new(2, 2, 2), at * CFrame.new(0, 1, 0), Color3.fromRGB(205, 208, 214), can)
	cylinder(Vector3.new(2.2, 0.2, 2.2), at * CFrame.new(0, 2, 0), Color3.fromRGB(150, 155, 165), can)
	cylinder(Vector3.new(2.06, 0.9, 2.06), at * CFrame.new(0, 1, 0), Color3.fromHex("F27730"), can)
	for i, hex in CANS do
		local turn = CFrame.Angles(0, i * math.pi * 2 / #CANS, 0)
		cylinder(Vector3.new(0.9, 0.24, 0.9), at * turn * CFrame.new(0, 2.02, 0.45), Color3.fromHex(hex), can)
	end
	can.PrimaryPart = base
	local use = prompt("UseCan", Enum.KeyCode.E, Enum.KeyCode.ButtonX, 0, base)
	local move = prompt("MoveCan", Enum.KeyCode.X, Enum.KeyCode.ButtonB, 76, base)
	use.Triggered:Connect(function(who)
		if who ~= player then
			return
		end
		local now = Carry.holding[player]
		if now and now.item == "Roller" then
			now.load = PaintCatalog.LOAD
			player:SetAttribute("Load", now.load)
			work:FireAllClients("dip", base)
		elseif not player:GetAttribute("Carrying") then
			Carry.take(player, KEY, "Roller", PaintCatalog.LOAD)
			work:FireAllClients("dip", base)
		end
		label(player)
	end)
	move.Triggered:Connect(function(who)
		if who ~= player then
			return
		end
		local now = Carry.holding[player]
		if now and now.item == "Roller" then
			Carry.drop(player, true)
			label(player)
		elseif not player:GetAttribute("Carrying") then
			removeCan(player)
			Carry.take(player, KEY, "PaintCan")
		end
	end)
	can.Parent = folder
	cans[player] = can
	label(player)
	work:FireAllClients("down", base)
end

-- At the store's counter.
local function getCan(player: Player)
	local held = Carry.holding[player]
	if held and held.item == "PaintCan" then
		Carry.drop(player, true)
	elseif player:GetAttribute("Carrying") or player:GetAttribute("Pushing") then
		say(player, "Your hands are full")
	else
		Carry.take(player, KEY, "PaintCan")
		say(player, "Carry it to a building and set it down")
	end
end

local function watchSpot(spot: Instance)
	local counter = spot:WaitForChild("PaintPrompt", 10) :: ProximityPrompt?
	if counter then
		counter.Triggered:Connect(function(player)
			if spot:GetAttribute("OwnerUserId") == player.UserId then
				getCan(player)
			end
		end)
	end
end
CollectionService:GetInstanceAddedSignal("PaintSpot"):Connect(watchSpot)
for _, spot in CollectionService:GetTagged("PaintSpot") do
	task.spawn(watchSpot, spot)
end

-- One patch of a piece. Returns true if it still needed that color.
local function roll(part: BasePart, patch: number, entry): boolean
	local across, up = PaintCatalog.patches(part)
	local all = across * up
	if patch < 1 or patch > all then
		return false
	end
	local state = progress[part]
	if not state or state.letter ~= entry.letter then
		if part:GetAttribute("Paint") == (if entry.bare then nil else entry.letter) and not state then
			return false -- it has that color already
		end
		Painting.prime(part)
		state = { letter = entry.letter, base = part.Color, goal = Painting.goal(part, entry), done = {}, count = 0 }
		progress[part] = state
		part:SetAttribute("Wet", true)
	end
	if state.done[patch] then
		return false
	end
	state.done[patch] = true
	state.count += 1
	if state.count >= all * PaintCatalog.FULL then
		progress[part] = nil
		Painting.finish(part, entry)
		work:FireAllClients("painted", part)
	else
		part.Color = state.base:Lerp(state.goal, state.count / all)
	end
	return true
end

local function paint(player: Player, parts: any, patches: any, letter: any)
	local held, root = Carry.holding[player], Carry.body(player)
	local entry = PaintCatalog.byLetter[letter]
	if not held or held.item ~= "Roller" or not root or not entry or typeof(parts) ~= "table" or typeof(patches) ~= "table" then
		return
	end
	-- Nobody paints faster than the roller allows, with a bit of room for a bad connection.
	local now = os.clock()
	local budget = allowance[player] or { left = PaintCatalog.RATE, at = now }
	budget.left = math.min(budget.left + (now - budget.at) * PaintCatalog.RATE * 1.2, PaintCatalog.RATE + 4)
	budget.at = now
	allowance[player] = budget
	local used = 0
	for i = 1, math.min(#parts, 40) do
		local part, patch = parts[i], patches[i]
		if budget.left < 1 or used >= held.load then
			break
		end
		if typeof(part) ~= "Instance" or typeof(patch) ~= "number" or patch % 1 ~= 0 or not PaintCatalog.canPaint(part) then
			continue
		end
		if not PaintCatalog.buildingOf(part, player.UserId) or PaintCatalog.distance(root.Position, part :: BasePart) > PaintCatalog.REACH + 4 then
			continue
		end
		if roll(part :: BasePart, patch, entry) then
			budget.left -= 1
			used += 1
		end
	end
	if used > 0 then
		held.load -= used
		player:SetAttribute("Load", held.load)
	end
end

work.OnServerEvent:Connect(function(player: Player, action: any, ...)
	if action == "put" then
		setDown(player)
	elseif action == "roll" then
		paint(player, ...)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	removeCan(player)
	allowance[player] = nil
end)

-- Walking off with the roller puts it away.
while true do
	task.wait(0.5)
	for player, held in table.clone(Carry.holding) do
		if held.site ~= KEY or held.item ~= "Roller" then
			continue
		end
		local root, can = Carry.body(player), cans[player]
		local base = can and can.PrimaryPart
		if root and (not base or (root.Position - base.Position).Magnitude > PaintCatalog.LEASH) then
			Carry.drop(player, true)
			label(player)
			say(player, "You put the roller back at the can")
		end
	end
	for player in cans do
		label(player) -- dying drops what you hold
	end
end
