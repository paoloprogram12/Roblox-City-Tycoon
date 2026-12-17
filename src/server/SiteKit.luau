-- Reusable scenery. None of it participates in footprint or placement queries.
local storage = game:GetService("ReplicatedStorage")
local kit = storage.Buildings.SiteKit
local Grid = require(storage.Shared.PlotGrid)
local SiteKit = {}

local function prop(folder, name, cf)
	local part = kit[name]:Clone()
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = name == "Crate"
	part.CanTouch = false
	part.CFrame = cf * CFrame.new(0, part.Size.Y/2, 0)
	part.Parent = folder
	return part
end

local function tape(parent, a, b)
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = a, b
	beam.Width0, beam.Width1 = 0.37, 0.37
	beam.FaceCamera = true
	beam.Color = ColorSequence.new(Color3.fromRGB(255,189,13))
	beam.LightEmission = 0.12
	beam.Parent = parent
	local delta = b.WorldPosition - a.WorldPosition
	local strips = math.floor(delta.Magnitude / 1.6)
	local cf = CFrame.lookAt(a.WorldPosition, b.WorldPosition)
	for i = 1, strips do
		local stripe = Instance.new("Part")
		stripe.Name = "Stripe"
		stripe.Size = Vector3.new(.055,.39,.52)
		stripe.Color = Color3.fromRGB(41,31,23)
		stripe.Anchored = true
		stripe.CanCollide, stripe.CanQuery, stripe.CanTouch = false, false, false
		stripe.CastShadow = false
		stripe.CFrame = cf * CFrame.new(0,0,-(i-.5)*delta.Magnitude/strips) * CFrame.Angles(.42,0,0)
		stripe.Parent = parent
	end
end

function SiteKit.create(site, plot, x, z, w, d)
	local folder = Instance.new("Folder")
	folder.Name = "SiteKit"
	local ground = plot.Ground
	local frame = Grid.center(ground,x,z,w,d)
	local dx,dz = w*Grid.CELL/2+.45,d*Grid.CELL/2+.45
	local points = {}
	folder.Parent = site
	for _, signs in {{-1,-1},{1,-1},{1,1},{-1,1}} do
		local post = prop(folder,"Post",frame*CFrame.new(dx*signs[1],0,dz*signs[2]))
		local point = Instance.new("Attachment")
		point.Position = Vector3.new(0,.55,0)
		point.Parent = post
		table.insert(points,point)
	end
	for i, a in points do
		tape(folder,a,points[i%4+1])
	end
	-- Prefer the front, then the sides, with an inside corner for a packed plot.
	local spot = frame * CFrame.new(0,0,-dz+2.6)
	for _, candidate in {{x+math.floor(w/2)-1,z-1},{x+w,z+math.floor(d/2)},{x-2,z+math.floor(d/2)},{x+math.floor(w/2)-1,z+d}} do
		local cx, cz = candidate[1],candidate[2]
		if Grid.inside(ground,cx,cz,2,1) and not Grid.blocked(plot,cx,cz,2,1) then
			spot = Grid.center(ground,cx,cz,2,1)
			break
		end
	end
	local crate = prop(folder,"Crate",spot)
	prop(folder,"HardHat",spot*CFrame.new(2.8,0,0))
	return crate
end

function SiteKit.carry(root, material)
	local part
	if material == "Wood" then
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
	part.CFrame = root.CFrame*CFrame.new(0,.25,-2.1)
	if material == "Wood" then part.CFrame *= CFrame.Angles(0,math.pi/2,0) end
	local weld = Instance.new("WeldConstraint")
	weld.Part0,weld.Part1 = root,part
	weld.Parent = part
	part.Parent = root.Parent
	return part
end

return SiteKit
