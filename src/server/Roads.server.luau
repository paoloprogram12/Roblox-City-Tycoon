-- Roads on players' plots. The client paints them (client/RoadMode) and swings at them
-- (client/RoadWork); this checks everything, keeps the squares and draws them.
-- The tape, cones and signs round a road in progress are RoadSite's.
-- How the squares are stored is in shared/RoadGrid, the kinds and steps in shared/RoadCatalog.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local PlotGrid = require(ReplicatedStorage.Shared.PlotGrid)
local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
local RoadGrid = require(ReplicatedStorage.Shared.RoadGrid)
local RoadLook = require(ReplicatedStorage.Shared.RoadLook)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local CityState = require(script.Parent.CityState)
local RoadSite = require(script.Parent.RoadSite)

local SWING_COOLDOWN = 0.35
local REACH = 9 -- studs from you to the nearest part of the patch
local PATCH, CELL = RoadGrid.PATCH, RoadGrid.CELL
local REDRAW_AT_ONCE = 40 -- patches, before taking a short break so the game never freezes

local remotes = ReplicatedStorage:WaitForChild("Remotes")
-- (plot, kind id, squares to add, squares to remove) -> ok, message. Squares are a buffer
-- of rows: where each starts (u32, z * plot width + x) and how many squares long it is (u16).
local paint = Instance.new("RemoteFunction")
paint.Name = "PaintRoad"
paint.Parent = remotes
-- Client to server: (plot, patchX, patchZ), one swing. While you hold E it also has the square you
-- look at (x, z on the plot). Back to the client: a message.
local work = Instance.new("RemoteEvent")
work.Name = "WorkRoad"
work.Parent = remotes
-- To everyone: (who, where, the step's fx, finished that step on the whole patch?)
local fx = Instance.new("RemoteEvent")
fx.Name = "RoadFX"
fx.Parent = remotes

local function roadsOf(plot: Instance): Folder
	local folder = plot:FindFirstChild("Roads")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Roads"
		folder.Parent = plot
	end
	return folder :: Folder
end

local function ownPlot(player: Player, plot: any): Model?
	if typeof(plot) == "Instance" and plot.Parent == workspace.Plots and plot:GetAttribute("OwnerUserId") == player.UserId then
		return plot :: Model
	end
	return nil
end

-- How many road squares a plot has along X and Z.
local function squareCount(plot: Model): (number, number)
	local wide, deep = PlotGrid.cellCount(plot:FindFirstChild("Ground") :: BasePart)
	return wide * RoadGrid.PER_BUILDING_CELL, deep * RoadGrid.PER_BUILDING_CELL
end

local function redraw(plot: Model, patchX: number, patchZ: number, road)
	local patch = roadsOf(plot):FindFirstChild(RoadGrid.name(patchX, patchZ))
	if not patch then
		return
	end
	if patch:GetAttribute("Cells") == RoadGrid.EMPTY then
		patch:Destroy()
		return
	end
	patch:ClearAllChildren()
	local ground = plot:FindFirstChild("Ground") :: BasePart
	local wide, deep = squareCount(plot)
	RoadLook.draw(patch, PlotGrid.corner(ground), wide, deep, patchX, patchZ, road)
end

-- Redraws the changed patches and the ones beside them, whose corners may be different now.
local function redrawAround(plot: Model, changed: { { number } })
	local done, count = {}, 0
	local road = RoadGrid.reader(plot)
	for _, at in changed do
		for dx = -1, 1 do
			for dz = -1, 1 do
				local name = RoadGrid.name(at[1] + dx, at[2] + dz)
				if not done[name] then
					done[name] = true
					if roadsOf(plot):FindFirstChild(name) then
						redraw(plot, at[1] + dx, at[2] + dz, road)
						count += 1
						if count % REDRAW_AT_ONCE == 0 then
							task.wait()
							if not plot:FindFirstChild("Ground") then
								return
							end
							road = RoadGrid.reader(plot) -- something may have changed during the break
						end
					end
				end
			end
		end
	end
end

local function setSquares(plot: Model, squares: any, wide: number, deep: number, changed, letterFor: (string?, number, number) -> string?)
	if typeof(squares) ~= "buffer" or buffer.len(squares) > wide * deep * 6 then
		return 0
	end
	local roads = roadsOf(plot)
	local patches: { [number]: any } = {} -- { folder, letters, edited }, or false if there's no such patch
	local count, left = 0, wide * deep -- nobody gets to send more squares than there are
	local function one(x: number, z: number)
		local patchX, patchZ, slot = RoadGrid.patchOf(x, z)
		local key = patchZ * 65536 + patchX
		local patch = patches[key]
		if patch == nil then
			local folder = roads:FindFirstChild(RoadGrid.name(patchX, patchZ))
			patch = if folder then { folder = folder, letters = string.split(folder:GetAttribute("Cells"), "") } else false
			patches[key] = patch
		end
		local old = if patch then patch.letters[slot] else "."
		local new = letterFor(if old == "." then nil else old, x, z)
		if not new or new == old then
			return
		end
		if not patch then
			local folder = Instance.new("Folder")
			folder.Name = RoadGrid.name(patchX, patchZ)
			folder:SetAttribute("Cells", RoadGrid.EMPTY)
			folder.Parent = roads
			patch = { folder = folder, letters = string.split(RoadGrid.EMPTY, "") }
			patches[key] = patch
		end
		if not patch.edited then
			patch.edited = true
			table.insert(changed, { patchX, patchZ })
		end
		patch.letters[slot] = new
		count += 1
	end
	for i = 0, buffer.len(squares) // 6 - 1 do
		local index, length = buffer.readu32(squares, i * 6), buffer.readu16(squares, i * 6 + 4)
		local x, z = index % wide, index // wide
		length = math.min(length, wide - x, left)
		if z >= deep then
			continue
		end
		left -= length
		for offset = 0, length - 1 do
			one(x + offset, z)
		end
	end
	for _, patch in patches do
		if patch and patch.edited then
			patch.folder:SetAttribute("Cells", table.concat(patch.letters))
			patch.folder:SetAttribute("Hits", nil)
		end
	end
	return count
end

paint.OnServerInvoke = function(player: Player, which: any, kindId: any, add: any, remove: any)
	local plot = ownPlot(player, which)
	local kind = typeof(kindId) == "string" and RoadCatalog.byId[kindId]
	if not plot or not kind or not kind.unlocked then
		return false, "Something went wrong"
	elseif plot:GetAttribute("Loading") then
		return false, "Your city is still loading"
	end
	local wide, deep = squareCount(plot)
	local taken = RoadGrid.buildings(plot)
	local changed = {}
	setSquares(plot, remove, wide, deep, changed, function()
		return "."
	end)
	local added = setSquares(plot, add, wide, deep, changed, function(old, x, z)
		-- Over another kind of road it's replaced.
		return if taken(x, z) or (old and RoadCatalog.read(old) == kind) then nil else RoadCatalog.letter(kind, 0)
	end)
	redrawAround(plot, changed)
	local character = player.Character
	RoadSite.update(plot, changed, (if character then character:GetPivot() else plot:GetPivot()).Position)
	return true, if added > 0 then "Road planned! " .. kind.steps[1].need else "Roads updated"
end

-- Puts saved roads back (see Cities): { name, cells, hits } per patch.
CityState.loadRoads = function(plot: Model, saved)
	local changed = {}
	for _, patch in saved do
		local x, z = string.match(patch.name, "^(%d+)_(%d+)$")
		if x and z then
			local folder = Instance.new("Folder")
			folder.Name = patch.name
			-- Whatever was still drying is dry by now.
			folder:SetAttribute("Cells", (string.gsub(patch.cells, "%a", function(letter)
				local step = RoadCatalog.nextStep(letter)
				if step and step.dry then
					local kind, stage = RoadCatalog.read(letter)
					return RoadCatalog.letter(kind, stage + 1)
				end
				return nil
			end)))
			folder:SetAttribute("Hits", patch.hits)
			folder.Parent = roadsOf(plot)
			table.insert(changed, { tonumber(x) :: number, tonumber(z) :: number })
		end
	end
	redrawAround(plot, changed)
	RoadSite.updateAll(plot, plot:GetPivot().Position)
end

------------------------------------------------------------------------------------------
-- Building it, one patch at a time
------------------------------------------------------------------------------------------

-- Trees, rocks and ore have to go before you can work on the ground under them.
local function overgrown(plot: Model, corner: CFrame, patchX: number, patchZ: number, squares: { number }): boolean
	local resources = plot:FindFirstChild("Resources")
	if not resources then
		return false
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { resources }
	local waiting = {}
	for _, i in squares do
		waiting[i] = true
	end
	for _, piece in RoadGrid.rectangles(function(dx, dz)
		return waiting[dz * PATCH + dx + 1]
	end) do
		local x, z = patchX * PATCH + piece.x + piece.wide / 2, patchZ * PATCH + piece.z + piece.deep / 2
		local middle = corner * CFrame.new(x * CELL, 1, z * CELL)
		for _, hit in workspace:GetPartBoundsInBox(middle, Vector3.new(piece.wide * CELL, 1.6, piece.deep * CELL), params) do
			if hit.CanCollide then
				return true
			end
		end
	end
	return false
end

-- These squares of a patch are one step further.
local function advance(plot: Model, patch: Instance, patchX: number, patchZ: number, squares: { number })
	local letters = string.split(patch:GetAttribute("Cells") :: string, "")
	for _, i in squares do
		local kind, stage = RoadCatalog.read(letters[i])
		letters[i] = RoadCatalog.letter(kind, stage + 1)
	end
	patch:SetAttribute("Hits", nil)
	patch:SetAttribute("Cells", table.concat(letters))
	redraw(plot, patchX, patchZ, RoadGrid.reader(plot))
end

-- Squares that only have to dry do that by themselves.
local function dry(plot: Model, patch: Instance, patchX: number, patchZ: number, squares: { number }, step)
	task.wait(step.dry)
	local cells = patch:GetAttribute("Cells")
	if not patch.Parent or patch.Parent.Parent ~= plot or not plot:FindFirstChild("Ground") then
		return -- it was cleared
	end
	local ready = {}
	for _, i in squares do
		local letter = string.sub(cells, i, i)
		if letter ~= "." and RoadCatalog.nextStep(letter) == step then
			table.insert(ready, i)
		end
	end
	if #ready == 0 then
		return
	end
	advance(plot, patch, patchX, patchZ, ready)
	if not RoadGrid.work(patch:GetAttribute("Cells"), RoadCatalog) then
		local size = PATCH * CELL
		local corner = PlotGrid.corner(plot:FindFirstChild("Ground") :: BasePart)
		fx:FireAllClients(nil, corner:PointToWorldSpace(Vector3.new((patchX + 0.5) * size, 0, (patchZ + 0.5) * size)), step.fx, true)
		RoadSite.update(plot, { { patchX, patchZ } })
	end
end

local lastSwing: { [Player]: number } = {}
local opened: { [Player]: number } = {} -- how much is left of the last Stone someone used
work.OnServerEvent:Connect(function(player: Player, which: any, patchX: any, patchZ: any, atX: any, atZ: any)
	local plot = ownPlot(player, which)
	if not plot or typeof(patchX) ~= "number" or typeof(patchZ) ~= "number" then
		return
	end
	local patch = roadsOf(plot):FindFirstChild(RoadGrid.name(patchX, patchZ))
	local cells = patch and patch:GetAttribute("Cells")
	local step, squares = RoadGrid.work(cells, RoadCatalog)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local tool = character and character:FindFirstChildOfClass("Tool")
	local entry = tool and ToolCatalog.byId[tool:GetAttribute("ToolId")]
	if not patch or not step or not squares or not root or not RoadCatalog.fits(step, entry) then
		return
	end
	local now = os.clock()
	if now < (lastSwing[player] or 0) then
		return
	end
	lastSwing[player] = now + (if step.hold then step.hold * 0.8 else ToolCatalog.cooldown(entry, SWING_COOLDOWN))

	local corner = PlotGrid.corner(plot:FindFirstChild("Ground") :: BasePart)
	local size = PATCH * CELL
	local at = corner:PointToObjectSpace(root.Position)
	local nearest = Vector3.new(math.clamp(at.X, patchX * size, (patchX + 1) * size), at.Y, math.clamp(at.Z, patchZ * size, (patchZ + 1) * size))
	if (nearest - at).Magnitude > REACH or math.abs(at.Y) > 12 then
		work:FireClient(player, "Move closer")
		return
	end
	if overgrown(plot, corner, patchX, patchZ, squares) then
		work:FireClient(player, "Clear the trees and rocks here first")
		return
	end

	if step.hold then
		if typeof(atX) ~= "number" or typeof(atZ) ~= "number" or atX ~= atX or atZ ~= atZ then
			return
		end
		local block = RoadGrid.block(squares, atX - patchX * PATCH, atZ - patchZ * PATCH)
		if step.squares then
			local use, left = #block / step.squares, opened[player] or 0
			if left < use then
				local materials = player:FindFirstChild("Materials")
				local stone = materials and materials:FindFirstChild("Stone") :: IntValue?
				if not stone or stone.Value < 1 then
					work:FireClient(player, "You're out of Stone. Mine some rocks")
					return
				end
				stone.Value -= 1
				left += 1
			end
			opened[player] = left - use
		end
		advance(plot, patch, patchX, patchZ, block)
		local middle = Vector3.zero
		for _, i in block do
			middle += Vector3.new(patchX * PATCH + (i - 1) % PATCH + 0.5, 0, patchZ * PATCH + (i - 1) // PATCH + 0.5) * CELL / #block
		end
		local all = #block == #squares
		fx:FireAllClients(player, corner:PointToWorldSpace(middle), step.fx, all)
		if all then
			task.spawn(RoadSite.update, plot, { { patchX, patchZ } })
		end
		local after = RoadCatalog.nextStep(string.sub(patch:GetAttribute("Cells") :: string, block[1], block[1]))
		if after and after.dry then
			task.spawn(dry, plot, patch, patchX, patchZ, block, after)
		end
		return
	end

	local need = RoadGrid.hits(step, #squares)
	local hits = (patch:GetAttribute("Hits") or 0) + entry.power * entry.count
	local finished = hits >= need
	local middle = corner:PointToWorldSpace(Vector3.new((patchX + 0.5) * size, 0, (patchZ + 0.5) * size))
	if finished then
		advance(plot, patch, patchX, patchZ, squares)
		task.spawn(RoadSite.update, plot, { { patchX, patchZ } })
	else
		patch:SetAttribute("Hits", hits)
	end
	fx:FireAllClients(player, middle, step.fx, finished)
end)

Players.PlayerRemoving:Connect(function(player)
	lastSwing[player], opened[player] = nil, nil
end)

-- A new building may stand right where there's tape round a road.
local function watchBuildings(plot: Instance)
	plot:WaitForChild("Buildings").ChildAdded:Connect(function(model)
		RoadSite.updateAll(plot :: Model, (model :: Model):GetPivot().Position)
	end)
end
local plots = workspace:WaitForChild("Plots")
plots.ChildAdded:Connect(watchBuildings)
for _, plot in plots:GetChildren() do
	task.spawn(watchBuildings, plot)
end
