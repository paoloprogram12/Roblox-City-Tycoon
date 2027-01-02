local player = game:GetService("Players").LocalPlayer
local Storage = game:GetService("ReplicatedStorage")
local Shared = Storage.Shared
local Style = require(Shared.UIStyle)
local Catalog = require(Shared.BuildingCatalog)
local RoadCatalog = require(Shared.RoadCatalog)
local RoadGrid = require(Shared.RoadGrid)
local RoadLook = require(Shared.RoadLook)
local Panel = require(script.Parent.Panel)
local Art = require(script.Parent.Artwork)
local create, colors = Style.create, Style.Colors

-- The tray, and the red rim on its left, right and bottom: wide enough for the bolts to sit in the
-- middle of it.
local TRAY, TOP, RIM = Vector2.new(596,284), 90, 36

local BuildMenu = {}
local holder, box

local function tile(parent, name, x, y, w, h, color, click)
	local obj = create(if click then "TextButton" else "Frame", {
		Name = name, AnchorPoint = Vector2.new(.5,.5), Position = UDim2.fromOffset(x+w/2,y+h/2),
		Size = UDim2.fromOffset(w,h), BackgroundColor3 = Color3.fromHex(color), Parent = parent,
	}, {Style.corner(12), Style.outline(3)})
	if click then
		obj.Text, obj.AutoButtonColor = "", false
		Style.pressable(obj)
		obj.Activated:Connect(click)
	end
	return obj
end

local function label(parent, text, x, y, w, h, size, color, left)
	return Style.text({
		Text = text, TextSize = size, TextColor3 = color or colors.White,
		TextXAlignment = if left then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(x,y), Size = UDim2.fromOffset(w,h), Parent = parent,
	})
end

local function selectFace(face, selected)
	face.BackgroundColor3 = if selected then colors.Orange else Color3.fromHex("704029")
	face.UIStroke.Color = if selected then colors.Gold else colors.Outline
end

-- A short path with a junction, drawn with the same corners as a finished plot.
local function roadPreview(view, kind)
	local n = RoadGrid.PATCH
	local size = n * RoadGrid.CELL
	local finish = RoadCatalog.letter(kind, #kind.steps)
	RoadLook.draw(view, CFrame.new(-size/2,0,-size/2), n,n,0,0,function(x,z)
		if (z >= 5 and z <= 7 and x >= 1 and x <= 14) or (x >= 4 and x <= 6 and z >= 1 and z <= 12)
			or (z >= 10 and z <= 12 and x >= 4 and x <= 13) then
			return finish
		end
		return nil
	end)
	return CFrame.lookAt(Vector3.new(.23,1,.49)*size*1.68, Vector3.zero)
end

local function preview(parent, entry, road)
	local view = create("ViewportFrame", {
		Name = "Preview", BackgroundTransparency = 1, Size = UDim2.fromScale(1,1),
		-- Lit from the camera's side: from behind, the front of a building is all shadow.
		Ambient = Color3.fromRGB(172,168,165), LightColor = Color3.fromRGB(255,250,240),
		LightDirection = Vector3.new(.35,-.9,1), Parent = parent,
	})
	local camera = create("Camera", {FieldOfView = 38, Parent = view})
	view.CurrentCamera = camera
	if road then
		camera.CFrame = roadPreview(view, entry)
	else
		local model = Storage.Buildings[entry.model]:Clone()
		model.Parent = view
		local cf, size = model:GetBoundingBox()
		local edge = math.max(size.X,size.Z) * 1.14
		local thickness = edge * .05
		create("Part", {
			Name = "Lawn", Anchored = true, Color = Color3.fromHex("88B954"),
			Size = Vector3.new(edge,thickness,edge),
			Position = cf.Position - Vector3.yAxis * ((size.Y + thickness)/2), Parent = view,
		})
		local eye = Vector3.new(-.48,.33,-.93).Unit * math.max(edge*2.13,size.Y*2.62)
		local focus = cf.Position - Vector3.yAxis * edge * .115
		camera.CFrame = CFrame.lookAt(focus + eye, focus)
	end
	return view
end

function BuildMenu.close()
	holder.Visible = false
end

function BuildMenu.toggle()
	if holder.Visible then BuildMenu.close() else Panel.show(holder, box) end
end

function BuildMenu.start(pickBuilding, pickRoad)
	local body
	holder, box, body = Panel.create("BuildMenu", "BUILD", BuildMenu.close, nil, function(header)
		Art.icon(header, "HammerAndNails", UDim2.fromOffset(75,37), 55)
		label(header,"BUILD",110,8,130,58,36,colors.Cream,true)
	end, Vector2.new(TRAY.X + RIM*2, TOP + TRAY.Y + RIM))
	local tray = tile(body,"Tray",RIM,TOP,TRAY.X,TRAY.Y,"412A21")
	local stage = tile(tray,"Stage",223,12,361,195,"89CDD5")
	local sky = create("Frame", { Name = "Sky", BackgroundTransparency = 1, Size = UDim2.fromScale(1,1), Parent = stage })
	for _, point in {Vector2.new(45,81),Vector2.new(298,23)} do
		for _, puff in {{50,10,0},{26,16,-5}} do
			create("Frame", {
				AnchorPoint = Vector2.new(.5,.5), Position = UDim2.fromOffset(point.X,point.Y+puff[3]),
				Size = UDim2.fromOffset(puff[1],puff[2]), BackgroundColor3 = Color3.fromHex("FFF5D8"),
				BorderSizePixel = 0, Parent = sky,
			}, {Style.corner(8)})
		end
	end
	local footer = tile(tray,"Details",223,217,361,55,"75412A")
	local action = tile(footer,"Pick",241,6,113,43,"76C832",function()
		local id = stage:GetAttribute("Selection")
		if stage:GetAttribute("Road") then pickRoad(id) else pickBuilding(id) end
	end)
	local verb = label(action,"Place",0,0,113,43,22)
	local cost = label(footer,"",6,1,230,53,16,colors.Cream)
	cost.TextWrapped = true
	local name = label(stage,"",12,5,337,32,24,colors.White,true)
	name.ZIndex = 3
	local levels = create("Frame", {
		Name = "Levels", BackgroundTransparency = 1, Position = UDim2.fromOffset(287,40),
		Size = UDim2.fromOffset(62,150), ZIndex = 3, Parent = stage,
	})
	local current, view
	local level = {} -- the last one you picked, by `home`
	local function refresh()
		if not current then return end
		if stage:GetAttribute("Road") then
			cost.Text, cost.TextColor3 = current.how, colors.Cream
			return
		end
		local short = Catalog.missing(current,player:FindFirstChild("Materials"))
		cost.TextColor3 = if next(short) then Color3.fromHex("FFD09C") else colors.Cream
		cost.Text = if next(short) then "Need " .. Catalog.costText(current,short) else Catalog.costText(current)
	end
	local function show(entry, road)
		if current == entry then return end
		current = entry
		if view then view:Destroy() end
		stage:SetAttribute("Selection",entry.id)
		stage:SetAttribute("Road",road)
		stage.BackgroundColor3 = Color3.fromHex(if road then "85B566" else "83C9DC")
		name.Text = if road then entry.name .. " road" else entry.name
		sky.Visible = not road
		local choices = not road and Catalog.menuLevels[entry.home]
		levels.Visible = choices ~= nil and choices ~= false
		for i, button in levels:GetChildren() do
			button.Visible = choices and choices[i] ~= nil or false
			selectFace(button,i == entry.level)
		end
		verb.Text = if road then "Paint" else "Place"
		view = preview(stage,entry,road)
		if not road then
			view.Position = UDim2.fromOffset(0,7)
			view.Size = UDim2.new(1,if levels.Visible then -58 else 0,1,-12)
		end
		refresh()
	end
	for i in Catalog.menuLevels.Shack do -- shacks have the most
		local button = tile(levels,"Level"..i,0,(i-1)*50,61,40,"704029",function()
			level[current.home] = i
			show(Catalog.menuLevels[current.home][i],false)
		end)
		label(button,"Lv "..i,0,0,61,40,18)
	end

	local tabs, lists, selected = {}, {}, {}
	local function choose(category)
		for key,list in lists do
			list.Visible = key == category
			selectFace(tabs[key],key == category)
		end
		local entry = selected[category]
		for _, row in lists[category]:GetChildren() do
			if row:IsA("TextButton") then selectFace(row,row.Name == entry.id) end
		end
		local choices = category ~= "Roads" and Catalog.menuLevels[entry.home]
		show(if choices then choices[level[entry.home] or 1] else entry,category == "Roads")
	end
	for _, category in {"Buildings","Roads"} do
		local road = category == "Roads"
		local entries = if road then RoadCatalog.list else Catalog.list
		local tab = tile(body,category.."Tab",if road then 447 else 252,13,if road then 141 else 181,50,"704029",function()
			choose(category)
		end)
		tabs[category] = tab
		Art.icon(tab,category,UDim2.fromOffset(29,25),39)
		label(tab,category,52,0,if road then 82 else 121,50,22,nil,true)
		local list = create("ScrollingFrame", {
			Name = category, Position = UDim2.fromOffset(3,4), Size = UDim2.fromOffset(216,276),
			CanvasSize = UDim2.fromOffset(0,#entries*67+8), BackgroundTransparency = 1,
			ScrollingDirection = Enum.ScrollingDirection.Y, BorderSizePixel = 0, ScrollBarThickness = 4,
			ScrollBarImageColor3 = colors.Gold, Parent = tray,
		})
		lists[category] = list
		for i, entry in entries do
			local function pick()
				selected[category] = entry
				choose(category)
			end
			local row = tile(list,entry.id,9,9+(i-1)*67,198,56,"503A32",if entry.unlocked then pick else nil)
			local icon = if not entry.unlocked then "Lock" elseif road then "Roads" elseif entry.shop then "Lantern" else "Buildings"
			Art.icon(row,icon,UDim2.fromOffset(28,28),40)
			label(row,entry.name,55,3,142,27,20,if entry.unlocked then colors.White else colors.Cream,true)
			local info = if not entry.unlocked then "Locked" elseif road then entry.cost elseif entry.shop then "Tool shop" elseif entry.hiring then ({ "Hire a worker", "Hire 3 workers", "Hire 5 workers" })[entry.hiring] elseif entry.paint then "Free paint" else "Earns rent"
			label(row,info,55,28,138,23,15,colors.Cream,true)
			if entry.unlocked and not selected[category] then selected[category] = entry end
		end
	end
	choose("Buildings")
	task.spawn(function()
		local materials = player:WaitForChild("Materials")
		local function watch(value)
			if value:IsA("IntValue") then value.Changed:Connect(refresh) end
			refresh()
		end
		materials.ChildAdded:Connect(watch)
		for _, value in materials:GetChildren() do watch(value) end
	end)
end

return BuildMenu
