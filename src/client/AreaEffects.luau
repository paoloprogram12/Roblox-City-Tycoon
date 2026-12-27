-- The ring that shows how far a hit reached, for dynamite and tools from level 8 up (server/Blast).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local EffectKit = require(script.Parent.EffectKit)

local TIME = 0.35

local function ring(at: Vector3, reach: number, hex: string)
	if not EffectKit.closeEnough(at) then
		return
	end
	local color = Color3.fromHex(hex)
	for i, look in { { Vector3.new(1, 0.12, 1), 0.45 }, { Vector3.new(0.8, 0.8, 0.8), 0.8 } } do
		local part = Instance.new("Part")
		part.Name = "AreaRing"
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
		part.Material, part.Color, part.Transparency = Enum.Material.Neon, color, look[2] :: number
		part.Shape = if i == 1 then Enum.PartType.Cylinder else Enum.PartType.Ball
		local size = look[1] :: Vector3
		if i == 1 then
			part.CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.pi / 2)
			part.Size = Vector3.new(0.12, 1, 1)
			size = Vector3.new(0.12, reach * 2, reach * 2)
		else
			part.Position, part.Size = at, Vector3.one
			size *= reach * 1.2
		end
		part.Parent = workspace
		local tween = TweenService:Create(part, TweenInfo.new(TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = size, Transparency = 1 })
		tween.Completed:Once(function()
			part:Destroy()
		end)
		tween:Play()
	end
	EffectKit.emit(at, EffectKit.sparkle(color), 8)
end

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("AreaFX") :: RemoteEvent
remote.OnClientEvent:Connect(ring)

return {}
