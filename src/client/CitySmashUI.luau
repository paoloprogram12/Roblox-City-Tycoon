-- Smashing the city's buildings, on your side: swinging at them, a bar that shows how much a piece
-- can still take, and what it all looks and sounds like (Remotes.CityFX, see server/CitySmash).
-- DemolitionUI passes on the clicks and draws the outline.
local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Style = require(ReplicatedStorage.Shared.UIStyle)
local Aim = require(script.Parent.Aim)
local EffectKit = require(script.Parent.EffectKit)
local HUD = require(script.Parent.HUD)
local ToolSwing = require(script.Parent.ToolSwing)

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local FAR = 700 -- a falling tower can be seen and heard from this far
-- ProSoundEffects, licensed by Roblox for every experience.
local SOUNDS = {
	concrete = { id = "rbxassetid://9118627392", volume = 0.8, length = 0.5, speed = 0.8 },
	glassHit = { id = "rbxassetid://9114756156", volume = 0.5, length = 0.3, speed = 1.7 },
	glass = { id = "rbxassetid://9118763679", volume = 0.9, length = 1.1 },
	rock = { id = "rbxassetid://9118588165", volume = 0.9, length = 1.1, speed = 0.8 },
	groan = { id = "rbxassetid://9114882891", volume = 2, length = 2.6, speed = 0.45 },
	rumble = { id = "rbxassetid://9116623943", volume = 1.8, length = 4, speed = 0.45 },
	crash = { id = "rbxassetid://9120957463", volume = 2, length = 2, speed = 0.6 },
	rise = { id = "rbxassetid://9116519119", volume = 0.5, length = 0.4, speed = 0.9 },
}
local DUST = Color3.fromRGB(204, 196, 182)
local CHIPS = {
	Glass = { Color3.fromRGB(150, 206, 214), Color3.fromRGB(196, 232, 236), Color3.fromRGB(112, 178, 194) },
	Concrete = { Color3.fromRGB(176, 166, 150), Color3.fromRGB(150, 142, 130), Color3.fromRGB(198, 186, 166) },
	Metal = { Color3.fromRGB(150, 156, 164), Color3.fromRGB(190, 194, 200) },
}

local CitySmashUI = {}
local smash: RemoteEvent

-- The city building this part is a piece of, if it is one.
function CitySmashUI.building(part: Instance?): Model?
	local model = part and part:FindFirstAncestorOfClass("Model")
	if model and model:GetAttribute("City") and (part :: Instance):FindFirstAncestor("Pieces") then
		return model
	end
	return nil
end

-- Doors and the ramps on the stairs belong to a bigger piece: that's the one you hit.
function CitySmashUI.piece(part: BasePart?): BasePart?
	if part and part:GetAttribute("Helper") and part.Parent and part.Parent:IsA("BasePart") then
		return part.Parent
	end
	return part
end

-- A click with a demolition tool. Returns true if it was at a city building.
function CitySmashUI.click(part: BasePart?, style: string?): boolean
	if not part or not CitySmashUI.building(part) then
		return false
	end
	if ToolSwing.play(style) then
		task.delay(ToolSwing.impact(style), function()
			if part.Parent then
				smash:FireServer(part)
			end
		end)
	end
	return true
end

------------------------------------------------------------------------------------------
-- Effects
------------------------------------------------------------------------------------------

local function distanceTo(position: Vector3): number
	return (workspace.CurrentCamera.CFrame.Position - position).Magnitude
end

-- EffectKit's sounds can't be heard far away, so the big ones are played closer to you.
local function playBig(sound, position: Vector3, pitch: number?)
	local camera = workspace.CurrentCamera.CFrame.Position
	local offset = position - camera
	if offset.Magnitude > FAR then
		return
	end
	local near = if offset.Magnitude > 30 then camera + offset.Unit * 30 else position
	EffectKit.play(sound, near, pitch, math.clamp(1.1 - offset.Magnitude / FAR, 0.1, 1))
end

local function shake(position: Vector3, strength: number, duration: number, range: number)
	local close = 1 - distanceTo(position) / range
	if close > 0 then
		EffectKit.shake(strength * close, duration)
	end
end

-- Dust that hangs around for a while.
local function cloud(position: Vector3, size: number, count: number)
	local dust = EffectKit.dust(DUST, size)
	dust.Lifetime = NumberRange.new(2, 4)
	dust.Speed = NumberRange.new(size * 1.5, size * 4.5)
	dust.Drag = 2
	-- EffectKit tidies up too soon for this.
	local holder = Instance.new("Attachment")
	holder.WorldPosition = position
	holder.Parent = workspace.Terrain
	local emitter = Instance.new("ParticleEmitter")
	for key, value in dust do
		(emitter :: any)[key] = value
	end
	emitter.Enabled = false
	emitter.Parent = holder
	emitter:Emit(count)
	Debris:AddItem(holder, 4.2)
end

local handlers = {}

function handlers.hit(part: BasePart, who: Player, health: number, from: Vector3, chips: { Color3 }?)
	if not part or not part.Parent or not EffectKit.closeEnough(part.Position) then
		return
	end
	local half = part.Size / 2
	local at = part.CFrame:PointToWorldSpace(part.CFrame:PointToObjectSpace(from):Max(-half):Min(half))
	local toward = (from - at) * Vector3.new(1, 0, 1)
	toward = if toward.Magnitude > 0.01 then toward.Unit else Vector3.zAxis
	local material = part:GetAttribute("Material") or "Concrete"
	EffectKit.play(if material == "Glass" then SOUNDS.glassHit else SOUNDS.concrete, at, 0.75 + 0.35 * health)
	EffectKit.bits(at + toward * 0.3, chips or CHIPS[material] or CHIPS.Concrete, 6, Vector3.new(0.35, 0.3, 0.3), 9, 9, 1, toward)
	EffectKit.emit(at, EffectKit.dust(DUST, 0.8), 5, toward)
	if who == player then
		EffectKit.shake(0.7)
	end
end

-- Dynamite going off.
function handlers.blast(position: Vector3)
	if distanceTo(position) > FAR then
		return
	end
	EffectKit.play(SOUNDS.crash, position, 1.35)
	cloud(position, 8, 14)
	shake(position, 2, 0.5, 90)
end

handlers["break"] = function(position: Vector3, material: string, kind: string, chips: { Color3 }?)
	if not EffectKit.closeEnough(position) then
		return
	end
	if material == "Glass" then
		EffectKit.play(SOUNDS.glass, position, EffectKit.random(0.9, 1.2))
	else
		EffectKit.play(SOUNDS.rock, position, EffectKit.random(0.85, 1.1))
	end
	EffectKit.bits(position, chips or CHIPS[material] or CHIPS.Concrete, if material == "Glass" then 14 else 8, Vector3.new(0.6, 0.5, 0.2), 14, 12, 1.4)
	cloud(position, 2, 6)
	shake(position, if kind == "Column" then 1.6 else 0.8, 0.25, 90)
end

function handlers.groan(position: Vector3)
	playBig(SOUNDS.groan, position)
	shake(position, 0.5, 0.7, 180)
end

function handlers.topple(root: BasePart?, position: Vector3, height: number)
	playBig(SOUNDS.rumble, position)
	-- Dust pours out from under it while it tips.
	if root and distanceTo(position) < FAR then
		local start = root.Position
		for i = 1, 8 do
			task.delay(i * 0.2, function()
				cloud(start + Vector3.new(EffectKit.random(-24, 24), EffectKit.random(-8, 2), EffectKit.random(-24, 24)), 7, 9)
			end)
		end
	end
	shake(position, 0.9, 2.5, 220)
end

function handlers.burst(middle: Vector3, spots: { Vector3 }, material: string, chips: { Color3 }?)
	if distanceTo(middle) > FAR then
		return
	end
	cloud(middle, 7, 8)
	if EffectKit.closeEnough(middle) then
		for _, spot in spots do
			EffectKit.bits(spot, chips or CHIPS[material] or CHIPS.Concrete, 5, Vector3.new(1, 0.8, 0.25), 18, 10, 1.6)
		end
	end
end

function handlers.land(position: Vector3, material: string)
	if distanceTo(position) > FAR then
		return
	end
	playBig(SOUNDS.crash, position, EffectKit.random(0.85, 1.15))
	if material == "Glass" then
		playBig(SOUNDS.glass, position, EffectKit.random(0.8, 1.1))
	end
	cloud(position + Vector3.yAxis * 3, 10, 24)
	shake(position, 2.6, 0.6, 260)
end

function handlers.cleared(position: Vector3)
	if distanceTo(position) < FAR then
		cloud(position + Vector3.yAxis * 4, 10, 24)
		playBig(SOUNDS.crash, position, 0.8)
	end
end

function handlers.rise(position: Vector3)
	if EffectKit.closeEnough(position) then
		EffectKit.play(SOUNDS.rise, position, EffectKit.random(0.95, 1.05))
		for _, side in { -1, 1 } do
			cloud(position + Vector3.new(side * 26, -5, side * 26), 3, 4)
			cloud(position + Vector3.new(side * 26, -5, -side * 26), 3, 4)
		end
	end
end

-- What you got for it. The money also shows up at the top of the screen.
function handlers.loot(position: Vector3, gained: { [string]: number }, cash: number)
	local list = {}
	for _, name in { "Wood", "Stone", "Metal" } do
		if gained[name] then
			table.insert(list, `+{gained[name]} {name}`)
		end
	end
	if cash > 0 then
		table.insert(list, `+${cash}`)
	end
	local text = table.concat(list, "  ")
	if cash > 0 then
		EffectKit.floatText(position, text, Style.Colors.Gold, 32, 2.4, 6) -- the whole building
	else
		EffectKit.floatText(position, text, Color3.new(1, 1, 1), 26, 1.3, 4)
	end
end

-- Under the dot: how much the piece you're looking at can still take.
local function makeBar()
	local screen = Style.screen("CityBar", 3)
	local back = Style.create("Frame", {
		Name = "Bar", Visible = false, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 34),
		Size = UDim2.fromOffset(120, 12), BackgroundColor3 = Style.Colors.Outline, Parent = screen,
	}, { Style.corner(6), Style.outline(2) })
	local fill = Style.create("Frame", {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = Style.Colors.Gold, Parent = back,
	}, { Style.corner(6) })
	RunService.Heartbeat:Connect(function()
		local part = if Aim.active then CitySmashUI.piece((Aim.part())) else nil
		local health = if CitySmashUI.building(part) then (part :: BasePart):GetAttribute("Health") else nil
		back.Visible = health ~= nil
		if health then
			fill.Size = UDim2.fromScale(health, 1)
		end
	end)
end

function CitySmashUI.start()
	smash = remotes:WaitForChild("SmashCity") :: RemoteEvent
	smash.OnClientEvent:Connect(HUD.toast)
	local fx = remotes:WaitForChild("CityFX") :: RemoteEvent
	fx.OnClientEvent:Connect(function(kind: string, ...)
		local handler = handlers[kind]
		if handler then
			-- One broken effect must never break the game.
			local ok, err = pcall(handler, ...)
			if not ok then
				warn("CitySmashUI " .. kind .. ": " .. tostring(err))
			end
		end
	end)
	makeBar()
end

return CitySmashUI
