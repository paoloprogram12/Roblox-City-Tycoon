-- Demolishing your own finished buildings: aim at a board with a crowbar (or a stronger
-- demolition tool) and click. What the collapse looks and sounds like is here too, driven by
-- Remotes.DemolitionFX (see server/Demolition.server.luau).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BuildingCatalog = require(ReplicatedStorage.Shared.BuildingCatalog)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local Reach = require(ReplicatedStorage.Shared.Reach)
local Aim = require(script.Parent.Aim)
local BuildMode = require(script.Parent.BuildMode)
local CitySmashUI = require(script.Parent.CitySmashUI)
local EffectKit = require(script.Parent.EffectKit)
local HUD = require(script.Parent.HUD)
local ToolSwing = require(script.Parent.ToolSwing)

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local remote = remotes:WaitForChild("Demolish") :: RemoteEvent
local effects = remotes:WaitForChild("DemolitionFX") :: RemoteEvent

local CONFIRM_TIME = 4 -- the first swing at an undamaged building only warns you

-- ProSoundEffects, the same recordings the hammer and falling trees use.
local SOUNDS = {
	pry = { id = "rbxassetid://9120860099", volume = 0.7, length = 0.4, speed = 0.8 },
	claw = { id = "rbxassetid://9114756156", volume = 0.35, length = 0.3, speed = 0.8 },
	hit = { id = "rbxassetid://9120950231", volume = 0.7, length = 0.45 },
	snap = { id = "rbxassetid://9120950231", volume = 0.9, length = 0.5, speed = 1.3 },
	creak = { id = "rbxassetid://9120860099", volume = 0.6, length = 0.5, speed = 0.55 },
	crash = { id = "rbxassetid://9120957463", volume = 0.7, length = 2 },
}
local DUST = Color3.fromRGB(196, 176, 140)
local CHIPS = { Color3.fromRGB(214, 168, 112), Color3.fromRGB(176, 124, 74), Color3.fromRGB(236, 200, 150) }
local COLORS = {
	Wood = Color3.fromRGB(240, 175, 95),
	Stone = Color3.fromRGB(210, 215, 228),
	Metal = Color3.fromRGB(245, 145, 85),
}

local DemolitionUI = {}
local warned: Model? = nil
local warnedUntil = 0
local agreed: Model? = nil -- the one you swung at again
local hintedUntil = 0

local function heldEntry()
	local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
	return tool and ToolCatalog.byId[tool:GetAttribute("ToolId")]
end

-- Called for every click in the world (see ConstructionUI). Returns true if the click was a
-- swing at one of your finished buildings, or at one in the city. `held` is for the swings after the
-- first while the button is held: those never count as saying yes to tearing a building down.
function DemolitionUI.click(part: BasePart?, held: boolean?): boolean
	local entry = heldEntry()
	local model = part and part:FindFirstAncestorOfClass("Model")
	local style = entry and entry.style
	if entry and entry.demolish and CitySmashUI.click(part, style) then
		return true
	end
	if
		not model
		or not model:GetAttribute("Finished")
		or model:GetAttribute("OwnerUserId") ~= player.UserId
		or not part:FindFirstAncestor("Pieces")
		or not entry
		or not entry.demolish
	then
		-- A demolition tool still swings at nothing, like the hammer does.
		if entry and entry.demolish then
			ToolSwing.play(style)
		elseif
			entry
			and entry.side == "Build"
			and model
			and model:GetAttribute("Finished")
			and model:GetAttribute("OwnerUserId") == player.UserId
			and os.clock() > hintedUntil
		then
			hintedUntil = os.clock() + 6
			HUD.toast("Use your " .. ToolCatalog.current(player, "Destroy").name:lower() .. " to demolish")
		end
		return false
	end
	if held and not model:GetAttribute("Demolished") and agreed ~= model then
		return true
	end
	if not model:GetAttribute("Demolished") and (warned ~= model or os.clock() > warnedUntil) then
		warned, warnedUntil = model, os.clock() + CONFIRM_TIME
		HUD.toast("Swing again to demolish this")
		return true
	end
	warnedUntil, agreed = os.clock() + CONFIRM_TIME, model
	if ToolSwing.play(style) then
		task.delay(ToolSwing.impact(style), function()
			if part.Parent then
				remote:FireServer(part)
			end
		end)
	end
	return true
end

------------------------------------------------------------------------------------------
-- Effects
------------------------------------------------------------------------------------------

local function shakeNear(position: Vector3, strength: number, duration: number)
	local distance = (workspace.CurrentCamera.CFrame.Position - position).Magnitude
	if distance < 80 then
		EffectKit.shake(strength * (1 - distance / 80), duration)
	end
end

local handlers = {}

function handlers.hit(part: BasePart, who: Player, health: number, from: Vector3, prying: boolean?)
	if not part or not part.Parent or not EffectKit.closeEnough(part.Position) then
		return
	end
	local point = part.CFrame:PointToObjectSpace(from)
	local half = part.Size / 2
	local at = part.CFrame:PointToWorldSpace(point:Max(-half):Min(half))
	local toward = (from - at) * Vector3.new(1, 0, 1)
	toward = if toward.Magnitude > 0.01 then toward.Unit else Vector3.zAxis
	-- Lower in pitch as the board weakens.
	if prying then
		EffectKit.play(SOUNDS.claw, at, EffectKit.random(0.9, 1.1))
		EffectKit.play(SOUNDS.pry, at, 0.8 + 0.3 * health)
	else
		EffectKit.play(SOUNDS.hit, at, 0.8 + 0.3 * health)
	end
	EffectKit.bits(at + toward * 0.2, CHIPS, 5, Vector3.new(0.35, 0.1, 0.2), 8, 9, 1, toward, Enum.Material.Wood)
	EffectKit.emit(at, EffectKit.dust(DUST, 0.6), 4, toward)
	if who == player then
		EffectKit.shake(0.6)
	end
end

function handlers.snap(position: Vector3, size: Vector3)
	if not EffectKit.closeEnough(position) then
		return
	end
	EffectKit.play(SOUNDS.snap, position, EffectKit.random(0.9, 1.1))
	EffectKit.bits(position, CHIPS, 9, Vector3.new(0.5, 0.12, 0.22), 9, 10, 1.2, nil, Enum.Material.Wood)
	EffectKit.emit(position, EffectKit.dust(DUST, 1), 8)
	shakeNear(position, 0.8, 0.18)
end

-- About to give: a groan and a tremble, so you know where it's going next.
function handlers.creak(part: BasePart)
	if not part or not part.Parent or not EffectKit.closeEnough(part.Position) then
		return
	end
	local rest = part.CFrame
	EffectKit.play(SOUNDS.creak, part.Position, EffectKit.random(0.9, 1.1))
	EffectKit.emit(part.Position, EffectKit.dust(DUST, 0.5), 3)
	EffectKit.animate(0.4, function(alpha)
		if part.Anchored then
			part.CFrame = rest * CFrame.Angles(0, 0, math.rad(1.2) * alpha * math.sin(alpha * 50))
		end
	end)
end

function handlers.fall(center: Vector3, count: number, landing: number, ground: number)
	if not EffectKit.closeEnough(center) then
		return
	end
	task.delay(landing, function()
		local at = Vector3.new(center.X, ground + 0.5, center.Z)
		EffectKit.play(SOUNDS.crash, at, EffectKit.random(0.95, 1.15), math.clamp(count / 5, 0.35, 1))
		EffectKit.emit(at, EffectKit.dust(DUST, 1.2 + count * 0.15), 5 + count * 2)
		shakeNear(at, 0.35 + count * 0.15, 0.3)
	end)
end

local function gains(gained: { [string]: number }): string
	local text = {}
	for _, name in BuildingCatalog.MATERIALS do
		if gained[name] then
			table.insert(text, "+" .. gained[name] .. " " .. name)
		end
	end
	return table.concat(text, "  ")
end

function handlers.pay(position: Vector3, gained: { [string]: number })
	local color
	for _, name in BuildingCatalog.MATERIALS do
		color = color or (gained[name] and COLORS[name])
	end
	EffectKit.floatText(position, gains(gained), color or Color3.new(1, 1, 1), 28, 1.3, 4)
end

function handlers.cleared(center: Vector3, owner: Player, name: string)
	if EffectKit.closeEnough(center) then
		EffectKit.emit(center, EffectKit.dust(DUST, 3), 40)
		shakeNear(center, 1.8, 0.5)
	end
	if owner == player then
		HUD.toast(name .. " cleared!")
	end
end

-- Outline the board a demolition tool would hit: warm white in reach, orange when too far.
local function outlineAimed()
	local outline = Instance.new("Highlight")
	outline.Name = "DemolitionTarget"
	outline.FillTransparency = 0.85
	outline.OutlineTransparency = 0.1
	outline.DepthMode = Enum.HighlightDepthMode.Occluded
	outline.Enabled = false
	outline.Parent = player:WaitForChild("PlayerGui")
	RunService.Heartbeat:Connect(function()
		local part = nil
		local entry = heldEntry()
		if Aim.active and entry and entry.demolish and not BuildMode.isActive() then
			local aimed = Aim.part()
			local model = aimed and aimed:FindFirstAncestorOfClass("Model")
			if
				model
				and model:GetAttribute("Finished")
				and model:GetAttribute("OwnerUserId") == player.UserId
				and aimed:FindFirstAncestor("Pieces")
				or CitySmashUI.building(aimed)
			then
				part = CitySmashUI.piece(aimed)
			end
		end
		outline.Adornee = part
		outline.Enabled = part ~= nil
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if part and root then
			local color = if Reach.check(root, part, Reach.DEMOLISH)
				then Color3.fromRGB(255, 244, 214)
				else Color3.fromRGB(255, 150, 100)
			outline.OutlineColor, outline.FillColor = color, color
		end
	end)
end

function DemolitionUI.start()
	task.spawn(outlineAimed)
	remote.OnClientEvent:Connect(function(message: string)
		HUD.toast(message)
	end)
	effects.OnClientEvent:Connect(function(kind: string, ...)
		local handler = handlers[kind]
		if handler then
			-- One broken effect must never break the game.
			local ok, err = pcall(handler, ...)
			if not ok then
				warn("DemolitionUI " .. kind .. ": " .. tostring(err))
			end
		end
	end)
end

return DemolitionUI
