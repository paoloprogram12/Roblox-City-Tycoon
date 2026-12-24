-- Your side of building with steel (server/SteelFrame).
--   * The crane: E at the controls. A and D turn it, W and S move the hook out and in, Space and
--     Shift raise and lower it. E picks a piece up or sets it down, and Q gets you out.
--   * Lining up: hold E and let go to turn the piece until its holes match.
--   * Bolts: hold E to tighten, and let go while the needle is in the green.
-- Also draws the crane on everyone's screen.
local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local SteelCatalog = require(ReplicatedStorage.Shared.SteelCatalog)
local Style = require(ReplicatedStorage.Shared.UIStyle)
local Aim = require(script.Parent.Aim)
local BuildMode = require(script.Parent.BuildMode)
local EffectKit = require(script.Parent.EffectKit)
local HUD = require(script.Parent.HUD)
local WorkHint = require(script.Parent.WorkHint)

local NOTICE = 42
local TURN_MAX = 18 -- how far a piece can be off while you line it up
local PUSH, PUSH_BACK = 15, 13 -- how fast it turns while you hold and after you let go
local KEYS = {
	[Enum.KeyCode.A] = { "Turn", -1 }, [Enum.KeyCode.D] = { "Turn", 1 },
	[Enum.KeyCode.W] = { "Out", 1 }, [Enum.KeyCode.S] = { "Out", -1 },
	[Enum.KeyCode.Space] = { "Hook", 1 }, [Enum.KeyCode.LeftShift] = { "Hook", -1 },
}
local SPEEDS = { Turn = SteelCatalog.TURN_SPEED, Out = SteelCatalog.OUT_SPEED, Hook = SteelCatalog.HOOK_SPEED }

local SOUNDS = {
	clank = { id = "rbxassetid://9116519119", volume = 0.7, length = 0.8, speed = 0.7 },
	hook = { id = "rbxassetid://9116519119", volume = 0.4, length = 0.4, speed = 1.3 },
	ratchet = { id = "rbxassetid://9116519119", volume = 0.18, length = 0.12, speed = 2.2 },
	thud = { id = "rbxassetid://9120957463", volume = 0.9, length = 0.8, speed = 0.8 },
	section = { id = "rbxassetid://130378474223829", volume = 0.6 },
}

local player = Players.LocalPlayer
local SteelWork = {}
local work: RemoteEvent
local target: any = nil -- { site, what = "crane"|"controls"|"piece"|"bolt", part, model }
local held = false
local driving: Model? = nil

-- The crane on your screen, for every site: where it is, how fast it goes and how the load swings.
local cranes: { [Instance]: any } = {}
local angles: { [Instance]: number } = {}

local function rootOf(who: Player): BasePart?
	return who.Character and who.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

----------------------------------------------------------------------------------------------------
-- The crane
----------------------------------------------------------------------------------------------------

local pressed: { [Enum.KeyCode]: boolean } = {}
local sinceSent = 0

-- You look right through the mast while you drive, so it's never in the way.
local function fadeMast(site: Model, amount: number)
	for _, part in site:GetChildren() do
		if part.Name == "Mast" or part.Name == "Rung" then
			(part :: BasePart).LocalTransparencyModifier = amount
		end
	end
end

local function stopDriving()
	if not driving then
		return
	end
	fadeMast(driving, 0)
	driving = nil
	table.clear(pressed)
	ContextActionService:UnbindAction("DriveCrane")
	RunService:UnbindFromRenderStep("CraneCamera")
	workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
end

local function startDriving(site: Model)
	driving = site
	fadeMast(site, 0.9)
	-- Takes these keys away from walking and jumping.
	local keys = {}
	for key in KEYS do
		table.insert(keys, key)
	end
	ContextActionService:BindActionAtPriority("DriveCrane", function(_, state, input)
		pressed[input.KeyCode] = state == Enum.UserInputState.Begin
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 50, table.unpack(keys))
	local camera = workspace.CurrentCamera
	local place = camera.CFrame
	RunService:BindToRenderStep("CraneCamera", Enum.RenderPriority.Camera.Value + 10, function(deltaTime)
		local crane = cranes[site]
		if not crane or not site.Parent then
			stopDriving()
			return
		end
		-- From the crane's side, above and behind the hook, so W is always away from you.
		local base = site:GetAttribute("Base") :: CFrame
		local hook = SteelCatalog.hook(base, crane.Turn, crane.Out, crane.Hook)
		local out = (hook - base.Position) * Vector3.new(1, 0, 1)
		local from = hook - out.Unit * 20 + Vector3.new(0, 11, 0)
		place = place:Lerp(CFrame.lookAt(from, hook - Vector3.yAxis * 6), math.min(deltaTime * 6, 1))
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = place
	end)
end

local function drawCrane(site: any, deltaTime: number)
	local crane = cranes[site]
	if not crane then
		crane = { speed = { Turn = 0, Out = 0, Hook = 0 }, swing = Vector3.zero, swingSpeed = Vector3.zero }
		for name in SPEEDS do
			crane[name] = site:GetAttribute(name)
		end
		cranes[site] = crane
	end
	local limits = { Turn = { -1e6, 1e6 }, Out = { SteelCatalog.OUT_MIN, SteelCatalog.OUT_MAX }, Hook = { SteelCatalog.HOOK_MIN, SteelCatalog.HOOK_MAX } }
	for name, top in SPEEDS do
		if driving == site then
			local want = 0
			for key, does in KEYS do
				if pressed[key] and does[1] == name then
					want += does[2]
				end
			end
			-- It takes a moment to get going and to stop.
			crane.speed[name] += (want * top - crane.speed[name]) * math.min(deltaTime * 4, 1)
			crane[name] = math.clamp(crane[name] + crane.speed[name] * deltaTime, limits[name][1], limits[name][2])
		else
			crane[name] += (site:GetAttribute(name) - crane[name]) * math.min(deltaTime * 8, 1)
		end
	end
	local base = site:GetAttribute("Base") :: CFrame
	local hook = SteelCatalog.hook(base, crane.Turn, crane.Out, crane.Hook)
	-- The load lags behind and swings.
	local speed = (hook - (crane.last or hook)) / math.max(deltaTime, 1 / 240)
	local push = (speed - (crane.lastSpeed or speed)) * Vector3.new(1, 0, 1)
	crane.last, crane.lastSpeed = hook, speed
	crane.swingSpeed += -push * 0.1 - (crane.swing * 7 + crane.swingSpeed * 1.3) * deltaTime
	crane.swing += crane.swingSpeed * deltaTime
	if crane.swing.Magnitude > 1.6 then
		crane.swing = crane.swing.Unit * 1.6
	end
	local hangs = hook + crane.swing

	local arm = base * CFrame.new(0, SteelCatalog.MAST, 0) * CFrame.Angles(0, -math.rad(crane.Turn), 0)
	local trolley = arm * CFrame.new(crane.Out, 0, 0)
	local parts, places = {}, {}
	for _, part in site.Crane:GetChildren() do
		local group, offset = part:GetAttribute("Group"), part:GetAttribute("Offset")
		local place
		if group == "Arm" then
			place = arm * offset
		elseif group == "Trolley" then
			place = trolley * offset
		elseif group == "Hook" then
			place = CFrame.new(hangs) * arm.Rotation * offset
		else
			local length = (trolley.Position - hangs).Magnitude
			part.Size = Vector3.new(0.14, length, 0.14)
			place = CFrame.lookAt((trolley.Position + hangs) / 2, hangs, arm.RightVector) * CFrame.Angles(math.rad(90), 0, 0)
		end
		table.insert(parts, part)
		table.insert(places, place)
	end
	local load = site:GetAttribute("Load")
	local piece = if load ~= "" then site.Pieces:FindFirstChild(load) else nil
	if piece and piece:GetAttribute("State") == "Hanging" then
		local half = if piece:GetAttribute("Kind") == "Column" then 5 else 0.73
		local place = CFrame.new(hangs - Vector3.yAxis * (SteelCatalog.CHAIN + half)) * base.Rotation
		crane.load = place
		for _, part in piece:GetChildren() do
			if part:IsA("BasePart") then
				table.insert(parts, part)
				table.insert(places, place * part:GetAttribute("Offset"))
			end
		end
	else
		crane.load = nil
	end
	workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
end

-- The outline the load is over, if it's close enough to set down.
local function overSpot(site: any): Model?
	local crane = cranes[site]
	local piece = site.Pieces:FindFirstChild(site:GetAttribute("Load"))
	if not crane or not crane.load or not piece then
		return nil
	end
	local at = crane.load.Position - crane.swing
	for _, spot in site.Spots:GetChildren() do
		if spot:GetAttribute("Kind") == piece:GetAttribute("Kind") then
			local offset = at - spot:GetAttribute("Place").Position
			if (offset * Vector3.new(1, 0, 1)).Magnitude <= SteelCatalog.LAND and offset.Y > -0.6 and offset.Y <= SteelCatalog.LAND_HIGH then
				return spot
			end
		end
	end
	return nil
end

----------------------------------------------------------------------------------------------------
-- On the ground
----------------------------------------------------------------------------------------------------

local function scan()
	target = nil
	local root = rootOf(player)
	if not root or BuildMode.isActive() then
		return
	end
	local site, near = nil, NOTICE
	for _, each in CollectionService:GetTagged(SteelCatalog.TAG) do
		local distance = (each:GetAttribute("Center") - root.Position).Magnitude
		if distance < near then
			site, near = each, distance
		end
	end
	if not site or not site:FindFirstChild("Pieces") or not site:FindFirstChild("Controls") then
		return
	end
	local found: any = { site = site }
	target = found
	if driving == site then
		found.what = "crane"
		return
	elseif site:GetAttribute("Finished") or player:GetAttribute("Carrying") then
		target = nil
		return
	end
	-- With the dot: what you're looking at. Otherwise whatever is closest to you.
	local _, point = nil, nil
	if Aim.active then
		_, point = Aim.point()
	end
	local best = if point then 3.5 else 13
	for _, model in site.Pieces:GetChildren() do
		local state = model:GetAttribute("State")
		if state == "Bolts" or state == "Loose" then
			for _, part in model:GetChildren() do
				if part:IsA("BasePart") and (state == "Loose" or part:GetAttribute("Open")) and SteelCatalog.near(root.Position, part.Position, if state == "Loose" then part.Size / 2 else nil) then
					local from = point or root.Position
					local at, half = part.CFrame:PointToObjectSpace(from), part.Size / 2
					local offset = part.CFrame:PointToWorldSpace(at:Max(-half):Min(half)) - from
					-- Things overhead count as close when you're standing under them.
					local away = (if point then offset else offset * Vector3.new(1, 0.15, 1)).Magnitude
					if away < best then
						best = away
						found.what, found.part, found.model = if state == "Loose" then "piece" else "bolt", part, model
					end
				end
			end
		end
	end
	local toControls = (site.Controls.Position - root.Position).Magnitude
	if toControls < SteelCatalog.CONTROLS and (not found.what or toControls < best) then
		found.what, found.part = "controls", site.Controls
	end
end

local function showPiece(model: Model, angle: number)
	-- The server knows it as turned by "Off"; this shows it at `angle` instead.
	local place = model:GetAttribute("Place") :: CFrame
	local straight = place * CFrame.Angles(0, -math.rad(model:GetAttribute("Off") or 0), 0)
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			part.CFrame = straight * CFrame.Angles(0, math.rad(angle), 0) * part:GetAttribute("Offset")
		end
	end
end

local lining: any = nil -- { model, speed, time, moving, sent }
local function lineUp(deltaTime: number)
	local current = target
	local model = current and current.what == "piece" and current.model
	if not model or model:GetAttribute("State") ~= "Loose" then
		lining = nil
		return
	end
	if not lining or lining.model ~= model then
		lining = { model = model, speed = 0, time = 0, moving = false, sent = false }
		held = false
	end
	local angle = angles[model] or model:GetAttribute("Off")
	lining.moving = lining.moving or held
	if lining.moving and not lining.sent then
		lining.speed += ((if held then PUSH else -PUSH_BACK) - lining.speed) * math.min(deltaTime * 5, 1)
		angle = math.clamp(angle + lining.speed * deltaTime, -TURN_MAX, TURN_MAX)
		if math.abs(angle) == TURN_MAX then
			lining.speed = 0
		end
		lining.time = if math.abs(angle) <= SteelCatalog.LINED_UP then lining.time + deltaTime else math.max(lining.time - deltaTime * 0.5, 0)
		if lining.time >= SteelCatalog.LINE_TIME then
			lining.sent = true
			angle = 0
			work:FireServer("lined", current.site, model)
		end
	end
	angles[model] = angle
	showPiece(model, angle)
end

local bolting: any = nil -- { bolt, amount, wrench }
local function stopBolting(good: boolean?)
	if not bolting then
		return
	end
	local bolt = bolting.bolt
	bolting.wrench:Destroy()
	if good ~= nil then
		work:FireServer("bolt", bolting.site, bolt, good)
	end
	bolting = nil
end

local function tighten(deltaTime: number)
	local current = target
	local bolt = current and current.what == "bolt" and current.part
	if not bolting then
		if held and bolt and bolt:GetAttribute("Open") then
			held = false -- one try per press
			local wrench = Instance.new("Part")
			wrench.Name = "Wrench"
			wrench.Size, wrench.Color = Vector3.new(2.6, 0.3, 0.45), Color3.fromRGB(230, 126, 50)
			wrench.Material = Enum.Material.SmoothPlastic
			wrench.Anchored, wrench.CanCollide, wrench.CanQuery, wrench.CanTouch = true, false, false, false
			wrench.Parent = EffectKit.folder
			bolting = { bolt = bolt, site = current.site, amount = 0, wrench = wrench, click = 0, down = true }
		end
		return
	end
	if not bolting.bolt.Parent or bolt ~= bolting.bolt then
		stopBolting(nil)
		return
	end
	if not bolting.down then
		local good = bolting.amount >= SteelCatalog.GREEN_FROM and bolting.amount <= SteelCatalog.GREEN_TO
		if not good then
			HUD.toast(if bolting.amount < SteelCatalog.GREEN_FROM then "Still loose. Hold it a bit longer" else "Too tight! Let go in the green")
		end
		stopBolting(good)
		return
	end
	bolting.amount = math.min(bolting.amount + deltaTime / SteelCatalog.TIGHTEN, 1)
	if bolting.amount // 0.12 > bolting.click then
		bolting.click = bolting.amount // 0.12
		EffectKit.play(SOUNDS.ratchet, bolting.bolt.Position, 0.9 + bolting.amount * 0.5)
	end
	bolting.wrench.CFrame = CFrame.new(bolting.bolt.Position) * CFrame.Angles(0, -bolting.amount * 9, 0) * CFrame.new(1.1, 0.1, 0)
	if bolting.amount >= 1 then
		bolting.down = false
	end
end

local function press()
	held = true
	scan()
	local current = target
	if not current then
		return
	elseif current.what == "controls" then
		held = false
		work:FireServer("operate", current.site)
	elseif current.what == "crane" then
		held = false
		work:FireServer("hook", current.site)
	end
end

local function release()
	held = false
	if bolting then
		bolting.down = false
	end
end

----------------------------------------------------------------------------------------------------

local effects = {}
function effects.hook(piece: Model)
	EffectKit.play(SOUNDS.hook, (piece:GetAttribute("Place") :: CFrame).Position)
end
function effects.land(piece: Model)
	local at = (piece:GetAttribute("Place") :: CFrame).Position
	angles[piece] = piece:GetAttribute("Off")
	EffectKit.play(SOUNDS.clank, at)
	EffectKit.play(SOUNDS.thud, at, 1, 0.6)
	EffectKit.emit(at - Vector3.yAxis * (if piece:GetAttribute("Kind") == "Column" then 4.6 else 0.6), EffectKit.dust(Color3.fromRGB(190, 186, 178), 1.6), 10)
	EffectKit.shake(0.6, 0.25)
end
function effects.lined(piece: Model)
	angles[piece] = nil
	EffectKit.play(SOUNDS.clank, (piece:GetAttribute("Place") :: CFrame).Position, 1.4)
end
function effects.bolt(bolt: BasePart, good: boolean)
	EffectKit.play(if good then SOUNDS.hook else SOUNDS.ratchet, bolt.Position, if good then 1.2 else 0.6)
	if good then
		EffectKit.emit(bolt.Position, EffectKit.sparkle(Color3.fromRGB(255, 226, 120)), 8)
	end
end
function effects.tight(piece: Model)
	EffectKit.play(SOUNDS.section, (piece:GetAttribute("Place") :: CFrame).Position)
end
function effects.finish(site: Model)
	EffectKit.floatText(site:GetAttribute("Center") + Vector3.yAxis * 15, "Steel frame built!", Style.Colors.Gold, 38, 3, 4)
end

function SteelWork.start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	work = remotes:WaitForChild("SteelWork", 20) :: RemoteEvent
	if not work then
		return -- only exists in Studio for now
	end
	work.OnClientEvent:Connect(HUD.toast)
	local fx = remotes:WaitForChild("SteelFX") :: RemoteEvent
	fx.OnClientEvent:Connect(function(kind: string, subject: any, ...)
		if subject then
			effects[kind](subject, ...)
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		elseif input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonX then
			press()
		elseif input.KeyCode == Enum.KeyCode.Q and driving then
			work:FireServer("operate", driving)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonX then
			release()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		release()
		table.clear(pressed)
	end)

	local hint = WorkHint.new("SteelUI", press, release)
	local focus = Instance.new("Highlight")
	focus.Name = "SteelTarget"
	focus.FillTransparency, focus.FillColor, focus.OutlineColor = 0.75, Style.Colors.Gold, Color3.fromRGB(255, 229, 127)
	focus.Enabled = false
	focus.Parent = workspace
	-- Straight down from the load, so you can tell where it is.
	local plumb = Instance.new("Part")
	plumb.Name = "PlumbLine"
	plumb.Anchored, plumb.CanCollide, plumb.CanQuery, plumb.CanTouch, plumb.CastShadow = true, false, false, false, false
	plumb.Material, plumb.Transparency = Enum.Material.Neon, 0.35

	local function refresh()
		local current = target
		focus.Enabled, plumb.Parent = false, nil
		if not current then
			hint.hide()
			return
		end
		local site, what = current.site, current.what
		local done, all, loose, open = 0, 0, 0, 0
		for _, model in site.Pieces:GetChildren() do
			all += 1
			local state = model:GetAttribute("State")
			done += if state == "Done" then 1 else 0
			loose += if state == "Loose" then 1 else 0
			open += if state == "Bolts" then 1 else 0
		end
		local step = `Steel frame:  {done}/{all} pieces`
		if what == "crane" then
			local crane = cranes[site]
			local loaded = site:GetAttribute("Load") ~= ""
			local spot = overSpot(site)
			local ready = spot ~= nil
			local hook = SteelCatalog.hook(site:GetAttribute("Base"), crane.Turn, crane.Out, crane.Hook)
			if not loaded then
				for _, model in site.Pieces:GetChildren() do
					if model:GetAttribute("State") == "Yard" and ((model:GetAttribute("Place").Position - hook) * Vector3.new(1, 0.6, 1)).Magnitude < SteelCatalog.GRAB then
						ready = true
						focus.Adornee, focus.Enabled = model, true
					end
				end
			elseif spot then
				focus.Adornee, focus.Enabled = spot, true
			end
			local text = if ready then (if loaded then "[E] Set it down" else "[E] Hook it on") elseif loaded then "Lower it onto a blue outline" elseif loose + open > 0 and site.Spots:FindFirstChildOfClass("Model") == nil then "[Q] Get out and bolt it together" else "Lower the hook onto a piece of steel"
			hint.show("A/D turn   W/S out and in   Space up   Shift down   Q get out", text, 0)
			-- From the bottom of whatever hangs there to the ground.
			local bottom = hook.Y - (if not loaded then 0.8 elseif crane.load then hook.Y - crane.load.Position.Y + (if site.Pieces[site:GetAttribute("Load")]:GetAttribute("Kind") == "Column" then 5 else 0.7) else 0)
			local ground = (site:GetAttribute("Base") :: CFrame).Y + 0.1
			if bottom > ground + 0.2 then
				plumb.Size = Vector3.new(0.15, bottom - ground, 0.15)
				plumb.Position = Vector3.new(hook.X, (bottom + ground) / 2, hook.Z)
				plumb.Color = if ready then Color3.fromRGB(110, 220, 80) else Color3.fromRGB(255, 205, 80)
				plumb.Parent = workspace
			end
			return
		end
		if what == "controls" then
			local operator = site:GetAttribute("Operator")
			hint.show(step, if operator == 0 then "[E] Drive the crane" else "Someone else is driving it", done / all)
			focus.Adornee, focus.Enabled = current.part, true
		elseif what == "piece" then
			hint.show("Line up the holes", if WorkHint.isTouch() then "Hold here and let go to center it" else "Hold [E] and let go to center it", if lining then lining.time / SteelCatalog.LINE_TIME else 0)
			hint.level((angles[current.model] or 0) / TURN_MAX, SteelCatalog.LINED_UP / TURN_MAX)
		elseif what == "bolt" then
			hint.show("Tighten the bolts", if WorkHint.isTouch() then "Hold here, let go in the green" else "Hold [E], let go in the green", 0)
			hint.gauge(if bolting then bolting.amount else 0, SteelCatalog.GREEN_FROM, SteelCatalog.GREEN_TO)
			focus.Adornee, focus.Enabled = current.part, true
		else
			hint.show(step, if loose > 0 then "Go to the crooked piece and line it up" elseif open > 0 then "Tighten the bolts" else "Go to the crane controls", done / all)
		end
	end

	local sinceHint = 0
	RunService.PreRender:Connect(function(deltaTime)
		for _, site in CollectionService:GetTagged(SteelCatalog.TAG) do
			if site:FindFirstChild("Crane") and site:FindFirstChild("Pieces") and site:GetAttribute("Base") then
				local mine = site:GetAttribute("Operator") == player.UserId
				if mine and driving ~= site then
					startDriving(site :: Model)
				elseif not mine and driving == site then
					stopDriving()
				end
				drawCrane(site, deltaTime)
			end
		end
		if driving and not driving.Parent then
			stopDriving()
		end
		sinceSent += deltaTime
		if driving and sinceSent > 1 / 15 then
			sinceSent = 0
			local crane = cranes[driving]
			work:FireServer("move", driving, crane.Turn, crane.Out, crane.Hook)
		end
		scan()
		lineUp(deltaTime)
		tighten(deltaTime)
		sinceHint += deltaTime
		if sinceHint > 0.05 or lining or bolting then
			sinceHint = 0
			refresh()
		end
	end)
end

return SteelWork
