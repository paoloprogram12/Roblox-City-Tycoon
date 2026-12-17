-- Build mode: an overhead camera over your plot, a grid on the ground, and a
-- see-through "ghost" of the building that snaps to the grid. Green = OK, red = blocked.
--
-- PC:    WASD / arrow keys move · scroll to zoom · hold right mouse to turn
--        R rotate · left click place · Q cancel
-- Touch: drag to move (the building stays in the middle) · pinch to zoom · buttons on screen
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local UIStyle = require(ReplicatedStorage.Shared.UIStyle)
local BuildingCatalog = require(ReplicatedStorage.Shared.BuildingCatalog)
local PlotGrid = require(ReplicatedStorage.Shared.PlotGrid)
local HUD = require(script.Parent.HUD)
local Colors = UIStyle.Colors
local create = UIStyle.create

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local VALID_COLOR = Color3.fromRGB(85, 255, 120)
local INVALID_COLOR = Color3.fromRGB(255, 70, 70)
local PITCH = math.rad(55) -- how steeply the camera looks down
local START_ZOOM, MIN_ZOOM, MAX_ZOOM = 75, 25, 130

local MOVE_KEYS = {
	[Enum.KeyCode.W] = Vector3.new(0, 0, -1),
	[Enum.KeyCode.Up] = Vector3.new(0, 0, -1),
	[Enum.KeyCode.S] = Vector3.new(0, 0, 1),
	[Enum.KeyCode.Down] = Vector3.new(0, 0, 1),
	[Enum.KeyCode.A] = Vector3.new(-1, 0, 0),
	[Enum.KeyCode.Left] = Vector3.new(-1, 0, 0),
	[Enum.KeyCode.D] = Vector3.new(1, 0, 0),
	[Enum.KeyCode.Right] = Vector3.new(1, 0, 0),
}

local BuildMode = {}

local active = false
local placing = false
local state: any = {} -- everything about the current build session; reset on exit
local ui: any = {}

local function findMyPlot(): Model?
	local plots = workspace:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	for _, plot in plots:GetChildren() do
		if plot:GetAttribute("OwnerUserId") == player.UserId then
			return plot
		end
	end
	return nil
end

-- Stops the character from walking or jumping while the keyboard moves the camera.
-- Returns a function that puts everything back.
local function freezeCharacter(humanoid: Humanoid?): () -> ()
	if not humanoid then
		return function() end
	end
	local walkSpeed, jumpPower, jumpHeight, autoRotate = humanoid.WalkSpeed, humanoid.JumpPower, humanoid.JumpHeight, humanoid.AutoRotate
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	humanoid.AutoRotate = false
	return function()
		humanoid.WalkSpeed = walkSpeed
		humanoid.JumpPower = jumpPower
		humanoid.JumpHeight = jumpHeight
		humanoid.AutoRotate = autoRotate
	end
end

local function canAfford(): boolean
	local stats = player:FindFirstChild("leaderstats")
	local cash = stats and stats:FindFirstChild("Cash")
	return cash ~= nil and cash.Value >= state.building.cost
end

-- Hide the tool belt and Build button while building; show them again after.
local function setOtherUIVisible(visible: boolean)
	local playerGui = player:FindFirstChild("PlayerGui")
	if not playerGui then
		return
	end
	local belt = playerGui:FindFirstChild("ToolBelt")
	if belt then
		belt.Enabled = visible
	end
	local hud = playerGui:FindFirstChild("HUD")
	local buildButton = hud and hud:FindFirstChild("BuildButton")
	if buildButton then
		buildButton.Visible = visible
	end
end

-- Thin white lines every 4 studs across the plot (only you can see them).
local function makeGrid(ground: BasePart): Folder
	local folder = create("Folder", { Name = "BuildGrid" })
	local corner = PlotGrid.corner(ground)
	local cellsX, cellsZ = PlotGrid.cellCount(ground)
	local lengthX, lengthZ = cellsX * PlotGrid.CELL, cellsZ * PlotGrid.CELL
	local function line(cframe: CFrame, size: Vector3)
		create("Part", {
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Material = Enum.Material.SmoothPlastic,
			Color = Colors.White,
			Transparency = 0.55,
			Size = size,
			CFrame = cframe,
			Parent = folder,
		})
	end
	for i = 0, cellsX do
		line(corner * CFrame.new(i * PlotGrid.CELL, 0.03, lengthZ / 2), Vector3.new(0.15, 0.05, lengthZ))
	end
	for i = 0, cellsZ do
		line(corner * CFrame.new(lengthX / 2, 0.03, i * PlotGrid.CELL), Vector3.new(lengthX, 0.05, 0.15))
	end
	folder.Parent = workspace
	return folder
end

-- A see-through copy of the building that only you can see.
local function makeGhost(template: Model): (Model, Highlight)
	local ghost = template:Clone()
	ghost.Name = "BuildGhost"
	for _, descendant in ghost:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.CastShadow = false
			descendant.Transparency = math.max(descendant.Transparency, 0.3)
		elseif descendant:IsA("BaseScript") then
			descendant:Destroy()
		end
	end
	local highlight = create("Highlight", {
		FillTransparency = 0.6,
		OutlineTransparency = 0.1,
		DepthMode = Enum.HighlightDepthMode.Occluded,
		Parent = ghost,
	})
	ghost.Parent = workspace
	return ghost, highlight
end

-- Keeps a point inside the plot's edges.
local function clampToPlot(point: Vector3): Vector3
	local corner = PlotGrid.corner(state.ground)
	local localPoint = corner:PointToObjectSpace(point)
	local x = math.clamp(localPoint.X, 0, state.ground.Size.X)
	local z = math.clamp(localPoint.Z, 0, state.ground.Size.Z)
	return corner:PointToWorldSpace(Vector3.new(x, 0, z))
end

-- Where a ray from the camera hits the plot's ground level.
local function groundPointFromRay(ray: Ray): Vector3?
	local groundY = PlotGrid.corner(state.ground).Position.Y
	if math.abs(ray.Direction.Y) < 1e-4 then
		return nil
	end
	local distance = (groundY - ray.Origin.Y) / ray.Direction.Y
	if distance <= 0 then
		return nil
	end
	return ray.Origin + ray.Direction * distance
end

local function rotate()
	if not active then
		return
	end
	state.rotation = (state.rotation + 1) % 4
	state.dirty = true
end

local function tryPlace()
	if not active or placing then
		return
	end
	if not canAfford() then
		HUD.toast("Not enough cash")
		return
	end
	if not state.valid then
		HUD.toast("Something is in the way")
		return
	end
	placing = true
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PlaceBuilding") :: RemoteFunction
	local ok, success, message = pcall(remote.InvokeServer, remote, state.building.id, state.cellX, state.cellZ, state.rotation)
	placing = false
	if not ok then
		HUD.toast("Couldn't reach the server")
		return
	end
	HUD.toast(message or (if success then "Placed!" else "Can't place there"))
	if success then
		BuildMode.stop()
	end
end

local function update(deltaTime: number)
	-- Move the camera with the keyboard (not while typing in chat).
	if not UserInputService:GetFocusedTextBox() then
		local direction = Vector3.zero
		for key, keyDirection in MOVE_KEYS do
			if UserInputService:IsKeyDown(key) then
				direction += keyDirection
			end
		end
		if direction.Magnitude > 0 then
			local flat = CFrame.Angles(0, state.yaw, 0)
			state.focus = clampToPlot(state.focus + flat:VectorToWorldSpace(direction.Unit) * state.zoom * 1.1 * deltaTime)
		end
	end

	local orbit = CFrame.Angles(0, state.yaw, 0) * CFrame.Angles(-PITCH, 0, 0)
	camera.CFrame = CFrame.lookAt(state.focus + orbit:VectorToWorldSpace(Vector3.new(0, 0, state.zoom)), state.focus)

	-- Aim: the mouse on PC, the middle of the screen on touch.
	local aim = state.focus
	if UserInputService.MouseEnabled then
		local mouse = UserInputService:GetMouseLocation()
		aim = groundPointFromRay(camera:ViewportPointToRay(mouse.X, mouse.Y)) or state.lastAim or state.focus
	end
	state.lastAim = aim

	local width, depth = PlotGrid.footprint(state.template, state.rotation)
	local cellX, cellZ = PlotGrid.snap(state.ground, aim, width, depth)
	if cellX ~= state.cellX or cellZ ~= state.cellZ or state.dirty then
		state.cellX, state.cellZ, state.dirty = cellX, cellZ, false
		state.valid = not PlotGrid.blocked(state.plot, cellX, cellZ, width, depth)
		local color = if state.valid and canAfford() then VALID_COLOR else INVALID_COLOR
		state.highlight.FillColor = color
		state.highlight.OutlineColor = color
		state.plate.Color = color
		state.plate.Size = Vector3.new(width * PlotGrid.CELL, 0.1, depth * PlotGrid.CELL)
		state.plate.CFrame = PlotGrid.center(state.ground, cellX, cellZ, width, depth) * CFrame.new(0, 0.06, 0)
		state.target = PlotGrid.pivotFor(state.ground, state.template, cellX, cellZ, state.rotation)
		state.current = state.current or state.target
	end

	-- Glide the ghost toward its snapped spot so it feels smooth.
	state.current = state.current:Lerp(state.target, math.min(1, deltaTime * 18))
	state.ghost:PivotTo(state.current)
end

local function button(parent: Instance, text: string, color: Color3, order: number, onClick: () -> ())
	local face = create("TextButton", {
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = order,
		Size = UDim2.fromOffset(124, 48),
		BackgroundColor3 = color,
		Parent = parent,
	}, { UIStyle.corner(12), UIStyle.outline(3) })
	UIStyle.pressable(face)
	UIStyle.text({ Text = text, TextSize = 20, Stroke = 2, Size = UDim2.fromScale(1, 1), Parent = face })
	face.Activated:Connect(onClick)
end

-- Simple placeholder bar at the bottom of the screen (to be restyled later).
local function buildUI()
	local screen = UIStyle.screen("BuildModeUI", 5)
	screen.Enabled = false
	local holder = create("Frame", {
		Name = "Bar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -18),
		Size = UDim2.fromOffset(590, 130),
		Parent = screen,
	})
	UIStyle.autoScale(holder)
	local hint = UIStyle.text({ Text = "", TextSize = 18, Stroke = 2, Size = UDim2.new(1, 0, 0, 24), Parent = holder })
	local bar = create("Frame", {
		Position = UDim2.fromOffset(0, 32),
		Size = UDim2.new(1, 0, 0, 96),
		BackgroundColor3 = Colors.Panel,
		Parent = holder,
	}, { UIStyle.corner(18), UIStyle.outline(4) })
	local title = UIStyle.text({
		Text = "",
		TextSize = 24,
		Stroke = 2.5,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(20, 0),
		Size = UDim2.new(0, 160, 1, 0),
		Parent = bar,
	})
	local buttons = create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		Size = UDim2.fromOffset(396, 48),
		Parent = bar,
	}, {
		create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			Padding = UDim.new(0, 12),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	button(buttons, "Rotate (R)", Colors.Orange, 1, rotate)
	button(buttons, "Place", Colors.Green, 2, tryPlace)
	button(buttons, "Cancel (Q)", Colors.Red, 3, function()
		BuildMode.stop()
	end)
	ui = { screen = screen, title = title, hint = hint }
end

local function connect(signal: RBXScriptSignal, callback: (...any) -> ())
	table.insert(state.connections, signal:Connect(callback))
end

local function bindInput()
	connect(UserInputService.InputBegan, function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			tryPlace()
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			state.turning = true
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
		elseif input.KeyCode == Enum.KeyCode.R then
			rotate()
		elseif input.KeyCode == Enum.KeyCode.Q then
			BuildMode.stop()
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
			state.zoom = math.clamp(state.zoom - input.Position.Z * 8, MIN_ZOOM, MAX_ZOOM)
		end
	end)
	-- Touch: one-finger drag moves around, pinch zooms.
	connect(UserInputService.TouchPan, function(touches, totalTranslation, _, inputState, processed)
		if processed or #touches ~= 1 then
			return
		end
		if inputState == Enum.UserInputState.Begin or not state.panLast then
			state.panLast = totalTranslation
		end
		local delta = totalTranslation - state.panLast
		state.panLast = totalTranslation
		local flat = CFrame.Angles(0, state.yaw, 0)
		state.focus = clampToPlot(state.focus + flat:VectorToWorldSpace(Vector3.new(-delta.X, 0, -delta.Y)) * (state.zoom / 500))
	end)
	connect(UserInputService.TouchPinch, function(_, scale, _, inputState, processed)
		if processed then
			return
		end
		if inputState == Enum.UserInputState.Begin or not state.pinchStart then
			state.pinchStart = state.zoom
		end
		state.zoom = math.clamp(state.pinchStart / scale, MIN_ZOOM, MAX_ZOOM)
	end)
end

-- Enter build mode for a building from BuildingCatalog (e.g. "Shack").
function BuildMode.start(buildingId: string)
	if active then
		BuildMode.stop()
	end
	local building = BuildingCatalog.byId[buildingId]
	if not building or not building.unlocked then
		HUD.toast("That building is locked")
		return
	end
	local template = ReplicatedStorage:WaitForChild("Buildings"):FindFirstChild(building.model)
	if not template then
		HUD.toast("That building isn't ready yet")
		return
	end
	local plot = findMyPlot()
	local ground = plot and plot:FindFirstChild("Ground")
	if not plot or not ground then
		HUD.toast("You don't have a plot yet")
		return
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:UnequipTools()
	end

	active = true
	state = {
		building = building,
		template = template,
		plot = plot,
		ground = ground,
		rotation = 0,
		dirty = true,
		valid = false,
		focus = Vector3.zero, -- set just below
		yaw = math.pi, -- start looking across the plot from its front edge
		zoom = START_ZOOM,
		connections = {},
	}
	state.focus = PlotGrid.corner(ground):PointToWorldSpace(Vector3.new(ground.Size.X / 2, 0, ground.Size.Z / 2))
	state.ghost, state.highlight = makeGhost(template)
	state.plate = create("Part", {
		Name = "BuildFootprint",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Material = Enum.Material.Neon,
		Transparency = 0.6,
		Parent = workspace,
	})
	state.grid = makeGrid(ground)
	state.unfreeze = freezeCharacter(humanoid)

	camera.CameraType = Enum.CameraType.Scriptable
	setOtherUIVisible(false)
	ui.title.Text = building.name .. "  " .. UIStyle.formatMoney(building.cost)
	ui.hint.Text = if UserInputService.TouchEnabled and not UserInputService.MouseEnabled
		then "Drag to move · Pinch to zoom"
		else "WASD move · Scroll zoom · Hold right-click to turn · Click to place"
	ui.screen.Enabled = true

	bindInput()
	if humanoid then
		connect(humanoid.Died, function()
			BuildMode.stop()
		end)
	end
	local cash = player:FindFirstChild("leaderstats") and player.leaderstats:FindFirstChild("Cash")
	if cash then
		connect(cash.Changed, function()
			state.dirty = true
		end)
	end
	RunService:BindToRenderStep("BuildMode", Enum.RenderPriority.Camera.Value + 1, update)
end

function BuildMode.stop()
	if not active then
		return
	end
	active = false
	RunService:UnbindFromRenderStep("BuildMode")
	for _, connection in state.connections do
		connection:Disconnect()
	end
	for _, object in { state.ghost, state.plate, state.grid } do
		object:Destroy()
	end
	state.unfreeze()
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default

	camera.CameraType = Enum.CameraType.Custom
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
	ui.screen.Enabled = false
	setOtherUIVisible(true)
	state = {}
end

function BuildMode.isActive(): boolean
	return active
end

function BuildMode.init()
	buildUI()
end

return BuildMode
