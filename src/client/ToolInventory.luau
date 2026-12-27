-- Keeps track of which tools the local player owns and which one is in their hand.
-- The tool belt and the Toolbox both read from here, and listen to `Changed`.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)

local player = Players.LocalPlayer
local changedEvent = Instance.new("BindableEvent")

local ToolInventory = {}
ToolInventory.Changed = changedEvent.Event

-- The catalog entry (name, icon, price...) for a Tool, using its ToolId attribute.
function ToolInventory.entryFor(tool: Tool)
	return ToolCatalog.byId[tool:GetAttribute("ToolId") or ""]
end

local function sortOrder(tool: Tool): number
	local entry = ToolInventory.entryFor(tool)
	return if entry then entry.order else math.huge
end

-- The tool currently in the player's hand, if any.
function ToolInventory.equipped(): Tool?
	local character = player.Character
	return if character then character:FindFirstChildOfClass("Tool") else nil
end

-- Every tool the player has (backpack + hand), in catalog order.
function ToolInventory.owned(): { Tool }
	local tools = {}
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		for _, child in backpack:GetChildren() do
			if child:IsA("Tool") then
				table.insert(tools, child)
			end
		end
	end
	local inHand = ToolInventory.equipped()
	if inHand then
		table.insert(tools, inHand)
	end
	table.sort(tools, function(a, b)
		local orderA, orderB = sortOrder(a), sortOrder(b)
		if orderA ~= orderB then
			return orderA < orderB
		end
		return a.Name < b.Name
	end)
	return tools
end

function ToolInventory.ownsId(toolId: string): boolean
	for _, tool in ToolInventory.owned() do
		if tool:GetAttribute("ToolId") == toolId then
			return true
		end
	end
	return false
end

-- Puts the tool in the player's hand, or puts it away if it's already there.
function ToolInventory.toggle(tool: Tool)
	if player:GetAttribute("Carrying") or player:GetAttribute("Pushing") then return end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	if tool.Parent == character then
		humanoid:UnequipTools()
	else
		humanoid:EquipTool(tool)
	end
end

-- Fire `Changed` (once per frame at most) whenever a tool moves between backpack and hand.
local firePending = false
local function fireChanged()
	if firePending then
		return
	end
	firePending = true
	task.defer(function()
		firePending = false
		changedEvent:Fire()
	end)
end

local function watch(container: Instance)
	container.ChildAdded:Connect(function(child)
		if child:IsA("Tool") then
			fireChanged()
		end
	end)
	container.ChildRemoved:Connect(function(child)
		if child:IsA("Tool") then
			fireChanged()
		end
	end)
	fireChanged()
end

-- Roblox gives the player a new Backpack and Character every time they respawn.
player.ChildAdded:Connect(function(child)
	if child:IsA("Backpack") then
		watch(child)
	end
end)
local backpack = player:FindFirstChildOfClass("Backpack")
if backpack then
	watch(backpack)
end
player.CharacterAdded:Connect(watch)
if player.Character then
	watch(player.Character)
end

-- A new level counts as a change too.
for _, line in ToolCatalog.lines do
	player:GetAttributeChangedSignal(ToolCatalog.attribute(line.id)):Connect(fireChanged)
end

return ToolInventory
