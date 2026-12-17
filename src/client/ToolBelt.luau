-- The tool belt: our replacement for Roblox's backpack bar.
-- Tools sit in 5 numbered pouches; the buckle (or the B key) opens the Toolbox.
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local UIStyle = require(ReplicatedStorage.Shared.UIStyle)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local ToolInventory = require(script.Parent.ToolInventory)
local Art = require(script.Parent.Artwork)
local Colors = UIStyle.Colors
local create = UIStyle.create

local POUCH_COUNT = 5
local POUCH_SIZE = 82
local LIFT = 12 -- how far the selected pouch pops up, in pixels

local POUCH_COLOR = Color3.fromHex("7A4A24")
local POUCH_INSIDE = Color3.fromHex("5E3519")
local STITCH_COLOR = Color3.fromHex("C9925A")

local KEYS = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five }

local ToolBelt = {}

type Pouch = {
	face: TextButton,
	icon: Frame,
	lock: Frame,
	price: Frame,
	priceLabel: TextLabel,
	dashes: Frame,
	sparkles: Frame,
	tool: Tool?,
	lockedEntry: any,
	selected: boolean,
}

local pouches: { Pouch } = {}
local callbacks: { onBuckle: (() -> ())?, onLockedPouch: ((any) -> ())? } = {}

-- Pouch states: "owned" shows the tool, "locked" shows a padlock + price, "empty" shows dashed stitching.
local function setPouch(pouch: Pouch, state: string, tool: Tool?, entry: any, selected: boolean)
	pouch.tool = if state == "owned" then tool else nil
	pouch.lockedEntry = if state == "locked" then entry else nil

	pouch.icon.Visible = state == "owned"
	pouch.dashes.Visible = state == "empty"
	pouch.lock.Visible = state == "locked"
	pouch.price.Visible = state == "locked"
	if state == "owned" then
		local id = if entry then entry.id else "HammerAndNails"
		if not pouch.icon:FindFirstChild(id) then
			pouch.icon:ClearAllChildren()
			Art.icon(pouch.icon, id, UDim2.fromScale(0.5, 0.5), 66)
		end
	elseif state == "locked" then
		pouch.priceLabel.Text = UIStyle.formatMoney(entry.price)
	end

	-- Selected: orange outline, sparkles, and the pouch bounces up.
	local stroke = pouch.face:FindFirstChildOfClass("UIStroke") :: UIStroke
	stroke.Color = if selected then Colors.Orange else Colors.Outline
	stroke.Thickness = if selected then 5 else 3
	pouch.sparkles.Visible = selected
	if selected ~= pouch.selected then
		pouch.selected = selected
		local target = UDim2.fromOffset(0, if selected then -LIFT else 0)
		TweenService:Create(pouch.face, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Position = target }):Play()
	end
end

local function refresh()
	local owned = ToolInventory.owned()
	local equipped = ToolInventory.equipped()

	-- The cheapest tool the player doesn't have yet is teased in the last pouch.
	local nextLocked = nil
	for _, entry in ToolCatalog.list do
		if not ToolInventory.ownsId(entry.id) then
			nextLocked = entry
			break
		end
	end

	for index, pouch in pouches do
		local tool = owned[index]
		if tool then
			setPouch(pouch, "owned", tool, ToolInventory.entryFor(tool), tool == equipped)
		elseif index == POUCH_COUNT and nextLocked then
			setPouch(pouch, "locked", nil, nextLocked, false)
		else
			setPouch(pouch, "empty", nil, nil, false)
		end
	end
end

local function makePouch(index: number, parent: Instance): Pouch
	local slot = create("Frame", {
		Name = "Pouch" .. index,
		LayoutOrder = index + 1,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(POUCH_SIZE, POUCH_SIZE),
		Parent = parent,
	})
	local face = create("TextButton", {
		Name = "Face",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = POUCH_COLOR,
		Parent = slot,
	}, { UIStyle.corner(14), UIStyle.outline(3) })
	UIStyle.pressable(face)

	create("Frame", {
		Name = "Inside",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -14, 1, -14),
		BackgroundColor3 = POUCH_INSIDE,
		Parent = face,
	}, { UIStyle.corner(10) })

	Art.fill(face, "A95B28")
	Art.fill(face.Inside, "5B3220")
	create("Frame", {
		Name = "Lip", Position = UDim2.fromOffset(3,60), Size = UDim2.fromOffset(76,20), Parent = face,
	}, { UIStyle.corner(9) })
	Art.fill(face.Lip, "B3602D")
	local pouch: Pouch = {
		face = face,
		dashes = UIStyle.dashedBox(face, POUCH_SIZE - 32, STITCH_COLOR),
		icon = create("Frame", { Name = "Icon", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, -12), Size = UDim2.fromScale(1, 1), Parent = face }),
		lock = Art.icon(face, "Lock", UDim2.fromOffset(41, 12), 42),
		price = create("Frame", {
			Name = "Price",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, 4),
			Size = UDim2.fromOffset(62, 24),
			BackgroundColor3 = Colors.Green,
			Parent = face,
		}, { UIStyle.corner(7), UIStyle.outline(2) }),
		priceLabel = nil :: any,
		sparkles = UIStyle.sparkles(UDim2.new(0.5, 0, 0, -10), 0),
		tool = nil,
		lockedEntry = nil,
		selected = false,
	}
	pouch.dashes.Position = UDim2.fromOffset(41,34)
	Art.fill(pouch.price, "97DE29")
	pouch.priceLabel = UIStyle.text({ Text = "", TextSize = 19, TextColor3 = Colors.Outline, Stroke = 0, Size = UDim2.fromScale(1, 1), Parent = pouch.price })
	pouch.sparkles.Visible = false
	pouch.sparkles.Parent = face

	-- Number tag hanging off the bottom edge
	local tag = create("Frame", {
		Name = "Number",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 1, -11),
		Size = UDim2.fromOffset(36, 22),
		BackgroundColor3 = Colors.Orange,
		Parent = face,
	}, { UIStyle.corner(6), UIStyle.outline(2) })
	Art.fill(tag, "FAC170")
	UIStyle.text({ Text = tostring(index), TextSize = 19, TextColor3 = Colors.Outline, Stroke = 0, Size = UDim2.fromScale(1, 1), Parent = tag })

	face.Activated:Connect(function()
		if pouch.tool then
			ToolInventory.toggle(pouch.tool)
		elseif pouch.lockedEntry and callbacks.onLockedPouch then
			callbacks.onLockedPouch(pouch.lockedEntry)
		end
	end)
	return pouch
end

local function makeBuckle(parent: Instance)
	local slot = create("Frame", {
		Name = "Buckle",
		LayoutOrder = 1,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(66, 62),
		Parent = parent,
	})
	-- Prong sticking out to the left (created first so it sits behind the buckle)
	create("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
		Size = UDim2.fromOffset(20, 12),
		BackgroundColor3 = Colors.Gold,
		Parent = slot,
	}, { UIStyle.corner(4), UIStyle.outline(2.5) })
	local face = create("TextButton", {
		Name = "Face",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Colors.Gold,
		Parent = slot,
	}, { UIStyle.corner(14), UIStyle.outline(3) })
	UIStyle.pressable(face)
	create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -16, 1, -16),
		BackgroundColor3 = Color3.fromHex("512C1D"),
		Parent = face,
	}, { UIStyle.corner(9), UIStyle.outline(2.5, Color3.fromHex("C98A12")) })
	Art.fill(face, "FDCA42")
	Art.fill(create("Frame", {Position = UDim2.fromOffset(-2,26), Size = UDim2.fromOffset(22,10), Parent = face}, {UIStyle.corner(4), UIStyle.outline(2)}), "F7C63F")
	UIStyle.text({ Text = "B", TextSize = 30, Stroke = 2, Size = UDim2.fromScale(1, 1), Parent = face })

	face.Activated:Connect(function()
		if callbacks.onBuckle then
			callbacks.onBuckle()
		end
	end)
end

local function makeStrap(holder: GuiObject)
	local strap = create("Frame", {
		Name = "Strap",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 0, 0, 56),
		BackgroundColor3 = Colors.Wood,
		Parent = holder,
	}, { UIStyle.corner(10), UIStyle.outline(3) })
	Art.fill(strap, "8B4723")
	-- Dashed stitching along the top and bottom of the strap
	for _, y in { 6, 47 } do
		local stitches = create("Frame", {
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			Position = UDim2.fromOffset(12, y),
			Size = UDim2.new(1, -24, 0, 3),
			Parent = strap,
		}, { create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) }) })
		for _ = 1, 50 do
			create("Frame", { Size = UDim2.fromOffset(8, 3), BackgroundColor3 = STITCH_COLOR, BorderSizePixel = 0, Parent = stitches })
		end
	end
end

-- L1 / R1 on a controller cycle through the tools on the belt.
local function cycle(direction: number)
	local tools = {}
	for _, pouch in pouches do
		if pouch.tool then
			table.insert(tools, pouch.tool)
		end
	end
	if #tools == 0 then
		return
	end
	local inHand = ToolInventory.equipped()
	local current = if inHand then table.find(tools, inHand) or 0 else 0
	local nextIndex
	if current == 0 then
		nextIndex = if direction > 0 then 1 else #tools
	else
		nextIndex = (current - 1 + direction) % #tools + 1
	end
	ToolInventory.toggle(tools[nextIndex])
end

local function bindKeys(screen: ScreenGui)
	ContextActionService:BindAction("ToolBeltSlot", function(_, inputState, input)
		if screen.Enabled and inputState == Enum.UserInputState.Begin then
			local index = table.find(KEYS, input.KeyCode)
			local pouch = index and pouches[index]
			if pouch and pouch.tool then
				ToolInventory.toggle(pouch.tool)
			end
		end
		return Enum.ContextActionResult.Sink
	end, false, table.unpack(KEYS))

	ContextActionService:BindAction("ToolBeltBuckle", function(_, inputState)
		if screen.Enabled and inputState == Enum.UserInputState.Begin and callbacks.onBuckle then
			callbacks.onBuckle()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.B)

	ContextActionService:BindAction("ToolBeltCycle", function(_, inputState, input)
		if screen.Enabled and inputState == Enum.UserInputState.Begin then
			cycle(if input.KeyCode == Enum.KeyCode.ButtonR1 then 1 else -1)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1)
end

-- options.onBuckle(): buckle pressed. options.onLockedPouch(entry): a locked pouch was pressed.
function ToolBelt.start(options: { onBuckle: (() -> ())?, onLockedPouch: ((any) -> ())? }?)
	callbacks = options or {}
	local screen = UIStyle.screen("ToolBelt", 2)
	local holder = create("Frame", {
		Name = "Belt",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
		Size = UDim2.fromOffset(610, 96),
		Parent = screen,
	})
	UIStyle.autoScale(holder)
	makeStrap(holder)

	local row = create("Frame", {
		Name = "Row",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = holder,
	}, {
		create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	makeBuckle(row)
	for index = 1, POUCH_COUNT do
		table.insert(pouches, makePouch(index, row))
	end

	ToolInventory.Changed:Connect(refresh)
	refresh()
	bindKeys(screen)
end

return ToolBelt
