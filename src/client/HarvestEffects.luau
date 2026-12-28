-- Tree movement and the split into pickups happen on the server. Clients add
-- chopping feedback, impact sound, leaf debris, mining fragments and pickup effects.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local EffectKit = require(script.Parent.EffectKit)

local player = Players.LocalPlayer
local random, play, emit, bits, animate = EffectKit.random, EffectKit.play, EffectKit.emit, EffectKit.bits, EffectKit.animate

-- Crown debris and rock pieces only collide with the ground (server/CollisionGroups): pieces
-- that start out touching each other don't get shoved apart, and nothing snags on trees.
local FALLING_GROUP = "Falling"

-- ProSoundEffects (licensed by Roblox for every experience). `length` trims long recordings.
local SOUNDS = {
	chop = { id = "rbxassetid://9120950231", volume = 0.8, length = 0.45 },
	rockHit = { id = "rbxassetid://9118627392", volume = 0.7, length = 0.5 },
	tink = { id = "rbxassetid://9114756156", volume = 0.3, length = 0.3, speed = 1.6 },
	treeFall = { id = "rbxassetid://9120957463", volume = 0.75, length = 2.2 },
	rockBreak = { id = "rbxassetid://9118588165", volume = 0.85, length = 1.1 },
	pickupWood = { id = "rbxassetid://9120860099", volume = 0.35, length = 0.25, speed = 1.5 },
	pickupStone = { id = "rbxassetid://9118627392", volume = 0.35, length = 0.25, speed = 1.6 },
	pickupMetal = { id = "rbxassetid://9116519119", volume = 0.3, length = 0.25, speed = 1.4 },
}

local CHIPS = { Color3.fromRGB(214, 168, 112), Color3.fromRGB(176, 124, 74), Color3.fromRGB(236, 200, 150) }
local LEAVES = { Color3.fromRGB(77, 106, 54), Color3.fromRGB(120, 142, 68), Color3.fromRGB(53, 84, 44) }
local STONE = { Color3.fromRGB(150, 154, 168), Color3.fromRGB(120, 124, 138), Color3.fromRGB(176, 180, 192) }
local IRON = { Color3.fromRGB(214, 115, 61), Color3.fromRGB(240, 150, 80) }
local MATERIAL_COLORS = {
	Wood = Color3.fromRGB(240, 175, 95),
	Stone = Color3.fromRGB(210, 215, 228),
	Metal = Color3.fromRGB(245, 145, 85),
}

-- While a model is swaying/jolting we remember where it really is, so effects that start
-- mid-sway (another hit, or it breaking) use the true position.
local resting: { [Model]: CFrame } = {}

-- `who` is a player, or the body of someone they hired.
local function rootOf(who: Instance?): BasePart?
	local character = if who and who:IsA("Player") then who.Character else who
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function flat(vector: Vector3, fallback: Vector3): Vector3
	local v = vector * Vector3.new(1, 0, 1)
	return if v.Magnitude > 0.01 then v.Unit else fallback
end

-- The model's solid part (trunk / rock) and its leaves (non-solid parts).
local function splitParts(model: Model): (BasePart?, { BasePart })
	local solid, soft = nil, {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			if part.CanCollide and (not solid or part.Size.Magnitude > solid.Size.Magnitude) then
				solid = part
			elseif not part.CanCollide then
				table.insert(soft, part)
			end
		end
	end
	return solid, soft
end

local function nearestPoint(part: BasePart, to: Vector3): Vector3
	local localPoint = part.CFrame:PointToObjectSpace(to)
	local half = part.Size / 2
	return part.CFrame:PointToWorldSpace(localPoint:Max(-half):Min(half))
end

-- Rotates a model about a point on the ground.
local function tilted(start: CFrame, pivotPoint: Vector3, axis: Vector3, angle: number): CFrame
	return CFrame.new(pivotPoint) * CFrame.fromAxisAngle(axis, angle) * CFrame.new(-pivotPoint) * start
end

-- Physical pieces (rock chunks) that tumble, settle, then fade away.
local function loosen(part: BasePart, velocity: Vector3, life: number)
	part.Anchored = false
	part.CanCollide = true
	part.CollisionGroup = FALLING_GROUP
	part.Massless = false
	if not part:IsDescendantOf(EffectKit.folder) then
		part.Parent = EffectKit.folder
	end
	part.AssemblyLinearVelocity = velocity
	part.AssemblyAngularVelocity = Vector3.new(random(-10, 10), random(-10, 10), random(-10, 10))
	TweenService:Create(part, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, life), { Transparency = 1 }):Play()
	Debris:AddItem(part, life + 0.7)
end

------------------------------------------------------------------------------------------
-- Hits
------------------------------------------------------------------------------------------

local function onHit(target: Model, hitter: Player, health: number, maxHealth: number)
	if not target or not target.Parent then
		return
	end
	local base = resting[target] or target:GetPivot()
	if not EffectKit.closeEnough(base.Position) then
		return
	end
	local kind = target:GetAttribute("Kind")
	local root = rootOf(hitter)
	local from = if root then root.Position else base.Position + Vector3.new(0, 3, 6)
	local toward = flat(from - base.Position, Vector3.zAxis) -- from the resource toward the hitter
	local progress = 1 - health / math.max(maxHealth, 1)
	local solid, soft = splitParts(target)
	if kind == "Tree" then solid = target.PrimaryPart end
	local hitAt = if solid then nearestPoint(solid, Vector3.new(from.X, base.Position.Y + 2.5, from.Z)) else base.Position

	if kind == "Tree" then
		play(SOUNDS.chop, hitAt, 0.95 + 0.25 * progress)
		bits(hitAt + toward * 0.3, CHIPS, 6, Vector3.new(0.35, 0.12, 0.25), 9, 12, 1.1, toward, Enum.Material.Wood)
		-- A few leaves shaken loose.
		local canopy = soft[1]
		if canopy then
			for _ = 1, 3 do
				local spot = canopy.Position + Vector3.new(random(-1, 1), random(-0.3, 0.1), random(-1, 1)) * canopy.Size * 0.4
				bits(spot, LEAVES, 2, Vector3.new(0.5, 0.06, 0.4), 2, 1, 1.8)
			end
		end
		-- Sway away from the hit and spring back.
		resting[target] = base
		local axis = Vector3.yAxis:Cross(-toward)
		animate(0.45, function(alpha)
			if not resting[target] or target:GetAttribute("Broken") then return end
			local angle = math.rad(2.2 + 1.5 * progress) * math.sin(alpha * math.pi * 2) * (1 - alpha)
			target:PivotTo(tilted(base, base.Position, axis, angle))
		end, function()
			if target.Parent and resting[target] == base and not target:GetAttribute("Broken") then
				target:PivotTo(base)
				resting[target] = nil
			end
		end)
	else
		play(SOUNDS.rockHit, hitAt, random(0.9, 1.1) + 0.15 * progress)
		bits(hitAt + toward * 0.3, STONE, 5, Vector3.new(0.3, 0.25, 0.3), 10, 12, 1, toward)
		emit(hitAt, EffectKit.dust(Color3.fromRGB(190, 190, 196), 0.7), 6, toward)
		if kind == "Ore" then
			play(SOUNDS.tink, hitAt, random(0.95, 1.1))
			emit(hitAt, EffectKit.sparkle(Color3.fromRGB(255, 170, 90)), 8, toward)
			bits(hitAt + toward * 0.3, IRON, 2, Vector3.new(0.25, 0.25, 0.25), 9, 11, 1, toward, Enum.Material.Metal)
		end
		-- Quick jolt.
		resting[target] = base
		animate(0.12, function(alpha)
			if not resting[target] or target:GetAttribute("Broken") then return end
			local amount = 0.18 * (1 - alpha)
			target:PivotTo(base * CFrame.new(random(-1, 1) * amount, -amount * 0.5, random(-1, 1) * amount))
		end, function()
			if target.Parent and resting[target] == base and not target:GetAttribute("Broken") then
				target:PivotTo(base)
				resting[target] = nil
			end
		end)
	end
	if hitter == player then
		EffectKit.shake(if kind == "Tree" then 0.5 else 0.7)
	end
end

------------------------------------------------------------------------------------------
-- Breaking
------------------------------------------------------------------------------------------

local function onFell(target: Model, breaker: Player, away: Vector3)
	if not target or not target.Parent then return end
	local base = resting[target] or target:GetPivot()
	resting[target] = nil
	if not EffectKit.closeEnough(base.Position) then return end
	play(SOUNDS.chop,base.Position+Vector3.new(0,2,0),1.25)
	bits(base.Position+Vector3.new(0,2.5,0),CHIPS,10,Vector3.new(.4,.14,.3),10,14,1.2,-away,Enum.Material.Wood)
end

local function onLand(hit: Vector3, breaker: Player, base: Vector3)
	if not EffectKit.closeEnough(hit) then return end
	play(SOUNDS.treeFall, hit, random(.95,1.05))
	for i=1,5 do
		emit(base:Lerp(hit,i/5),EffectKit.dust(Color3.fromRGB(196,176,140),1.3),7)
	end
	emit(hit,EffectKit.dust(Color3.fromRGB(93,118,61),1.8),16)
	for _=1,6 do
		local spot=hit+Vector3.new(random(-2,2),random(0,2),random(-2,2))
		bits(spot,LEAVES,3,Vector3.new(.55,.06,.45),6,7,2.4)
	end
	if (workspace.CurrentCamera.CFrame.Position-hit).Magnitude < 70 then
		EffectKit.shake(if breaker==player then 1.4 else .7,.3)
	end
end

-- The server captures the center before the stone pieces leave the model.
local function onBreak(target: Model, breaker: Player, center: Vector3)
	if not target then return end
	resting[target] = nil
	if not EffectKit.closeEnough(center) then return end
	local isOre = target:GetAttribute("Kind") == "Ore"
	if isOre then
		-- Replication can deliver this event before the metal is reparented.
		-- Only hide and tumble the slate, never a real metal pickup.
		for _, part in target:GetChildren() do
			if part:IsA("BasePart") and part:GetAttribute("OrePart") == "Host" then
				local piece = EffectKit.copy(part) :: BasePart
				EffectKit.hide(part)
				local out = flat(piece.Position - center, Vector3.zAxis)
				loosen(piece, out * random(3,5) + Vector3.yAxis * 4, random(.65,1.1))
				piece.AssemblyAngularVelocity = Vector3.yAxis:Cross(out) * 2
			end
		end
	end

	play(SOUNDS.rockBreak, center, random(0.95, 1.08))
	if isOre then
		play(SOUNDS.tink, center, 1.2)
		emit(center, EffectKit.sparkle(Color3.fromRGB(255, 170, 90)), 16)
	end
	emit(center, EffectKit.dust(Color3.fromRGB(186, 184, 190), 1.4), 22)
	bits(center, if isOre then { STONE[1], STONE[2], IRON[1] } else STONE, 8, Vector3.new(0.25, 0.2, 0.25), 8, 10, 1)

	if breaker == player or (workspace.CurrentCamera.CFrame.Position - center).Magnitude < 40 then
		EffectKit.shake(if breaker == player then 1.0 else 0.5, 0.22)
	end
end


------------------------------------------------------------------------------------------
-- Picking up
------------------------------------------------------------------------------------------

local function onPickup(item: BasePart, who: Player, material: string)
	local root = rootOf(who)
	if not item or not item.Parent or not root or not EffectKit.closeEnough(item.Position) then
		return
	end
	local copy = EffectKit.copy(item) :: BasePart
	EffectKit.hide(item)
	local start, startSize = copy.CFrame, copy.Size
	animate(0.2, function(alpha)
		local t = alpha * alpha
		local goal = root.Position + Vector3.new(0, 0.5, 0)
		copy.CFrame = start.Rotation + start.Position:Lerp(goal, t) + Vector3.new(0, math.sin(alpha * math.pi) * 1.2, 0)
		copy.Size = startSize * (1 - 0.75 * t)
	end, function()
		copy:Destroy()
		if who == player then
			play(SOUNDS["pickup" .. material] or SOUNDS.pickupWood, root.Position, random(0.95, 1.1))
			EffectKit.floatText(root.Position + Vector3.new(0, 3, 0), "+1 " .. material, MATERIAL_COLORS[material] or Color3.new(1, 1, 1), 24, 0.9, 2.5)
		end
	end)
end

local handlers = {
	fell = onFell,
	land = onLand,
	hit = onHit,
	["break"] = onBreak,
	pickup = onPickup,
}

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("HarvestFX") :: RemoteEvent
remote.OnClientEvent:Connect(function(kind: string, ...)
	local handler = handlers[kind]
	if handler then
		-- One broken effect must never break the game.
		local ok, err = pcall(handler, ...)
		if not ok then
			warn("HarvestEffects " .. kind .. ": " .. tostring(err))
		end
	end
end)

return {}
