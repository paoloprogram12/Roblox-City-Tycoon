-- Painting roads: your plot from above, with squares of one stud to colour in.
--   Brush  drag to paint a road as wide as the slider says. It keeps a straight line while your
--          hand wobbles, and turns the corner once you clearly head the other way.
--   Box    drag from one corner to the other to fill the whole area.
--   Erase  like the brush, but takes road away, also road that's already built.
-- Nothing is real until you press Done: then the server gets the squares (server/Roads).
--
-- PC:    drag paints · Z narrower · X wider · WASD moves · scroll zooms · hold right mouse to turn ·
--        Enter done · Q cancel
-- Touch: one finger paints · two fingers move and zoom
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local PlotGrid = require(ReplicatedStorage.Shared.PlotGrid)
local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
local RoadGrid = require(ReplicatedStorage.Shared.RoadGrid)
local RoadLook = require(ReplicatedStorage.Shared.RoadLook)
local BuildMode = require(script.Parent.BuildMode)
local HUD = require(script.Parent.HUD)
local RoadBar = require(script.Parent.RoadBar)

local PITCH = math.rad(72) -- steeper than build mode: it's a drawing board
local START_ZOOM, MIN_ZOOM, MAX_ZOOM = 80, 25, 420
local STUD_LINES_UNTIL = 170 -- zoomed out further than this, the lines between studs would be a blur
local MIN_WIDTH, MAX_WIDTH = 2, 64 -- squares; for anything bigger there's the box
local START_WIDTH = 12
local TURN_AFTER = 6 -- squares off the line before the brush goes round a corner
local WIDTH_KEYS = { [Enum.KeyCode.Z] = -1, [Enum.KeyCode.X] = 1 }
local KEY_DELAY, KEY_REPEAT = 0.3, 0.05 -- holding a width key keeps changing it
local DRAW_AT_ONCE = 12 -- patches per frame
local CELL, PATCH = RoadGrid.CELL, RoadGrid.PATCH
local PAINT_COLOR, ERASE_COLOR = Color3.fromRGB(147, 235, 64), Color3.fromRGB(255, 70, 70)

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local RoadMode = {}

local active = false
local tool, width = "Brush", START_WIDTH -- kept for next time
local state: any = {}

------------------------------------------------------------------------------------------
-- The squares
------------------------------------------------------------------------------------------

-- state.new[index]: true = road to add (or another kind to replace), false = road to take away.
local function indexOf(x: number, z: number): number
	return z * state.wide + x
end

local function planned(x: number, z: number): string?
	local change = state.new[indexOf(x, z)]
	if change == true then
		return state.letter
	elseif change == false then
		return nil
	end
	return state.road(x, z)
end

local function set(x: number, z: number, road: boolean)
	if x < 0 or z < 0 or x >= state.wide or z >= state.deep then
		return
	end
	local index = indexOf(x, z)
	local old = state.road(x, z)
	local change: boolean? = nil
	-- Over another kind of road it's replaced.
	if road and not (old and RoadCatalog.read(old) == state.kind) then
		if state.taken(x, z) then
			state.hitBuilding = true
			return
		end
		change = true
	elseif not road and old then
		change = false
	end
	local before = state.new[index]
	if before ~= change then
		state.new[index] = change
		-- How many new squares each patch has.
		local more = (if change == true then 1 else 0) - (if before == true then 1 else 0)
		if more ~= 0 then
			local key = (z // PATCH) * 65536 + x // PATCH
			local count = (state.added[key] or 0) + more
			state.added[key] = if count > 0 then count else nil
		end
		-- The squares around it may get different corners.
		for patchX = (x - 5) // PATCH, (x + 5) // PATCH do
			for patchZ = (z - 5) // PATCH, (z + 5) // PATCH do
				if patchX >= 0 and patchZ >= 0 then
					state.dirty[patchZ * 65536 + patchX] = true
				end
			end
		end
		state.changed = true
	end
end

local function drawPatch(patchX: number, patchZ: number)
	local name = RoadGrid.name(patchX, patchZ)
	local old = state.preview:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	-- A little higher, or you wouldn't see it over a road that's being replaced.
	RoadLook.draw(folder, state.corner * CFrame.new(0, 0.15, 0), state.wide, state.deep, patchX, patchZ, planned, function(x, z)
		return state.new[indexOf(x, z)] == true
	end)
	-- Red over road that will be removed.
	for _, piece in RoadGrid.rectangles(function(dx, dz)
		return if state.new[indexOf(patchX * PATCH + dx, patchZ * PATCH + dz)] == false then true else nil
	end) do
		state.marker(folder, patchX * PATCH + piece.x, patchZ * PATCH + piece.z, piece.wide, piece.deep, ERASE_COLOR, 0.2)
	end
	if #folder:GetChildren() > 0 then
		folder.Parent = state.preview
	end
end

-- How many patches there will be to build.
local function countPatches(): number
	local count = 0
	for _ in state.added do
		count += 1
	end
	return count
end

local function refreshBar()
	RoadBar.update(tool, width, countPatches(), next(state.new) ~= nil, state.sending)
end

------------------------------------------------------------------------------------------
-- Strokes
------------------------------------------------------------------------------------------

local function stampFrom(at: number): number
	return at - (width - 1) // 2
end

local function stamp(x: number, z: number)
	for dx = 0, width - 1 do
		for dz = 0, width - 1 do
			set(stampFrom(x) + dx, stampFrom(z) + dz, tool ~= "Erase")
		end
	end
end

-- Paints along one axis from where the brush is, so fast drags leave no gaps.
local function slide(axis: string, to: number)
	local stroke = state.stroke
	while stroke[axis] ~= to do
		local way = math.sign(to - stroke[axis])
		stroke[axis] += way
		-- Only the front row is new.
		local front = stampFrom(stroke[axis]) + (if way > 0 then width - 1 else 0)
		for i = 0, width - 1 do
			if axis == "x" then
				set(front, stampFrom(stroke.z) + i, tool ~= "Erase")
			else
				set(stampFrom(stroke.x) + i, front, tool ~= "Erase")
			end
		end
	end
end

local function dragBrush(x: number, z: number)
	local stroke = state.stroke
	if tool == "Erase" then
		slide("x", x)
		slide("z", z)
		return
	end
	if not stroke.axis then
		-- Wait for a clear direction.
		if math.max(math.abs(x - stroke.x), math.abs(z - stroke.z)) < 2 then
			return
		end
		stroke.axis = if math.abs(x - stroke.x) >= math.abs(z - stroke.z) then "x" else "z"
	end
	local along, across = stroke.axis, if stroke.axis == "x" then "z" else "x"
	local goal = { x = x, z = z }
	slide(along, goal[along])
	if math.abs(goal[across] - stroke[across]) >= math.max(TURN_AFTER, width) then
		stroke.axis = across
		slide(across, goal[across])
	end
end

local function beginStroke(x: number, z: number)
	state.hitBuilding = false
	state.stroke = { x = x, z = z, startX = x, startZ = z }
	if tool ~= "Box" then
		stamp(x, z)
	end
end

local function endStroke()
	local stroke = state.stroke
	if not stroke then
		return
	end
	state.stroke = nil
	if tool == "Box" and stroke.boxX then
		for x = math.min(stroke.startX, stroke.boxX), math.max(stroke.startX, stroke.boxX) do
			for z = math.min(stroke.startZ, stroke.boxZ), math.max(stroke.startZ, stroke.boxZ) do
				set(x, z, true)
			end
		end
	end
	if state.hitBuilding then
		HUD.toast("Roads go around buildings")
	end
end

------------------------------------------------------------------------------------------
-- Looking and pointing
------------------------------------------------------------------------------------------

-- Which square is under this point of the screen (viewport pixels)?
local function squareAt(point: Vector2): (number, number)
	local ray = camera:ViewportPointToRay(point.X, point.Y)
	local distance = (state.corner.Position.Y - ray.Origin.Y) / math.min(ray.Direction.Y, -1e-3)
	local at = state.corner:PointToObjectSpace(ray.Origin + ray.Direction * distance)
	return math.clamp(at.X // CELL, 0, state.wide - 1), math.clamp(at.Z // CELL, 0, state.deep - 1)
end

local function clampFocus(point: Vector3): Vector3
	local at = state.corner:PointToObjectSpace(point)
	return state.corner:PointToWorldSpace(Vector3.new(math.clamp(at.X, 0, state.wide * CELL), 0, math.clamp(at.Z, 0, state.deep * CELL)))
end

local function pan(direction: Vector3)
	state.focus = clampFocus(state.focus + CFrame.Angles(0, state.yaw, 0):VectorToWorldSpace(direction))
end

local function setWidth(squares: number)
	squares = math.clamp(squares, MIN_WIDTH, MAX_WIDTH)
	if squares ~= width and not state.stroke then
		width = squares
		refreshBar()
	end
end

-- While a width key is held down.
local function repeatWidthKey()
	local held = state.widthKey
	if not held then
		return
	elseif not UserInputService:IsKeyDown(held.key) then
		state.widthKey = nil
	elseif os.clock() >= held.nextAt then
		held.nextAt = os.clock() + KEY_REPEAT
		setWidth(width + WIDTH_KEYS[held.key])
	end
end

local function update(deltaTime: number)
	repeatWidthKey()
	state.studLines.Parent = if state.zoom <= STUD_LINES_UNTIL then state.preview else nil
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

	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local point = if touch then state.finger else UserInputService:GetMouseLocation()
	local over = point and RoadBar.contains(point - GuiService:GetGuiInset())
	local cursor = state.cursor
	if point and (not over or state.stroke) then
		local x, z = squareAt(point)
		local stroke = state.stroke
		local color = if tool == "Erase" then ERASE_COLOR else PAINT_COLOR
		if tool == "Box" then
			local fromX, fromZ = if stroke then stroke.startX else x, if stroke then stroke.startZ else z
			if stroke then
				stroke.boxX, stroke.boxZ = x, z
			end
			local wide, deep = math.abs(x - fromX) + 1, math.abs(z - fromZ) + 1
			state.place(cursor, math.min(x, fromX), math.min(z, fromZ), wide, deep, color)
		else
			if stroke then
				dragBrush(x, z)
				x, z = stroke.x, stroke.z
			end
			state.place(cursor, stampFrom(x), stampFrom(z), width, width, color)
		end
		cursor.Transparency = 0.55
	else
		cursor.Transparency = 1
	end

	if state.changed then
		local drawn = 0
		for key in state.dirty do
			drawPatch(key % 65536, key // 65536)
			state.dirty[key] = nil
			drawn += 1
			if drawn >= DRAW_AT_ONCE then
				break
			end
		end
		state.changed = next(state.dirty) ~= nil -- the rest comes next frame
		refreshBar()
	end
end

local function connect(signal: RBXScriptSignal, callback: (...any) -> ())
	table.insert(state.connections, signal:Connect(callback))
end

local function bindInput()
	connect(UserInputService.InputBegan, function(input, processed)
		if processed or state.sending then
			return
		end
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			local inset = GuiService:GetGuiInset()
			local onGui = Vector2.new(input.Position.X, input.Position.Y)
			if RoadBar.contains(onGui) or state.stroke then
				return
			end
			if kind == Enum.UserInputType.Touch then
				state.finger, state.touch = onGui + inset, input
			end
			beginStroke(squareAt(onGui + inset))
		elseif kind == Enum.UserInputType.MouseButton2 then
			state.turning = true
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
		elseif WIDTH_KEYS[input.KeyCode] then
			setWidth(width + WIDTH_KEYS[input.KeyCode])
			state.widthKey = { key = input.KeyCode, nextAt = os.clock() + KEY_DELAY }
		elseif input.KeyCode == Enum.KeyCode.Q then
			RoadMode.stop()
		elseif input.KeyCode == Enum.KeyCode.Return then
			RoadMode.finish()
		end
	end)
	connect(UserInputService.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input == state.touch then
			endStroke()
			state.finger, state.touch = nil, nil
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			state.turning = false
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
	end)
	connect(UserInputService.InputChanged, function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseMovement and state.turning then
			state.yaw -= input.Delta.X * 0.008
		elseif input.UserInputType == Enum.UserInputType.MouseWheel and not processed then
			state.zoom = math.clamp(state.zoom - input.Position.Z * 10, MIN_ZOOM, MAX_ZOOM)
		elseif input == state.touch then
			state.finger = Vector2.new(input.Position.X, input.Position.Y) + GuiService:GetGuiInset()
		end
	end)
	connect(UserInputService.TouchPan, function(touches, total, _, phase, processed)
		if processed or #touches ~= 2 then
			return
		end
		if phase == Enum.UserInputState.Begin or not state.panLast then
			state.panLast = total
		end
		local moved = total - state.panLast
		state.panLast = total
		pan(Vector3.new(-moved.X, 0, -moved.Y) * (state.zoom / 500))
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

------------------------------------------------------------------------------------------
-- Starting, saving and stopping
------------------------------------------------------------------------------------------

-- Thin lines between the studs. BuildMode's grid adds the thicker one every 4 studs.
local function makeStudLines(corner: CFrame, wide: number, deep: number): Folder
	local folder = Instance.new("Folder")
	folder.Name = "StudLines"
	local function line(x: number, z: number, size: Vector3)
		local part = Instance.new("Part")
		part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = true, false, false, false, false
		part.Material, part.Color, part.Transparency = Enum.Material.SmoothPlastic, Color3.new(1, 1, 1), 0.78
		part.Size, part.CFrame = size, corner * CFrame.new(x, 0.02, z)
		part.Parent = folder
	end
	local per = RoadGrid.PER_BUILDING_CELL
	for x = 1, wide - 1 do
		if x % per ~= 0 then
			line(x * CELL, deep * CELL / 2, Vector3.new(0.09, 0.05, deep * CELL))
		end
	end
	for z = 1, deep - 1 do
		if z % per ~= 0 then
			line(wide * CELL / 2, z * CELL, Vector3.new(wide * CELL, 0.05, 0.09))
		end
	end
	return folder
end

function RoadMode.start(kindId: string)
	if active then
		RoadMode.stop()
	end
	BuildMode.stop()
	local kind = RoadCatalog.byId[kindId]
	local plot = PlotGrid.plotOf(player)
	local ground = plot and plot:FindFirstChild("Ground") :: BasePart?
	if not kind or not kind.unlocked then
		HUD.toast("That road is locked")
		return
	elseif not plot or not ground then
		HUD.toast("You don't have a plot yet")
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if humanoid then
		humanoid:UnequipTools()
	end

	active = true
	BuildMode.other = true
	local wide, deep = PlotGrid.cellCount(ground)
	wide, deep = wide * RoadGrid.PER_BUILDING_CELL, deep * RoadGrid.PER_BUILDING_CELL
	local corner = PlotGrid.corner(ground)
	local preview = Instance.new("Folder")
	preview.Name = "RoadPreview"
	preview.Parent = workspace
	-- Flat coloured squares: the cursor, and red where road goes away.
	local function place(part: BasePart, x: number, z: number, w: number, d: number, color: Color3)
		part.Size = Vector3.new(w * CELL, 0.1, d * CELL)
		part.CFrame = corner * CFrame.new((x + w / 2) * CELL, 0.2, (z + d / 2) * CELL)
		part.Color = color
	end
	local function marker(parent: Instance, x: number, z: number, w: number, d: number, color: Color3, transparency: number): Part
		local part = Instance.new("Part")
		part.Name = "Marker"
		part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = true, false, false, false, false
		part.Material, part.Transparency = Enum.Material.Neon, transparency
		place(part, x, z, w, d, color)
		part.Parent = parent
		return part
	end
	state = {
		kind = kind, letter = RoadCatalog.letter(kind, 0), plot = plot, corner = corner, wide = wide, deep = deep,
		new = {}, added = {}, dirty = {}, road = RoadGrid.reader(plot), taken = RoadGrid.buildings(plot),
		studLines = makeStudLines(corner, wide, deep), preview = preview, place = place, marker = marker,
		cursor = marker(preview, 0, 0, 1, 1, PAINT_COLOR, 1),
		yaw = PlotGrid.yaw(ground) + math.pi, zoom = START_ZOOM, connections = {}, sending = false,
	}
	state.focus = clampFocus(if root then root.Position else ground.Position)
	state.grid = BuildMode.makeGrid(ground)
	state.unfreeze = BuildMode.freezeCharacter(humanoid)
	camera.CameraType = Enum.CameraType.Scriptable
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	BuildMode.setOtherUIVisible(false)
	RoadBar.show(kind.name .. " road")
	refreshBar()
	bindInput()
	if humanoid then
		connect(humanoid.Died, RoadMode.stop)
	end
	RunService:BindToRenderStep("RoadMode", Enum.RenderPriority.Camera.Value + 1, update)
end

function RoadMode.finish()
	if not active or state.sending then
		return
	end
	if not next(state.new) then
		HUD.toast("Drag on the ground to paint a road first")
		return
	end
	-- Sent as rows of squares: where each starts, and how long it is.
	local function pack(which: boolean): buffer
		local rows = {}
		for z = 0, state.deep - 1 do
			local start = nil
			for x = 0, state.wide do
				local isIt = x < state.wide and state.new[indexOf(x, z)] == which
				if isIt and not start then
					start = x
				elseif not isIt and start then
					table.insert(rows, { indexOf(start, z), x - start })
					start = nil
				end
			end
		end
		local packed = buffer.create(#rows * 6)
		for i, row in rows do
			buffer.writeu32(packed, (i - 1) * 6, row[1])
			buffer.writeu16(packed, (i - 1) * 6 + 4, row[2])
		end
		return packed
	end
	local session = state
	state.sending = true
	refreshBar()
	local paint = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PaintRoad") :: RemoteFunction
	local ok, success, message = pcall(paint.InvokeServer, paint, state.plot, state.kind.id, pack(true), pack(false))
	if session ~= state then
		return
	end
	state.sending = false
	HUD.toast(if ok then message or "Something went wrong" else "Couldn't reach the server")
	if ok and success then
		RoadMode.stop()
	else
		refreshBar()
	end
end

function RoadMode.stop()
	if not active then
		return
	end
	active = false
	RunService:UnbindFromRenderStep("RoadMode")
	for _, connection in state.connections do
		connection:Disconnect()
	end
	state.studLines:Destroy()
	state.preview:Destroy()
	state.grid:Destroy()
	state.unfreeze()
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	camera.CameraType = Enum.CameraType.Custom
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
	RoadBar.hide()
	BuildMode.setOtherUIVisible(true)
	BuildMode.other = false
	state = {}
end

function RoadMode.init()
	RoadBar.init({
		tool = function(name)
			tool = name
			refreshBar()
		end,
		width = setWidth,
		done = RoadMode.finish,
		cancel = RoadMode.stop,
	}, MIN_WIDTH, MAX_WIDTH)
end

return RoadMode
