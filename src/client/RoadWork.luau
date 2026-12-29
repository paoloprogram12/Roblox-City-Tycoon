-- Building the roads you painted, patch by patch: every kind has its own steps (RoadCatalog). For some
-- you swing a tool, for others you hold E and it goes where you look (or on a touch screen, hold the
-- hint). The patch you're looking at gets an outline, a hint and a progress bar.
-- HarvestUI and ConstructionUI ask RoadWork.swing() first when you click with those tools.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local PlotGrid = require(ReplicatedStorage.Shared.PlotGrid)
local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
local RoadGrid = require(ReplicatedStorage.Shared.RoadGrid)
local RoadLook = require(ReplicatedStorage.Shared.RoadLook)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local Style = require(ReplicatedStorage.Shared.UIStyle)
local Art = require(script.Parent.Artwork)
local Input = game:GetService("UserInputService")
local Aim = require(script.Parent.Aim)
local BuildMode = require(script.Parent.BuildMode)
local CartUI = require(script.Parent.CartUI)
local EffectKit = require(script.Parent.EffectKit)
local HUD = require(script.Parent.HUD)
local ToolSwing = require(script.Parent.ToolSwing)

local REACH = 8 -- a little less than the server allows
local NOTICE = 14 -- hints show from this far away
local SCAN_EVERY = 0.1
local SIZE = RoadGrid.PATCH * RoadGrid.CELL

local SOUNDS = {
	dig = { id = "rbxassetid://9120950231", volume = 0.6, length = 0.35, speed = 0.55 },
	pack = { id = "rbxassetid://9120957463", volume = 0.35, length = 0.3, speed = 1.5 },
	lay = { id = "rbxassetid://9120957463", volume = 0.4, length = 0.35, speed = 1.7 },
	tap = { id = "rbxassetid://9114756156", volume = 0.5, length = 0.25, speed = 1.2 },
	pour = { id = "rbxassetid://9120950231", volume = 0.6, length = 0.5, speed = 0.45 },
	smooth = { id = "rbxassetid://9120950231", volume = 0.2, length = 0.25, speed = 0.9 },
	pop = { id = "rbxassetid://106984966606682", volume = 0.35 },
	done = { id = "rbxassetid://9120957463", volume = 0.6, length = 0.8, speed = 1.1 },
}
local SOIL = { Color3.fromRGB(104, 74, 50), Color3.fromRGB(126, 92, 62), Color3.fromRGB(84, 60, 42) }
local DUST = Color3.fromRGB(176, 146, 108)
local STONES = { Color3.fromRGB(150, 146, 138), Color3.fromRGB(178, 176, 170) }
local WET = { Color3.fromRGB(118, 115, 110), Color3.fromRGB(143, 140, 134) }

local player = Players.LocalPlayer
local RoadWork = {}
local target: any = nil -- { plot, patch, x, z, step, reachable }
local work: RemoteEvent
local holding: any = nil -- while you hold E: { step, nextAt }

local function held()
	local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
	return tool and ToolCatalog.byId[tool:GetAttribute("ToolId")]
end

-- How far you are from the nearest side of a patch, in studs along the ground.
local function distanceTo(at: Vector3, x: number, z: number): number
	local nearest = Vector3.new(math.clamp(at.X, x * SIZE, (x + 1) * SIZE), 0, math.clamp(at.Z, z * SIZE, (z + 1) * SIZE))
	return (nearest - at * Vector3.new(1, 0, 1)).Magnitude
end

local function look(plot: Instance, x: number, z: number, at: Vector3)
	local roads = plot:FindFirstChild("Roads")
	local patch = roads and roads:FindFirstChild(RoadGrid.name(x, z))
	local step, squares = RoadGrid.work(patch and patch:GetAttribute("Cells"), RoadCatalog)
	if not patch or not step or not squares then
		return nil
	end
	local distance = distanceTo(at, x, z)
	return { plot = plot, patch = patch, x = x, z = z, step = step, waiting = squares, squares = #squares, distance = distance, reachable = distance <= REACH, at = at }
end

local function scan()
	target = nil
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local plot = PlotGrid.plotOf(player)
	local roads = plot and plot:FindFirstChild("Roads")
	if not root or not plot or not roads or BuildMode.isActive() or player:GetAttribute("Carrying") then
		return
	end
	local ground = plot:FindFirstChild("Ground") :: BasePart
	local corner = PlotGrid.corner(ground)
	local at = corner:PointToObjectSpace(root.Position)
	if math.abs(at.Y) > 12 then
		return
	end
	-- With the dot on screen: the patch it's on, as long as nothing else is in front of it.
	if Aim.active then
		local part, point = Aim.point()
		if part ~= ground or not point then
			return
		end
		local spot = corner:PointToObjectSpace(point)
		local found = look(plot, spot.X // SIZE, spot.Z // SIZE, at)
		if found and found.distance <= NOTICE then
			found.at = spot
			target = found
		end
		return
	end
	-- Otherwise the nearest one that needs work, first of all for the tool in your hand.
	local entry, best, bestScore = held(), nil, math.huge
	local middleX, middleZ = at.X // SIZE, at.Z // SIZE
	for x = middleX - 1, middleX + 1 do
		for z = middleZ - 1, middleZ + 1 do
			local found = look(plot, x, z, at)
			if found and found.distance <= NOTICE then
				local score = found.distance + (if entry and not RoadCatalog.fits(found.step, entry) then 100 else 0)
				if score < bestScore then
					best, bestScore = found, score
				end
			end
		end
	end
	target = best
end

-- Returns true if the click was a swing at a road.
function RoadWork.swing(): boolean
	scan()
	local current = target
	if not current or not current.step.tool or not RoadCatalog.fits(current.step, held()) then
		return false
	end
	if ToolSwing.play() then
		if current.reachable then
			task.delay(ToolSwing.impact(), function()
				work:FireServer(current.plot, current.x, current.z)
			end)
		else
			HUD.toast("Move closer")
		end
	end
	return true
end

local function press()
	scan()
	if target and target.step.hold and not CartUI.wantsE() then
		holding = { step = target.step, nextAt = 0 }
	end
end

local function release()
	holding = nil
end

-- The next bit, where you're looking.
local function keepGoing()
	local current = target
	if not holding or os.clock() < holding.nextAt or not current then
		return
	elseif current.step ~= holding.step then
		-- Let go first before the next step, so you see that it changed.
		if current.step.hold then
			release()
		end
		return
	end
	holding.nextAt = os.clock() + current.step.hold
	if current.reachable then
		work:FireServer(current.plot, current.x, current.z, current.at.X / RoadGrid.CELL, current.at.Z / RoadGrid.CELL)
	else
		HUD.toast("Move closer")
		release()
	end
end

------------------------------------------------------------------------------------------
-- The outline and the hint
------------------------------------------------------------------------------------------

local function makeHint()
	local frame = Instance.new("Part")
	frame.Name = "RoadTarget"
	frame.Anchored, frame.CanCollide, frame.CanTouch, frame.CanQuery, frame.CastShadow = true, false, false, false, false
	frame.Transparency = 1
	frame.Size = Vector3.one
	local traced = nil -- which squares the outline is drawn round right now

	local gui = Instance.new("BillboardGui")
	gui.Name = "RoadHint"
	gui.Size = UDim2.fromOffset(310, 66)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 3.5, 0)
	gui.AlwaysOnTop, gui.LightInfluence, gui.ResetOnSpawn = true, 0, false
	gui.Adornee = frame
	gui.Parent = player:WaitForChild("PlayerGui")
	local card = Style.create("Frame", {
		Position = UDim2.fromOffset(4,4), Size = UDim2.fromOffset(302,58), Parent = gui,
	}, { Style.corner(14), Style.outline(3) })
	Art.fill(card, "553020")
	local pick = Art.icon(card,"Pickaxe",UDim2.fromOffset(28,29),43)
	local hammer = Art.icon(card,"HammerAndNails",UDim2.fromOffset(28,29),43)
	local stone = Art.icon(card,"Stone",UDim2.fromOffset(28,29),43)
	-- On a touch screen you hold the card itself.
	local button = Style.create("TextButton", {
		Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Active = true, Parent = card,
	})
	button.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			press()
		end
	end)
	button.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			release()
		end
	end)
	local text = Style.text({
		Text = "", TextScaled = true, TextColor3 = Style.Colors.Cream,
		Position = UDim2.fromOffset(55,4), Size = UDim2.fromOffset(235,33), Parent = card,
	})
	Style.create("UITextSizeConstraint", {MaxTextSize = 18, Parent = text})
	local back = Style.create("Frame", {
		Position = UDim2.fromOffset(56,39), Size = UDim2.fromOffset(232,9),
		BackgroundColor3 = Style.Colors.Outline, Parent = card,
	}, { Style.corner(5), Style.outline(2) })
	local fill = Style.create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Style.Colors.Gold, Parent = back }, { Style.corner(5) })

	return function()
		local current = target
		if not current or not current.patch.Parent then
			frame.Parent, gui.Enabled = nil, false
			return
		end
		local corner = PlotGrid.corner(current.plot:FindFirstChild("Ground") :: BasePart)
		-- Round the squares that need work, following the shape of the road.
		local which = current.plot.Name .. current.patch.Name .. current.patch:GetAttribute("Cells")
		if which ~= traced then
			traced = which
			frame:ClearAllChildren()
			local squares, middle = {}, Vector3.zero
			for _, i in current.waiting do
				local x = current.x * RoadGrid.PATCH + (i - 1) % RoadGrid.PATCH
				local z = current.z * RoadGrid.PATCH + (i - 1) // RoadGrid.PATCH
				table.insert(squares, { x, z })
				middle += Vector3.new(x + 0.5, 0, z + 0.5) * RoadGrid.CELL / #current.waiting
			end
			frame.CFrame = corner * CFrame.new(middle)
			local wide, deep = PlotGrid.cellCount(current.plot:FindFirstChild("Ground") :: BasePart)
			wide, deep = wide * RoadGrid.PER_BUILDING_CELL, deep * RoadGrid.PER_BUILDING_CELL
			local road = RoadGrid.reader(current.plot)
			RoadLook.outline(frame, corner, squares, function(x, z): any
				-- Past the plot's edge counts as road, like in RoadLook.draw.
				return if x < 0 or z < 0 or x >= wide or z >= deep then true else road(x, z)
			end)
		end
		frame.Parent = workspace
		gui.Enabled = true
		local ready = RoadCatalog.fits(current.step, held())
		pick.Visible = current.step.tool == "Pickaxe"
		hammer.Visible = current.step.tool == "Build"
		stone.Visible = not current.step.tool
		local touch = Input.PreferredInput == Enum.PreferredInput.Touch
		button.Visible = touch and current.step.hold ~= nil
		local prompt = if current.step.hold then (if touch then "Hold here to " else "Hold [E] to ") elseif touch then "Tap to " else "Click to "
		text.Text = if not ready then current.step.need elseif not current.reachable then "Move closer" else prompt .. current.step.verb
		local color = if ready and current.reachable then Color3.fromRGB(255, 244, 214) else Color3.fromRGB(255, 170, 110)
		for _, bit in frame:GetChildren() do
			(bit :: BasePart).Color = color
		end
		local share
		if current.step.tool then
			share = (current.patch:GetAttribute("Hits") or 0) / RoadGrid.hits(current.step, current.squares)
		else
			local _, empty = string.gsub(current.patch:GetAttribute("Cells"), "%.", "")
			share = 1 - current.squares / (RoadGrid.PATCH * RoadGrid.PATCH - empty)
		end
		fill.Visible = share > 0
		fill.Size = UDim2.fromScale(share, 1)
	end
end

-- Steps you hold E for, one block at a time.
local gentle = {}
function gentle.lay(at: Vector3)
	EffectKit.play(SOUNDS.lay, at, EffectKit.random(0.85, 1.15))
	EffectKit.bits(at, STONES, 4, Vector3.new(0.35, 0.25, 0.35), 5, 8, 0.6)
end
function gentle.pour(at: Vector3)
	EffectKit.play(SOUNDS.pour, at, EffectKit.random(0.9, 1.1))
	EffectKit.bits(at + Vector3.yAxis * 1.5, WET, 7, Vector3.new(0.4, 0.4, 0.4), 4, 3, 0.5)
end
function gentle.smooth(at: Vector3)
	EffectKit.play(SOUNDS.smooth, at, EffectKit.random(0.85, 1.15))
end
function gentle.dry(at: Vector3)
	for _ = 1, 4 do
		EffectKit.emit(at + Vector3.new(EffectKit.random(-6, 6), 0.4, EffectKit.random(-6, 6)), EffectKit.sparkle(Color3.fromRGB(255, 226, 120)), 5)
	end
end

local function effect(who: Player?, middle: Vector3, kind: string, finished: boolean)
	if not EffectKit.closeEnough(middle) then
		return
	end
	if gentle[kind] then
		gentle[kind](middle + Vector3.yAxis * 0.2)
		if finished then
			EffectKit.play(SOUNDS.done, middle)
		end
		return
	end
	local dig = kind == "dig"
	-- In front of whoever's swinging, not in the middle of the patch.
	local root = who and who.Character and who.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local at = middle
	if root then
		local ahead = root.Position + root.CFrame.LookVector * 4
		at = Vector3.new(ahead.X, middle.Y + 0.2, ahead.Z)
	end
	EffectKit.play(SOUNDS[kind], at, EffectKit.random(0.9, 1.1))
	EffectKit.emit(at, EffectKit.dust(DUST, 0.8), if dig then 5 else 8)
	if dig then
		EffectKit.bits(at, SOIL, 7, Vector3.new(0.4, 0.35, 0.4), 8, 14, 1, nil, Enum.Material.Ground)
	end
	if finished then
		EffectKit.play(SOUNDS.done, middle)
		for _ = 1, 6 do
			local spot = middle + Vector3.new(EffectKit.random(-7, 7), 0.3, EffectKit.random(-7, 7))
			EffectKit.emit(spot, EffectKit.dust(DUST, 1.6), 4)
		end
	end
	if who == player then
		EffectKit.shake(if finished then 0.7 else 0.35)
	end
end

-- The tape and signs of a finished stretch sink into the ground. The server removes them after.
local function clearAway(folder: Instance?)
	if not folder then
		return -- too far away to be loaded
	end
	local first = true
	for _, part in folder:GetDescendants() do
		if part:IsA("BasePart") then
			if first and EffectKit.closeEnough(part.Position) then
				first = false
				EffectKit.play(SOUNDS.pop, part.Position)
			end
			local info = TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.In, 0, false, EffectKit.random(0, 0.2))
			TweenService:Create(part, info, { CFrame = part.CFrame - Vector3.yAxis * 5 }):Play()
		end
	end
end

function RoadWork.start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	work = remotes:WaitForChild("WorkRoad") :: RemoteEvent
	work.OnClientEvent:Connect(function(message: string)
		release() -- or it would say it again and again
		HUD.toast(message)
	end)
	Input.InputBegan:Connect(function(input, processed)
		if not processed and (input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonX) then
			press()
		end
	end)
	Input.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonX then
			release()
		end
	end)
	Input.WindowFocusReleased:Connect(release)
	local fx = remotes:WaitForChild("RoadFX") :: RemoteEvent
	fx.OnClientEvent:Connect(effect)
	local cleared = remotes:WaitForChild("RoadSiteCleared") :: RemoteEvent
	cleared.OnClientEvent:Connect(clearAway)
	local refresh = makeHint()
	local sinceScan = 0
	RunService.Heartbeat:Connect(function(deltaTime)
		sinceScan += deltaTime
		if sinceScan >= SCAN_EVERY then
			sinceScan = 0
			scan()
			refresh()
		end
		keepGoing()
	end)
end

return RoadWork
