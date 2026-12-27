-- Building with stone, row by row: spread mortar, set a block, then tap down whichever side is
-- high until it sits level. When the whole row is level you can spread mortar on top of it.
--
-- A site is a Model tagged "StoneSite" with these attributes:
--   Row, Rows     the row you're on
--   Phase         "Mortar" -> "Blocks", and "Done" at the end
--   Done, Goal    how far this phase is
-- Work holds what's left: "Tile" parts to spread mortar on, and "Spot" parts to put blocks on. A set
-- block has Left and Right attributes until it's level: how many taps each side still needs.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local StoneCatalog = require(ReplicatedStorage.Shared.StoneCatalog)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local Carry = require(script.Parent.Carry)

local BLOCK, MORTAR = StoneCatalog.BLOCK, StoneCatalog.MORTAR
local SWING_COOLDOWN = 0.3
local STONES = { Color3.fromRGB(150, 146, 138), Color3.fromRGB(136, 132, 126), Color3.fromRGB(163, 158, 148), Color3.fromRGB(142, 140, 142) }
local WET = Color3.fromRGB(178, 176, 170)
local GHOST = Color3.fromRGB(80, 170, 230)

local StoneWall = {}

local remotes = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
remotes.Name = "Remotes"
remotes.Parent = ReplicatedStorage
local work = Instance.new("RemoteEvent")
work.Name = "StoneWork"
work.Parent = remotes
local fx = Instance.new("RemoteEvent")
fx.Name = "StoneFX"
fx.Parent = remotes

local sites: { [Model]: any } = {}
local lastSwing: { [Player]: number } = {}
local lastSpread: { [Player]: { left: number, at: number } } = {}
local random = Random.new()

local function part(name: string, size: Vector3, place: CFrame, color: Color3, parent: Instance): Part
	local new = Instance.new("Part")
	new.Name = name
	new.Anchored, new.CanTouch = true, false
	new.TopSurface, new.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	new.Material = Enum.Material.SmoothPlastic
	new.Size, new.CFrame, new.Color = size, place, color
	new.Parent = parent
	return new
end

local function show(site)
	for _, name in { "Row", "Phase", "Done", "Goal" } do
		site.model:SetAttribute(name, site[name])
	end
end

local startRow

local function startBlocks(site)
	site.Phase, site.Done = "Blocks", 0
	local y = (site.Row - 1) * (BLOCK.Y + MORTAR) + MORTAR + BLOCK.Y / 2
	-- Every other row starts with half a block, so the joints never line up.
	local widths = {}
	local offset = site.Row % 2 == 0
	if offset then
		table.insert(widths, BLOCK.X / 2)
	end
	for _ = 1, site.length - (if offset then 1 else 0) do
		table.insert(widths, BLOCK.X)
	end
	if offset then
		table.insert(widths, BLOCK.X / 2)
	end
	local x = -site.length * BLOCK.X / 2
	for _, width in widths do
		local spot = part("Spot", Vector3.new(width - 0.12, BLOCK.Y, BLOCK.Z), site.place * CFrame.new(x + width / 2, y, 0), GHOST, site.work)
		spot.Transparency, spot.CanCollide, spot.CastShadow = 0.75, false, false
		spot:SetAttribute("Item", if width < BLOCK.X then "HalfBlock" else "Block")
		x += width
	end
	site.Goal = #widths
	show(site)
end

function startRow(site, row: number)
	site.work:ClearAllChildren()
	Carry.clear(site)
	if row > site.Rows then
		site.Phase = "Done"
		show(site)
		fx:FireAllClients("finish", site.model)
		return
	end
	site.Row, site.Phase, site.Done = row, "Mortar", 0
	local count = site.length * 3
	local y = (row - 1) * (BLOCK.Y + MORTAR) + MORTAR / 2
	for i = 1, count do
		local tile = part("Tile", Vector3.new(site.length * BLOCK.X / count, MORTAR, BLOCK.Z - 0.1), site.place * CFrame.new((i - 0.5 - count / 2) * site.length * BLOCK.X / count, y, 0), WET, site.work)
		tile.Transparency, tile.CanCollide, tile.CanQuery = 1, false, false
	end
	site.Goal = count
	show(site)
end

local actions = {}

function actions.supply(player, site)
	local root = Carry.body(player)
	if not root or not StoneCatalog.near(root.Position, site.supply, StoneCatalog.SUPPLY_REACH) then
		return
	end
	if Carry.holding[player] then
		Carry.drop(player)
		return
	end
	if site.Phase == "Mortar" then
		Carry.take(player, site, "Mortar")
	elseif site.Phase == "Blocks" then
		-- Whichever kind the row still needs, leaving out what others are already bringing.
		local need = { Block = 0, HalfBlock = 0 }
		for _, spot in site.work:GetChildren() do
			if spot.Name == "Spot" then
				need[spot:GetAttribute("Item")] += 1
			end
		end
		for _, held in Carry.holding do
			if held.site == site and need[held.item] then
				need[held.item] -= 1
			end
		end
		local item = if need.HalfBlock > 0 then "HalfBlock" elseif need.Block > 0 then "Block" else nil
		if not item then
			return "Tap the loose blocks level first"
		end
		Carry.take(player, site, item)
	else
		return
	end
	fx:FireAllClients("take", site.supply)
	return
end

function actions.spread(player, site, tiles)
	local root = Carry.body(player)
	local held = Carry.holding[player]
	if site.Phase ~= "Mortar" or not root or not held or held.item ~= "Mortar" or typeof(tiles) ~= "table" then
		return
	end
	local now = os.clock()
	local budget = lastSpread[player] or { left = 4, at = now }
	budget.left = math.min(budget.left + (now - budget.at) * StoneCatalog.RATE * 1.2, StoneCatalog.RATE)
	budget.at = now
	lastSpread[player] = budget
	for i, tile in tiles do
		if i > 20 or budget.left < 1 then
			break
		end
		if typeof(tile) == "Instance" and tile.Parent == site.work and tile.Name == "Tile" and StoneCatalog.near(root.Position, tile :: any, StoneCatalog.REACH) then
			budget.left -= 1
			tile.Name = "Mortar";
			(tile :: any).Transparency = 0
			tile.Parent = site.wall
			site.Done += 1
		end
	end
	show(site)
	if site.Done >= site.Goal then
		Carry.clear(site)
		fx:FireAllClients("row", site.model)
		startBlocks(site)
	end
	return
end

function actions.place(player, site, spot)
	local root = Carry.body(player)
	local held = Carry.holding[player]
	if not root or not held or typeof(spot) ~= "Instance" or spot.Parent ~= site.work or spot.Name ~= "Spot" then
		return
	end
	if held.item ~= spot:GetAttribute("Item") then
		return if held.item == "Block" then "That spot is too small for this one" else "This is a small one. It goes at the end"
	end
	if not StoneCatalog.near(root.Position, spot :: any, StoneCatalog.REACH) then
		return "Move closer"
	end
	-- One side always sits higher than the other.
	local left, right = random:NextInteger(0, 1), random:NextInteger(2, 4)
	if random:NextNumber() < 0.5 then
		left, right = right, left
	end
	local at, size = (spot :: any).CFrame, (spot :: any).Size
	spot:Destroy()
	local block = part("Block", size, at * StoneCatalog.seat(size, left, right), STONES[random:NextInteger(1, #STONES)], site.wall)
	block:SetAttribute("Left", left)
	block:SetAttribute("Right", right)
	site.blocks[block] = at
	Carry.drop(player, true)
	fx:FireAllClients("place", block, player)
	return
end

function actions.tap(player, site, block, right)
	local root = Carry.body(player)
	local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
	local entry = tool and ToolCatalog.byId[tool:GetAttribute("ToolId")]
	local at = if typeof(block) == "Instance" then site.blocks[block] else nil
	local now = os.clock()
	if not root or not at or not entry or entry.side ~= "Build" or now < (lastSwing[player] or 0) then
		return
	end
	if not StoneCatalog.near(root.Position, block, StoneCatalog.REACH) then
		return "Move closer"
	end
	lastSwing[player] = now + ToolCatalog.cooldown(entry, SWING_COOLDOWN)
	local side = if right == true then "Right" else "Left"
	local left = block:GetAttribute(side)
	if left <= 0 then
		fx:FireAllClients("tap", block, player, false, right == true)
		return "That side is already down. Tap the other one"
	end
	block:SetAttribute(side, math.max(left - math.floor(entry.power), 0))
	block.CFrame = at * StoneCatalog.seat(block.Size, block:GetAttribute("Left"), block:GetAttribute("Right"))
	local level = block:GetAttribute("Left") == 0 and block:GetAttribute("Right") == 0
	fx:FireAllClients("tap", block, player, level, right == true)
	if level then
		site.blocks[block] = nil
		block:SetAttribute("Left", nil)
		block:SetAttribute("Right", nil)
		site.Done += 1
		show(site)
		if site.Done >= site.Goal then
			fx:FireAllClients("row", site.model)
			startRow(site, site.Row + 1)
		end
	end
	return
end

work.OnServerEvent:Connect(function(player: Player, action: any, model: any, ...)
	local site = if typeof(model) == "Instance" then sites[model] else nil
	if site and actions[action] then
		local message = actions[action](player, site, ...)
		if message then
			work:FireClient(player, message)
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	lastSwing[player], lastSpread[player] = nil, nil
end)

-- `ground` is the middle of the wall, on the ground. `length` is how many blocks fit in a row.
function StoneWall.new(parent: Instance, ground: CFrame, length: number, rows: number): Model
	local model = Instance.new("Model")
	model.Name = "StoneSite"
	local site: any = { model = model, length = length, Rows = rows, blocks = {}, place = ground * CFrame.new(0, 0.5, 0) }
	for key, name in { work = "Work", wall = "Wall" } do
		local folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = model
		site[key] = folder
	end
	part("Footing", Vector3.new(length * BLOCK.X + 1.4, 0.5, BLOCK.Z + 1.4), ground * CFrame.new(0, 0.25, 0), Color3.fromRGB(172, 172, 174), model).Material = Enum.Material.Concrete
	part("Pallet", Vector3.new(5, 0.4, 4), ground * CFrame.new(-length * BLOCK.X / 2 - 8, 0.2, -5), Color3.fromRGB(214, 180, 128), model)
	site.supply = part("Supply", Vector3.new(4.4, 2.4, 3.4), ground * CFrame.new(-length * BLOCK.X / 2 - 8, 1.6, -5), STONES[1], model)
	model:SetAttribute("Center", site.place.Position)
	model:SetAttribute("Rows", rows)
	sites[model] = site
	CollectionService:AddTag(model, StoneCatalog.TAG)
	model.Destroying:Once(function()
		sites[model] = nil
		Carry.clear(site)
	end)
	model.Parent = parent
	startRow(site, 1)
	return model
end

return StoneWall
