-- Your side of laying stone (server/StoneWall): spread mortar by holding E, set blocks with E, and
-- tap them level with the hammer. Which side you look at is the side you hit.
-- ConstructionUI asks StoneWork.swing() first when you click with a hammer.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local StoneCatalog = require(ReplicatedStorage.Shared.StoneCatalog)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local Style = require(ReplicatedStorage.Shared.UIStyle)
local Aim = require(script.Parent.Aim)
local BuildMode = require(script.Parent.BuildMode)
local EffectKit = require(script.Parent.EffectKit)
local HUD = require(script.Parent.HUD)
local ToolSwing = require(script.Parent.ToolSwing)
local WorkHint = require(script.Parent.WorkHint)

local NOTICE = 30
local SOUNDS = {
	tap = { id = "rbxassetid://9114756156", volume = 0.5, length = 0.25, speed = 1.25 },
	stone = { id = "rbxassetid://9120957463", volume = 0.6, length = 0.5, speed = 1.3 },
	spread = { id = "rbxassetid://9120950231", volume = 0.2, length = 0.2, speed = 0.9 },
	section = { id = "rbxassetid://130378474223829", volume = 0.6 },
}
local CHIPS = { Color3.fromRGB(150, 146, 138), Color3.fromRGB(178, 176, 170) }

local player = Players.LocalPlayer
local StoneWork = {}
local work: RemoteEvent
local target: any = nil -- { site, what = "supply"|"tiles"|"spot"|"block", part, point, right }
local held = false

local function rootOf(who: Player): BasePart?
	return who.Character and who.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function hammerInHand(): boolean
	local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
	local entry = tool and ToolCatalog.byId[tool:GetAttribute("ToolId")]
	return entry ~= nil and entry.side == "Build"
end

local function looking(): (BasePart?, Vector3?)
	if Aim.active then
		return Aim.point()
	end
	local mouse = UserInputService:GetMouseLocation()
	local ray = workspace.CurrentCamera:ViewportPointToRay(mouse.X, mouse.Y)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { player.Character :: any }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 100, params)
	return if hit then hit.Instance :: BasePart else nil, if hit then hit.Position else nil
end

local function scan()
	target = nil
	local root = rootOf(player)
	if not root or BuildMode.isActive() then
		return
	end
	local site, near = nil, NOTICE
	for _, each in CollectionService:GetTagged(StoneCatalog.TAG) do
		local distance = (each:GetAttribute("Center") - root.Position).Magnitude
		if distance < near then
			site, near = each, distance
		end
	end
	if not site or not site:FindFirstChild("Work") or site:GetAttribute("Phase") == "Done" then
		return
	end
	local found: any = { site = site, phase = site:GetAttribute("Phase") }
	target = found
	local carrying = player:GetAttribute("Carrying")
	local part, point = looking()
	local atSupply = StoneCatalog.near(root.Position, site.Supply, StoneCatalog.SUPPLY_REACH)
	if atSupply and (part == site.Supply or not (Aim.active or carrying)) then
		found.what, found.part = "supply", site.Supply
	elseif not part or not point then
		return
	elseif carrying == "Mortar" then
		if (point - root.Position).Magnitude < StoneCatalog.REACH + 3 then
			found.what, found.point = "tiles", point
		end
	elseif carrying then
		if part.Name == "Spot" and part.Parent == site.Work then
			found.what, found.part = "spot", part
		end
	elseif part.Parent == site.Wall and part:GetAttribute("Left") then
		found.what, found.part, found.right = "block", part, part.CFrame:PointToObjectSpace(point).X > 0
	end
	if found.part then
		found.reachable = StoneCatalog.near(root.Position, found.part, StoneCatalog.REACH)
	end
end

-- Returns true if the click was a tap on a loose block.
function StoneWork.swing(): boolean
	scan()
	local current = target
	if not current or current.what ~= "block" then
		return false
	end
	if ToolSwing.play() then
		if current.reachable then
			task.delay(ToolSwing.impact(), function()
				work:FireServer("tap", current.site, current.part, current.right)
			end)
		else
			HUD.toast("Move closer")
		end
	end
	return true
end

local function press()
	held = true
	scan()
	local current = target
	if not current then
		return
	elseif current.what == "supply" then
		work:FireServer("supply", current.site)
	elseif current.what == "spot" then
		work:FireServer("place", current.site, current.part)
	end
end

local budget, sinceSent = 0, 0
local waiting: { BasePart } = {}
local function spread(deltaTime: number)
	sinceSent += deltaTime
	local current = target
	if held and current and current.what == "tiles" then
		budget = math.min(budget + StoneCatalog.RATE * deltaTime, 2)
		local best, near = nil, StoneCatalog.RADIUS
		for _, tile in current.site.Work:GetChildren() do
			if tile.Name == "Tile" and tile.Transparency == 1 then
				local away = (tile.Position - current.point).Magnitude
				if away < near then
					best, near = tile, away
				end
			end
		end
		if best and budget >= 1 then
			budget -= 1
			best.Transparency = 0
			table.insert(waiting, best)
			EffectKit.play(SOUNDS.spread, best.Position, EffectKit.random(0.85, 1.15))
		end
	end
	if #waiting > 0 and sinceSent > 0.1 then
		sinceSent = 0
		local sent = waiting
		waiting = {}
		if current then
			work:FireServer("spread", current.site, sent)
		end
		task.delay(1.5, function()
			for _, tile in sent do
				if tile.Parent and tile.Name == "Tile" then
					tile.Transparency = 1 -- the server didn't take it
				end
			end
		end)
	end
end

local effects = {}
function effects.take(supply: BasePart)
	EffectKit.play(SOUNDS.stone, supply.Position, 1.4, 0.5)
end
function effects.place(block: BasePart, who: Player)
	EffectKit.play(SOUNDS.stone, block.Position)
	EffectKit.bits(block.Position - Vector3.yAxis * 0.7, { CHIPS[2] }, 6, Vector3.new(0.2, 0.15, 0.2), 6, 6, 0.5)
	if who == player then
		EffectKit.shake(0.4)
	end
end
function effects.tap(block: BasePart, who: Player, level: boolean, right: boolean)
	local at = block.CFrame * Vector3.new(block.Size.X / 2 * (if right then 0.8 else -0.8), block.Size.Y / 2, 0)
	EffectKit.play(SOUNDS.tap, at, EffectKit.random(0.92, 1.08))
	EffectKit.bits(at, CHIPS, 3, Vector3.new(0.15, 0.1, 0.15), 5, 9, 0.5)
	if level then
		EffectKit.play(SOUNDS.section, at, 1.2, 0.6)
		EffectKit.emit(at, EffectKit.sparkle(Color3.fromRGB(255, 226, 120)), 10)
	end
	if who == player then
		EffectKit.shake(0.25)
	end
end
function effects.row(site: Model)
	EffectKit.play(SOUNDS.section, site:GetAttribute("Center"))
end
function effects.finish(site: Model)
	EffectKit.floatText(site:GetAttribute("Center") + Vector3.yAxis * 8, "Stone wall built!", Style.Colors.Gold, 38, 3, 4)
end

function StoneWork.start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	work = remotes:WaitForChild("StoneWork", 20) :: RemoteEvent
	if not work then
		return -- only exists in Studio for now
	end
	work.OnClientEvent:Connect(HUD.toast)
	local fx = remotes:WaitForChild("StoneFX") :: RemoteEvent
	fx.OnClientEvent:Connect(function(kind: string, subject: any, ...)
		if subject then
			effects[kind](subject, ...)
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonX or (input.UserInputType == Enum.UserInputType.MouseButton1 and player:GetAttribute("Carrying")) then
			press()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonX or input.UserInputType == Enum.UserInputType.MouseButton1 then
			held = false
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		held = false
	end)
	local hint = WorkHint.new("StoneUI", press, function()
		held = false
	end)
	local focus = Instance.new("Highlight")
	focus.Name = "StoneTarget"
	focus.FillTransparency, focus.FillColor, focus.OutlineColor = 0.8, Style.Colors.Gold, Color3.fromRGB(255, 229, 127)
	focus.Enabled = false
	focus.Parent = workspace

	local function refresh()
		local current = target
		focus.Enabled = false
		if not current then
			hint.hide()
			return
		end
		local site, what, carrying = current.site, current.what, player:GetAttribute("Carrying")
		local mortar = current.phase == "Mortar"
		local text
		local loose, empty = 0, 0
		for _, block in site.Wall:GetChildren() do
			loose += if block:GetAttribute("Left") then 1 else 0
		end
		for _, spot in site.Work:GetChildren() do
			empty += if spot.Name == "Spot" then 1 else 0
		end
		if what == "supply" then
			text = "[E] " .. (if carrying then "Put it back" elseif mortar then "Take some mortar" else "Take a stone block")
		elseif carrying == "Mortar" then
			text = if what == "tiles" then "Hold [E] to spread mortar along the row" else "Look at the top of the wall"
		elseif carrying then
			text = if what == "spot" then (if current.reachable then "[E] Set it down" else "Move closer") else "Look at a blue spot"
		elseif what == "block" then
			local left, right = current.part:GetAttribute("Left"), current.part:GetAttribute("Right")
			local high = if left > right then "left" else "right"
			text = if not hammerInHand() then "Take out your building tool" elseif not current.reachable then "Move closer" else `Tap the high side until it's level`
			hint.show(`Row {site:GetAttribute("Row")}/{site:GetAttribute("Rows")}:  Blocks`, text, site:GetAttribute("Done") / site:GetAttribute("Goal"))
			-- The bubble goes to the high side, whichever way round you're looking at the wall.
			local flip = if (current.part.CFrame.RightVector):Dot(workspace.CurrentCamera.CFrame.RightVector) >= 0 then 1 else -1
			hint.level((right - left) / 4 * flip, 0.06)
			focus.Adornee, focus.Enabled = current.part, true
			return
		elseif mortar then
			text = "Take some mortar from the pile"
		elseif loose > 0 and empty == 0 then
			text = "Tap the crooked blocks level with your building tool"
		else
			text = if loose > 0 then "Get another block, or tap the crooked ones" else "Take a stone block from the pile"
		end
		hint.show(`Row {site:GetAttribute("Row")}/{site:GetAttribute("Rows")}:  {if mortar then "Mortar" else "Blocks"}`, text, site:GetAttribute("Done") / math.max(site:GetAttribute("Goal"), 1))
		focus.Adornee, focus.Enabled = current.part, current.part ~= nil
	end
	local sinceHint = 0
	RunService.PreRender:Connect(function(deltaTime)
		scan()
		spread(deltaTime)
		sinceHint += deltaTime
		if sinceHint > 0.05 then
			sinceHint = 0
			refresh()
		end
	end)
end

return StoneWork
