-- The construction site round a road you're building, like the one round a new shack: caution tape
-- along the grass, cones where the road meets the street, and a work spot beside it with a sign, a
-- table and a pile of the dirt you dug out. The tape comes down patch by patch as you finish.
--
-- Everything is in plot.Roads.Site, so it goes when the roads are cleared:
--   <patchX>_<patchZ>   the tape and cones of one patch
--   Station             a work spot. Its Patches attribute says which patches it's there for.
-- It's only scenery: it never decides what you can build.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlotGrid = require(ReplicatedStorage.Shared.PlotGrid)
local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
local RoadGrid = require(ReplicatedStorage.Shared.RoadGrid)
local SiteKit = require(script.Parent.SiteKit)

local CELL, PATCH = RoadGrid.CELL, RoadGrid.PATCH
local OUT = 1.2 -- how far the tape stands from the road
local LONE_POST = 8 -- squares: no post between two patches if there's a corner closer than this
local STATION = Vector3.new(10.6, 5, 3) -- the room a work spot needs: along the road, up, away from it
local SMALL_STATION = Vector3.new(3, 5, 2) -- just the sign, for when that doesn't fit anywhere
local TRIES = 90 -- how many places to try for a work spot
local FULL_PILE = 500 -- dug squares that make the pile as big as it gets
local CLEAR_TIME = 0.8 -- how long the client gets to make things drop away
local AT_ONCE = 60 -- patches, before taking a short break so the game never freezes

local ORANGE, WHITE, BLACK = Color3.fromRGB(240, 108, 38), Color3.fromRGB(245, 240, 230), Color3.fromRGB(46, 36, 32)
local WOOD = Color3.fromRGB(150, 98, 56)
local SOIL = { Color3.fromRGB(118, 82, 54), Color3.fromRGB(104, 72, 48), Color3.fromRGB(132, 94, 62) }
local SIDES = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local RoadSite = {}

-- To everyone: (folder), this part of a site is done and about to disappear.
local cleared = Instance.new("RemoteEvent")
cleared.Name = "RoadSiteCleared"
cleared.Parent = ReplicatedStorage:WaitForChild("Remotes")

------------------------------------------------------------------------------------------
-- Props
------------------------------------------------------------------------------------------

local function shape(parent: Instance, size: Vector3, cframe: CFrame, color: Color3, kind: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
	part.Shape = kind or Enum.PartType.Block
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part.Size, part.CFrame, part.Color = size, cframe, color
	part.Parent = parent
	return part
end

local function cone(parent: Instance, at: CFrame)
	shape(parent, Vector3.new(1.3, 0.16, 1.3), at * CFrame.new(0, 0.08, 0), BLACK)
	local bottom = 0.16
	for i, across in { 0.94, 0.78, 0.62, 0.46, 0.3 } do
		local height = 0.36
		-- Cylinders lie on their side in Roblox.
		shape(parent, Vector3.new(height, across, across), at * CFrame.new(0, bottom + height / 2, 0) * CFrame.Angles(0, 0, math.pi / 2), if i % 2 == 0 then WHITE else ORANGE, Enum.PartType.Cylinder)
		bottom += height
	end
end

local function sign(parent: Instance, at: CFrame)
	for _, side in { -1, 1 } do
		shape(parent, Vector3.new(0.24, 2.7, 0.24), at * CFrame.new(side * 0.75, 1.3, 0.25) * CFrame.Angles(math.rad(-7), 0, 0), WOOD)
	end
	shape(parent, Vector3.new(1.9, 0.24, 0.24), at * CFrame.new(0, 0.7, 0.3), WOOD)
	local middle = at * CFrame.new(0, 2.9, 0)
	shape(parent, Vector3.new(2.3, 2.3, 0.14), middle * CFrame.Angles(0, 0, math.pi / 4), BLACK)
	shape(parent, Vector3.new(2.06, 2.06, 0.2), middle * CFrame.Angles(0, 0, math.pi / 4), ORANGE)
	-- The words are on their own see-through plate, because the board stands on its point.
	local plate = shape(parent, Vector3.new(2.4, 1.3, 0.24), middle, ORANGE)
	plate.Transparency = 1
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face, gui.SizingMode, gui.PixelsPerStud = face, Enum.SurfaceGuiSizingMode.PixelsPerStud, 60
		gui.Parent = plate
		local text = Instance.new("TextLabel")
		text.BackgroundTransparency, text.Size = 1, UDim2.fromScale(1, 1)
		text.Font, text.TextSize, text.TextColor3 = Enum.Font.FredokaOne, 31, BLACK
		text.Text = "ROAD\nWORK"
		text.Parent = gui
	end
end

-- `full` is from 0 to 1.
local function pile(parent: Instance, at: CFrame, full: number)
	local size = 0.6 + 0.7 * math.sqrt(full)
	for i, lump in {
		{ 0, 0, 3, 1.9, 2.6 }, { -0.95, 0.35, 1.7, 1.15, 1.6 }, { 0.95, -0.3, 1.8, 1.2, 1.7 }, { 0.2, 0.85, 1.5, 0.9, 1.3 },
	} do
		local part = shape(parent, Vector3.new(lump[3], lump[4], lump[5]) * size, at * CFrame.new(lump[1] * size, 0.1, lump[2] * size), SOIL[(i - 1) % #SOIL + 1])
		part.Material = Enum.Material.Ground
		local round = Instance.new("SpecialMesh")
		round.MeshType = Enum.MeshType.Sphere
		round.Parent = part
	end
end

------------------------------------------------------------------------------------------
-- Looking at the roads
------------------------------------------------------------------------------------------

-- What's needed to work out a plot's site. Make a new one after the roads change.
local function survey(plot: Model)
	local ground = plot:FindFirstChild("Ground") :: BasePart
	local wide, deep = PlotGrid.cellCount(ground)
	wide, deep = wide * RoadGrid.PER_BUILDING_CELL, deep * RoadGrid.PER_BUILDING_CELL
	local road = RoadGrid.reader(plot)
	local function inside(x: number, z: number): boolean
		return x >= 0 and z >= 0 and x < wide and z < deep
	end
	return {
		plot = plot, corner = PlotGrid.corner(ground), road = road, inside = inside, taken = RoadGrid.buildings(plot),
		-- Is there road here that still needs work?
		open = function(x: number, z: number): boolean
			local letter = inside(x, z) and road(x, z)
			return if letter then RoadCatalog.nextStep(letter) ~= nil else false
		end,
	}
end

-- What's beside a square of the site: "street", "grass" with room for tape, or nil.
local function beside(view, x: number, z: number, sx: number, sz: number): string?
	if not view.inside(x + sx, z + sz) then
		return "street"
	end
	for i = 1, 2 do
		local atX, atZ = x + sx * i, z + sz * i
		if not view.inside(atX, atZ) or view.road(atX, atZ) or view.taken(atX, atZ) then
			return nil
		end
	end
	return "grass"
end

-- Calls found(what, x, z, sx, sz, length) for every straight stretch along a patch's site: it starts
-- at the square (x, z), runs along the axis that isn't its side's, and has `what` on side (sx, sz).
local function stretches(view, patchX: number, patchZ: number, found)
	for _, side in SIDES do
		local sx, sz = side[1], side[2]
		local alongX, alongZ = math.abs(sz), math.abs(sx)
		for row = 0, PATCH - 1 do
			local startX, startZ = patchX * PATCH + alongZ * row, patchZ * PATCH + alongX * row
			local from, what = 0, nil :: string?
			for i = 0, PATCH do
				local x, z = startX + alongX * i, startZ + alongZ * i
				local here = if i < PATCH and view.open(x, z) then beside(view, x, z, sx, sz) else nil
				if here ~= what then
					if what then
						found(what, startX + alongX * from, startZ + alongZ * from, sx, sz, i - from)
					end
					from, what = i, here
				end
			end
		end
	end
end

------------------------------------------------------------------------------------------
-- Tape and cones
------------------------------------------------------------------------------------------

local function fence(view, patchX: number, patchZ: number, site: Instance)
	local posts: { Vector3 }, tapes, cones = {}, {}, {}
	local function post(at: Vector3)
		for _, other in posts do
			if (other - at).Magnitude < 2.5 then
				return
			end
		end
		table.insert(posts, at)
	end
	stretches(view, patchX, patchZ, function(what, x, z, sx, sz, length)
		local along = Vector3.new(math.abs(sz), 0, math.abs(sx))
		local side = Vector3.new(sx, 0, sz)
		-- The road's edge here, from the first square's corner.
		local edge = Vector3.new(if sx > 0 then x + 1 else x, 0, if sz > 0 then z + 1 else z) * CELL
		if what == "street" then
			-- A row of cones across, just inside the plot.
			local room = length * CELL - 1.6
			local count = math.max(1, math.round(room / 4))
			for i = 0, count do
				table.insert(cones, edge - side * 1 + along * (if room < 2 then length * CELL / 2 else 0.8 + room * i / count))
				if room < 2 then
					break
				end
			end
			return
		end
		-- How each end meets what's next to it: how much longer the tape gets, and is there a post?
		local function ending(lastX: number, lastZ: number, way: number): (number, boolean)
			local nextX, nextZ = lastX + along.X * way, lastZ + along.Z * way
			if not view.inside(nextX, nextZ) then
				return -0.6, true -- the plot's edge
			elseif not view.road(nextX, nextZ) then
				return OUT, true -- round an outside corner
			elseif view.inside(nextX + sx, nextZ + sz) and view.road(nextX + sx, nextZ + sz) then
				-- An inside corner. Both pieces of tape end at the same post.
				return -OUT, true
			end
			-- Straight on: does the tape go on in the next patch?
			local function runs(fromX: number, fromZ: number, direction: number): number
				local count = 0
				while count < LONE_POST and view.open(fromX, fromZ) and beside(view, fromX, fromZ, sx, sz) == "grass" do
					count += 1
					fromX += along.X * direction
					fromZ += along.Z * direction
				end
				return count
			end
			local onward = runs(nextX, nextZ, way)
			if onward == 0 then
				return 0, true
			end
			return 0, onward == LONE_POST and runs(lastX, lastZ, -way) == LONE_POST
		end
		local more0, post0 = ending(x, z, -1)
		local more1, post1 = ending(x + along.X * (length - 1), z + along.Z * (length - 1), 1)
		local from = edge + side * OUT - along * more0
		local to = edge + side * OUT + along * (length * CELL + more1)
		if (to - from):Dot(along) < 1.5 then
			return
		end
		-- The tape stops at the side of a post.
		table.insert(tapes, { from + along * (if post0 then 0.27 else 0), to - along * (if post1 then 0.27 else 0) })
		if post0 then
			post(from)
		end
		if post1 then
			post(to)
		end
	end)

	-- Only rebuild it if something's different, so it doesn't flicker.
	local parts = {}
	for _, at in posts do
		table.insert(parts, "p" .. tostring(at))
	end
	for _, piece in tapes do
		table.insert(parts, "t" .. tostring(piece[1]) .. tostring(piece[2]))
	end
	for _, at in cones do
		table.insert(parts, "c" .. tostring(at))
	end
	local plan = table.concat(parts, "|")
	local name = RoadGrid.name(patchX, patchZ)
	local old = site:FindFirstChild(name)
	if (old and old:GetAttribute("Plan") or "") == plan then
		return
	end
	if plan == "" then
		RoadSite.clear(old)
		return
	elseif old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder:SetAttribute("Plan", plan)
	for _, at in posts do
		SiteKit.prop(folder, "Post", view.corner * CFrame.new(at))
	end
	for _, piece in tapes do
		local from, to = piece[1], piece[2]
		-- Tape runs along X.
		local turn = if math.abs(to.X - from.X) > 0.01 then CFrame.identity else CFrame.Angles(0, math.pi / 2, 0)
		SiteKit.tape(folder, view.corner * CFrame.new((from + to) / 2) * turn, (to - from).Magnitude)
	end
	for _, at in cones do
		cone(folder, view.corner * CFrame.new(at))
	end
	folder.Parent = site
end

------------------------------------------------------------------------------------------
-- The work spot
------------------------------------------------------------------------------------------

-- Is there room at `frame` (on the ground, facing the road)?
local function hasRoom(view, frame: CFrame, size: Vector3): boolean
	for x = -size.X / 2, size.X / 2, size.X / 6 do
		for z = -size.Z / 2, size.Z / 2, size.Z / 2 do
			local at = view.corner:PointToObjectSpace(frame * Vector3.new(x, 0, z))
			local squareX, squareZ = at.X // CELL, at.Z // CELL
			if not view.inside(squareX, squareZ) or view.road(squareX, squareZ) or view.taken(squareX, squareZ) then
				return false
			end
		end
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local things = {}
	for _, name in { "Resources", "Curbside" } do
		table.insert(things, view.plot:FindFirstChild(name))
	end
	params.FilterDescendantsInstances = things
	for _, hit in workspace:GetPartBoundsInBox(frame * CFrame.new(0, size.Y / 2, 0), size, params) do
		if hit.CanCollide then
			return false -- leaves overhead are fine
		end
	end
	return true
end

-- The free place beside these patches that's closest to `near`. Returns the size that fits, too.
local function findSpot(view, patches: { Vector2 }, near: Vector3): (CFrame?, Vector3?)
	local spots = {}
	for _, patch in patches do
		stretches(view, patch.X, patch.Y, function(what, x, z, sx, sz, length)
			if what ~= "grass" then
				return
			end
			local along, side = Vector3.new(math.abs(sz), 0, math.abs(sx)), Vector3.new(sx, 0, sz)
			local edge = Vector3.new(if sx > 0 then x + 1 else x, 0, if sz > 0 then z + 1 else z) * CELL
			for i = math.min(2, length / 2), length, 4 do
				table.insert(spots, { edge = edge + along * i * CELL, side = side })
			end
		end)
	end
	local here = view.corner:PointToObjectSpace(near) * Vector3.new(1, 0, 1)
	table.sort(spots, function(a, b)
		return (a.edge - here).Magnitude < (b.edge - here).Magnitude
	end)
	for _, size in { STATION, SMALL_STATION } do
		for i = 1, math.min(#spots, TRIES) do
			local spot = spots[i]
			local at = spot.edge + spot.side * (OUT + 0.7 + size.Z / 2)
			local frame = view.corner * CFrame.lookAt(at, at - spot.side)
			if hasRoom(view, frame, size) then
				return frame, size
			end
		end
	end
	return nil, nil
end

local function buildStation(site: Instance, frame: CFrame, small: boolean): Folder
	local station = Instance.new("Folder")
	station.Name = "Station"
	station:SetAttribute("Frame", frame)
	station:SetAttribute("Small", small)
	sign(station, frame * CFrame.new(if small then 0 else -4, 0, 0))
	if not small then
		local bench = frame * CFrame.new(-0.7, 0, 0)
		SiteKit.prop(station, "Worktable", bench)
		SiteKit.prop(station, "HardHat", bench * CFrame.new(0.9, 2.61, 0))
	end
	station.Parent = site
	return station
end

-- Patches with work left, in groups that hang together: one group is one road being built.
local function jobs(view, roads: Instance): { { Vector2 } }
	local waiting: { [string]: Vector2 } = {}
	for _, folder in roads:GetChildren() do
		local cells = folder:GetAttribute("Cells")
		if cells and RoadGrid.work(cells, RoadCatalog) then
			local x, z = string.match(folder.Name, "(%d+)_(%d+)")
			waiting[folder.Name] = Vector2.new(tonumber(x) :: number, tonumber(z) :: number)
		end
	end
	local found = {}
	while true do
		local _, first = next(waiting)
		if not first then
			return found
		end
		local job, i = { first }, 1
		waiting[RoadGrid.name(first.X, first.Y)] = nil
		while job[i] do
			local patch = job[i]
			i += 1
			for _, side in SIDES do
				local name = RoadGrid.name(patch.X + side[1], patch.Y + side[2])
				local other = waiting[name]
				if not other then
					continue
				end
				-- Do they touch anywhere along the line between them?
				for step = 0, PATCH - 1 do
					local x = patch.X * PATCH + (if side[1] ~= 0 then (if side[1] > 0 then PATCH - 1 else 0) else step)
					local z = patch.Y * PATCH + (if side[2] ~= 0 then (if side[2] > 0 then PATCH - 1 else 0) else step)
					if view.open(x, z) and view.open(x + side[1], z + side[2]) then
						waiting[name] = nil
						table.insert(job, other)
						break
					end
				end
			end
		end
		table.insert(found, job)
	end
end

-- Takes down the spots that are done with, and updates the dirt piles of the others.
local function checkStations(view, roads: Instance, site: Instance)
	for _, station in site:GetChildren() do
		if station.Name ~= "Station" then
			continue
		end
		local left, dug = false, 0
		for name in string.gmatch(station:GetAttribute("Patches") or "", "%d+_%d+") do
			local patch = roads:FindFirstChild(name)
			local cells = patch and patch:GetAttribute("Cells") or ""
			for i = 1, #cells do
				local letter = string.sub(cells, i, i)
				if letter ~= "." and RoadCatalog.nextStep(letter) then
					left = true
					local _, stage = RoadCatalog.read(letter)
					if stage > 0 then
						dug += 1
					end
				end
			end
		end
		if not left then
			RoadSite.clear(station)
			continue
		end
		local frame = station:GetAttribute("Frame")
		local full = math.min(1, dug / FULL_PILE)
		if not station:GetAttribute("Small") and station:GetAttribute("Pile") ~= full then
			station:SetAttribute("Pile", full)
			local old = station:FindFirstChild("Pile")
			if old then
				old:Destroy()
			end
			if dug > 0 then
				local heap = Instance.new("Folder")
				heap.Name = "Pile"
				pile(heap, frame * CFrame.new(3.5, 0, 0), full)
				heap.Parent = station
			end
		end
	end
end

-- After painting: every road in progress gets a work spot, unless it has a good one.
local function placeStations(view, roads: Instance, site: Instance, near: Vector3)
	for _, job in jobs(view, roads) do
		local names, has = {}, {}
		for _, patch in job do
			local name = RoadGrid.name(patch.X, patch.Y)
			table.insert(names, name)
			has[name] = true
		end
		local mine = nil
		for _, station in site:GetChildren() do
			if station.Name ~= "Station" then
				continue
			end
			local matches = false
			for name in string.gmatch(station:GetAttribute("Patches") or "", "%d+_%d+") do
				matches = matches or has[name] == true
			end
			if matches then
				-- One is enough, and it can't stay if there's something in its place now.
				if mine or not hasRoom(view, station:GetAttribute("Frame"), if station:GetAttribute("Small") then SMALL_STATION else STATION) then
					station:Destroy()
				else
					mine = station
				end
			end
		end
		if not mine then
			local frame, size = findSpot(view, job, near)
			if frame then
				mine = buildStation(site, frame, size == SMALL_STATION)
			end
		end
		if mine then
			mine:SetAttribute("Patches", table.concat(names, " "))
		end
	end
end

------------------------------------------------------------------------------------------

-- Lets players see it drop away, then removes it.
function RoadSite.clear(folder: Instance?)
	if not folder then
		return
	end
	folder.Name = "Cleared"
	cleared:FireAllClients(folder)
	task.delay(CLEAR_TIME, folder.Destroy, folder)
end

-- Call after the roads in these patches changed ({ patchX, patchZ } each). `near` is where the
-- player is, if they just painted: only then do new work spots appear.
function RoadSite.update(plot: Model, changed: { { number } }, near: Vector3?)
	local roads = plot:FindFirstChild("Roads")
	if not roads or not plot:FindFirstChild("Ground") then
		return
	end
	local site = roads:FindFirstChild("Site")
	if not site then
		site = Instance.new("Folder")
		site.Name = "Site"
		site.Parent = roads
	end
	local view = survey(plot)
	local done, count = {}, 0
	-- The patches next to them too: their tape may have to go on, or stop.
	for _, at in changed do
		for x = at[1] - 1, at[1] + 1 do
			for z = at[2] - 1, at[2] + 1 do
				local name = RoadGrid.name(x, z)
				if done[name] or not (roads:FindFirstChild(name) or site:FindFirstChild(name)) then
					continue
				end
				done[name] = true
				fence(view, x, z, site)
				count += 1
				if count % AT_ONCE == 0 then
					task.wait()
					if not plot:FindFirstChild("Ground") or site.Parent ~= roads then
						return -- cleared in the meantime
					end
					view = survey(plot)
				end
			end
		end
	end
	if near then
		placeStations(view, roads, site, near)
	end
	checkStations(view, roads, site)
end

-- A new building may stand where there was tape or a work spot.
function RoadSite.updateAll(plot: Model, near: Vector3)
	local roads = plot:FindFirstChild("Roads")
	local all = {}
	for _, folder in if roads then roads:GetChildren() else {} do
		if RoadGrid.work(folder:GetAttribute("Cells"), RoadCatalog) then
			local x, z = string.match(folder.Name, "(%d+)_(%d+)")
			table.insert(all, { tonumber(x) :: number, tonumber(z) :: number })
		end
	end
	if #all > 0 then
		RoadSite.update(plot, all, near)
	end
end

return RoadSite
