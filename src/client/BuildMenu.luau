local player = game:GetService("Players").LocalPlayer
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Style = require(ReplicatedStorage.Shared.UIStyle)
local Catalog = require(ReplicatedStorage.Shared.BuildingCatalog)
local PlotGrid = require(ReplicatedStorage.Shared.PlotGrid)
local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
local RoadLook = require(ReplicatedStorage.Shared.RoadLook)
local Panel = require(script.Parent.Panel)
local Art = require(script.Parent.Artwork)
local create = Style.create
local colors = Style.Colors

local BuildMenu = {}
local holder, box
local onPick -- called with the building's ID when an unlocked card is clicked
local onPickRoad -- the same for the kinds of road

local function label(parent, text, y, size, color)
	return Style.text({
		Text = text,
		TextSize = size,
		TextColor3 = color or colors.White,
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.new(1, 0, 0, size + 6),
		Parent = parent,
	})
end

local function preview(card, building)
	local name = building.name
	local view = create("ViewportFrame", {
		Name = "Preview",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, if name == "Shack" then 25 else 38),
		Size = UDim2.fromOffset(178, 144),
		Ambient = Color3.fromRGB(190, 181, 176),
		LightDirection = Vector3.new(-1, -2, -2),
		LightColor = Color3.fromRGB(255, 242, 219),
		Parent = card,
	})
	local camera = create("Camera", {
		FieldOfView = 31,
		CFrame = CFrame.lookAt(Vector3.new(24, 15, 44), Vector3.zero),
		Parent = view,
	})
	view.CurrentCamera = camera
	if name == "Shack" or building.shop then
		local function show(entry)
			local previous = view:FindFirstChildOfClass("Model")
			if previous then previous:Destroy() end
			local model = ReplicatedStorage.Buildings[entry.model]:Clone()
			model.Parent = view
			local cf, size = model:GetBoundingBox()
			local eye = Vector3.new(-.48,.33,-.93).Unit * math.max(size.X*2.14, size.Y*2.75)
			camera.CFrame = CFrame.lookAt(cf.Position+eye,cf.Position)
			card:SetAttribute("BuildingId",entry.id)
		end
		camera.FieldOfView = 38
		if building.shop then
			view.Size = UDim2.fromOffset(178, 126)
			show(building)
			return
		end
		view.Position = UDim2.fromOffset(0, 34)
		view.Size = UDim2.fromOffset(178, 96)
		local tabs = {}
		local function selectLevel(index)
			show(Catalog.menuShacks[index])
			for i, tab in tabs do
				tab.BackgroundColor3 = if i == index then colors.Orange else colors.Outline
			end
		end
		for i in Catalog.menuShacks do
			local tab = create("TextButton", {
				Name = "Level" .. i, Text = "Lv " .. i, Font = Style.Font, TextSize = 17,
				TextColor3 = colors.White, Size = UDim2.fromOffset(48, 28),
				Position = UDim2.fromOffset(11 + (i-1)*54,131), ZIndex = 3, Parent = card,
			}, {Style.corner(7), Style.outline(2)})
			tabs[i] = tab
			tab.Activated:Connect(function() selectLevel(i) end)
		end
		selectLevel(1)
		return
	end

	-- Muted silhouettes distinguish upcoming buildings without promising a final design.
	local function block(x, y, z, w, h, d, hex, tilt)
		create("Part", {
			Anchored = true,
			Size = Vector3.new(w, h, d),
			CFrame = CFrame.new(x, y, z) * CFrame.Angles(0, 0, math.rad(tilt or 0)),
			Color = Color3.fromHex(hex),
			Material = Enum.Material.SmoothPlastic,
			Parent = view,
		})
	end
	if name == "House" then
		block(0, -3, 0, 20, 13, 16, "856D5C")
		block(6, 6, -3, 3, 9, 4, "705846")
		for _, side in {-1, 1} do
			block(side * 5.5, 6, 0, 14, 2, 19, "50423D", -side * 31)
			block(side * 6, -2, 8, 4, 4, 0.5, "382D29")
		end
		block(0, -5, 8, 5, 9, 0.6, "493B34")
	else
		block(0, 0, 0, 17, 22, 13, "79665A")
		for floor = -1, 1 do
			block(0, floor * 7 + 4, 0, 19, 1, 15, "473A34")
			for column = -1, 1 do
				block(column * 5, floor * 7, 6.5, 3, 4, 0.5, "342C29")
			end
		end
	end
end

local function card(parent, building)
	local name, index, locked = building.name, building.order, not building.unlocked
	local frame = create("Frame", {
		Name = name,
		Position = UDim2.fromOffset(15 + (index - 1) * 192, 16),
		Size = UDim2.fromOffset(178, 244),
		Parent = parent,
	}, {
		Style.corner(14),
		Style.outline(3, if locked then Color3.fromHex("A78C78") else colors.Orange),
	})
	Art.fill(frame, if locked then "443531" else "73432A")
	label(frame, name, 8, 26, if locked then colors.Cream else colors.White)
	preview(frame, building)
	if locked then
		Art.icon(frame, "Lock", UDim2.fromOffset(89, 143), 52)
		label(frame, "Locked", 188, 23, colors.Cream)
	else
		local tag = create("Frame", {
			Name = "Price",
			Position = UDim2.fromOffset(18, 168),
			Size = UDim2.fromOffset(142, 36),
			Parent = frame,
		}, { Style.corner(10), Style.outline(3) })
		Art.fill(tag, "97DE29")
		local price = label(tag, Catalog.costText(building), 4, 20)
		-- Long material lists shrink to fit the tag.
		price.TextScaled = true
		price.Size = UDim2.new(1, -12, 1, -8)
		price.Position = UDim2.fromOffset(6, 4)
		-- Players can still preview the footprint before they have the materials.
		task.spawn(function()
			local materials = player:WaitForChild("Materials")
			local function refreshPrice()
				local short = Catalog.missing(building, materials)
				if next(short) then
					tag.UIGradient.Enabled = false
					tag.BackgroundColor3 = Color3.fromHex("A04A31")
					price.Text = "Need " .. Catalog.costText(building, short)
				else
					tag.UIGradient.Enabled = true
					tag.BackgroundColor3 = colors.White
					price.Text = Catalog.costText(building)
				end
			end
			for _, value in materials:GetChildren() do
				if value:IsA("IntValue") then
					value.Changed:Connect(refreshPrice)
				end
			end
			refreshPrice()
		end)
		label(frame, if building.shop then "Your tool shop" else "Earns rent", 208, 22, Color3.fromHex("B1F52E"))

		-- Invisible button over the whole card: clicking it enters build mode.
		local pick = create("TextButton", {
			Name = "Pick",
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Parent = frame,
		})
		pick.MouseEnter:Connect(function()
			frame.UIStroke.Color = colors.Gold
		end)
		pick.MouseLeave:Connect(function()
			frame.UIStroke.Color = colors.Orange
		end)
		pick.Activated:Connect(function()
			if onPick then
				onPick(frame:GetAttribute("BuildingId") or building.id)
			end
		end)
	end
end

-- A bend and a crossing of finished road, on grass.
local ROAD_SAMPLE = {
	"..##....",
	"..##....",
	"########",
	"########",
	"..##....",
	"..#####.",
	"...####.",
	"........",
}

local function roadCard(parent, kind, index)
	local frame = create("Frame", {
		Name = kind.id, Position = UDim2.fromOffset(15 + (index - 1) * 192, 16), Size = UDim2.fromOffset(178, 244), Parent = parent,
	}, { Style.corner(14), Style.outline(3, if kind.unlocked then colors.Orange else Color3.fromHex("A78C78")) })
	Art.fill(frame, if kind.unlocked then "73432A" else "443531")
	label(frame, kind.name, 8, 26, if kind.unlocked then colors.White else colors.Cream)
	if not kind.unlocked then
		Art.icon(frame, "Lock", UDim2.fromOffset(89, 118), 52)
		label(frame, "Coming soon", 188, 21, colors.Cream)
		return
	end

	local view = create("ViewportFrame", {
		Name = "Preview", BackgroundColor3 = Color3.fromRGB(110, 161, 89), Position = UDim2.fromOffset(17, 42), Size = UDim2.fromOffset(144, 118),
		Ambient = Color3.fromRGB(190, 185, 180), LightColor = Color3.fromRGB(255, 244, 224), LightDirection = Vector3.new(-1, -2, -1), Parent = frame,
	}, { Style.corner(10), Style.outline(3) })
	local size = #ROAD_SAMPLE * PlotGrid.CELL
	local finished = RoadCatalog.letter(kind, #kind.steps)
	for x = 0, 1 do
		for z = 0, 1 do
			RoadLook.draw(view, CFrame.new(-size / 2, 0, -size / 2), #ROAD_SAMPLE, #ROAD_SAMPLE, x, z, function(cellX, cellZ)
				return if string.sub(ROAD_SAMPLE[cellZ + 1], cellX + 1, cellX + 1) == "#" then finished else nil
			end)
		end
	end
	view.CurrentCamera = create("Camera", { FieldOfView = 30, CFrame = CFrame.lookAt(Vector3.new(0, 52, 22), Vector3.zero), Parent = view })

	local tag = create("Frame", {
		Name = "Price", Position = UDim2.fromOffset(18, 170), Size = UDim2.fromOffset(142, 34), Parent = frame,
	}, { Style.corner(10), Style.outline(3) })
	Art.fill(tag, "97DE29")
	label(tag, kind.cost, 4, 20)
	label(frame, "Paint it anywhere", 209, 18, colors.Cream)
	local pick = create("TextButton", { Name = "Pick", Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = frame })
	pick.MouseEnter:Connect(function()
		frame.UIStroke.Color = colors.Gold
	end)
	pick.MouseLeave:Connect(function()
		frame.UIStroke.Color = colors.Orange
	end)
	pick.Activated:Connect(function()
		if onPickRoad then
			onPickRoad(kind.id)
		end
	end)
end

function BuildMenu.close()
	holder.Visible = false
end

function BuildMenu.toggle()
	if holder.Visible then
		BuildMenu.close()
	else
		Panel.show(holder, box)
	end
end

function BuildMenu.start(pickCallback, pickRoadCallback)
	onPick, onPickRoad = pickCallback, pickRoadCallback
	local body
	holder, box, body = Panel.create("BuildMenu", "BUILD", BuildMenu.close)
	local tray = create("Frame", {
		Name = "Tray",
		Position = UDim2.fromOffset(24, 92),
		Size = UDim2.fromOffset(592, 276),
		Parent = body,
	}, { Style.corner(16), Style.outline(3) })
	Art.fill(tray, "3B2C26")
	-- Scrolls sideways once there are more cards than fit.
	local function makeRow(name, count)
		return create("ScrollingFrame", {
			Name = name,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			CanvasSize = UDim2.fromOffset(16 + count * 192, 0),
			ScrollingDirection = Enum.ScrollingDirection.X,
			ScrollBarThickness = 8,
			ScrollBarImageColor3 = colors.Orange,
			Parent = tray,
		})
	end
	local rows = { Buildings = makeRow("Buildings", #Catalog.list), Roads = makeRow("Roads", #RoadCatalog.list) }
	for _, building in Catalog.list do
		card(rows.Buildings, building)
	end
	for index, kind in RoadCatalog.list do
		roadCard(rows.Roads, kind, index)
	end

	-- One tab on each side of the title.
	local tabs = {}
	local function choose(name)
		for each, row in rows do
			row.Visible = each == name
			tabs[each].BackgroundColor3 = if each == name then colors.Orange else Color3.fromHex("8E1F14")
		end
	end
	for name, x in { Buildings = 34, Roads = 466 } do
		tabs[name] = create("TextButton", {
			Name = name .. "Tab", Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x + 60, 36), Size = UDim2.fromOffset(if name == "Roads" then 96 else 124, 42), Parent = body,
		}, { Style.corner(12), Style.outline(3) })
		Style.pressable(tabs[name])
		Style.text({ Text = name, TextSize = 21, Size = UDim2.fromScale(1, 1), Parent = tabs[name] })
		tabs[name].Activated:Connect(function()
			choose(name)
		end)
	end
	choose("Buildings")
end

return BuildMenu
