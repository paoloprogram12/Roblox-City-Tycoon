-- Your side of raising a wall (server/WallRaise): nail the loose boards, stand at the far end and
-- hold E to push it up, then nail down the bottom. Also moves the boards on everyone's screen, and
-- does the sounds, dust and arms.
-- ConstructionUI asks WallWork.swing() first when you click with a hammer.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Reach = require(ReplicatedStorage.Shared.Reach)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local Style = require(ReplicatedStorage.Shared.UIStyle)
local WallShape = require(ReplicatedStorage.Shared.WallShape)
local Aim = require(script.Parent.Aim)
local Art = require(script.Parent.Artwork)
local BuildMode = require(script.Parent.BuildMode)
local EffectKit = require(script.Parent.EffectKit)
local HUD = require(script.Parent.HUD)
local HouseWork = require(script.Parent.HouseWork)
local ToolSwing = require(script.Parent.ToolSwing)

local NOTICE = 26 -- the hint shows from this far away
local PUSH_SLACK = 4 -- how close to the right spot you have to be (the server allows a bit more)
local AIM_SLACK = 1.6 -- boards are thin, so looking right next to one counts

local SOUNDS = {
	hammer = { id = "rbxassetid://9114756156", volume = 0.7, length = 0.35 },
	wood = { id = "rbxassetid://9120860099", volume = 0.5, length = 0.6 },
	creak = { id = "rbxassetid://9120860099", volume = 0.25, length = 0.4, speed = 0.5 },
	thud = { id = "rbxassetid://9120957463", volume = 0.9, length = 0.9, speed = 0.8 },
	section = { id = "rbxassetid://130378474223829", volume = 0.6 },
}
local DUST = Color3.fromRGB(190, 186, 178)
local CHIPS = { Color3.fromRGB(220, 200, 165), Color3.fromRGB(196, 170, 130) }

local player = Players.LocalPlayer
local WallWork = {}
local work: RemoteEvent

-- What there is to do right now: { site, wall, state, board?, ready }
local target: any = nil
local pushing: Model? = nil
local putAway: Tool? = nil -- what you were holding before you pushed

local function rootOf(who: Player): BasePart?
	local body: any = if who:IsA("Player") then who.Character else who -- a hired builder is just a body
	return body and body:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function hammerInHand(): boolean
	local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
	local entry = tool and ToolCatalog.byId[tool:GetAttribute("ToolId")]
	return entry ~= nil and entry.side == "Build"
end

local function gap(part: BasePart, point: Vector3): number
	local at, half = part.CFrame:PointToObjectSpace(point), part.Size / 2
	return (at - at:Max(-half):Min(half)).Magnitude
end

local function currentWall(site: Instance): Model?
	for _, wall in site:GetChildren() do
		local state = wall:GetAttribute("State")
		if state and state ~= "Done" then
			return wall :: Model
		end
	end
	return nil
end

local function scan()
	target = nil
	local root = rootOf(player)
	if not root or BuildMode.isActive() or player:GetAttribute("Carrying") then
		return
	end
	local site, near = nil, NOTICE
	for _, each in CollectionService:GetTagged(WallShape.TAG) do
		local distance = (each:GetAttribute("Center") - root.Position).Magnitude
		if distance < near and (each:GetAttribute("OwnerUserId") or player.UserId) == player.UserId then
			site, near = each, distance
		end
	end
	local wall = site and currentWall(site)
	if not wall then
		return
	end
	local state = wall:GetAttribute("State")
	local found = { site = site, wall = wall, state = state, board = nil :: BasePart?, ready = false }
	target = found
	if state == "Raise" then
		local at = (wall:GetAttribute("Hinge") :: CFrame):PointToObjectSpace(root.Position)
		found.ready = WallShape.canPush(at, wall:GetAttribute("Length"), wall:GetAttribute("Angle"), PUSH_SLACK)
		return
	end
	-- The board you're looking at, or without the dot the nearest one.
	local point, slack = root.Position, math.huge
	if Aim.active then
		local _, spot = Aim.point()
		if not spot then
			return
		end
		point, slack = spot, if state == "Nail" then AIM_SLACK else 4
	end
	for _, part in wall:GetChildren() do
		local wanted = if state == "Nail" then part:GetAttribute("Loose") else part:GetAttribute("Bottom")
		if wanted then
			local distance = gap(part :: BasePart, point)
			if distance < slack then
				found.board, slack = part :: BasePart, distance
			end
		end
	end
	found.ready = found.board ~= nil and Reach.check(root, found.board, WallShape.NAIL)
end

-- Returns true if the click was a swing at a wall.
function WallWork.swing(): boolean
	scan()
	local current = target
	if not current or not current.board then
		return false
	end
	if ToolSwing.play() then
		if current.ready then
			task.delay(ToolSwing.impact(), function()
				work:FireServer("hit", current.wall, current.board)
			end)
		else
			local root = rootOf(player)
			HUD.toast(root and select(2, Reach.check(root, current.board, WallShape.NAIL)) or "Move closer")
		end
	end
	return true
end

----------------------------------------------------------------------------------------------------
-- Pushing: you walk in under the wall as it goes up
----------------------------------------------------------------------------------------------------

local function stopPushing()
	if not pushing then
		return
	end
	pushing = nil
	RunService:UnbindFromRenderStep("WallPush")
	work:FireServer("release")
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.AutoRotate = true
		if putAway and putAway.Parent == player:FindFirstChild("Backpack") then
			humanoid:EquipTool(putAway)
		end
	end
	putAway = nil
end

local function startPushing()
	scan()
	local current = target
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if pushing or not current or current.state ~= "Raise" or not humanoid then
		return
	end
	if not current.ready then
		HUD.toast("Stand at the far end of the wall")
		return
	end
	local wall = current.wall
	pushing = wall
	putAway = (player.Character :: Model):FindFirstChildOfClass("Tool")
	humanoid:UnequipTools() -- you need both hands
	work:FireServer("push", wall)
	-- Right after Roblox's own controls, so these win.
	RunService:BindToRenderStep("WallPush", Enum.RenderPriority.Input.Value + 1, function()
		local root = rootOf(player)
		if not root or not wall.Parent or wall:GetAttribute("State") ~= "Raise" then
			stopPushing()
			return
		end
		local hinge = wall:GetAttribute("Hinge") :: CFrame
		local at = hinge:PointToObjectSpace(root.Position)
		local limit = wall:GetAttribute("Length") / 2 - 1
		local goal = Vector3.new(math.clamp(at.X, -limit, limit), at.Y, WallShape.stand(wall:GetAttribute("Shown") or 0))
		local way = hinge:VectorToWorldSpace((goal - at) * Vector3.new(1, 0, 1))
		player:Move(if way.Magnitude > 0.15 then way.Unit * math.min(way.Magnitude / 1.5, 1) else Vector3.zero, false)
		humanoid.AutoRotate = false
		root.CFrame = CFrame.lookAlong(root.Position, -hinge.ZVector * Vector3.new(1, 0, 1))
	end)
end

-- Both arms reach for the spot you're holding, on anyone who's pushing.
local function poseArms(who: Player)
	local root, character = rootOf(who), who.Character
	if not root or not character or not character:FindFirstChild("UpperTorso") then
		return
	end
	for _, site in CollectionService:GetTagged(WallShape.TAG) do
		local wall = currentWall(site)
		if wall and wall:GetAttribute("State") == "Raise" and (site:GetAttribute("Center") - root.Position).Magnitude < 40 then
			local shown = wall:GetAttribute("Shown") or 0
			local depth, height = WallShape.grip(shown)
			local hinge = wall:GetAttribute("Hinge") :: CFrame
			for side, name in { Right = "RightShoulder", Left = "LeftShoulder" } do
				local arm = character:FindFirstChild(side .. "UpperArm")
				local joint = arm and arm:FindFirstChild(name) :: any
				local forearm = character:FindFirstChild(side .. "LowerArm")
				local elbow = forearm and forearm:FindFirstChild(side .. "Elbow") :: any
				local shoulder = character.UpperTorso:FindFirstChild(side .. "ShoulderRigAttachment")
				if joint and elbow and shoulder then
					-- From the shoulder straight to the wall, whatever size the avatar is.
					local at = hinge:PointToObjectSpace(shoulder.WorldPosition)
					local pitch = math.rad(90) + math.atan2(height - at.Y, math.max(at.Z - depth, 0.5))
					joint.Transform = CFrame.Angles(pitch, 0, 0)
					elbow.Transform = CFrame.identity
				end
			end
			return
		end
	end
end

----------------------------------------------------------------------------------------------------
-- Moving the boards
----------------------------------------------------------------------------------------------------

local wobble: { [Model]: number } = {} -- when it was last hit while it still stood loose

local function drawWall(wall: Model, deltaTime: number)
	local state = wall:GetAttribute("State")
	local real, shown = wall:GetAttribute("Angle"), wall:GetAttribute("Shown") or 0
	local lean = 0
	if state == "Brace" then
		-- Sways a little until the bottom is nailed down, more right after a hit.
		local loose = 1 - wall:GetAttribute("Hits") / wall:GetAttribute("Goal")
		local since = os.clock() - (wobble[wall] or 0)
		lean = loose * (0.35 * math.sin(os.clock() * 2) + 1.4 * math.exp(-since * 5) * math.sin(since * 26))
	elseif state ~= "Raise" and shown == real and wall:GetAttribute("Drawn") == state then
		return
	end
	local goingUp = real - shown
	shown = if real == 90 then math.min(90, shown + 220 * deltaTime) else shown + goingUp * math.min(deltaTime * 14, 1)
	if math.abs(real - shown) < 0.02 then
		shown = real
	end
	if real < 90 and shown // 14 ~= (wall:GetAttribute("Shown") or 0) // 14 and goingUp > 0 then
		EffectKit.play(SOUNDS.creak, (wall:GetAttribute("Hinge") :: CFrame).Position, EffectKit.random(0.85, 1.15))
	end
	wall:SetAttribute("Shown", shown)
	if state == "Nail" then
		return -- the server places these; they only move when they're hit
	end
	wall:SetAttribute("Drawn", if shown == real then state else nil)
	local hinge = (wall:GetAttribute("Hinge") :: CFrame) * WallShape.turn(shown + lean)
	local parts, places = {}, {}
	for _, part in wall:GetChildren() do
		local offset = part:GetAttribute("Offset")
		if offset then
			table.insert(parts, part)
			table.insert(places, hinge * offset)
		end
	end
	workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
end

----------------------------------------------------------------------------------------------------
-- Sounds and dust
----------------------------------------------------------------------------------------------------

local function dustAlong(wall: Model, depth: number, count: number)
	local hinge, length = wall:GetAttribute("Hinge") :: CFrame, wall:GetAttribute("Length")
	for i = 1, count do
		local x = (i - 0.5) / count * length - length / 2
		EffectKit.emit(hinge * Vector3.new(x, 0.3, depth), EffectKit.dust(DUST, 1.5), 4)
	end
end

local effects = {}
function effects.lay(wall: Model)
	EffectKit.play(SOUNDS.wood, (wall:GetAttribute("Hinge") :: CFrame).Position)
end
function effects.nail(wall: Model, part: BasePart, who: Player, done: boolean)
	local root = rootOf(who)
	local at = part.Position
	if root then
		local spot, half = part.CFrame:PointToObjectSpace(root.Position), part.Size / 2
		at = part.CFrame:PointToWorldSpace(spot:Max(-half):Min(half))
	end
	wobble[wall] = os.clock()
	EffectKit.play(SOUNDS.hammer, at, if done then 1.15 else EffectKit.random(0.92, 1.02))
	EffectKit.bits(at, CHIPS, if done then 6 else 3, Vector3.new(0.15, 0.1, 0.3), 5, 12, 0.6)
	if done then
		EffectKit.emit(at, EffectKit.sparkle(Color3.fromRGB(255, 226, 120)), 6)
	end
	if who == player then
		EffectKit.shake(0.3)
	end
	if done and wall:GetAttribute("State") ~= "Nail" then
		EffectKit.play(SOUNDS.section, at)
	end
end
function effects.up(wall: Model)
	task.wait(0.1) -- it still has to swing the last bit on your screen
	local hinge = wall:GetAttribute("Hinge") :: CFrame
	EffectKit.play(SOUNDS.thud, hinge.Position)
	EffectKit.play(SOUNDS.wood, hinge.Position, 0.6)
	dustAlong(wall, 0, 8)
	EffectKit.shake(1.1, 0.3)
end
function effects.drop(wall: Model)
	local hinge = wall:GetAttribute("Hinge") :: CFrame
	EffectKit.play(SOUNDS.thud, hinge.Position, 1.2, 0.7)
	dustAlong(wall, WallShape.HEIGHT, 8)
	EffectKit.shake(0.7, 0.2)
end
function effects.finish(site: Model)
	local center = site:GetAttribute("Center")
	EffectKit.play(SOUNDS.section, center, 0.9, 1.3)
	EffectKit.floatText(center + Vector3.yAxis * 6, "Walls are up!", Style.Colors.Gold, 34, 2.5, 4)
end

----------------------------------------------------------------------------------------------------
-- The hint at the bottom of the screen, the outline, and the strip that shows where to stand
----------------------------------------------------------------------------------------------------

local function makeHint()
	local gui = Style.screen("WallUI", 3)
	local card = Style.create("TextButton", {
		Name = "WallHint", Text = "", AutoButtonColor = false, Visible = false,
		AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(430, 72), Parent = gui,
	}, { Style.corner(16), Style.outline(3) })
	local scale = Style.autoScale(card)
	Art.fill(card, "553020")
	Art.icon(card, "HammerAndNails", UDim2.fromOffset(36, 36), 50)
	local title = Style.text({ TextSize = 20, TextColor3 = Style.Colors.Cream, Position = UDim2.fromOffset(70, 5), Size = UDim2.fromOffset(346, 34), Parent = card })
	local back = Style.create("Frame", {
		Position = UDim2.fromOffset(74, 47), Size = UDim2.fromOffset(338, 10),
		BackgroundColor3 = Style.Colors.Outline, Parent = card,
	}, { Style.corner(5), Style.outline(2) })
	local fill = Style.create("Frame", { BackgroundColor3 = Style.Colors.Gold, BorderSizePixel = 0, Parent = back }, { Style.corner(5) })
	card.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			startPushing()
		end
	end)
	card.InputEnded:Connect(stopPushing)

	local focus = Instance.new("Highlight")
	focus.Name = "WallTarget"
	focus.FillTransparency, focus.FillColor, focus.OutlineColor = 0.7, Style.Colors.Gold, Color3.fromRGB(255, 229, 127)
	focus.Enabled = false
	focus.Parent = workspace

	local strip = Instance.new("Part")
	strip.Name = "StandHere"
	strip.Anchored, strip.CanCollide, strip.CanQuery, strip.CanTouch, strip.CastShadow = true, false, false, false, false
	strip.Material, strip.Color = Enum.Material.Neon, Color3.fromRGB(255, 205, 80)

	return function()
		local current = target
		card.Visible = current ~= nil and not HouseWork.bringing
		focus.Enabled, strip.Parent = false, nil
		if not card.Visible then
			return
		end
		card.Position = UDim2.new(0.5, 0, 1, -18 - 108 * scale.Scale)
		local wall, state = current.wall, current.state
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		local alpha, text = 0, ""
		if state == "Raise" then
			alpha = (wall:GetAttribute("Shown") or 0) / 90
			text = if pushing then "Keep pushing!" elseif not current.ready then "Stand on the yellow line" elseif touch then "Hold here to push" else "Hold [E] to push the wall up"
			if not pushing then
				strip.Size = Vector3.new(wall:GetAttribute("Length") - 2, 0.1, 1.2)
				strip.CFrame = (wall:GetAttribute("Hinge") :: CFrame) * CFrame.new(0, 0.06, WallShape.stand(wall:GetAttribute("Shown") or 0))
				strip.Transparency = 0.35 + 0.25 * math.sin(os.clock() * 5)
				strip.Parent = workspace
			end
		else
			local swing = if touch then "Tap to " else "Click to "
			if state == "Nail" then
				local loose, all = 0, 0
				for _, part in wall:GetChildren() do
					all += if part.Name == "Stud" or part.Name == "Header" then 1 else 0
					loose += if part:GetAttribute("Loose") or part:GetAttribute("Missing") then 1 else 0
				end
				alpha = 1 - loose / math.max(all, 1)
				text = if not current.board then "Look at a loose board" else swing .. "nail the board"
			else
				alpha = wall:GetAttribute("Hits") / wall:GetAttribute("Goal")
				text = if not current.board then "Look at the bottom of the wall" else swing .. "nail it to the floor"
			end
			local root = rootOf(player)
			if not hammerInHand() then
				text = "Take out your building tool"
			elseif current.board and not current.ready and root then
				text = select(2, Reach.check(root, current.board, WallShape.NAIL)) or text
			end
			focus.Adornee = current.board
			focus.Enabled = current.board ~= nil
		end
		title.Text = `Wall {current.site:GetAttribute("Wall")}/{current.site:GetAttribute("Walls")}:  {text}`
		fill.Size = UDim2.fromScale(math.clamp(alpha, 0, 1), 1)
		fill.Visible = alpha > 0.01
	end
end

function WallWork.start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	work = remotes:WaitForChild("WallWork", 20) :: RemoteEvent
	if not work then
		return -- only exists in Studio for now
	end
	work.OnClientEvent:Connect(HUD.toast)
	local fx = remotes:WaitForChild("WallFX") :: RemoteEvent
	fx.OnClientEvent:Connect(function(kind: string, subject: Instance?, ...)
		if not subject then
			return -- too far away to be loaded
		end
		local place = subject:GetAttribute("Center") or subject:GetAttribute("Hinge")
		local at = if typeof(place) == "CFrame" then place.Position else place
		if at and EffectKit.closeEnough(at) then
			effects[kind](subject, ...)
		end
	end)

	local KEYS = { [Enum.KeyCode.E] = true, [Enum.KeyCode.ButtonX] = true }
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and KEYS[input.KeyCode] and target and target.state == "Raise" then
			startPushing()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if KEYS[input.KeyCode] then
			stopPushing()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(stopPushing)

	local refresh = makeHint()
	local sinceScan = 0
	RunService.PreRender:Connect(function(deltaTime)
		for _, site in CollectionService:GetTagged(WallShape.TAG) do
			for _, wall in site:GetChildren() do
				if wall:GetAttribute("Hinge") then
					drawWall(wall :: Model, deltaTime)
				end
			end
		end
		sinceScan += deltaTime
		if sinceScan >= 0.05 then
			sinceScan = 0
			scan()
			refresh()
		end
	end)
	-- After Roblox's animations, like in CarryPose.
	RunService.PreSimulation:Connect(function()
		for _, who in Players:GetPlayers() do
			if who:GetAttribute("Pushing") == true then -- a number means a cart
				poseArms(who)
			end
		end
	end)
end

return WallWork
