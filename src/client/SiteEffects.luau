-- Construction "juice": sounds, particles and small animations for taking, placing,
-- hammering, finishing a section and finishing a building.
-- The server reports what happened through the SiteFX remote (see Construction.luau).
-- Nothing here changes the game, it only makes it look and sound good, so every
-- change made to a real part is put back right after.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local UIStyle = require(ReplicatedStorage.Shared.UIStyle)

local player = Players.LocalPlayer

local MAX_DISTANCE = 160 -- skip effects this far from the camera

-- Free sounds: ProSoundEffects (licensed by Roblox for every experience), Daily Sounds,
-- and an APM Music sting. `length` cuts a long recording down to its first hit.
local SOUNDS = {
	hammer = { id = "rbxassetid://9114756156", volume = 0.7, length = 0.35 },
	placeWood = { id = "rbxassetid://9120860099", volume = 0.6, length = 0.7 },
	placeMetal = { id = "rbxassetid://9116519119", volume = 0.45, length = 0.7 },
	grabWood = { id = "rbxassetid://9120860099", volume = 0.3, length = 0.25, speed = 1.5 },
	grabMetal = { id = "rbxassetid://9116519119", volume = 0.25, length = 0.25, speed = 1.4 },
	section = { id = "rbxassetid://130378474223829", volume = 0.6 },
	pop = { id = "rbxassetid://106984966606682", volume = 0.5 },
	finish = { id = "rbxassetid://1839881844", volume = 0.5, length = 3.5 },
}

local DUST = {
	Texture = "rbxasset://textures/particles/smoke_main.dds",
	Color = ColorSequence.new(Color3.fromRGB(214, 196, 160)),
	Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 2.2) }),
	Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) }),
	Lifetime = NumberRange.new(0.45, 0.8),
	Speed = NumberRange.new(2, 5),
	SpreadAngle = Vector2.new(180, 180),
	Acceleration = Vector3.new(0, 2, 0),
	Drag = 4,
	Rotation = NumberRange.new(0, 360),
	RotSpeed = NumberRange.new(-90, 90),
}

local SPARKLE = {
	Texture = "rbxasset://textures/particles/sparkles_main.dds",
	Color = ColorSequence.new(Color3.fromRGB(255, 226, 120)),
	Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) }),
	Lifetime = NumberRange.new(0.4, 0.7),
	Speed = NumberRange.new(4, 8),
	SpreadAngle = Vector2.new(180, 180),
	LightEmission = 1,
	Drag = 3,
}

local CONFETTI_COLORS = {
	Color3.fromRGB(242, 119, 48), Color3.fromRGB(247, 197, 49), Color3.fromRGB(93, 187, 47),
	Color3.fromRGB(70, 160, 230), Color3.fromRGB(230, 80, 140), Color3.fromRGB(255, 255, 255),
}

local function random(min: number, max: number): number
	return min + math.random() * (max - min)
end

local function closeEnough(position: Vector3): boolean
	return (workspace.CurrentCamera.CFrame.Position - position).Magnitude <= MAX_DISTANCE
end

-- Plays a sound in the world at `position`. `pitch` multiplies its speed (and pitch).
local function play(name: string, position: Vector3, pitch: number?)
	local def = SOUNDS[name]
	local holder = Instance.new("Attachment")
	holder.WorldPosition = position
	holder.Parent = workspace.Terrain
	local sound = Instance.new("Sound")
	sound.SoundId = def.id
	sound.Volume = def.volume
	sound.PlaybackSpeed = (def.speed or 1) * (pitch or 1)
	sound.RollOffMaxDistance = 120
	sound.Parent = holder
	sound:Play()
	if def.length then
		-- Fade out quickly instead of cutting off with a click.
		task.delay(def.length, function()
			TweenService:Create(sound, TweenInfo.new(0.08), { Volume = 0 }):Play()
		end)
	end
	Debris:AddItem(holder, (def.length or 4) + 0.5)
end

local function emit(position: Vector3, props: { [string]: any }, count: number)
	local holder = Instance.new("Attachment")
	holder.WorldPosition = position
	holder.Parent = workspace.Terrain
	local emitter = Instance.new("ParticleEmitter")
	for key, value in props do
		(emitter :: any)[key] = value
	end
	emitter.Enabled = false
	emitter.Parent = holder
	emitter:Emit(count)
	Debris:AddItem(holder, 2)
end

-- Little flat pieces that fly out and fall: wood chips, metal flecks, confetti.
local function debris(position: Vector3, colors: { Color3 }, count: number, size: Vector3, upSpeed: number, life: number)
	for _ = 1, count do
		local bit = Instance.new("Part")
		bit.Size = size
		bit.Color = colors[math.random(1, #colors)]
		bit.Material = Enum.Material.SmoothPlastic
		bit.CanCollide = false
		bit.CanQuery = false
		bit.CanTouch = false
		bit.CastShadow = false
		bit.Massless = true
		bit.CFrame = CFrame.new(position) * CFrame.Angles(random(0, 6), random(0, 6), random(0, 6))
		bit.Parent = workspace
		bit.AssemblyLinearVelocity = Vector3.new(random(-1, 1) * upSpeed * 0.5, random(0.6, 1) * upSpeed, random(-1, 1) * upSpeed * 0.5)
		bit.AssemblyAngularVelocity = Vector3.new(random(-20, 20), random(-20, 20), random(-20, 20))
		TweenService:Create(bit, TweenInfo.new(life * 0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, life * 0.5), { Transparency = 1 }):Play()
		Debris:AddItem(bit, life + 0.1)
	end
end

-- Floating text that rises and fades, e.g. hammer progress or "+$1/s".
local function floatText(position: Vector3, text: string, color: Color3, size: number, duration: number, rise: number)
	local holder = Instance.new("Attachment")
	holder.WorldPosition = position
	holder.Parent = workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(200, size + 12)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Adornee = holder
	gui.Parent = holder
	local label = UIStyle.text({ Text = text, TextSize = size, TextColor3 = color, Stroke = 2.5, Size = UDim2.fromScale(1, 1), Parent = gui })
	local info = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(gui, info, { StudsOffset = Vector3.new(0, rise, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(duration * 0.4, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, duration * 0.6), { TextTransparency = 1 }):Play()
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke then
		TweenService:Create(stroke, TweenInfo.new(duration * 0.4, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, duration * 0.6), { Transparency = 1 }):Play()
	end
	Debris:AddItem(holder, duration + 0.1)
end

-- Runs `step(alpha)` every frame for `duration` seconds (alpha goes 0 -> 1).
local function animate(duration: number, step: (number) -> (), done: (() -> ())?)
	local start = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local alpha = math.min(1, (os.clock() - start) / duration)
		step(alpha)
		if alpha >= 1 then
			connection:Disconnect()
			if done then
				done()
			end
		end
	end)
end

local function nearestPoint(part: BasePart, to: Vector3): Vector3
	local localPoint = part.CFrame:PointToObjectSpace(to)
	local half = part.Size / 2
	return part.CFrame:PointToWorldSpace(localPoint:Max(-half):Min(half))
end

-- A brief white flash over a part (a SelectionBox with a see-through surface).
local function flash(part: BasePart, duration: number)
	local box = Instance.new("SelectionBox")
	box.Adornee = part
	box.Color3 = Color3.fromRGB(255, 236, 160)
	box.LineThickness = 0.04
	box.SurfaceColor3 = Color3.new(1, 1, 1)
	box.SurfaceTransparency = 0.35
	box.Parent = part
	local info = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(box, info, { SurfaceTransparency = 1, Transparency = 1 }):Play()
	Debris:AddItem(box, duration + 0.05)
end

-- Camera shake for the local player's own hammer hits.
local shakeUntil, shakeStrength = 0, 0
RunService:BindToRenderStep("SiteEffectsShake", Enum.RenderPriority.Camera.Value + 2, function()
	local remaining = shakeUntil - os.clock()
	if remaining <= 0 then
		return
	end
	local strength = shakeStrength * remaining / 0.15
	local camera = workspace.CurrentCamera
	camera.CFrame *= CFrame.Angles(math.rad(random(-1, 1) * strength), math.rad(random(-1, 1) * strength), 0)
end)
local function shake(strength: number)
	shakeStrength = strength
	shakeUntil = os.clock() + 0.15
end

------------------------------------------------------------------------------------------
-- Effects
------------------------------------------------------------------------------------------

-- A see-through copy of a part for flying around: keeps its look, drops scripts/welds/outlines.
local function visualCopy(part: BasePart): BasePart
	local copy = part:Clone()
	for _, child in copy:GetChildren() do
		if not (child:IsA("SurfaceAppearance") or child:IsA("Decal") or child:IsA("Texture")) then
			child:Destroy()
		end
	end
	copy.Name = "FXCopy"
	copy.Anchored = true
	copy.CanCollide, copy.CanQuery, copy.CanTouch = false, false, false
	copy.Transparency = 0
	copy.LocalTransparencyModifier = 0
	copy.Parent = workspace
	return copy
end

-- Carried pieces are hidden with Transparency, not LocalTransparencyModifier: Roblox's
-- camera scripts rewrite the modifier on everything inside a character, which made the
-- real plank show up in the hands while the flying copy was still on its way.
local function hideCarried(piece: BasePart)
	if piece:GetAttribute("FXHidden") == nil then
		piece:SetAttribute("FXHidden", piece.Transparency)
	end
	piece.Transparency = 1
end

local function showCarried(piece: BasePart)
	local original = piece:GetAttribute("FXHidden")
	if original ~= nil then
		piece.Transparency = original
		piece:SetAttribute("FXHidden", nil)
	end
end

-- Taking from the crate. The server reports the take *before* it hands the piece over,
-- so when the piece arrives in the hands it's hidden straight away and a copy rises out
-- of the crate and settles into the hands. Then the real one is shown again.
local recentTakes: { [Player]: { crate: BasePart, time: number } } = {}

local function onTake(crate: BasePart, taker: Player, material: string)
	if not crate or not crate.Parent or not closeEnough(crate.Position) then
		return
	end
	recentTakes[taker] = { crate = crate, time = os.clock() }
	play(if material == "Metal" then "grabMetal" else "grabWood", crate.Position)

	local baseSize, baseCFrame = crate.Size, crate.CFrame
	animate(0.28, function(alpha)
		local squash = math.sin(alpha * math.pi)
		local size = Vector3.new(baseSize.X * (1 + 0.06 * squash), baseSize.Y * (1 - 0.12 * squash), baseSize.Z * (1 + 0.06 * squash))
		crate.Size = size
		crate.CFrame = baseCFrame * CFrame.new(0, (size.Y - baseSize.Y) / 2, 0) -- keep the bottom on the ground
	end, function()
		crate.Size, crate.CFrame = baseSize, baseCFrame
	end)
end

local function liftFromCrate(piece: BasePart, crate: BasePart, delay: number)
	hideCarried(piece)
	task.delay(delay, function()
		if not piece.Parent then
			return
		end
		local flying = visualCopy(piece)
		local top = crate.Position + Vector3.new(0, crate.Size.Y / 2, 0)
		local start = top - Vector3.new(0, 0.3, 0) -- just inside the crate
		local rise = top + Vector3.new(0, 1.2, 0)
		animate(0.26, function(alpha)
			local t = 1 - (1 - alpha) ^ 2 -- quick out of the crate, gentle into the hands
			local hand = piece.CFrame -- follows the player if they're moving
			local control = rise:Lerp(Vector3.new(hand.X, rise.Y, hand.Z), 0.35)
			local position = (1 - t) ^ 2 * start + 2 * (1 - t) * t * control + t ^ 2 * hand.Position
			flying.CFrame = hand.Rotation + position -- same angle as in the hands: no spinning
		end, function()
			flying:Destroy()
			showCarried(piece)
		end)
	end)
end

local function watchCharacter(owner: Player, character: Model)
	character.ChildAdded:Connect(function(child)
		if child.Name ~= "CarriedPiece" or not child:IsA("BasePart") then
			return
		end
		local take = recentTakes[owner]
		if not take or os.clock() - take.time > 1 or not take.crate.Parent then
			return
		end
		-- A stack of several pieces comes out one after another.
		local index = 0
		for _, other in character:GetChildren() do
			if other ~= child and other.Name == "CarriedPiece" then
				index += 1
			end
		end
		liftFromCrate(child, take.crate, index * 0.07)
	end)
end

local function watchPlayer(owner: Player)
	if owner.Character then
		watchCharacter(owner, owner.Character)
	end
	owner.CharacterAdded:Connect(function(character)
		watchCharacter(owner, character)
	end)
end
for _, owner in Players:GetPlayers() do
	watchPlayer(owner)
end
Players.PlayerAdded:Connect(watchPlayer)
Players.PlayerRemoving:Connect(function(owner)
	recentTakes[owner] = nil
end)

-- Placing. The server reports the place *before* it changes anything, so the piece in the
-- hands and the blueprint ghost are hidden first. Once the finished piece arrives, a copy of
-- it is lowered into the slot (already lined up, no spinning), lands with a little bounce,
-- dust and a thud, and the slot flashes.
local function topCarried(character: Model?): BasePart?
	local top, height = nil, -math.huge
	if character then
		for _, piece in character:GetChildren() do
			if piece.Name == "CarriedPiece" and piece:IsA("BasePart") and piece.Position.Y > height then
				top, height = piece, piece.Position.Y
			end
		end
	end
	return top
end

local function onPlace(target: BasePart, from: CFrame, material: string, placer: Player?, quiet: boolean?)
	if not target or not target.Parent or not closeEnough(target.Position) then
		return
	end
	-- `quiet`: the other boards of a panel land along with the first, without their own thud.
	local held = not quiet and placer and topCarried(placer.Character)
	if held then
		hideCarried(held) -- the server removes it a moment later
	end
	target.LocalTransparencyModifier = 1

	task.spawn(function()
		-- Wait for the finished piece (it replicates right after this event).
		local waited = 0
		while not target:GetAttribute("Set") and target.Parent and waited < 1 do
			waited += task.wait()
		end
		if not target.Parent or not target:GetAttribute("Set") then
			target.LocalTransparencyModifier = 0
			return
		end
		local landing = target.CFrame
		local flying = visualCopy(target)
		-- Start a bit above the slot, nudged toward the player so it reads as set down by them.
		local toward = (from.Position - landing.Position) * Vector3.new(1, 0, 1)
		toward = if toward.Magnitude > 0.01 then toward.Unit * 0.5 else Vector3.zero
		local start = landing.Position + toward + Vector3.new(0, 1.3, 0)
		animate(0.16, function(alpha)
			local t = alpha * alpha -- speeds up as it drops into place
			flying.CFrame = landing.Rotation + start:Lerp(landing.Position, t)
		end, function()
			if not quiet then
				play(if material == "Metal" then "placeMetal" else "placeWood", landing.Position)
				emit(landing.Position - Vector3.new(0, target.Size.Y / 2, 0), DUST, 10)
			end
			animate(0.14, function(alpha)
				flying.CFrame = landing * CFrame.new(0, -0.1 * math.sin(alpha * math.pi), 0)
			end, function()
				flying:Destroy()
				target.LocalTransparencyModifier = 0
				flash(target, 0.3)
			end)
		end)
	end)
end

-- Hammer hit: wood chips (or metal flecks) fly, the section jolts, the nail "tink" climbs
-- in pitch with progress, progress pops up, and your own camera shakes a little.
local function onHit(folder: Instance, work: number, goal: number, hitter: Player, target: BasePart)
	if not folder or not target or not target.Parent or not closeEnough(target.Position) then
		return
	end
	local root = hitter.Character and hitter.Character:FindFirstChild("HumanoidRootPart")
	local point = if root then nearestPoint(target, root.Position) else target.Position
	local metal = target:GetAttribute("Resource") == "Metal"

	play("hammer", point, 0.9 + 0.25 * (work / goal))
	if metal then
		emit(point, SPARKLE, 8)
		debris(point, { Color3.fromRGB(190, 195, 205), Color3.fromRGB(140, 145, 155) }, 4, Vector3.new(0.12, 0.04, 0.12), 14, 0.6)
	else
		debris(point, { target.Color, target.Color:Lerp(Color3.new(1, 1, 1), 0.25) }, 6, Vector3.new(0.18, 0.08, 0.32), 16, 0.6)
	end
	floatText(point + Vector3.new(0, 1, 0), work .. " / " .. goal, Color3.fromRGB(255, 236, 160), 22, 0.7, 2.5)

	-- Jolt every piece of the section a hair, then put it back exactly.
	for _, part in folder:GetChildren() do
		if part:IsA("BasePart") then
			local base = part.CFrame
			local jolted = base * CFrame.new(0, -0.05, 0) * CFrame.Angles(math.rad(random(-1.5, 1.5)), 0, math.rad(random(-1.5, 1.5)))
			part.CFrame = jolted
			task.delay(0.07, function()
				if part.CFrame == jolted then -- don't undo a newer update from the server
					part.CFrame = base
				end
			end)
		end
	end

	if hitter == player then
		shake(0.6)
	end
end

-- Section finished: every piece flashes and sparkles as it snaps straight, with a chime.
local function onSection(folder: Instance)
	if not folder then
		return
	end
	local center
	for _, part in folder:GetChildren() do
		if part:IsA("BasePart") then
			center = center or part.Position
			flash(part, 0.45)
			emit(part.Position, SPARKLE, 4)
		end
	end
	if center and closeEnough(center) then
		play("section", center)
	end
end

local function showBanner(text: string)
	local screen = UIStyle.screen("Celebration", 20)
	local label = UIStyle.text({
		Text = text,
		TextSize = 64,
		Stroke = 4,
		TextColor3 = Color3.fromRGB(255, 236, 160),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.32),
		Size = UDim2.fromOffset(700, 90),
		Parent = screen,
	})
	local scale = Instance.new("UIScale")
	scale.Scale = 0
	scale.Parent = label
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	task.delay(1.8, function()
		TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 }):Play()
		Debris:AddItem(screen, 0.3)
	end)
end

-- Building finished: the props pop away one by one, confetti bursts, the building does a
-- little bounce, a banner shows for the owner, and its income floats up.
local function onFinish(site: Model, kit: Instance?, name: string, income: number?)
	if not site or not site.Parent then
		return
	end
	local boxCFrame, boxSize = site:GetBoundingBox()
	if not closeEnough(boxCFrame.Position) then
		return
	end

	local props = {}
	if kit then
		for _, prop in kit:GetChildren() do
			if prop:IsA("BasePart") and prop.Transparency < 1 then
				table.insert(props, prop)
			end
		end
	end
	table.sort(props, function(a, b)
		return a.Position.X + a.Position.Z < b.Position.X + b.Position.Z
	end)
	for index, prop in props do
		task.delay(0.06 * index, function()
			if not prop.Parent then
				return
			end
			TweenService:Create(prop, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Size = prop.Size * 0.05, Transparency = 1 }):Play()
			emit(prop.Position, DUST, 6)
			if index % 2 == 1 then
				play("pop", prop.Position, random(0.9, 1.2))
			end
		end)
	end

	task.delay(0.06 * #props + 0.2, function()
		if not site.Parent then
			return
		end
		local top = boxCFrame.Position + Vector3.new(0, boxSize.Y / 2, 0)
		play("finish", top)
		debris(top, CONFETTI_COLORS, 40, Vector3.new(0.35, 0.03, 0.22), 30, 2.2)
		emit(top, SPARKLE, 20)
		-- A quick bounce of the whole building, then exactly back to normal size.
		local ok = pcall(function()
			animate(0.35, function(alpha)
				site:ScaleTo(1 + 0.05 * math.sin(alpha * math.pi))
			end, function()
				site:ScaleTo(1)
			end)
		end)
		if not ok then
			pcall(site.ScaleTo, site, 1)
		end
		if income then
			floatText(top + Vector3.new(0, 1, 0), "+" .. UIStyle.formatMoney(income) .. "/s", Color3.fromRGB(150, 230, 90), 34, 2.2, 6)
		end
		if site:GetAttribute("OwnerUserId") == player.UserId then
			showBanner(string.upper(name) .. " BUILT!")
		end
	end)
end

local handlers = {
	take = onTake,
	place = onPlace,
	hit = onHit,
	section = onSection,
	finish = onFinish,
}

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SiteFX") :: RemoteEvent
remote.OnClientEvent:Connect(function(kind: string, ...)
	local handler = handlers[kind]
	if handler then
		-- One broken effect must never break the game: run each in its own protected call.
		local ok, err = pcall(handler, ...)
		if not ok then
			warn("SiteEffects " .. kind .. ": " .. tostring(err))
		end
	end
end)

return {}
