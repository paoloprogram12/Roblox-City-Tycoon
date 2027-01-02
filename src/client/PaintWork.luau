-- Your side of painting (server/Paint): setting the can down, picking a color and rolling it on.
-- Hold E or the mouse button and look around. Q and R go through the colors, or tap one.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local PaintCatalog = require(ReplicatedStorage.Shared.PaintCatalog)
local Style = require(ReplicatedStorage.Shared.UIStyle)
local Aim = require(script.Parent.Aim)
local BuildMode = require(script.Parent.BuildMode)
local EffectKit = require(script.Parent.EffectKit)
local HUD = require(script.Parent.HUD)
local WorkHint = require(script.Parent.WorkHint)

local COLORS = PaintCatalog.COLORS
local RESEND = 1.5 -- a patch the server didn't take can be rolled again after this long
local BARE = Color3.fromRGB(190, 176, 158)
local SOUNDS = {
	roll = { id = "rbxassetid://9120950231", volume = 0.12, length = 0.15, speed = 1.7 },
	dip = { id = "rbxassetid://9120950231", volume = 0.5, length = 0.5, speed = 0.7 },
	down = { id = "rbxassetid://9120957463", volume = 0.5, length = 0.4, speed = 1.4 },
	done = { id = "rbxassetid://106984966606682", volume = 0.4 },
}

local player = Players.LocalPlayer
local PaintWork = {}
local work: RemoteEvent

local chosen = 8
local held = false
local pointer: Vector3? = nil -- where the finger is, on a touch screen
local wall: BasePart? = nil -- the piece you could paint now
local point: Vector3? = nil
local normal = Vector3.yAxis
local sent: { [BasePart]: { [number]: number } } = {} -- patches the server hasn't answered yet
local letter = "" -- the color those are for
local parts, patches = {}, {}
local budget, used, sinceSent, sinceSound = 0, 0, 0, 0

local function carrying(): string?
	local item = player:GetAttribute("Carrying")
	return if item == "PaintCan" or item == "Roller" then item else nil
end

local function swatch(entry): Color3
	return entry.color or BARE
end

-- What's under the dot, or under your finger.
local function look()
	wall, point = nil, nil
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or BuildMode.isActive() or carrying() ~= "Roller" then
		return
	end
	local part, at
	if Aim.active then
		part, at = Aim.point()
	else
		local spot = pointer or UserInputService:GetMouseLocation() :: any
		local ray = workspace.CurrentCamera:ViewportPointToRay(spot.X, spot.Y)
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { character :: any }
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 150, params)
		part, at = if hit then hit.Instance else nil, if hit then hit.Position else nil
	end
	if part and at and PaintCatalog.canPaint(part) and PaintCatalog.buildingOf(part, player.UserId) and (at - root.Position).Magnitude <= PaintCatalog.REACH then
		wall, point = part, at
		-- Which way the wall faces: along its thin side.
		local size = part.Size
		local thin = math.min(size.X, size.Y, size.Z)
		normal = if size.Z == thin then part.CFrame.LookVector elseif size.X == thin then part.CFrame.RightVector else part.CFrame.UpVector
	end
end

local function send()
	if #parts > 0 and sinceSent > 0.1 then
		sinceSent = 0
		work:FireServer("roll", parts, patches, letter)
		parts, patches = {}, {}
	end
end

local function roll(deltaTime: number)
	sinceSent += deltaTime
	sinceSound += deltaTime
	local entry = COLORS[chosen]
	if entry.letter ~= letter then
		sinceSent = 1
		send()
		letter, sent = entry.letter, {}
	end
	send()
	if #parts == 0 and sinceSent > 1 then
		used = 0 -- what the server didn't count by now, it didn't take
	end
	local left = (player:GetAttribute("Load") or 0) - used
	if not held or not wall or not point or left < 1 then
		return
	end
	budget = math.min(budget + PaintCatalog.RATE * deltaTime, 4)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { PaintCatalog.buildingOf(wall, player.UserId) :: any }
	local list, now = {}, os.clock()
	local depth = normal:Dot(wall.Position)
	for _, part in workspace:GetPartBoundsInRadius(point, PaintCatalog.RADIUS, params) do
		-- Only what's on the same side of the same wall.
		if part:GetAttribute("Kind") ~= wall:GetAttribute("Kind") or not PaintCatalog.canPaint(part) or math.abs(normal:Dot(part.Position) - depth) > 0.7 then
			continue
		end
		if not part:GetAttribute("Wet") and part:GetAttribute("Paint") == (if entry.bare then nil else entry.letter) then
			continue -- it has that color already
		end
		local across, up = PaintCatalog.patches(part)
		local mine = sent[part] or {}
		sent[part] = mine
		for number = 1, across * up do
			local _, _, middle = PaintCatalog.patches(part, number)
			local away = (part.CFrame:PointToWorldSpace(middle :: Vector3) - point).Magnitude
			if away <= PaintCatalog.RADIUS and now > (mine[number] or 0) then
				table.insert(list, { part = part, number = number, away = away })
			end
		end
	end
	table.sort(list, function(a, b)
		return a.away < b.away
	end)
	for _, item in list do
		if budget < 1 or left < 1 then
			break
		end
		budget -= 1
		left -= 1
		used += 1
		sent[item.part][item.number] = now + RESEND
		table.insert(parts, item.part)
		table.insert(patches, item.number)
	end
	if #list > 0 and sinceSound > 0.1 then
		sinceSound = 0
		EffectKit.play(SOUNDS.roll, point, EffectKit.random(0.9, 1.15))
		EffectKit.bits(point, { swatch(entry) }, 1, Vector3.new(0.12, 0.12, 0.12), 3, 4, 0.4)
	end
end

-- E is for painting while you aim at a wall, even right next to the can. Look away to refill.
local function shareKey()
	local busy = wall ~= nil and (player:GetAttribute("Load") or 0) - used >= 1
	for _, can in workspace.PaintCans:GetChildren() do
		local prompt = if can:GetAttribute("OwnerUserId") == player.UserId then can:FindFirstChild("UseCan", true) else nil
		if prompt and prompt.Enabled == busy then
			prompt.Enabled = not busy
		end
	end
end

local function atCounter(): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	for _, spot in CollectionService:GetTagged("PaintSpot") do
		if root and (spot.Position - root.Position).Magnitude < 9 then
			return true
		end
	end
	return false
end

local function press()
	held = true
	if carrying() == "PaintCan" and not atCounter() then
		work:FireServer("put")
	end
end

local function change(by: number)
	chosen = (chosen - 1 + by) % #COLORS + 1
end

local effects = {}
function effects.message(text: string)
	HUD.toast(text)
end
function effects.dip(can: BasePart)
	EffectKit.play(SOUNDS.dip, can.Position, 1.3)
end
function effects.down(can: BasePart)
	EffectKit.play(SOUNDS.down, can.Position)
	EffectKit.emit(can.Position - Vector3.yAxis, EffectKit.dust(Color3.fromRGB(205, 198, 184), 1), 5)
end
function effects.painted(part: BasePart)
	EffectKit.play(SOUNDS.done, part.Position, EffectKit.random(1, 1.2))
end

-- Only your own counter and can work for you.
local function onlyMine(thing: Instance, owner: Instance)
	local function check(item: Instance)
		if item:IsA("ProximityPrompt") and owner:GetAttribute("OwnerUserId") ~= player.UserId then
			item.Enabled = false
		end
	end
	thing.DescendantAdded:Connect(check)
	for _, item in thing:GetDescendants() do
		check(item)
	end
end

function PaintWork.start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	work = remotes:WaitForChild("PaintWork") :: RemoteEvent
	work.OnClientEvent:Connect(function(kind: string, subject: any)
		if subject then
			effects[kind](subject)
		end
	end)
	player:GetAttributeChangedSignal("Load"):Connect(function()
		used = 0
	end)
	local cans = workspace:WaitForChild("PaintCans")
	local function watchCan(can: Instance)
		onlyMine(can, can)
	end
	cans.ChildAdded:Connect(watchCan)
	for _, can in cans:GetChildren() do
		watchCan(can)
	end
	CollectionService:GetInstanceAddedSignal("PaintSpot"):Connect(function(spot)
		onlyMine(spot, spot)
	end)
	for _, spot in CollectionService:GetTagged("PaintSpot") do
		onlyMine(spot, spot)
	end

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not carrying() then
			return
		end
		local key, kind = input.KeyCode, input.UserInputType
		if key == Enum.KeyCode.E or key == Enum.KeyCode.ButtonX or kind == Enum.UserInputType.MouseButton1 then
			press()
		elseif kind == Enum.UserInputType.Touch then
			pointer, held = input.Position + Vector3.new(0, 58, 0), true
		elseif carrying() == "Roller" and (key == Enum.KeyCode.Q or key == Enum.KeyCode.R or key == Enum.KeyCode.ButtonY) then
			change(if key == Enum.KeyCode.Q then -1 else 1)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch and pointer then
			pointer = input.Position + Vector3.new(0, 58, 0)
		end
	end)
	local function release()
		held, pointer = false, nil
	end
	UserInputService.InputEnded:Connect(function(input)
		local key, kind = input.KeyCode, input.UserInputType
		if key == Enum.KeyCode.E or key == Enum.KeyCode.ButtonX or kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			release()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(release)

	local hint = WorkHint.new("PaintUI", press, release)
	local row = Style.create("Frame", {
		Name = "Colors", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -10), Size = UDim2.fromOffset(#COLORS * 40, 44), Parent = hint.card,
	})
	local buttons = {}
	for i, entry in COLORS do
		local button = Style.create("TextButton", {
			Name = entry.name, Text = if entry.bare then "X" else "", Font = Style.Font, TextSize = 20, TextColor3 = Style.Colors.Outline,
			AutoButtonColor = false, BackgroundColor3 = swatch(entry), AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, i * 40 - 20, 0.5, 0), Size = UDim2.fromOffset(30, 30), Parent = row,
		}, { Style.corner(9), Style.outline(3) })
		button.Activated:Connect(function()
			chosen = i
		end)
		buttons[i] = button
	end

	local function refresh()
		local item = carrying()
		if not item then
			hint.hide()
			return
		end
		local touch = WorkHint.isTouch()
		row.Visible = item == "Roller"
		if item == "PaintCan" then
			if atCounter() then
				hint.hide()
			else
				hint.show("Paint can", (if touch then "Tap: " else "[E] ") .. "Set it down by a building", 0)
			end
			return
		end
		for i, button in buttons do
			button.Size = UDim2.fromOffset(if i == chosen then 40 else 30, if i == chosen then 40 else 30)
			button.UIStroke.Color = if i == chosen then Style.Colors.Gold else Style.Colors.Outline
		end
		local entry = COLORS[chosen]
		local left = math.max((player:GetAttribute("Load") or 0) - used, 0)
		local text
		if left < 1 then
			text = "Out of paint! Refill at the can"
		elseif not wall then
			text = "Look at a wall of your building"
		elseif entry.bare then
			text = (if touch then "Drag" else "Hold [E]") .. " to take the paint off"
		else
			text = (if touch then "Drag" else "Hold [E]") .. " to paint"
		end
		hint.show(entry.name .. (if touch then "" else "   (Q and R change the color)"), text, left / PaintCatalog.LOAD)
	end

	local sinceHint = 0
	RunService.PreRender:Connect(function(deltaTime)
		if carrying() == "Roller" then
			look()
			roll(deltaTime)
		else
			wall = nil
			if next(sent) then
				sent, parts, patches, used = {}, {}, {}, 0
			end
		end
		shareKey()
		sinceHint += deltaTime
		if sinceHint > 0.05 then
			sinceHint = 0
			refresh()
		end
	end)
end

return PaintWork
