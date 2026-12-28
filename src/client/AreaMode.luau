-- Picking which part of your plot a lumberjack or miner clears: your plot from above, with a green square to
-- put down. For the wrecking crew you click one of your buildings instead, and then confirm.
-- HiringUI starts it, and the server checks and keeps what you picked (server/Workers).
--
-- PC:    click to choose · R changes the size · WASD moves · scroll zooms · hold right mouse to turn · Q cancel
-- Touch: drag to move (the square stays in the middle) · pinch to zoom · buttons on screen
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local BuildingCatalog = require(ReplicatedStorage.Shared.BuildingCatalog)
local HiringCatalog = require(ReplicatedStorage.Shared.HiringCatalog)
local PlotGrid = require(ReplicatedStorage.Shared.PlotGrid)
local Style = require(ReplicatedStorage.Shared.UIStyle)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local Art = require(script.Parent.Artwork)
local BuildMode = require(script.Parent.BuildMode)
local HUD = require(script.Parent.HUD)

local create, colors = Style.create, Style.Colors
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local PITCH = math.rad(60)
local START_ZOOM, MIN_ZOOM, MAX_ZOOM = 110, 35, 420
local GOOD, EMPTY, OTHERS = Color3.fromRGB(147, 235, 64), Color3.fromRGB(255, 70, 70), Color3.fromRGB(255, 208, 60)
local COUNT_EVERY = 0.15 -- seconds between counting what's inside again

local AreaMode = {}

local active = false
local sizeIndex = 1 -- kept for next time
local state: any = {}
local screen, holder, title, detail, sizeText, choose, guideText, icon
local sizePanel, sizeButton, guidePanel, chooseText -- hidden or changed for buildings

------------------------------------------------------------------------------------------
-- The bar at the bottom
------------------------------------------------------------------------------------------

local function panel(parent, x, y, w, h, color, radius, stroke)
	return Art.fill(create("Frame", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), Parent = parent,
	}, { Style.corner(radius), Style.outline(stroke) }), color)
end

local function button(parent, name, text, key, x, width, color, onClick)
	local face = create("TextButton", {
		Name = name, Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x + width / 2, 48), Size = UDim2.fromOffset(width, 56),
		BackgroundColor3 = Color3.fromHex(color), Parent = parent,
	}, { Style.corner(13), Style.outline(3) })
	local caption = Style.text({ Text = text, TextSize = 23, Size = UDim2.fromScale(1, 1), Parent = face })
	if key then
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		local badge = panel(face, 10, 13, 30, 30, "FFDA91", 7, 2)
		badge.Visible = not touch
		Style.text({ Text = key, Stroke = 0, TextSize = 19, TextColor3 = colors.Outline, Size = UDim2.fromScale(1, 1), Parent = badge })
		caption.Position = UDim2.fromOffset(if touch then 0 else 17, 0)
	end
	Style.pressable(face)
	face.Activated:Connect(onClick)
	return face, caption
end

local function makeBar()
	screen = Style.screen("AreaModeUI", 5)
	screen.Enabled = false
	holder = create("Frame", {
		Name = "Bar", BackgroundTransparency = 1, Active = true,
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.fromOffset(790, 134), Parent = screen,
	})
	Style.autoScale(holder)
	local size = panel(holder, 18, 0, 160, 51, "8B502B", 14, 3)
	sizePanel = size
	sizeText = Style.text({ Text = "", TextSize = 17, TextColor3 = colors.Gold, Size = UDim2.new(1, 0, 0, 36), Parent = size })
	local guide = panel(holder, 188, 0, 584, 51, "47291C", 15, 3)
	guidePanel = guide
	guideText = Style.text({
		Text = "",
		TextSize = 17, TextColor3 = colors.Cream, Size = UDim2.new(1, 0, 0, 36), Parent = guide,
	})
	local body = panel(holder, 0, 38, 790, 96, "F4B400", 21, 4)
	panel(body, 9, 9, 772, 78, "4A2348", 15, 3)
	icon = create("Frame", { Name = "Icon", BackgroundTransparency = 1, Size = UDim2.fromOffset(98, 96), Parent = body })
	title = Style.text({ Text = "", TextSize = 26, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(88, 20), Size = UDim2.fromOffset(230, 29), Parent = body })
	detail = Style.text({ Text = "", TextSize = 18, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(88, 47), Size = UDim2.fromOffset(230, 27), Parent = body })
	sizeButton = button(body, "Size", "Size", "R", 330, 124, "F5802D", function()
		AreaMode.resize()
	end)
	choose, chooseText = button(body, "Choose", "Choose", nil, 466, 154, "75CF31", function()
		AreaMode.finish()
	end)
	button(body, "Cancel", "Cancel", "Q", 632, 138, "E84332", function()
		AreaMode.stop(nil)
	end)
end

local function overBar(point: Vector2): boolean
	local at = point - holder.AbsolutePosition
	return at.X >= 0 and at.Y >= 0 and at.X <= holder.AbsoluteSize.X and at.Y <= holder.AbsoluteSize.Y
end

------------------------------------------------------------------------------------------
-- The square
------------------------------------------------------------------------------------------

-- How many of each kind are inside, and altogether.
local function thingsIn(cellX: number, cellZ: number, size: number): ({ [string]: number }, number)
	local corner, counts, total = PlotGrid.corner(state.ground), {}, 0
	local x, z, long = cellX * PlotGrid.CELL, cellZ * PlotGrid.CELL, size * PlotGrid.CELL
	for _, model in state.plot.Resources:GetChildren() do
		local kind = model:GetAttribute("Kind") or ""
		if state.kinds[kind] and not model:GetAttribute("Broken") then
			local at = corner:PointToObjectSpace(model:GetPivot().Position)
			if at.X >= x and at.X <= x + long and at.Z >= z and at.Z <= z + long then
				counts[kind] = (counts[kind] or 0) + 1
				total += 1
			end
		end
	end
	return counts, total
end

-- A see-through square on the ground with a bright edge. Returns a function that moves it.
local function makeSquare(color: Color3, fill: number): (number, number, number, Color3) -> ()
	local parts = {}
	for i = 1, 5 do
		parts[i] = create("Part", {
			Name = "Area", Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
			Material = Enum.Material.Neon, Color = color, Transparency = if i == 1 then fill else 0.1, Parent = state.folder,
		})
	end
	return function(cellX, cellZ, size, tint)
		local long = size * PlotGrid.CELL
		local middle = PlotGrid.center(state.ground, cellX, cellZ, size, size)
		parts[1].Size, parts[1].CFrame = Vector3.new(long, 0.1, long), middle * CFrame.new(0, 0.08, 0)
		for i, way in { Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 0, -1) } do
			local edge = parts[i + 1]
			edge.Size = if way.X ~= 0 then Vector3.new(0.7, 1.2, long + 0.7) else Vector3.new(long + 0.7, 1.2, 0.7)
			edge.CFrame = middle * CFrame.new(way * long / 2 + Vector3.new(0, 0.6, 0))
		end
		for _, part in parts do
			part.Color = tint
		end
	end
end

local function clampFocus(point: Vector3): Vector3
	local corner = PlotGrid.corner(state.ground)
	local at = corner:PointToObjectSpace(point)
	return corner:PointToWorldSpace(Vector3.new(math.clamp(at.X, 0, state.ground.Size.X), 0, math.clamp(at.Z, 0, state.ground.Size.Z)))
end

local function pan(direction: Vector3)
	state.focus = clampFocus(state.focus + CFrame.Angles(0, state.yaw, 0):VectorToWorldSpace(direction))
end

local function nameOf(model: Model): string
	local entry = BuildingCatalog.byId[model:GetAttribute("BuildingId")]
	return if entry then entry.name else "Building"
end

local function touching(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

-- The finished building under this point of the screen.
local function buildingAt(x: number, y: number): Model?
	local ray = camera:ViewportPointToRay(x, y)
	local params = RaycastParams.new()
	params.FilterType, params.FilterDescendantsInstances = Enum.RaycastFilterType.Include, { state.plot.Buildings }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 2000, params)
	local model = hit and hit.Instance :: Instance?
	while model and model.Parent ~= state.plot.Buildings do
		model = model.Parent
	end
	return if model and model:GetAttribute("Finished") then model :: Model else nil
end

-- Shows which building you point at (white) and which one you picked (red).
local function updateBuilding()
	local hover
	if touching() then
		hover = buildingAt(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)
	else
		local mouse = UserInputService:GetMouseLocation()
		hover = if overBar(mouse - GuiService:GetGuiInset()) then nil else buildingAt(mouse.X, mouse.Y)
	end
	if state.picked and not state.picked.Parent then
		state.picked = nil
	end
	local picked = state.picked
	state.hover = hover
	state.hoverLight.Adornee = if hover ~= picked then hover else nil
	state.pickedLight.Adornee = picked
	local shown = picked or hover
	if not shown then
		detail.Text = "No building picked yet"
	elseif shown:GetAttribute("Tenancy") == "taken" then
		detail.Text = nameOf(shown) .. "   •   Someone lives here!"
	else
		detail.Text = nameOf(shown)
	end
	detail.TextColor3 = if shown and shown:GetAttribute("Tenancy") == "taken" then Color3.fromHex("FFAA87") else colors.Cream
	chooseText.Text = if touching() and not picked then "Pick this" else "Tear down"
	choose.BackgroundColor3 = Color3.fromHex(if picked or (touching() and hover) then "F5802D" else "806E62")
	if picked then
		local back = {}
		local entry = BuildingCatalog.byId[picked:GetAttribute("BuildingId")]
		for _, material in if entry then BuildingCatalog.MATERIALS else {} do
			local amount = (entry.cost[material] or 0) // 2
			if amount > 0 then
				table.insert(back, `{amount} {material}`)
			end
		end
		guideText.Text = if #back > 0 then `You get back {table.concat(back, ", ")}` else "Press Tear down to start"
	else
		guideText.Text = if touching() then "Drag to move   •   Pinch to zoom   •   Tap Pick this"
			else "Click on a building   •   WASD move   •   Scroll zoom   •   Right-drag turn"
	end
end

local function update(deltaTime: number)
	if not UserInputService:GetFocusedTextBox() then
		local direction = Vector3.zero
		for key, way in BuildMode.MOVE_KEYS do
			if UserInputService:IsKeyDown(key) then
				direction += way
			end
		end
		if direction.Magnitude > 0 then
			pan(direction.Unit * state.zoom * 1.1 * deltaTime)
		end
	end
	local orbit = CFrame.Angles(0, state.yaw, 0) * CFrame.Angles(-PITCH, 0, 0)
	camera.CFrame = CFrame.lookAt(state.focus + orbit:VectorToWorldSpace(Vector3.new(0, 0, state.zoom)), state.focus)

	if state.words.building then
		updateBuilding()
		return
	end
	local aim = state.focus
	if UserInputService.PreferredInput ~= Enum.PreferredInput.Touch then
		local mouse = UserInputService:GetMouseLocation()
		if overBar(mouse - GuiService:GetGuiInset()) then
			aim = state.aim or aim
		else
			local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
			local distance = (PlotGrid.corner(state.ground).Position.Y - ray.Origin.Y) / math.min(ray.Direction.Y, -1e-3)
			aim = ray.Origin + ray.Direction * distance
		end
	end
	state.aim = aim

	local size = HiringCatalog.AREAS[sizeIndex]
	local cellX, cellZ = PlotGrid.snap(state.ground, aim, size, size)
	local moved = cellX ~= state.x or cellZ ~= state.z or size ~= state.size
	if moved or os.clock() >= state.countAt then
		if moved then
			state.x, state.z, state.size = cellX, cellZ, size
		end
		if os.clock() >= state.countAt then
			state.countAt = os.clock() + COUNT_EVERY
			local counts
			counts, state.inside = thingsIn(cellX, cellZ, size)
			detail.Text = if state.inside == 0 then `No {state.words.things} here` else HiringCatalog.countText(counts)
			detail.TextColor3 = if state.inside == 0 then Color3.fromHex("FFAA87") else colors.Cream
			choose.BackgroundColor3 = Color3.fromHex(if state.inside == 0 then "806E62" else "75CF31")
		end
		state.square(cellX, cellZ, size, if state.inside == 0 then EMPTY else GOOD)
		sizeText.Text = size * PlotGrid.CELL .. " × " .. size * PlotGrid.CELL .. " studs"
	end
end

function AreaMode.resize()
	if active and not state.words.building then
		sizeIndex = sizeIndex % #HiringCatalog.AREAS + 1
		state.countAt = 0
	end
end

function AreaMode.finish()
	if not active then
		return
	end
	if state.words.building then
		if state.picked then
			AreaMode.stop(state.picked)
		elseif touching() and state.hover then
			state.picked = state.hover
		else
			HUD.toast("Pick a building first")
		end
		return
	end
	if select(2, thingsIn(state.x, state.z, state.size)) == 0 then
		HUD.toast(`There are no {state.words.things} there`)
		return
	end
	AreaMode.stop({ x = state.x, z = state.z, size = state.size })
end

------------------------------------------------------------------------------------------
-- Starting and stopping
------------------------------------------------------------------------------------------

local function connect(signal: RBXScriptSignal, callback: (...any) -> ())
	table.insert(state.connections, signal:Connect(callback))
end

local function bindInput()
	connect(UserInputService.InputBegan, function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			if not overBar(UserInputService:GetMouseLocation() - GuiService:GetGuiInset()) then
				if state.words.building then
					state.picked = state.hover
				else
					AreaMode.finish()
				end
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			state.turning = true
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
		elseif input.KeyCode == Enum.KeyCode.R then
			AreaMode.resize()
		elseif input.KeyCode == Enum.KeyCode.Q then
			AreaMode.stop(nil)
		end
	end)
	connect(UserInputService.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			state.turning = false
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
	end)
	connect(UserInputService.InputChanged, function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseMovement and state.turning then
			state.yaw -= input.Delta.X * 0.008
		elseif input.UserInputType == Enum.UserInputType.MouseWheel and not processed then
			state.zoom = math.clamp(state.zoom - input.Position.Z * 10, MIN_ZOOM, MAX_ZOOM)
		end
	end)
	connect(UserInputService.TouchPan, function(touches, total, _, phase, processed)
		if processed or #touches ~= 1 then
			return
		end
		if phase == Enum.UserInputState.Begin or not state.panLast then
			state.panLast = total
		end
		local by = total - state.panLast
		state.panLast = total
		pan(Vector3.new(-by.X, 0, -by.Y) * (state.zoom / 500))
	end)
	connect(UserInputService.TouchPinch, function(_, scale, _, phase, processed)
		if processed then
			return
		end
		if phase == Enum.UserInputState.Begin or not state.pinchStart then
			state.pinchStart = state.zoom
		end
		state.zoom = math.clamp(state.pinchStart / scale, MIN_ZOOM, MAX_ZOOM)
	end)
end

-- `worker` is who it's for and `others` everybody else, as the server sent them to HiringUI.
-- `onDone` gets the area (or the building), or nil if you cancelled.
function AreaMode.start(plot: Model, worker: any, others: { any }, onDone: (any?) -> ())
	if active then
		AreaMode.stop(nil)
	end
	BuildMode.stop()
	if not screen then
		makeBar()
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if humanoid then
		humanoid:UnequipTools()
	end
	active = true
	BuildMode.other = true
	local ground = plot:FindFirstChild("Ground") :: BasePart
	state = {
		plot = plot, ground = ground, onDone = onDone, connections = {}, countAt = 0, inside = 0,
		words = HiringCatalog.JOBS[worker.job].area,
		kinds = ToolCatalog.lineById[HiringCatalog.JOBS[worker.job].line].gathers,
		yaw = PlotGrid.yaw(ground) + math.pi, zoom = START_ZOOM, folder = create("Folder", { Name = "AreaPreview", Parent = workspace }),
	}
	state.focus = clampFocus(if root then root.Position else ground.Position)
	-- Start where they work now, with everyone else's areas in yellow.
	local building = state.words.building
	if worker.area and not building then
		state.focus = PlotGrid.center(ground, worker.area.x, worker.area.z, worker.area.size, worker.area.size).Position
		sizeIndex = table.find(HiringCatalog.AREAS, worker.area.size) or sizeIndex
	end
	for _, other in others do
		if other.area and other.area.model and building then
			create("Highlight", { Adornee = other.area.model, FillColor = OTHERS, FillTransparency = 0.6, OutlineColor = OTHERS, Parent = state.folder })
		elseif other.area and other.area.size and not building then
			makeSquare(OTHERS, 0.85)(other.area.x, other.area.z, other.area.size, OTHERS)
		end
	end
	if building then
		state.hoverLight = create("Highlight", { FillTransparency = 0.8, FillColor = Color3.new(1, 1, 1), OutlineColor = Color3.new(1, 1, 1), Parent = state.folder })
		state.pickedLight = create("Highlight", { FillTransparency = 0.45, FillColor = EMPTY, OutlineColor = EMPTY, Parent = state.folder })
	else
		state.square = makeSquare(GOOD, 0.65)
	end
	sizePanel.Visible, sizeButton.Visible = not building, not building
	guidePanel.Position, guidePanel.Size = UDim2.fromOffset(if building then 18 else 188, 0), UDim2.fromOffset(if building then 754 else 584, 51)
	detail.Size = UDim2.fromOffset(if building then 370 else 230, 27)
	chooseText.Text = "Choose"
	state.unfreeze = BuildMode.freezeCharacter(humanoid)
	camera.CameraType = Enum.CameraType.Scriptable
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	BuildMode.setOtherUIVisible(false)
	ProximityPromptService.Enabled = false
	title.Text = `{worker.name}'s {state.words.things}`
	guideText.Text = if UserInputService.PreferredInput == Enum.PreferredInput.Touch then "Drag to move   •   Pinch to zoom   •   Tap Choose"
		else `Click on some {state.words.things}   •   WASD move   •   Scroll zoom   •   Right-drag turn`
	icon:ClearAllChildren()
	Art.icon(icon, state.words.icon, UDim2.fromOffset(49, 48), 53)
	screen.Enabled = true
	bindInput()
	if humanoid then
		connect(humanoid.Died, function()
			AreaMode.stop(nil)
		end)
	end
	RunService:BindToRenderStep("AreaMode", Enum.RenderPriority.Camera.Value + 1, update)
end

function AreaMode.stop(area: any?)
	if not active then
		return
	end
	active = false
	RunService:UnbindFromRenderStep("AreaMode")
	for _, connection in state.connections do
		connection:Disconnect()
	end
	state.folder:Destroy()
	state.unfreeze()
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	camera.CameraType = Enum.CameraType.Custom
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
	screen.Enabled = false
	BuildMode.setOtherUIVisible(true)
	BuildMode.other = false
	ProximityPromptService.Enabled = true
	local onDone = state.onDone
	state = {}
	onDone(area)
end

return AreaMode
