-- Small building blocks for client-only effects: sounds, particle puffs, flying bits,
-- floating text, frame-by-frame animations and camera shake.
-- Nothing here changes the game; it only makes things look and sound good.
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local UIStyle = require(ReplicatedStorage.Shared.UIStyle)

local EffectKit = {}

export type Sound = { id: string, volume: number, length: number?, speed: number? }

EffectKit.MAX_DISTANCE = 160 -- skip effects this far from the camera

-- A folder for everything effects create, so it's easy to find (and ignore) in the Explorer.
local folder = Instance.new("Folder")
folder.Name = "ClientEffects"
folder.Parent = workspace
EffectKit.folder = folder

local DUST_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

function EffectKit.dust(color: Color3, size: number?): { [string]: any }
	local s = size or 1
	return {
		Texture = DUST_TEXTURE,
		Color = ColorSequence.new(color),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6 * s), NumberSequenceKeypoint.new(1, 2.4 * s) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.5, 0.9),
		Speed = NumberRange.new(2, 6),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, 2, 0),
		Drag = 4,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-90, 90),
	}
end

function EffectKit.sparkle(color: Color3): { [string]: any }
	return {
		Texture = SPARKLE_TEXTURE,
		Color = ColorSequence.new(color),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0) }),
		Lifetime = NumberRange.new(0.3, 0.55),
		Speed = NumberRange.new(6, 11),
		SpreadAngle = Vector2.new(70, 70),
		LightEmission = 1,
		Drag = 3,
		Acceleration = Vector3.new(0, -20, 0),
	}
end

function EffectKit.random(min: number, max: number): number
	return min + math.random() * (max - min)
end
local random = EffectKit.random

function EffectKit.closeEnough(position: Vector3): boolean
	return (workspace.CurrentCamera.CFrame.Position - position).Magnitude <= EffectKit.MAX_DISTANCE
end

-- Plays a sound in the world at `position`. `pitch` multiplies its speed (and pitch).
function EffectKit.play(def: Sound, position: Vector3, pitch: number?, volume: number?)
	local holder = Instance.new("Attachment")
	holder.WorldPosition = position
	holder.Parent = workspace.Terrain
	local sound = Instance.new("Sound")
	sound.SoundId = def.id
	sound.Volume = def.volume * (volume or 1)
	sound.PlaybackSpeed = (def.speed or 1) * (pitch or 1)
	sound.RollOffMaxDistance = 140
	sound.Parent = holder
	sound:Play()
	if def.length then
		-- Fade out quickly instead of cutting off with a click.
		task.delay(def.length, function()
			TweenService:Create(sound, TweenInfo.new(0.1), { Volume = 0 }):Play()
		end)
	end
	Debris:AddItem(holder, (def.length or 5) + 0.5)
end

-- A one-off burst of particles at `position`.
function EffectKit.emit(position: Vector3, props: { [string]: any }, count: number, direction: Vector3?)
	local holder = Instance.new("Attachment")
	holder.WorldPosition = position
	if direction and direction.Magnitude > 0 then
		-- Particles leave along the attachment's +Y.
		holder.WorldCFrame = CFrame.lookAt(position, position + direction) * CFrame.Angles(-math.pi / 2, 0, 0)
	end
	holder.Parent = workspace.Terrain
	local emitter = Instance.new("ParticleEmitter")
	for key, value in props do
		(emitter :: any)[key] = value
	end
	emitter.Enabled = false
	emitter.Parent = holder
	emitter:Emit(count)
	Debris:AddItem(holder, 2.5)
end

-- Little pieces that fly out, tumble and fade: wood chips, stone flecks, leaves.
-- `spread` = sideways speed, `up` = upward speed. `fall` < 1 makes them drift (leaves).
function EffectKit.bits(position: Vector3, colors: { Color3 }, count: number, size: Vector3, spread: number, up: number, life: number, toward: Vector3?, material: Enum.Material?)
	for _ = 1, count do
		local bit = Instance.new("Part")
		bit.Size = size * random(0.7, 1.3)
		bit.Color = colors[math.random(1, #colors)]
		bit.Material = material or Enum.Material.SmoothPlastic
		bit.CanCollide = false
		bit.CanQuery = false
		bit.CanTouch = false
		bit.CastShadow = false
		bit.Massless = true
		bit.CFrame = CFrame.new(position) * CFrame.Angles(random(0, 6), random(0, 6), random(0, 6))
		bit.Parent = folder
		local push = if toward then toward * spread * random(0.4, 1) else Vector3.zero
		bit.AssemblyLinearVelocity = push + Vector3.new(random(-1, 1) * spread * 0.6, random(0.5, 1) * up, random(-1, 1) * spread * 0.6)
		bit.AssemblyAngularVelocity = Vector3.new(random(-20, 20), random(-20, 20), random(-20, 20))
		TweenService:Create(bit, TweenInfo.new(life * 0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, life * 0.6), { Transparency = 1 }):Play()
		Debris:AddItem(bit, life + 0.1)
	end
end

-- Floating text that rises and fades, e.g. "+1 Wood".
function EffectKit.floatText(position: Vector3, text: string, color: Color3, size: number, duration: number, rise: number)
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
	TweenService:Create(gui, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = Vector3.new(0, rise, 0) }):Play()
	local fade = TweenInfo.new(duration * 0.4, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, duration * 0.6)
	TweenService:Create(label, fade, { TextTransparency = 1 }):Play()
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke then
		TweenService:Create(stroke, fade, { Transparency = 1 }):Play()
	end
	Debris:AddItem(holder, duration + 0.1)
end

-- Runs `step(alpha)` every frame for `duration` seconds (alpha goes 0 -> 1).
function EffectKit.animate(duration: number, step: (number) -> (), done: (() -> ())?)
	local start = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local alpha = math.min(1, (os.clock() - start) / duration)
		local ok, err = pcall(step, alpha)
		if not ok or alpha >= 1 then
			connection:Disconnect()
			if not ok then
				warn("EffectKit animation: " .. tostring(err))
			end
			if done then
				done()
			end
		end
	end)
end

-- A see-through copy of a model (or part) for animating: no scripts, prompts or welds,
-- anchored, and not clickable or solid.
function EffectKit.copy(source: Instance): Instance
	local copy = source:Clone()
	for _, item in copy:GetDescendants() do
		if item:IsA("LuaSourceContainer") or item:IsA("ProximityPrompt") or item:IsA("JointInstance") or item:IsA("WeldConstraint") or item:IsA("Highlight") or item:IsA("BillboardGui") then
			item:Destroy()
		end
	end
	local parts = if copy:IsA("BasePart") then { copy } else copy:GetDescendants()
	for _, part in parts do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.LocalTransparencyModifier = 0
		end
	end
	copy.Parent = folder
	return copy
end

-- Hides a real model or part on this screen only (the server is about to remove it).
function EffectKit.hide(source: Instance)
	local parts = if source:IsA("BasePart") then { source } else source:GetDescendants()
	for _, part in parts do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = 1
		end
	end
end

-- Camera shake (strength in degrees), fading out over `duration`.
local shakeUntil, shakeStrength, shakeLength = 0, 0, 0.15
RunService:BindToRenderStep("EffectKitShake", Enum.RenderPriority.Camera.Value + 3, function()
	local remaining = shakeUntil - os.clock()
	if remaining <= 0 then
		return
	end
	local strength = shakeStrength * remaining / shakeLength
	workspace.CurrentCamera.CFrame *= CFrame.Angles(math.rad(random(-1, 1) * strength), math.rad(random(-1, 1) * strength), 0)
end)
function EffectKit.shake(strength: number, duration: number?)
	shakeLength = duration or 0.15
	shakeStrength = strength
	shakeUntil = os.clock() + shakeLength
end

return EffectKit
