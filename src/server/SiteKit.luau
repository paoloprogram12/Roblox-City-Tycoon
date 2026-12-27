-- Reusable scenery. None of it participates in footprint or placement queries.
local storage = game:GetService("ReplicatedStorage")
local kit = storage.Buildings.SiteKit
local Grid = require(storage.Shared.PlotGrid)
local CollisionGroups = require(script.Parent.CollisionGroups)
local CarryRig = require(storage.Shared.CarryRig)
local SiteKit = {}

-- Props players shouldn't walk through. Each gets an invisible box collider, so
-- collision doesn't depend on mesh collision data (which live sync can drop).
-- The colliders are in the "SiteBlockers" group: they stop characters but are skipped
-- by mouse clicks and placement checks (see CollisionGroups.luau).
-- The number is the collider's minimum height: the posts are short enough that
-- characters would just step over them, so their colliders reach higher than the mesh.
local SOLID = {Post = 6, Worktable = 0, Crate = 0}

local function collider(folder, part)
	local box = Instance.new("Part")
	box.Name = part.Name .. "Collider"
	box.Anchored = true
	box.Transparency = 1
	box.CanCollide = true
	box.CollisionGroup = CollisionGroups.SITE_BLOCKERS
	box.CanTouch = false
	box.CastShadow = false
	local height = math.max(part.Size.Y, SOLID[part.Name])
	box.Size = Vector3.new(part.Size.X, height, part.Size.Z)
	-- Keep the bottom on the ground and grow upward.
	box.CFrame = part.CFrame * CFrame.new(0, (height - part.Size.Y)/2, 0)
	box.Parent = folder
end

local function prop(folder, name, cf)
	local part = kit[name]:Clone()
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = name == "Crate"
	part.CanTouch = false
	part.CFrame = cf * CFrame.new(0, part.Size.Y/2, 0)
	part.Parent = folder
	if SOLID[name] then collider(folder, part) end
	return part
end

-- The tape mesh has its own continuous diagonal bands and a shallow sag.
-- Only stretch it along X so the ribbon stays level with the post clips.
local function tape(folder, frame, length)
	local ribbon = prop(folder,"Tape",frame * CFrame.new(0,1.325,0))
	ribbon.Size = Vector3.new(length,ribbon.Size.Y,ribbon.Size.Z)
	ribbon.CastShadow = false
end

-- For the sites round new roads (RoadSite).
SiteKit.prop, SiteKit.tape = prop, tape

-- The crate and table fill a two-cell strip on whichever side is free.
local function station(plot,x,z,w,d)
	local ground = plot.Ground
	local midX, midZ = x+math.floor(w/2)-1, z+math.floor(d/2)-1
	for _, candidate in {
		{midX,z-1,2,1,0}, {x+w,midZ,1,2,-1},
		{x-1,midZ,1,2,1}, {midX,z+d,2,1,2},
	} do
		local cx,cz,cw,cd,turn = table.unpack(candidate)
		if Grid.inside(ground,cx,cz,cw,cd) and not Grid.blocked(plot,cx,cz,cw,cd) then
			return Grid.center(ground,cx,cz,cw,cd)*CFrame.Angles(0,turn*math.pi/2,0)
		end
	end
	return Grid.center(ground,midX,z,2,1)
end

function SiteKit.create(site, plot, x, z, w, d)
	local folder = Instance.new("Folder")
	folder.Name = "SiteKit"
	folder.Parent = site
	local frame = Grid.center(plot.Ground,x,z,w,d)
	local dx,dz = w*Grid.CELL/2, d*Grid.CELL/2
	for _,sign in {-1,1} do
		for _,side in {-1,1} do
			prop(folder,"Post",frame*CFrame.new(dx*sign,0,dz*side))
		end
		tape(folder,frame*CFrame.new(0,0,dz*sign),2*dx-.54)
		tape(folder,frame*CFrame.new(dx*sign,0,0)*CFrame.Angles(0,math.pi/2,0),2*dz-.54)
	end
	local spot = station(plot,x,z,w,d)
	local bench = spot*CFrame.new(-2,0,0)
	prop(folder,"Worktable",bench)
	-- The pencil sits above the 2.6-stud tabletop, so use the wood surface.
	prop(folder,"HardHat",bench*CFrame.new(.9,2.61,0))
	return prop(folder,"Crate",spot*CFrame.new(2,0,0))
end

-- Builds the stack of pieces a player is carrying and rests it on their hands
-- (CarryPose.luau on the client raises the arms into the carrying pose).
-- `name` is what the piece is called, when it isn't a plain plank: a "log" looks like one.
-- Returns the pieces, bottom first, so one can be removed from the top as it's used.
local CHEST = CFrame.new(0,-.55,-1.45) -- fallback for rigs we can't measure (R6)
function SiteKit.carry(character, material, count, name)
	local body = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	local anchor = body or character:FindFirstChild("HumanoidRootPart")
	local base
	local hand = CarryRig.handPosition(character)
	if hand and body then
		-- Centered left-right, sitting just above where the posed hands grip.
		base = body.CFrame*CFrame.new(0,hand.Y+.1,hand.Z)
	elseif body then
		base = body.CFrame*CHEST
	else
		base = anchor.CFrame*CFrame.new(0,.25,-2.1)
	end
	local pieces = {}
	local height = 0
	for i = 1, count do
		local part
		if name == "log" then
			part = storage.Buildings.Cabin.Pieces.WallsLow.Cabin_WallsLow_01_Log:Clone()
			part.Size = Vector3.new(4.4,.9,.9)
		elseif material == "Wood" then
			-- Carry the same textured lumber as the floor, scaled to the hand prop.
			part = storage.Buildings.ShackLevel1.Pieces.Floor.L1_Floor_01_Plank:Clone()
			local size = kit.Wood.Size
			part.Size = Vector3.new(size.Z,size.Y,size.X)
		else
			part = kit[material]:Clone()
		end
		part.Name = "CarriedPiece"
		part.CanCollide,part.CanTouch,part.CanQuery = false,false,false
		part.Massless = true
		part.Anchored = false
		-- Stack them, each a little crooked so it looks like a real armful.
		local wobble = CFrame.Angles(0, math.rad(({0,6,-5})[(i-1)%3+1]), 0)
		part.CFrame = base*CFrame.new(0,height+part.Size.Y/2,0)*wobble
		if material == "Wood" and name ~= "log" then part.CFrame *= CFrame.Angles(0,math.pi/2,0) end
		height += part.Size.Y
		local weld = Instance.new("WeldConstraint")
		weld.Part0,weld.Part1 = anchor,part
		weld.Parent = part
		part.Parent = character
		table.insert(pieces, part)
	end
	return pieces
end

return SiteKit
