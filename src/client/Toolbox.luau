-- The Toolbox: the full inventory. Owned tools on the top-left tray, locked tools
-- on the top-right tray, materials in the bottom drawer. Opens from the belt buckle or B.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Panel = require(script.Parent.Panel)

local UIStyle = require(ReplicatedStorage.Shared.UIStyle)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local ToolInventory = require(script.Parent.ToolInventory)
local HUD = require(script.Parent.HUD)
local Art = require(script.Parent.Artwork)
local Colors = UIStyle.Colors
local create = UIStyle.create

local player = Players.LocalPlayer

local CARD_SIZE = 86
local CARD_COLOR = Color3.fromHex("533227")
local DRAWER_COLOR = Color3.fromHex("C4321F")
local LABEL_TEXT = Color3.fromHex("4A2A12")

local Toolbox = {}

local holder: Frame? = nil
local box: Frame? = nil
local ownedList: ScrollingFrame? = nil
local lockedList: ScrollingFrame? = nil
local isOpen = false

-- Cream label sitting on the top edge of a tray, like "Owned Tools".
local function headerPill(parent: GuiObject, text: string, width: number)
	local pill = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(width, 28),
		BackgroundColor3 = Colors.Cream,
		ZIndex = 2,
		Parent = parent,
	}, { UIStyle.corner(10), UIStyle.outline(2.5) })
	UIStyle.text({ Text = text, TextSize = 18, TextColor3 = LABEL_TEXT, Stroke = 0, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = pill })
end

local function tray(parent: GuiObject, title: string, position: UDim2, size: UDim2): ScrollingFrame
	local frame = create("Frame", {
		Position = position,
		Size = size,
		BackgroundColor3 = Colors.Dark,
		Parent = parent,
	}, { UIStyle.corner(14), UIStyle.outline(3) })
	Art.fill(frame, "3B2C26")
	headerPill(frame, title, 150)
	return create("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(12, 22),
		Size = UDim2.new(1, -24, 1, -28),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = 4,
		Parent = frame,
	}, {
		create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		create("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }),
	})
end

-- A tool card. `tool` is nil for tools the player hasn't bought yet.
local function toolCard(entry: any, tool: Tool?, equipped: boolean): TextButton
	local card = create("TextButton", {
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(CARD_SIZE, CARD_SIZE),
		BackgroundColor3 = CARD_COLOR,
	}, { UIStyle.corner(12), UIStyle.outline(if equipped then 5 else 3, if equipped then Colors.Orange else Color3.fromHex("C99F85")) })
	UIStyle.pressable(card)
	Art.fill(card, "523227")
	Art.icon(card, if entry then entry.id else "HammerAndNails", UDim2.fromOffset(43,32), 53)

	if tool then
		UIStyle.text({
			Text = if entry then entry.name else tool.Name,
			TextSize = 12,
			Stroke = 1.5,
			Position = UDim2.new(0, 2, 1, -18),
			Size = UDim2.new(1, -4, 0, 16),
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = card,
		})
	else
		-- Locked: darken it like a silhouette, add a padlock and the price.
		create("Frame", {
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.45,
			Size = UDim2.fromScale(1, 1),
			Parent = card,
		}, { UIStyle.corner(12) })
		Art.icon(card, "Lock", UDim2.fromOffset(14,70), 23)
		local tag = create("Frame", {
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -4, 1, -5),
			Size = UDim2.fromOffset(52, 20),
			BackgroundColor3 = Colors.Green,
			Parent = card,
		}, { UIStyle.corner(6), UIStyle.outline(2) })
		UIStyle.text({ Text = UIStyle.formatMoney(entry.price), TextSize = 14, Stroke = 1.5, Size = UDim2.fromScale(1, 1), Parent = tag })
	end
	return card
end

local function clearCards(list: Instance)
	for _, child in list:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end
end

local function refresh()
	if not ownedList or not lockedList then
		return
	end
	clearCards(ownedList)
	clearCards(lockedList)

	local equipped = ToolInventory.equipped()
	for index, tool in ToolInventory.owned() do
		local card = toolCard(ToolInventory.entryFor(tool), tool, tool == equipped)
		card.LayoutOrder = index
		card.Activated:Connect(function()
			ToolInventory.toggle(tool)
		end)
		card.Parent = ownedList
	end

	for _, entry in ToolCatalog.list do
		if not ToolInventory.ownsId(entry.id) then
			local card = toolCard(entry, nil, false)
			card.LayoutOrder = entry.order
			card.Activated:Connect(function()
				HUD.toast(entry.name .. ": " .. UIStyle.formatMoney(entry.price) .. " (shop coming soon)")
			end)
			card.Parent = lockedList
		end
	end
end

local function materialCard(parent: GuiObject, name: string, order: number)
	local card = create("Frame", {
		LayoutOrder = order,
		Size = UDim2.fromOffset(172, 76),
		BackgroundColor3 = CARD_COLOR,
		Parent = parent,
	}, { UIStyle.corner(12), UIStyle.outline(2, Color3.fromHex("DEB095")) })
	Art.fill(card, "522F22")
	Art.icon(card, name, UDim2.fromOffset(34,38), 58)
	UIStyle.text({ Text = name, TextSize = 20, Stroke = 2, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(66, 8), Size = UDim2.new(1, -70, 0, 24), Parent = card })
	local count = UIStyle.text({ Text = "x0", TextSize = 28, Stroke = 2.5, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(66, 34), Size = UDim2.new(1, -70, 0, 32), Parent = card })

	task.spawn(function()
		local value = player:WaitForChild("Materials"):WaitForChild(name) :: IntValue
		local function render()
			count.Text = "x" .. value.Value
		end
		value.Changed:Connect(render)
		render()
	end)
end

local function build()
	local outer, inner, body = Panel.create("Toolbox", "TOOLBOX", Toolbox.close)

	-- Top trays
	ownedList = tray(body, "Owned Tools", UDim2.fromOffset(24, 96), UDim2.new(0.6, -36, 0, 132))
	lockedList = tray(body, "Locked", UDim2.new(0.6, 0, 0, 96), UDim2.new(0.4, -24, 0, 132))

	-- Bottom drawer with materials
	local drawer = create("Frame", {
		Name = "Drawer",
		Position = UDim2.fromOffset(24, 252),
		Size = UDim2.new(1, -48, 0, 118),
		BackgroundColor3 = DRAWER_COLOR,
		Parent = body,
	}, { UIStyle.corner(14), UIStyle.outline(3) })
	Art.fill(drawer, "CB3220")
	headerPill(drawer, "Materials", 130)
	local drawerHandle = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(110, 16),
		BackgroundColor3 = Colors.Tin,
		ZIndex = 2,
		Parent = drawer,
	}, { UIStyle.corner(6), UIStyle.outline(2.5) })
	Art.fill(drawerHandle, "B9B5C0")
	drawerHandle.Name = "Handle"
	for _, x in {0, 1} do
		Art.fill(create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(x, if x == 0 then 7 else -7, 0, 0),
			Size = UDim2.fromOffset(15, 23), Parent = drawerHandle,
		}, { UIStyle.corner(4), UIStyle.outline(2) }), "B0ACBA")
	end
	local cards = create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 22),
		Size = UDim2.new(1, 0, 1, -34),
		Parent = drawer,
	}, {
		create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 12),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	materialCard(cards, "Wood", 1)
	materialCard(cards, "Brick", 2)
	materialCard(cards, "Steel", 3)

	holder = outer
	box = inner
end

function Toolbox.open()
	if isOpen or not holder or not box then
		return
	end
	isOpen = true
	refresh()
	Panel.show(holder, box)
end

function Toolbox.close()
	isOpen = false
	if holder then
		holder.Visible = false
	end
end

function Toolbox.toggle()
	if isOpen then
		Toolbox.close()
	else
		Toolbox.open()
	end
end

function Toolbox.start()
	build()
	ToolInventory.Changed:Connect(function()
		if isOpen then
			refresh()
		end
	end)
end

return Toolbox
