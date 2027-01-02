-- Building a real house by hand, one step after the other (see HouseCatalog for the steps).
--
-- It works on the pieces the building's template already has. They stay where they belong, hidden,
-- and come out step by step. A piece's Kind says which step it's for:
--   Slab                       Pour, Smooth
--   Stud                       Walls (WallRaise nails them together and stands them up)
--   Board, Corner              Boards. The ones above the walls go up with the roof frames
--   Truss                      Trusses
--   RoofDeck, Shingle, RoofTrim   Shingles
--   Window, Glass, Door, DoorFrame   Fit
--   Drywall                    Drywall
--   FloorPlank                 Floor
--   Porch...                   PorchPour, PorchFrame, PorchRoof, if the house has a porch
--
-- While it's being built there's a Model tagged "HouseSite" inside the building:
--   Step        attribute: which step of its plan (HouseCatalog.plan) it's on
--   Porch       attribute: true if it has one
--   Done, Goal  attributes: how far this step is
--   OwnerUserId attribute: who may build here (nil = everyone)
--   Supply      the prop you take things from
--   Work        what's left to do in this step: "Area" parts to place and fit things on, or "Tile"
--               parts to sweep over
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local HouseCatalog = require(ReplicatedStorage.Shared.HouseCatalog)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local Carry = require(script.Parent.Carry)
local WallRaise = require(script.Parent.WallRaise)
local WallShape = require(ReplicatedStorage.Shared.WallShape)

local TALL = WallShape.HEIGHT
local SLAB = 0.6 -- how thick the concrete floor is
local WALL = 1.1 -- from the edge of the floor to the inside of the wall frames
local DRY_TIME = 6
local AUTO_FINISH = 0.85 -- a side finishes itself from here, so nobody hunts for the last bit
local SWING_COOLDOWN = 0.4
local SHORT = 2.4 -- wall boards shorter than this come along with the board they're nailed to

local C = {
	pine = Color3.fromRGB(214, 180, 128),
	wet = Color3.fromRGB(104, 104, 108),
	gravel = Color3.fromRGB(128, 112, 94),
	metal = Color3.fromRGB(150, 155, 165),
	orange = Color3.fromRGB(230, 126, 50),
	ghost = Color3.fromRGB(80, 170, 230),
}

local Blast = require(script.Parent.Blast)
local HouseBuild = {}

local remotes = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
remotes.Name = "Remotes"
remotes.Parent = ReplicatedStorage
local work = Instance.new("RemoteEvent")
work.Name = "HouseWork" -- to the server: an action, the site, and what it's about. Back: a message
work.Parent = remotes
local fx = Instance.new("RemoteEvent")
fx.Name = "HouseFX"
fx.Parent = remotes

local sites: { [Model]: any } = {} -- by the HouseSite model
local byHouse: { [Model]: any } = {} -- by the building
local holding, body, take, drop, use = Carry.holding, Carry.body, Carry.take, Carry.drop, Carry.use
local lastSwing: { [Player]: number } = {}
local allowance: { [Player]: { left: number, at: number } } = {}

local function part(name: string, size: Vector3, place: CFrame, color: Color3, parent: Instance?, class: string?): any
	local new = Instance.new(class or "Part") :: any
	new.Name = name
	new.Anchored, new.CanTouch = true, false
	new.TopSurface, new.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	new.Material = Enum.Material.SmoothPlastic
	new.Size, new.CFrame, new.Color = size, place, color
	new.Parent = parent
	return new
end

----------------------------------------------------------------------------------------------------
-- The pieces
----------------------------------------------------------------------------------------------------

local function hide(piece: any)
	piece.Transparency, piece.CastShadow = 1, false
	piece.CanCollide, piece.CanQuery, piece.CanTouch = false, false, false
end

local function outline(piece: any)
	hide(piece)
	piece.Transparency, piece.Color = 0.7, C.ghost
end

-- Looks like the real thing. Not solid yet.
local function show(site, piece: any)
	local info = site.info[piece]
	piece.Transparency, piece.CastShadow, piece.CanQuery = info.clear, info.clear == 0, true
	piece.Color = info.color
end

-- Exactly how the template has it, for good.
local function finishPiece(site, piece: any)
	local info = site.info[piece]
	show(site, piece)
	piece.Size, piece.CFrame, piece.Name = info.size, info.at, info.name
	piece.CanCollide, piece.CanTouch = true, true
	for _, name in { "Group", "Id", "Under", "Swept", "Offset" } do
		piece:SetAttribute(name, nil)
	end
	piece.Parent = info.home
	piece:SetAttribute("Fastened", true)
	site.built[piece] = true
end

-- The pieces of these kinds that still have to be built. `where` narrows it down more.
local function left(site, kinds: { string }, where: ((info: any) -> boolean)?): { any }
	local list = {}
	for _, piece in site.list do
		local info = site.info[piece]
		if not site.built[piece] and table.find(kinds, info.kind) and (not where or where(info)) then
			table.insert(list, piece)
		end
	end
	return list
end

-- Which way is out, for a piece on one of the walls.
local function outward(site, info): Vector3
	local p, WIDE, DEEP = info.spot, site.wide, site.deep
	if math.abs(p.X) > WIDE / 2 - 1.5 and math.abs(p.X) / WIDE >= math.abs(p.Z) / DEEP - 0.02 then
		return Vector3.xAxis * math.sign(p.X)
	end
	return Vector3.zAxis * math.sign(p.Z)
end

local function aboveWalls(info): boolean
	return info.spot.Y > TALL + 1
end

----------------------------------------------------------------------------------------------------
-- Steps
----------------------------------------------------------------------------------------------------

local startStep

local function finishStep(site)
	if site.ending then
		return
	end
	site.ending = true
	Carry.clear(site)
	fx:FireAllClients("step", site.model, site.number)
	local id = site.steps[site.number].id
	local dries = id == "Smooth" or id == "PorchPour"
	if id == "Shingles" then
		for _, piece in left(site, { "RoofDeck", "Shingle", "RoofTrim" }) do
			finishPiece(site, piece)
		end
	elseif id == "PorchRoof" then
		for _, piece in left(site, { "PorchDeck", "PorchShingle", "PorchTrim" }) do
			finishPiece(site, piece)
		end
	elseif dries then
		local slab = if id == "Smooth" then site.slab else site.porch
		site.model:SetAttribute("Drying", true)
		TweenService:Create(slab, TweenInfo.new(DRY_TIME), { Color = site.info[slab].color }):Play()
	end
	task.delay(if dries then DRY_TIME else 0.6, function()
		if site.model.Parent then
			site.model:SetAttribute("Drying", nil)
			startStep(site, site.number + 1)
		end
	end)
end

local function progress(site, done: number, goal: number)
	site.done, site.goal = done, goal
	site.model:SetAttribute("Done", done)
	site.model:SetAttribute("Goal", goal)
	if done >= goal and not site.steps[site.number].optional then
		finishStep(site)
	end
end

local function supply(site, what: string, color: Color3?)
	site.supply:ClearAllChildren()
	local at = site.pile
	local prop
	if what == "Bucket" then
		prop = part("Prop", Vector3.new(3.4, 3.2, 3.2), at * CFrame.new(0, 3, 0) * CFrame.Angles(0, 0, math.rad(35)), C.orange, site.supply)
		prop.Shape = Enum.PartType.Cylinder
		part("Leg", Vector3.new(0.5, 3, 3), at * CFrame.new(-0.8, 1.5, 0), C.metal, site.supply)
		part("Leg", Vector3.new(3.6, 0.4, 3.4), at * CFrame.new(0, 0.2, 0), C.metal, site.supply)
	else
		part("Leg", Vector3.new(5, 0.4, 3.8), at * CFrame.new(0, 0.2, 0), C.pine, site.supply)
		prop = part("Prop", Vector3.new(4.4, 2.2, 3.3), at * CFrame.new(0, 1.5, 0), color or C.pine, site.supply)
	end
	site.color = color
end

-- An invisible box over a spot, to look at. What goes there is outlined in blue until it's filled.
local function area(site, name: string, item: string, size: Vector3, at: CFrame, pieces: { any })
	local box = part("Area", size:Max(Vector3.one * 0.8), at, C.ghost, nil)
	box.Transparency, box.CanCollide, box.CastShadow = 1, false, false
	box:SetAttribute("Label", name)
	box:SetAttribute("Item", item)
	box:SetAttribute("State", "Empty")
	for _, piece in pieces do
		outline(piece)
	end
	box.Parent = site.work
	return box
end

-- A spot for one piece that gets nailed on. `loose` is how far it hangs off until then.
local function spot(site, name: string, item: string, piece: any, loose: Vector3)
	local info = site.info[piece]
	local box = area(site, name, item, info.size, info.at, { piece })
	site.areas[box] = { piece = piece, item = item, hits = 0, loose = site.place:VectorToWorldSpace(loose) }
	return box
end

-- Turns pieces into tiles to sweep over. `order` gives each one its row; a tile can go on once the
-- one under it (in the row before) is there.
local function tiles(site, group: string, pieces: { any }, order: (info: any) -> number)
	if #pieces == 0 then
		return
	end
	local rows = {}
	-- All of them, also the ones that are there already: they decide what's under what.
	for _, piece in site.list do
		local info = site.info[piece]
		if info.kind == site.info[pieces[1]].kind and info.group == group then
			local row = order(info)
			rows[row] = rows[row] or {}
			table.insert(rows[row], piece)
		end
	end
	local numbers = {}
	for row in rows do
		table.insert(numbers, row)
	end
	table.sort(numbers)
	site.groups[group] = { all = #pieces, done = 0, tiles = {} }
	for i, row in numbers do
		for _, piece in rows[row] do
			if site.built[piece] then
				continue
			end
			local info = site.info[piece]
			local under, near = nil, math.huge
			for _, other in if i > 1 then rows[numbers[i - 1]] else {} do
				local away = math.abs(site.info[other].spot.X - info.spot.X)
				if away < near then
					under, near = other, away
				end
			end
			hide(piece)
			piece.Color = info.color
			piece:SetAttribute("Group", group)
			piece:SetAttribute("Id", info.name)
			piece:SetAttribute("Under", under and site.info[under].name)
			piece.Name = "Tile"
			piece.Parent = site.work
			site.groups[group].tiles[piece] = true
		end
	end
end

-- The concrete in the mold, as high as `level`.
local function concrete(site, slab: any, level: number)
	local info = site.info[slab]
	slab.Transparency, slab.CanCollide, slab.CanQuery, slab.CastShadow = 0, true, true, true
	return {
		Size = Vector3.new(info.size.X, level, info.size.Z), CFrame = site.place * CFrame.new(info.spot.X, level / 2 - SLAB, info.spot.Z),
	}
end

-- The wooden mold with gravel in it. It comes off when the concrete is dry.
local function mold(site, slab: any, parent: Instance)
	local info = site.info[slab]
	local middle, w, d = site.place * CFrame.new(info.spot.X, -SLAB, info.spot.Z), info.size.X, info.size.Z
	for _, way in { -1, 1 } do
		if slab == site.slab or way == -1 then -- the porch is up against the house
			part("Mold", Vector3.new(w + 0.8, SLAB + 0.15, 0.4), middle * CFrame.new(0, (SLAB + 0.15) / 2, way * (d / 2 + 0.2)), C.pine, parent)
		end
		part("Mold", Vector3.new(0.4, SLAB + 0.15, d), middle * CFrame.new(way * (w / 2 + 0.2), (SLAB + 0.15) / 2, 0), C.pine, parent)
	end
	part("Gravel", Vector3.new(w - 0.02, 0.05, d - 0.02), middle * CFrame.new(0, 0.025, 0), C.gravel, parent).Material = Enum.Material.Pebble
end

local function pour(site, slab: any, step, done: number)
	supply(site, "Bucket")
	hide(slab)
	slab.Color = C.wet
	if done > 0 then
		local poured = concrete(site, slab, SLAB * done / step.goal)
		slab.Size, slab.CFrame = poured.Size, poured.CFrame
	end
	local info = site.info[slab]
	local box = area(site, "Mold", "Bucket", Vector3.new(info.size.X - 0.6, 1.6, info.size.Z - 0.6), site.place * CFrame.new(info.spot.X, -SLAB / 2, info.spot.Z), {})
	box:SetAttribute("Pour", true)
	progress(site, done, step.goal)
end

local starts = {}

function starts.Pour(site, step, done: number)
	pour(site, site.slab, step, done)
end

function starts.Smooth(site)
	supply(site, "Trowel", C.metal)
	local full = concrete(site, site.slab, SLAB)
	site.slab.Size, site.slab.CFrame, site.slab.Color = full.Size, full.CFrame, C.wet
	local random = Random.new(5)
	local WIDE, DEEP = site.wide, site.deep
	local across, down = math.round(WIDE / 2.4), math.round(DEEP / 2.25)
	local w, d = WIDE / across, DEEP / down
	site.groups.Floor = { all = across * down, done = 0, tiles = {} }
	for i = 0, across - 1 do
		for j = 0, down - 1 do
			local tilt = CFrame.Angles(math.rad(random:NextNumber(-5, 5)), 0, math.rad(random:NextNumber(-5, 5)))
			local at = CFrame.new(-WIDE / 2 + (i + 0.5) * w, random:NextNumber(0, 0.12), -DEEP / 2 + (j + 0.5) * d)
			local tile = part("Tile", Vector3.new(w - 0.1, 0.3, d - 0.1), site.place * at * tilt, C.wet:Lerp(Color3.new(1, 1, 1), random:NextNumber(0.03, 0.14)), site.work)
			tile.CanCollide = false
			tile:SetAttribute("Group", "Floor")
			site.groups.Floor.tiles[tile] = true
		end
	end
	progress(site, 0, across * down)
end

-- The front and the back go up first: the other two fit in between them.
local WALLS = { "Back", "Front", "Left", "Right" }
function starts.Walls(site)
	if not site.built[site.slab] then
		finishPiece(site, site.slab)
	end
	local frameX, frameZ = site.wide / 2 - WALL, site.deep / 2 - WALL
	local plans, done = {}, 0
	for _, wall in WALLS do
		local studs = {}
		for _, piece in site.list do
			local info = site.info[piece]
			if info.kind == "Stud" and info.section == wall then
				table.insert(studs, piece)
			end
		end
		local hinge
		if wall == "Back" then
			hinge = CFrame.new(0, 0, frameZ) * CFrame.Angles(0, math.pi, 0)
		elseif wall == "Front" then
			hinge = CFrame.new(0, 0, -frameZ)
		else
			-- Whichever side the model has it on.
			local x = math.sign(site.info[studs[1]].spot.X)
			hinge = CFrame.new(x * frameX, 0, 0) * CFrame.Angles(0, -x * math.pi / 2, 0)
		end
		local plan = { name = wall, hinge = hinge, length = 0, built = true, boards = {} }
		for _, piece in studs do
			local info = site.info[piece]
			local at = hinge:PointToObjectSpace(info.spot)
			local size = Vector3.new(math.max(info.size.X, info.size.Z) , info.size.Y, 0)
			if info.size.Y > 1 then -- an upright board
				size = Vector3.new(0.4, info.size.Y, 0)
			end
			plan.length = math.max(plan.length, (math.abs(at.X) + size.X / 2) * 2)
			plan.built = plan.built and site.built[piece] == true
			hide(piece)
			local long = size.X > 4.5
			table.insert(plan.boards, {
				part = piece, at = info.at, color = info.color, home = info.home, x = at.X, y = at.Y, size = size,
				bottom = long and at.Y < 1,
				ready = long, -- the long ones at the top and bottom are there already
				short = size.Y > 1 and size.Y < SHORT,
			})
		end
		for _, board in plan.boards do
			if board.short then
				local near = math.huge
				for _, other in plan.boards do
					local away = math.abs(other.x - board.x) + math.abs(other.y - board.y)
					if other.size.X > 3 and other.size.X < 4.5 and away < near then
						near, board.with = away, other.part
					end
				end
			end
		end
		if plan.built then
			done += 1
			for _, piece in studs do
				finishPiece(site, piece)
			end
		end
		table.insert(plans, plan)
	end
	supply(site, "Stud", plans[1].boards[1].color)
	progress(site, done, #WALLS)
	if site.ending then
		return
	end
	site.walls = WallRaise.new(site.model, site.place, plans, site.owner, function(plan)
		for _, board in plan.boards do
			finishPiece(site, board.part)
		end
		progress(site, site.done + 1, #WALLS)
	end)
end

local function placeStep(site, item: string, color: Color3?, add: () -> number)
	supply(site, item, color)
	local count = add()
	progress(site, 0, count)
end

function starts.Boards(site)
	local boards = left(site, { "Board" }, function(info)
		return not aboveWalls(info)
	end)
	local corners = left(site, { "Corner" })
	placeStep(site, "Board", boards[1] and site.info[boards[1]].color, function()
		for _, piece in boards do
			spot(site, "Board", "Board", piece, outward(site, site.info[piece]) * 0.45)
		end
		for _, piece in corners do
			spot(site, "Corner", "Corner", piece, outward(site, site.info[piece]) * 0.45)
		end
		return #boards + #corners
	end)
end

function starts.Trusses(site)
	local frames, ends = left(site, { "Truss" }), left(site, { "Board" }, aboveWalls)
	placeStep(site, "Truss", nil, function()
		for _, piece in frames do
			spot(site, "Roof frame", "Truss", piece, Vector3.yAxis * 0.5)
		end
		for _, piece in ends do
			spot(site, "Board", "Board", piece, outward(site, site.info[piece]) * 0.45)
		end
		return #frames + #ends
	end)
end

function starts.Shingles(site)
	for _, piece in left(site, { "RoofDeck" }) do
		finishPiece(site, piece)
	end
	local count, color = 0, nil
	for _, way in { -1, 1 } do
		local group = if way == 1 then "Back" else "Front"
		local pieces = left(site, { "Shingle" }, function(info)
			return info.group == group
		end)
		tiles(site, group, pieces, function(info)
			return -math.round(math.abs(info.spot.Z) * 2) -- from the bottom edge up
		end)
		count += #pieces
		color = color or (pieces[1] and site.info[pieces[1]].color)
		local ladder = part("Ladder", Vector3.new(2, 12, 2), site.place * CFrame.new(-6 * way, 6 - SLAB, way * (site.deep / 2 + 2.4)), C.metal, site.extras, "TrussPart")
		ladder.CanCollide = true
	end
	supply(site, "Shingles", color)
	progress(site, 0, count)
end

function starts.Fit(site)
	supply(site, "Window", Color3.new(1, 1, 1))
	local count = 0
	for _, piece in left(site, { "Window", "Door" }) do
		local info = site.info[piece]
		local door = info.kind == "Door"
		local with = left(site, { if door then "DoorFrame" else "Glass" }, function(other)
			return door or (other.spot - info.spot).Magnitude < 1
		end)
		local pieces = { piece, table.unpack(with) }
		local box = area(site, info.kind, info.kind, info.size, info.at, pieces)
		site.areas[box] = { item = info.kind, pieces = pieces, center = info.at }
		count += 1
	end
	progress(site, 0, count)
end

function starts.Drywall(site)
	HouseBuild.light(site.house) -- it gets dark in there once the walls are closed
	local pieces = left(site, { "Drywall" })
	local room = Vector3.new(site.wide - WALL * 2, TALL, site.deep - WALL * 2)
	placeStep(site, "Panel", pieces[1] and site.info[pieces[1]].color, function()
		for _, piece in pieces do
			local info = site.info[piece]
			local ceiling = info.size.Y < 1
			local box = spot(site, if ceiling then "Ceiling" else "Drywall", "Panel", piece, if ceiling then Vector3.yAxis * -0.5 else outward(site, info) * -0.45)
			box:SetAttribute("Room", site.place)
			box:SetAttribute("RoomSize", room)
		end
		return #pieces
	end)
end

function starts.Floor(site)
	local pieces = left(site, { "FloorPlank" })
	supply(site, "Planks", pieces[1] and site.info[pieces[1]].color)
	tiles(site, "Floor", pieces, function(info)
		return -math.round(info.spot.Z * 2) -- from the back wall to the door
	end)
	progress(site, 0, #pieces)
end

function starts.PorchPour(site, step, done: number)
	mold(site, site.porch, site.extras)
	pour(site, site.porch, step, done)
end

-- Posts, then what goes on top of them. `loose` is how each of them hangs off until it's nailed.
local PORCH = {
	PorchPost = { "Post", Vector3.zAxis * -0.4 },
	PorchBeam = { "Beam", Vector3.yAxis * 0.4 },
	PorchRafter = { "Rafter", Vector3.yAxis * 0.4 },
	PorchRail = { "Rail", Vector3.zAxis * -0.45 },
}
function starts.PorchFrame(site)
	for _, piece in left(site, { "PorchSlab", "PorchStep" }) do
		finishPiece(site, piece)
	end
	local pieces = left(site, { "PorchPost", "PorchBeam", "PorchRafter", "PorchRail" })
	placeStep(site, "Post", nil, function()
		for _, piece in pieces do
			local item = PORCH[site.info[piece].kind]
			spot(site, item[1], item[1], piece, item[2])
		end
		return #pieces
	end)
end

function starts.PorchRoof(site)
	for _, piece in left(site, { "PorchDeck" }) do
		finishPiece(site, piece)
	end
	local pieces = left(site, { "PorchShingle" })
	supply(site, "Shingles", pieces[1] and site.info[pieces[1]].color)
	tiles(site, "Porch", pieces, function(info)
		return -math.round(math.abs(info.spot.Z) * 2) -- from the bottom edge up
	end)
	local slab = site.info[site.porch]
	part("Ladder", Vector3.new(2, 12, 2), site.place * CFrame.new(slab.size.X / 4, 6 - SLAB, slab.spot.Z - slab.size.Z / 2 - 1.8), C.metal, site.extras, "TrussPart")
	progress(site, 0, #pieces)
end

-- Rolling over a panel slowly turns the whole panel into the new color. The patches you roll over
-- are invisible; they only count how much of it you've had.
function starts.Paint(site)
	supply(site, "Roller", C.orange)
	site.model:SetAttribute("Built", true)
	fx:FireAllClients("finish", site.model)
	local count = 0
	for _, piece in site.list do
		local info = site.info[piece]
		if (info.kind ~= "Board" and info.kind ~= "Drywall") or info.size.Y < 1 then
			continue
		end
		piece:SetAttribute("Group", info.name)
		local group = { panel = piece, base = piece.Color, tiles = {}, all = 0, done = 0, shade = 0 }
		site.groups[info.name] = group
		local thinX = info.size.X < info.size.Z
		local wide = if thinX then info.size.Z else info.size.X
		local across, up = math.round(wide / 2), math.round(info.size.Y / 2)
		for i = 0, across - 1 do
			for j = 0, up - 1 do
				local x, y = ((i + 0.5) / across - 0.5) * wide, ((j + 0.5) / up - 0.5) * info.size.Y
				local size = Vector3.new(wide / across, info.size.Y / up, 0.4)
				local tile = part("Tile", if thinX then Vector3.new(size.Z, size.Y, size.X) else size, info.at * (if thinX then CFrame.new(0, y, x) else CFrame.new(x, y, 0)), piece.Color, site.work)
				tile.Transparency, tile.CanCollide, tile.CanQuery, tile.CastShadow = 1, false, false, false
				tile:SetAttribute("Group", info.name)
				group.tiles[tile] = true
				group.all += 1
			end
		end
		count += 1
	end
	progress(site, 0, count)
end

local function close(site)
	sites[site.model], byHouse[site.house] = nil, nil
	Carry.clear(site)
	site.model:Destroy()
end

function startStep(site, number: number, done: number?)
	site.number, site.ending = number, false
	site.areas, site.groups = {}, {}
	site.work:ClearAllChildren()
	site.extras:ClearAllChildren()
	if site.walls and number > 3 then
		site.walls:Destroy()
		site.walls = nil
	end
	if site.mold and number > 2 then
		site.mold:Destroy()
		site.mold = nil
	end
	local step = site.steps[number]
	if number > site.needed and not site.paint then
		close(site)
		site.finished()
		return
	end
	site.model:SetAttribute("Step", number)
	starts[step.id](site, step, done or 0)
end

----------------------------------------------------------------------------------------------------
-- Things players do
----------------------------------------------------------------------------------------------------

local function fasten(site, box, where)
	finishPiece(site, where.piece)
	site.areas[box] = nil
	box:Destroy()
	progress(site, site.done + 1, site.goal)
end

-- Puts a window or the door in its opening. Each player's screen tilts it while they level it
-- (client/HouseWork).
local function makeUnit(site, box, where)
	box:SetAttribute("State", "Loose")
	local model = Instance.new("Model")
	model.Name = where.item
	model:SetAttribute("Center", where.center)
	for _, piece in where.pieces do
		show(site, piece)
		piece:SetAttribute("Offset", where.center:ToObjectSpace(site.info[piece].at))
		piece.Parent = model
	end
	model.Parent = site.extras
	local link = Instance.new("ObjectValue")
	link.Name, link.Value = "Unit", model
	link.Parent = box
	where.unit, where.at = model, os.clock()
end

local function lockUnit(site, box, where)
	site.areas[box] = nil
	for _, piece in where.pieces do
		finishPiece(site, piece)
	end
	-- It was only crooked on people's screens, so they have to straighten it themselves.
	local places = {}
	for i, piece in where.pieces do
		places[i] = site.info[piece].at
	end
	fx:FireAllClients("fit", where.center, where.pieces, places)
	box:Destroy()
	progress(site, site.done + 1, site.goal)
end

local function mark(site, tile: any)
	local group = site.groups[tile:GetAttribute("Group")]
	group.tiles[tile] = nil
	group.done += 1
	if site.steps[site.number].id == "Smooth" then
		tile:Destroy() -- the smooth floor is right under it
	else
		finishPiece(site, tile)
	end
end

-- Returns true if this patch still needed that color.
local function paint(site, tile: any, shade: number): boolean
	local group = site.groups[tile:GetAttribute("Group")]
	if group.shade ~= shade then
		-- Another color goes over whatever is on it now.
		group.base, group.shade, group.done = group.panel.Color, shade, 0
		for each in group.tiles do
			each:SetAttribute("Shade", nil)
		end
	end
	if tile:GetAttribute("Shade") == shade then
		return false
	end
	tile:SetAttribute("Shade", shade)
	group.done += 1
	local full = group.done >= group.all * AUTO_FINISH
	group.panel.Color = group.base:Lerp(HouseCatalog.COLORS[shade], if full then 1 else group.done / group.all)
	if full and group.done < group.all then
		group.done = group.all
		for each in group.tiles do
			each:SetAttribute("Shade", shade)
		end
		fx:FireAllClients("section", site.model, tile.Position)
	end
	return true
end

local function mayPlace(site, player: Player, box: any): any
	local root = body(player)
	local where = if typeof(box) == "Instance" then site.areas[box] else nil
	if not root or not where or not HouseCatalog.inReach(root.Position, box) then
		return nil
	end
	return where
end

local actions = {}
local fromCart: number? = nil -- set while a player takes pieces out of their wheelbarrow: what's in it

function actions.supply(player, site, step)
	local root = body(player)
	local prop = site.supply:FindFirstChild("Prop") :: BasePart?
	if site.ending or not root or not prop or (not fromCart and HouseCatalog.distance(root.Position, prop) > HouseCatalog.SUPPLY_REACH) then
		return
	end
	if holding[player] then
		drop(player)
		return
	end
	local item, color = step.item, site.color
	local count = math.min(player:GetAttribute("CarryCapacity") or 1, fromCart or math.huge) -- pieces, or how many times the usual load
	if step.kind == "Fit" or step.kind == "Place" then
		-- Only as many as there are empty spots, the big things first and the door last.
		local need = {}
		for box, where in site.areas do
			if box:GetAttribute("State") == "Empty" then
				need[where.item] = (need[where.item] or 0) + 1
				if where.piece and where.item ~= "Truss" then
					need[where.item .. "Color"] = site.info[where.piece].color
				end
			end
		end
		for _, held in holding do
			if held.site == site and need[held.item] then
				need[held.item] -= held.count
			end
		end
		item = nil
		for _, each in { "Truss", "Board", "Corner", "Window", "Panel", "Door", "Post", "Beam", "Rafter", "Rail" } do
			if not item and (need[each] or 0) > 0 then
				item, color, count = each, need[each .. "Color"], math.min(count, need[each])
			end
		end
		if not item then
			return if step.kind == "Fit" then "Level the ones you've set first" else "Nail the loose ones first"
		end
	end
	if step.kind == "Walls" then
		local missing = if site.walls then WallRaise.missing(site.walls) else 0
		for _, held in holding do
			missing -= if held.site == site then held.count else 0
		end
		if missing <= 0 then
			return "Finish this wall first"
		end
		count = math.min(count, missing)
	elseif step.kind == "Pour" then
		count = math.clamp(site.goal - site.done, 1, count)
	end
	local load = step.load and step.load * count
	take(player, site, item, load, if step.kind == "Pour" or step.id == "Smooth" or step.id == "Paint" then nil else color, if step.kind == "Sweep" then 1 else count)
	fx:FireAllClients("take", prop, item)
	return
end

function actions.pour(player, site, step, point)
	local root = body(player)
	local held = holding[player]
	if step.kind ~= "Pour" or site.ending or not root or not held or typeof(point) ~= "Vector3" or point ~= point then
		return
	end
	local at = site.place:PointToObjectSpace(point)
	local slab = if step.id == "PorchPour" then site.porch else site.slab
	local info = site.info[slab]
	if math.abs(at.X - info.spot.X) > info.size.X / 2 + 1 or math.abs(at.Z - info.spot.Z) > info.size.Z / 2 + 1 or (root.Position - point).Magnitude > 18 then
		return
	end
	use(player)
	local level = SLAB * (site.done + 1) / site.goal
	if site.done == 0 then
		local start = concrete(site, slab, 0.06)
		slab.Size, slab.CFrame = start.Size, start.CFrame
	end
	TweenService:Create(slab, TweenInfo.new(0.5, Enum.EasingStyle.Quad), concrete(site, slab, level)):Play()
	fx:FireAllClients("pour", site.model, Vector3.new(point.X, site.place.Y - SLAB + level, point.Z), root.Position)
	progress(site, site.done + 1, site.goal)
	return
end

function actions.place(player, site, step, box)
	if step.kind == "Walls" then
		local root = body(player)
		if root and holding[player] and site.walls and typeof(box) == "Instance" and box:IsDescendantOf(site.walls) and HouseCatalog.inReach(root.Position, box) and WallRaise.lay(box) then
			use(player, true)
			fx:FireAllClients("place", box, player)
		end
		return
	end
	local held, where = holding[player], mayPlace(site, player, box)
	if not held or not where or box:GetAttribute("State") ~= "Empty" then
		return
	end
	if held.item ~= where.item then
		return if where.item == "Door" then "The door goes there" else "That goes somewhere else"
	end
	if step.kind == "Fit" then
		makeUnit(site, box, where)
	else
		box:SetAttribute("State", "Loose")
		show(site, where.piece)
		where.piece.CFrame = site.info[where.piece].at + where.loose
	end
	use(player, true)
	fx:FireAllClients("place", box, player)
	return
end

-- One hit on a loose piece, by a player or a hired builder (their body).
local function land(site, step, box, where, entry, who: Instance)
	where.hits += entry.power
	local alpha = math.min(where.hits / step.hits, 1)
	fx:FireAllClients("nail", box.CFrame, box.Size, who, alpha == 1)
	if alpha == 1 then
		fasten(site, box, where)
	else
		where.piece.CFrame = site.info[where.piece].at + where.loose * (1 - alpha)
	end
end

function actions.nail(player, site, step, box)
	local where = mayPlace(site, player, box)
	local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
	local entry = tool and ToolCatalog.byId[tool:GetAttribute("ToolId")]
	local now = os.clock()
	if step.kind ~= "Place" or not where or box:GetAttribute("State") ~= "Loose" or not entry or entry.side ~= "Build" or now < (lastSwing[player] or 0) then
		return
	end
	lastSwing[player] = now + ToolCatalog.cooldown(entry, SWING_COOLDOWN)
	land(site, step, box, where, entry, player)
	-- From level 8 one hit reaches the other loose pieces too.
	local number, more = site.number, entry.count - 1
	if more > 0 then
		Blast.ring(box.Position, 8 + entry.count, entry)
	end
	for other, there in if more > 0 then table.clone(site.areas) else {} do
		if more <= 0 or site.number ~= number or site.ending then
			break
		elseif other ~= box and other.Parent and other:GetAttribute("State") == "Loose" then
			more -= 1
			there.hits += entry.power
			local done = math.min(there.hits / step.hits, 1)
			fx:FireAllClients("nail", other.CFrame, other.Size, player, done == 1)
			if done == 1 then
				fasten(site, other, there)
			else
				there.piece.CFrame = site.info[there.piece].at + there.loose * (1 - done)
			end
		end
	end
	return
end

function actions.fit(player, site, step, box)
	local where = mayPlace(site, player, box)
	if step.kind ~= "Fit" or not where or not where.unit or os.clock() - where.at < HouseCatalog.LEVEL_TIME * 0.8 then
		return
	end
	lockUnit(site, box, where)
	return
end

function actions.sweep(player, site, step, list, color)
	local root = body(player)
	local held = holding[player]
	if step.kind ~= "Sweep" or site.ending or not root or not held or held.item ~= step.item or typeof(list) ~= "table" then
		return
	end
	-- Nobody gets more done than the tool allows, with a bit of room for a bad connection.
	local now = os.clock()
	local budget = allowance[player] or { left = step.rate, at = now }
	budget.left = math.min(budget.left + (now - budget.at) * step.rate * 1.2, step.rate + 4)
	budget.at = now
	allowance[player] = budget
	local shade = if typeof(color) == "number" and HouseCatalog.COLORS[color] then color else 1
	local count, used = 0, 0
	for i, tile in list do
		if i > 40 or budget.left < 1 or (held.load and used >= held.load) then
			break
		end
		if typeof(tile) ~= "Instance" or not tile:IsA("BasePart") or (tile.Position - root.Position).Magnitude > HouseCatalog.SWEEP_REACH + 4 then
			continue
		end
		local group = site.groups[tile:GetAttribute("Group")]
		if not group or not group.tiles[tile] then
			continue
		end
		if step.id == "Paint" then
			if paint(site, tile, shade) then
				budget.left -= 1
				used += 1
			end
			continue
		end
		budget.left -= 1
		used += 1
		count += 1
		mark(site, tile)
		if group.done >= group.all * AUTO_FINISH then
			for rest in table.clone(group.tiles) do
				mark(site, rest)
				count += 1
			end
			fx:FireAllClients("section", site.model, root.Position)
		end
	end
	if count > 0 then
		progress(site, site.done + count, site.goal)
	end
	if held.load and used > 0 and holding[player] == held then
		held.load -= used
		player:SetAttribute("Load", held.load)
		if held.load <= 0 then
			drop(player)
			return step.empty
		end
	end
	return
end

work.OnServerEvent:Connect(function(player: Player, action: any, model: any, ...)
	local site = if typeof(model) == "Instance" then sites[model] else nil
	local step = site and site.steps[site.number]
	if not step or not actions[action] or (site.owner and site.owner ~= player) or player:GetAttribute("Pushing") then
		return
	end
	local message = actions[action](player, site, step, ...)
	if message then
		work:FireClient(player, message)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	lastSwing[player], allowance[player] = nil, nil
end)

----------------------------------------------------------------------------------------------------

-- Starts building `house`, a copy of the template that's already in its place.
--   owner      who may build it (nil = everyone)
--   pile       where the materials stand, on the ground (nil = to the left of it)
--   paint      ends with the painting step instead of being finished
--   finished   called when it's done
function HouseBuild.start(house: Model, options: { owner: Player?, pile: CFrame?, paint: boolean?, finished: (() -> ())? })
	local ground = house:GetPivot()
	local model = Instance.new("Model")
	model.Name = "HouseSite"
	local site: any = {
		house = house, model = model, place = ground * CFrame.new(0, SLAB, 0), number = 0, done = 0, goal = 1,
		areas = {}, groups = {}, list = {}, info = {}, built = {},
		owner = options.owner, paint = options.paint, finished = options.finished or function() end,
	}
	for _, piece in (house:FindFirstChild("Pieces") :: Instance):GetDescendants() do
		if not piece:IsA("BasePart") then
			continue
		end
		local at = site.place:PointToObjectSpace(piece.Position)
		local kind = piece:GetAttribute("Kind")
		site.info[piece] = {
			name = piece.Name, kind = kind, section = piece:GetAttribute("Section"), home = piece.Parent,
			at = piece.CFrame, spot = at, size = piece.Size, color = piece.Color, clear = piece.Transparency,
			group = if kind == "FloorPlank" then "Floor" elseif kind == "PorchShingle" then "Porch" elseif kind == "Shingle" and math.abs(at.Z) > 0.3 then (if at.Z > 0 then "Back" else "Front") else nil,
		}
		table.insert(site.list, piece)
		if kind == "Slab" then
			site.slab, site.wide, site.deep = piece, piece.Size.X, piece.Size.Z
		elseif kind == "PorchSlab" then
			site.porch = piece
		end
		hide(piece)
	end
	site.pile = options.pile or ground * CFrame.new(-site.wide / 2 - 7, 0, 4)
	model:SetAttribute("Porch", site.porch ~= nil)
	local plan = HouseCatalog.plan(model)
	site.steps, site.needed = plan.steps, plan.needed
	table.sort(site.list, function(a, b)
		return a.Name < b.Name
	end)
	for key, name in { supply = "Supply", work = "Work", extras = "Extras", mold = "Mold" } do
		local folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = model
		site[key] = folder
	end
	model:SetAttribute("Center", site.place.Position)
	model:SetAttribute("OwnerUserId", options.owner and options.owner.UserId)
	mold(site, site.slab, site.mold)
	sites[model], byHouse[house] = site, site
	CollectionService:AddTag(model, HouseCatalog.TAG)
	model.Destroying:Once(function()
		if sites[model] then
			sites[model], byHouse[house] = nil, nil
			Carry.clear(site)
		end
	end)
	model.Parent = house
	startStep(site, 1)
end

-- Where a player's wheelbarrow can be filled (see Construction.supplies).
function HouseBuild.supplies(player: Player): { any }
	local list = {}
	for house, site in byHouse do
		local prop = site.supply and site.supply:FindFirstChild("Prop")
		if site.owner == player and prop then
			table.insert(list, { site = house, position = prop.Position })
		end
	end
	return list
end

function HouseBuild.takeFrom(player: Player, house: Model, most: number): (number, string?)
	local site = byHouse[house]
	local step = site and site.steps[site.number]
	if not step or site.owner ~= player then
		return 0
	end
	fromCart = most
	local ok, message = pcall(actions.supply, player, site, step)
	fromCart = nil
	if not ok then
		warn(message)
		return 0
	end
	return if holding[player] then holding[player].count else 0, message
end

-- What only needs hammering, and which houses are being built (see Construction.loose and open).
function HouseBuild.loose(player: Player): { any }
	local list = {}
	for house, site in byHouse do
		local step = site.steps[site.number]
		if site.owner ~= player or site.ending or not step then
			continue
		end
		if step.kind == "Place" then
			for box, where in site.areas do
				if box:GetAttribute("State") == "Loose" then
					table.insert(list, {
						model = house, parts = { box },
						needed = function()
							return site.areas[box] == where and not site.ending and site.steps[site.number] == step
						end,
						hit = function(entry, who)
							land(site, step, box, where, entry, who)
						end,
					})
				end
			end
		elseif step.kind == "Walls" and site.walls then
			for _, job in WallRaise.loose(site.walls) do
				job.model = house
				table.insert(list, job)
			end
		end
	end
	return list
end

function HouseBuild.open(player: Player): { Model }
	local list = {}
	for house, site in byHouse do
		local step = site.steps[site.number]
		if site.owner == player and step and not step.optional then
			table.insert(list, house)
		end
	end
	return list
end

-- How far it is, for a save: the step, how far that is, and which pieces are there ("0110").
function HouseBuild.progress(house: Model): any
	local site = byHouse[house]
	if not site then
		return nil
	end
	local built = {}
	for i, piece in site.list do
		built[i] = if site.built[piece] then "1" else "0"
	end
	-- Once the last bucket is in, the next step is what counts.
	local number = site.number + (if site.ending then 1 else 0)
	local pouring = not site.ending and site.steps[number].kind == "Pour"
	return { step = number, done = if pouring then site.done else 0, built = table.concat(built) }
end

-- Puts back what a save says, on a house that was just started.
function HouseBuild.resume(house: Model, saved: any): boolean
	local site = byHouse[house]
	if not site then
		return false
	end
	if typeof(saved) ~= "table" or typeof(saved.step) ~= "number" or typeof(saved.built) ~= "string" then
		return true
	end
	local list = site.list
	if #saved.built < #list then
		-- From before the glass was its own piece.
		list = {}
		for _, piece in site.list do
			if site.info[piece].kind ~= "Glass" then
				table.insert(list, piece)
			end
		end
	end
	if #saved.built == #list then
		for i, piece in list do
			if string.sub(saved.built, i, i) == "1" then
				finishPiece(site, piece)
			end
		end
		for _, piece in left(site, { "Glass" }) do
			for other in site.built do
				if site.info[other].kind == "Window" and (site.info[other].spot - site.info[piece].spot).Magnitude < 1 then
					finishPiece(site, piece)
					break
				end
			end
		end
		startStep(site, math.clamp(saved.step, 1, site.needed + 1), saved.done)
	end
	return true
end

-- The lights inside.
function HouseBuild.light(house: Model)
	local slab
	for _, piece in house:GetDescendants() do
		if piece:GetAttribute("Kind") == "Slab" then
			slab = piece
		end
	end
	if not slab or slab:FindFirstChild("Lamp") then
		return
	end
	local wide = slab.Size.X
	for _, side in { -1, 1 } do
		local lamp = Instance.new("Attachment")
		lamp.Name = "Lamp"
		lamp.Position = Vector3.new(side * wide * 0.23, TALL - 2.2, 0)
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = Color3.fromRGB(255, 232, 200), math.max(20, wide * 0.8), 0.45
		light.Parent = lamp
		lamp.Parent = slab
	end
end

-- Finishes the step it's on. For testing.
function HouseBuild.skip(house: Model)
	local site = byHouse[house]
	local step = site and site.steps[site.number]
	if not step or site.ending or step.optional then
		return
	end
	if step.kind == "Pour" then
		progress(site, site.goal, site.goal)
	elseif step.kind == "Walls" then
		WallRaise.complete(site.walls)
	elseif step.kind == "Sweep" then
		for _, group in site.groups do
			for tile in table.clone(group.tiles) do
				mark(site, tile)
			end
		end
		progress(site, site.goal, site.goal)
	else
		for box, where in table.clone(site.areas) do
			if where.piece then
				fasten(site, box, where)
			else
				lockUnit(site, box, where)
			end
		end
	end
end

return HouseBuild
