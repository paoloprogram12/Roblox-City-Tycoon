-- Your side of building a house by hand (server/HouseBuild). Every step starts at the supply pile:
-- press E to take something, then look at where it goes. The hint at the bottom says what to do.
--   * pouring, placing: E or click
--   * smoothing, shingles, paint: hold E or the mouse button and look around
--   * windows and the door: hold E to tip it one way and let go to tip it back, until it's level
--   * nailing: click with the hammer (ConstructionUI asks HouseWork.swing() first)
-- The walls have their own script (WallWork).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local HouseCatalog = require(ReplicatedStorage.Shared.HouseCatalog)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local Style = require(ReplicatedStorage.Shared.UIStyle)
local Aim = require(script.Parent.Aim)
local Art = require(script.Parent.Artwork)
local BuildMode = require(script.Parent.BuildMode)
local CartUI = require(script.Parent.CartUI)
local EffectKit = require(script.Parent.EffectKit)
local HUD = require(script.Parent.HUD)
local ToolSwing = require(script.Parent.ToolSwing)

local NOTICE = 45 -- the hint shows from this far away
local TIP, TIP_BACK = 13, 11 -- how fast a window tips while you hold and after you let go
local TIP_MAX = 14

local SOUNDS = {
	hammer = { id = "rbxassetid://9114756156", volume = 0.7, length = 0.35 },
	wood = { id = "rbxassetid://9120860099", volume = 0.6, length = 0.7 },
	grab = { id = "rbxassetid://9120860099", volume = 0.3, length = 0.25, speed = 1.5 },
	pour = { id = "rbxassetid://9120950231", volume = 0.7, length = 0.9, speed = 0.45 },
	scrape = { id = "rbxassetid://9120950231", volume = 0.18, length = 0.2, speed = 0.9 },
	roll = { id = "rbxassetid://9120950231", volume = 0.12, length = 0.15, speed = 1.7 },
	tick = { id = "rbxassetid://9114756156", volume = 0.25, length = 0.2, speed = 1.4 },
	thud = { id = "rbxassetid://9120957463", volume = 0.6, length = 0.7 },
	section = { id = "rbxassetid://130378474223829", volume = 0.6 },
	pop = { id = "rbxassetid://106984966606682", volume = 0.5 },
	finish = { id = "rbxassetid://1839881844", volume = 0.5, length = 3.5 },
}
local WET = { Color3.fromRGB(104, 104, 108), Color3.fromRGB(130, 130, 134) }
local CHIPS = { Color3.fromRGB(220, 200, 165), Color3.fromRGB(196, 170, 130) }
local DUST = Color3.fromRGB(205, 198, 184)
local CONFETTI = { Color3.fromRGB(242, 119, 48), Color3.fromRGB(247, 197, 49), Color3.fromRGB(93, 187, 47), Color3.fromRGB(70, 160, 230), Color3.fromRGB(230, 80, 140) }

local player = Players.LocalPlayer
local HouseWork = {}
local work: RemoteEvent

local target: any = nil -- { site, step, what = "supply"|"mold"|"area"|"tiles"|nil, part?, point?, state? }
HouseWork.bringing = false -- is it time to bring boards for a wall? (Then WallWork hides its hint.)
local held = false -- is the button down?
local pointer: Vector3? = nil -- where the finger or mouse is, when there's no dot
local color = 1
local level: any = nil -- the window you're leveling: { box, unit, angle, speed, time }

local function rootOf(who: Player): BasePart?
	local body: any = if who:IsA("Player") then who.Character else who -- a hired builder is just a body
	return body and body:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function hammerInHand(): boolean
	local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
	local entry = tool and ToolCatalog.byId[tool:GetAttribute("ToolId")]
	return entry ~= nil and entry.side == "Build"
end

-- What's under the dot, or under your finger or mouse without one.
local function looking(only: { Instance }?): (BasePart?, Vector3?)
	if Aim.active then
		if only then
			local part = Aim.among(only)
			return part, nil
		end
		return Aim.point()
	end
	local spot = pointer or UserInputService:GetMouseLocation() :: any
	local ray = workspace.CurrentCamera:ViewportPointToRay(spot.X, spot.Y)
	local params = RaycastParams.new()
	if only then
		params.FilterType, params.FilterDescendantsInstances = Enum.RaycastFilterType.Include, only
	else
		params.FilterDescendantsInstances = { player.Character :: any }
	end
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 150, params)
	return if hit then hit.Instance :: BasePart else nil, if hit then hit.Position else nil
end

local function scan()
	target = nil
	local root = rootOf(player)
	if not root or BuildMode.isActive() or player:GetAttribute("Pushing") then
		return
	end
	local site, near = nil, NOTICE
	for _, each in CollectionService:GetTagged(HouseCatalog.TAG) do
		local distance = (each:GetAttribute("Center") - root.Position).Magnitude
		if distance < near and (each:GetAttribute("OwnerUserId") or player.UserId) == player.UserId then
			site, near = each, distance
		end
	end
	if not site or not site:FindFirstChild("Work") then
		return
	end
	local step = HouseCatalog.plan(site).steps[site:GetAttribute("Step")]
	local found: any = { site = site, step = step }
	target = found

	local part, point = looking()
	-- With the mouse free there's no dot, so it's whatever you're standing next to.
	local nearest = not Aim.active and not player:GetAttribute("Carrying")
	if not step or site:GetAttribute("Drying") then
		return
	end
	if nearest or (part and part.Parent == site.Supply) then
		local prop = site.Supply:FindFirstChild("Prop")
		if prop and HouseCatalog.distance(root.Position, prop) <= HouseCatalog.SUPPLY_REACH then
			found.what, found.part = "supply", prop
			return
		end
	end
	local carrying = player:GetAttribute("Carrying")
	if step.kind == "Sweep" then
		if carrying and part and point and (point - root.Position).Magnitude <= HouseCatalog.SWEEP_REACH then
			found.what, found.point, found.part = "tiles", point, part
		end
		return
	end
	if step.kind == "Walls" then
		-- The boards are thin, so looking right next to one counts.
		local best = 2.2
		local walls = site:FindFirstChild("WallSite")
		for _, wall in if walls and carrying and point then walls:GetChildren() else {} do
			for _, board in if wall:GetAttribute("State") == "Nail" then wall:GetChildren() else {} do
				if board:GetAttribute("Missing") then
					local at, half = board.CFrame:PointToObjectSpace(point), board.Size / 2
					local away = (at - at:Max(-half):Min(half)).Magnitude
					if away < best then
						best = away
						found.what, found.part, found.state = "area", board, "Empty"
						found.reachable = HouseCatalog.inReach(root.Position, board)
					end
				end
			end
		end
		return
	end
	-- Spots to pour, place, nail or level.
	local wanted = {}
	for _, box in site.Work:GetChildren() do
		local state = box:GetAttribute("State")
		-- With your hands full: empty spots that fit what you're holding. Otherwise: the loose ones.
		local fits = if carrying then state == "Empty" and carrying == box:GetAttribute("Item") else state == "Loose"
		if fits then
			table.insert(wanted, box)
		end
	end
	if #wanted == 0 then
		return
	end
	local box
	if nearest then
		local best = 8
		for _, each in wanted do
			local along = HouseCatalog.distance(root.Position, each)
			if along < best then
				box, best = each, along
			end
		end
	else
		box = looking(wanted)
	end
	if box and box:GetAttribute("Pour") then
		if point and (point - root.Position).Magnitude <= 18 then
			found.what, found.part, found.point = "mold", box, point
		end
	elseif box then
		found.what, found.part, found.state = "area", box, box:GetAttribute("State")
		found.reachable = HouseCatalog.inReach(root.Position, box)
	end
end

-- Returns true if the click was a swing at a loose board.
function HouseWork.swing(): boolean
	scan()
	local current = target
	if not current or current.what ~= "area" or current.state ~= "Loose" or current.step.kind ~= "Place" then
		return false
	end
	if ToolSwing.play() then
		if current.reachable then
			task.delay(ToolSwing.impact(), function()
				work:FireServer("nail", current.site, current.part)
			end)
		else
			HUD.toast("Move closer")
		end
	end
	return true
end

----------------------------------------------------------------------------------------------------
-- Sweeping
----------------------------------------------------------------------------------------------------

local budget = 0
local used = 0 -- how much of your bundle is gone that the server hasn't counted yet
local shades: { [Instance]: number } = {} -- fresh paint that only your screen knows about yet
local side: string? = nil -- the wall you're painting, so it doesn't go through to the other side
local waiting: { BasePart } = {}
local sinceSent, sinceSound = 0, 0

-- Shingles go on from the bottom up: only once the one under it isn't open any more.
local function ready(tile: BasePart, open: { [string]: boolean }): boolean
	local under = tile:GetAttribute("Under")
	return under == nil or not open[under]
end

local function sweep(deltaTime: number)
	sinceSent += deltaTime
	sinceSound += deltaTime
	local current = target
	local step = current and current.step
	if held and step and step.kind == "Sweep" and current.what == "tiles" and player:GetAttribute("Carrying") then
		budget = math.min(budget + step.rate * deltaTime, 4)
		local left = (player:GetAttribute("Load") or math.huge) - used
		local paint = step.id == "Paint"
		if paint then
			side = current.part:GetAttribute("Group") or side
		end
		local site, point = current.site, current.point
		local list, open = {}, {}
		for _, tile in site.Work:GetChildren() do
			local wanted = not tile:GetAttribute("Swept")
			if wanted and tile:GetAttribute("Id") then
				open[tile:GetAttribute("Id")] = true
			end
			if paint then
				wanted = tile:GetAttribute("Group") == side and (shades[tile] or tile:GetAttribute("Shade")) ~= color
			end
			if tile.Name == "Tile" and wanted then
				local at, half = tile.CFrame:PointToObjectSpace(point), tile.Size / 2
				local away = (at - at:Max(-half):Min(half)).Magnitude
				if away <= step.radius * 0.75 and (tile.Position - point).Magnitude <= step.radius * 1.6 then
					table.insert(list, { tile = tile, away = (tile.Position - point).Magnitude })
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
			local tile = item.tile
			if ready(tile, open) then
				budget -= 1
				left -= 1
				used += 1
				-- Show it right away; the server agrees a moment later.
				if paint then
					shades[tile] = color
				else
					tile:SetAttribute("Swept", true)
					if tile:GetAttribute("Id") then
						open[tile:GetAttribute("Id")] = nil
					end
				end
				table.insert(waiting, tile)
				if paint then
					EffectKit.bits(point, { HouseCatalog.COLORS[color] }, 1, Vector3.new(0.12, 0.12, 0.12), 3, 4, 0.4)
				elseif step.id ~= "Smooth" then
					local place = tile.CFrame
					tile.Transparency = 0
					tile.CFrame = place * CFrame.new(0, 0.7, 0)
					TweenService:Create(tile, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = place }):Play()
				else
					TweenService:Create(tile, TweenInfo.new(0.2), { Transparency = 1 }):Play()
				end
				if sinceSound > 0.09 then
					sinceSound = 0
					EffectKit.play(if step.id == "Paint" then SOUNDS.roll elseif step.id ~= "Smooth" then SOUNDS.tick else SOUNDS.scrape, tile.Position, EffectKit.random(0.9, 1.15))
				end
			end
		end
	end
	if #waiting > 0 and sinceSent > 0.1 then
		sinceSent = 0
		if current then
			work:FireServer("sweep", current.site, waiting, color)
		end
		-- If the server didn't take one, it can be done again.
		local sent, shade = waiting, color
		waiting = {}
		task.delay(1.5, function()
			for _, tile in sent do
				if shades[tile] then
					if shades[tile] == shade then
						shades[tile] = nil
					end
				elseif tile.Parent and tile.Parent.Name == "Work" then
					tile:SetAttribute("Swept", nil)
					tile.Transparency = if tile:GetAttribute("Id") then 1 else 0
				end
			end
		end)
	end
end

----------------------------------------------------------------------------------------------------
-- Leveling
----------------------------------------------------------------------------------------------------

local function tilt(unit: Model, angle: number)
	local center = unit:GetAttribute("Center") :: CFrame
	for _, piece in unit:GetChildren() do
		if piece:IsA("BasePart") and piece:GetAttribute("Offset") then
			piece.CFrame = center * CFrame.Angles(0, 0, math.rad(angle)) * piece:GetAttribute("Offset")
		end
	end
end

local angles: { [Instance]: number } = {} -- how crooked each one is on your screen

local function levelStep(deltaTime: number)
	local current = target
	local on = current and current.what == "area" and current.state == "Loose" and current.step.kind == "Fit" and current.reachable and current.part
	if not on then
		level = nil
		return
	end
	if not level or level.box ~= on then
		local link = on:FindFirstChild("Unit")
		if not link or not link.Value then
			return
		end
		level = { box = on, unit = link.Value, speed = 0, time = 0, moving = false }
	end
	local angle = angles[level.box] or 0
	if held then
		level.moving = true -- it stays put until you grab it
	end
	if level.moving then
		local goal = if held then TIP else -TIP_BACK
		level.speed += (goal - level.speed) * math.min(deltaTime * 5, 1)
		angle = math.clamp(angle + level.speed * deltaTime, -TIP_MAX, TIP_MAX)
		if math.abs(angle) >= TIP_MAX then
			level.speed = 0
		end
		level.time = if math.abs(angle) <= HouseCatalog.LEVEL then level.time + deltaTime else math.max(level.time - deltaTime * 0.5, 0)
		if level.time >= HouseCatalog.LEVEL_TIME and not level.sent then
			level.sent = true
			angle = 0
			work:FireServer("fit", current.site, level.box)
			task.delay(1, function()
				if level then
					level.sent = false
				end
			end)
		end
		if level.sent then
			angle = 0
		end
	end
	angles[level.box] = angle
	tilt(level.unit, angle)
end

----------------------------------------------------------------------------------------------------
-- Buttons
----------------------------------------------------------------------------------------------------

local function press()
	held = true
	scan()
	local current = target
	if not current then
		return
	end
	if current.what == "supply" then
		work:FireServer("supply", current.site)
	elseif current.what == "mold" then
		work:FireServer("pour", current.site, current.point)
	elseif current.what == "area" and current.state == "Empty" then
		if current.reachable then
			work:FireServer("place", current.site, current.part)
		else
			HUD.toast("Move closer")
		end
	end
end

----------------------------------------------------------------------------------------------------
-- Sounds and dust
----------------------------------------------------------------------------------------------------

local effects = {}
function effects.take(prop: BasePart, item: string)
	EffectKit.play(if item == "Bucket" then SOUNDS.pour else SOUNDS.grab, prop.Position, if item == "Bucket" then 1.6 else 1)
end
function effects.pour(_site: Model, at: Vector3, from: Vector3)
	EffectKit.play(SOUNDS.pour, at)
	-- A stream of wet concrete from the bucket to the floor.
	local start = from + (at - from) * Vector3.new(0.35, 0, 0.35) + Vector3.yAxis * 1.2
	for i = 1, 9 do
		task.delay(i * 0.06, function()
			local blob = Instance.new("Part")
			blob.Shape = Enum.PartType.Ball
			blob.Size = Vector3.one * EffectKit.random(0.6, 1.1)
			blob.Color, blob.Material = WET[math.random(1, 2)], Enum.Material.SmoothPlastic
			blob.Anchored, blob.CanCollide, blob.CanQuery, blob.CanTouch = true, false, false, false
			blob.Parent = EffectKit.folder
			local goal = at + Vector3.new(EffectKit.random(-0.8, 0.8), 0, EffectKit.random(-0.8, 0.8))
			EffectKit.animate(0.28, function(alpha)
				blob.Position = start:Lerp(goal, alpha) + Vector3.yAxis * (1 - (2 * alpha - 1) ^ 2) * 0.8
			end, function()
				blob:Destroy()
				EffectKit.bits(goal, WET, 2, Vector3.new(0.25, 0.25, 0.25), 5, 7, 0.4)
			end)
		end)
	end
end
function effects.place(box: BasePart, who: Player)
	if box:GetAttribute("Label") == "Window" or box:GetAttribute("Label") == "Door" then
		-- It never goes in straight.
		angles[box] = (if math.random() < 0.5 then -1 else 1) * EffectKit.random(7, 12)
		local link = box:WaitForChild("Unit", 3) :: ObjectValue?
		if link and link.Value then
			tilt(link.Value :: Model, angles[box])
		end
	end
	EffectKit.play(SOUNDS.wood, box.Position)
	if who == player then
		EffectKit.shake(0.3)
	end
end
function effects.nail(place: CFrame, size: Vector3, who: Player, done: boolean)
	local root, at = rootOf(who), place.Position
	if root then
		local spot, half = place:PointToObjectSpace(root.Position + root.CFrame.LookVector), size / 2
		at = place:PointToWorldSpace(spot:Max(-half):Min(half))
	end
	EffectKit.play(SOUNDS.hammer, at, if done then 1.1 else 0.95)
	EffectKit.bits(at, CHIPS, 5, Vector3.new(0.15, 0.1, 0.3), 5, 12, 0.6)
	if done then
		EffectKit.play(SOUNDS.thud, at)
		EffectKit.emit(at, EffectKit.dust(DUST, 1.2), 6)
	end
	if who == player then
		EffectKit.shake(if done then 0.6 else 0.3)
	end
end
function effects.fit(center: CFrame, pieces: { BasePart }, places: { CFrame })
	local at = center.Position
	-- Twice, in case the last bit of tilting comes in after it.
	for _, wait in { 0, 0.15 } do
		task.delay(wait, function()
			for i, piece in pieces do
				if piece.Parent then
					piece.CFrame = places[i]
				end
			end
		end)
	end
	EffectKit.play(SOUNDS.section, at)
	EffectKit.emit(at, EffectKit.sparkle(Color3.fromRGB(255, 226, 120)), 14)
end
function effects.section(_site: Model, at: Vector3)
	EffectKit.play(SOUNDS.section, at)
end
function effects.step(site: Model, number: number)
	local plan = HouseCatalog.plan(site)
	local step = plan.steps[number]
	local center = site:GetAttribute("Center")
	EffectKit.play(SOUNDS.pop, center, 1, 1.4)
	if step.id ~= "Walls" and number ~= plan.needed then
		EffectKit.floatText(center + Vector3.yAxis * 8, step.name .. " done!", Style.Colors.Gold, 32, 2, 4)
	end
end
function effects.finish(site: Model)
	local center = site:GetAttribute("Center")
	EffectKit.play(SOUNDS.finish, center)
	EffectKit.floatText(center + Vector3.yAxis * 18, "House built!", Style.Colors.Gold, 46, 4, 6)
	for _ = 1, 8 do
		EffectKit.bits(center + Vector3.new(EffectKit.random(-12, 12), 17, EffectKit.random(-9, 9)), CONFETTI, 9, Vector3.new(0.4, 0.05, 0.3), 14, 30, 2.4)
	end
end

----------------------------------------------------------------------------------------------------
-- The hint, the bubble level and the paint colors
----------------------------------------------------------------------------------------------------

local function makeHint()
	local gui = Style.screen("HouseUI", 3)
	local card = Style.create("TextButton", {
		Name = "HouseHint", Text = "", AutoButtonColor = false, Visible = false,
		AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(500, 76), Parent = gui,
	}, { Style.corner(16), Style.outline(3) })
	local scale = Style.autoScale(card)
	Art.fill(card, "553020")
	local stepName = Style.text({ TextSize = 16, TextColor3 = Style.Colors.Gold, Position = UDim2.fromOffset(16, 3), Size = UDim2.fromOffset(468, 20), Parent = card })
	local title = Style.text({ TextSize = 20, TextColor3 = Style.Colors.Cream, Position = UDim2.fromOffset(16, 22), Size = UDim2.fromOffset(468, 28), Parent = card })
	local back = Style.create("Frame", {
		Position = UDim2.fromOffset(24, 56), Size = UDim2.fromOffset(452, 10),
		BackgroundColor3 = Style.Colors.Outline, Parent = card,
	}, { Style.corner(5), Style.outline(2) })
	local fill = Style.create("Frame", { BackgroundColor3 = Style.Colors.Gold, BorderSizePixel = 0, Parent = back }, { Style.corner(5) })

	-- The bubble level, like on a real one: get the bubble between the two lines.
	local tube = Style.create("Frame", {
		Name = "Level", Visible = false, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -12), Size = UDim2.fromOffset(300, 40),
		BackgroundColor3 = Color3.fromRGB(190, 224, 80), Parent = card,
	}, { Style.corner(20), Style.outline(4) })
	local zone = HouseCatalog.LEVEL / TIP_MAX * 250 + 34
	for _, side in { -1, 1 } do
		Style.create("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, side * zone / 2, 0, 0), Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = Style.Colors.Outline, BorderSizePixel = 0, Parent = tube })
	end
	local bubble = Style.create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(34, 26), BackgroundColor3 = Color3.fromRGB(245, 255, 214), Parent = tube }, { Style.corner(13), Style.outline(2, Color3.fromRGB(130, 160, 40)) })

	local swatches = Style.create("Frame", {
		Name = "Colors", Visible = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -10), Size = UDim2.fromOffset(#HouseCatalog.COLORS * 44, 40), Parent = card,
	})
	local buttons = {}
	for i, each in HouseCatalog.COLORS do
		local button = Style.create("TextButton", {
			Text = "", AutoButtonColor = false, BackgroundColor3 = each, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, i * 44 - 22, 0.5, 0), Size = UDim2.fromOffset(32, 32), Parent = swatches,
		}, { Style.corner(9), Style.outline(3) })
		button.Activated:Connect(function()
			color = i
		end)
		buttons[i] = button
	end

	card.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			press()
		end
	end)
	card.InputEnded:Connect(function()
		held = false
	end)

	local focus = Instance.new("Highlight")
	focus.Name = "HouseTarget"
	focus.FillTransparency, focus.FillColor, focus.OutlineColor = 0.75, Style.Colors.Gold, Color3.fromRGB(255, 229, 127)
	focus.Enabled = false
	focus.Parent = workspace

	return function()
		local current = target
		local step = current and current.step
		local laying, missing = false, 0
		if step and step.kind == "Walls" then
			-- WallWork takes over as soon as there's something to nail or push.
			local walls, loose = current.site:FindFirstChild("WallSite"), 0
			for _, wall in if walls then walls:GetChildren() else {} do
				for _, board in if wall:GetAttribute("State") == "Nail" then wall:GetChildren() else {} do
					missing += if board:GetAttribute("Missing") then 1 else 0
					loose += if board:GetAttribute("Loose") then 1 else 0
				end
			end
			laying = player:GetAttribute("Carrying") ~= nil or (missing > 0 and (loose == 0 or current.what == "supply" or not hammerInHand()))
		end
		HouseWork.bringing = laying
		-- Painting is extra, so it only says something at the paint or when you hold the roller.
		local quiet = step and step.optional and current.what ~= "supply" and not player:GetAttribute("Carrying")
		card.Visible = current ~= nil and step ~= nil and not quiet and (step.kind ~= "Walls" or laying)
		focus.Enabled, tube.Visible, swatches.Visible = false, false, false
		if not card.Visible then
			return
		end
		card.Position = UDim2.new(0.5, 0, 1, -18 - 108 * scale.Scale)
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		local key = if touch then "Tap: " else "[E] "
		local site, what, carrying = current.site, current.what, player:GetAttribute("Carrying")
		local alpha = (site:GetAttribute("Done") or 0) / math.max(site:GetAttribute("Goal") or 1, 1)
		local text
		local mark: Instance? = nil
		local loose, empty = 0, 0
		for _, box in site.Work:GetChildren() do
			loose += if box:GetAttribute("State") == "Loose" then 1 else 0
			empty += if box:GetAttribute("State") == "Empty" then 1 else 0
		end
		if site:GetAttribute("Drying") then
			text, alpha = "The concrete is drying...", 1
		elseif what == "supply" then
			mark = current.part
			text = key .. (if carrying then "Put it back" elseif step.kind == "Fit" and empty > 0 and empty <= 1 then "Take the door" else step.take)
		elseif step.kind == "Sweep" then
			text = if not carrying then step.take .. " from the pile" elseif what == "tiles" then (if touch then "Drag to " else "Hold [E] to ") .. step.act else step.look
			if step.id == "Paint" and carrying then
				swatches.Visible = true
				for i, button in buttons do
					button.Size = UDim2.fromOffset(if i == color then 40 else 30, if i == color then 40 else 30)
				end
			end
			if step.item == "Shingles" and carrying and what == "tiles" then
				text ..= ", bottom row first"
			elseif step.id == "Floor" and carrying and what == "tiles" then
				text ..= ", from the back wall"
			end
			local load = player:GetAttribute("Load")
			if load then
				text ..= `   ({math.max(load - used, 0)} left)`
			end
		elseif carrying then
			if what == "mold" then
				text = key .. "Pour it"
			elseif what == "area" then
				mark = current.part
				text = if current.reachable then key .. step.act:gsub("^%l", string.upper) else "Move closer"
			else
				text = if carrying == "Door" then "Look at the blue doorway" else step.look
			end
		elseif what == "area" and step.kind == "Fit" then
			tube.Visible = true
			bubble.Position = UDim2.new(0.5, -(angles[current.part] or 0) / TIP_MAX * 125, 0.5, 0)
			text = if current.reachable then (if touch then "Hold here" else "Hold [E]") .. " and let go to center the bubble" else "Move closer"
			alpha = if level then math.clamp(level.time / HouseCatalog.LEVEL_TIME, 0, 1) else 0
		elseif what == "area" then
			mark = current.part
			text = if not hammerInHand() then "Take out your building tool" elseif not current.reachable then "Move closer" else (if touch then "Tap" else "Click") .. " to nail it"
		elseif loose > 0 and empty == 0 then
			text = if step.kind == "Fit" then "Look at the crooked one to level it" else "Nail the loose ones: look at one"
		else
			text = step.take .. " from the pile" .. (if loose > 0 then ", or nail the loose ones" else "")
			if step.kind == "Pour" then
				text = "Fill a bucket at the mixer"
			elseif step.kind == "Fit" and loose > 0 then
				text = "Level the crooked one, or get the next"
			end
		end
		local pieces = player:GetAttribute("CarryCount")
		if carrying and pieces then
			text ..= `   ({pieces} left)`
		end
		stepName.Text = (if step.optional then "Paint (optional)" else `Step {site:GetAttribute("Step")}/{HouseCatalog.plan(site).needed}:  {step.name}` .. (if step.kind == "Walls" then `, {missing} boards to go` else "")) .. (if step.id == "Paint" and carrying and not touch then "   (Q changes the color)" else "")
		title.Text = text
		fill.Visible = alpha > 0.005
		fill.Size = UDim2.fromScale(math.clamp(alpha, 0, 1), 1)
		focus.Adornee = mark
		focus.Enabled = mark ~= nil
	end
end

function HouseWork.start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	work = remotes:WaitForChild("HouseWork", 20) :: RemoteEvent
	if not work then
		return -- only exists in Studio for now
	end
	work.OnClientEvent:Connect(HUD.toast)
	player:GetAttributeChangedSignal("Load"):Connect(function()
		used = 0
	end)
	local fx = remotes:WaitForChild("HouseFX") :: RemoteEvent
	fx.OnClientEvent:Connect(function(kind: string, subject: any, ...)
		if subject then
			effects[kind](subject, ...)
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.E and CartUI.wantsE() then
			return -- E is for the wheelbarrow
		elseif input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonX then
			press()
		elseif input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonY then
			if player:GetAttribute("Carrying") == "Roller" then
				color = color % #HouseCatalog.COLORS + 1
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			pointer = if input.UserInputType == Enum.UserInputType.Touch then input.Position + Vector3.new(0, 58, 0) else nil
			if player:GetAttribute("Carrying") then
				press()
			end
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch and pointer then
			pointer = input.Position + Vector3.new(0, 58, 0)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonX or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			held = false
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		held = false
	end)

	local refresh = makeHint()
	local sinceHint = 0
	RunService.PreRender:Connect(function(deltaTime)
		scan()
		sweep(deltaTime)
		levelStep(deltaTime)
		sinceHint += deltaTime
		if sinceHint >= 0.05 or level then
			sinceHint = 0
			refresh()
		end
	end)
end

return HouseWork
