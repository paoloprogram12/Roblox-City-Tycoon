-- What hired workers wear on top of their uniform, by the `gear` in shared/NPCLooks.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CollisionGroups = require(script.Parent.CollisionGroups)

local function attach(body: Model, holder: BasePart, part: BasePart, offset: CFrame)
	part.Anchored = false
	part.CanCollide, part.CanTouch, part.CanQuery, part.Massless = false, false, false, true
	part.CollisionGroup = CollisionGroups.TENANTS
	part.CFrame = holder.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = holder, part
	weld.Parent = part
	part.Parent = body
end

local function piece(body: Model, holder: BasePart, name: string, size: Vector3, offset: CFrame, hex: string)
	local part = Instance.new("Part")
	part.Name = name
	part.Size, part.Color, part.Material = size, Color3.fromHex(hex), Enum.Material.SmoothPlastic
	attach(body, holder, part, offset)
end

local WorkerGear = {}

-- A brown bag, a badge and a collar.
function WorkerGear.Mail(body: Model)
	local torso = body:FindFirstChild("Torso") :: BasePart
	piece(body, torso, "Bag", Vector3.new(0.5, 1, 1.3), CFrame.new(1.35, -1.15, 0), "7A4A26")
	piece(body, torso, "Flap", Vector3.new(0.56, 0.45, 1.36), CFrame.new(1.35, -0.85, 0), "5E371B")
	piece(body, torso, "Badge", Vector3.new(0.36, 0.36, 0.08), CFrame.new(-0.55, 0.45, -0.52), "F7C531")
	piece(body, torso, "Collar", Vector3.new(0.9, 0.16, 1.06), CFrame.new(0, 0.93, 0), "F4EBD8")
	piece(body, torso, "Strap", Vector3.new(0.22, 2.75, 1.1), CFrame.new(0.05, 0, 0) * CFrame.Angles(0, 0, math.rad(48)), "5E371B")
end

-- The hard hat from the construction sites.
local function hardHat(body: Model): BasePart
	local templates = ReplicatedStorage:WaitForChild("Buildings")
	while not templates:GetAttribute("Ready") do
		task.wait() -- Placement is still loading the meshes
	end
	local hat = templates.SiteKit.HardHat:Clone()
	hat.Name, hat.Size = "HardHat", hat.Size * 0.86
	attach(body, body:FindFirstChild("Head") :: BasePart, hat, CFrame.new(0, 0.62, 0))
	return hat
end

-- The hard hat, and stripes on the vest.
function WorkerGear.Builder(body: Model)
	local torso = body:FindFirstChild("Torso") :: BasePart
	piece(body, torso, "StripeLow", Vector3.new(2.04, 0.2, 1.04), CFrame.new(0, -0.45, 0), "F8E45C")
	for _, side in { -1, 1 } do
		piece(body, torso, "StripeUp", Vector3.new(0.2, 1.36, 1.04), CFrame.new(side * 0.6, 0.33, 0), "F8E45C")
	end
	piece(body, torso, "Belt", Vector3.new(2.06, 0.24, 1.06), CFrame.new(0, -0.9, 0), "6B4022")
	hardHat(body)
end

-- Suspenders, a belt with a buckle, and dark lines across the shirt.
function WorkerGear.Lumberjack(body: Model)
	local torso = body:FindFirstChild("Torso") :: BasePart
	for _, height in { 0.62, 0.02, -0.5 } do
		piece(body, torso, "Line", Vector3.new(2.03, 0.13, 1.03), CFrame.new(0, height, 0), "6E1D1A")
	end
	for _, side in { -1, 1 } do
		piece(body, torso, "Suspender", Vector3.new(0.22, 1.92, 1.07), CFrame.new(side * 0.55, 0.06, 0), "3B2A20")
	end
	piece(body, torso, "Belt", Vector3.new(2.06, 0.24, 1.09), CFrame.new(0, -0.88, 0), "3B2A20")
	piece(body, torso, "Buckle", Vector3.new(0.4, 0.3, 0.08), CFrame.new(0, -0.88, -0.56), "F7C531")
end

-- Overalls with a pocket, and a lamp on the hard hat.
function WorkerGear.Miner(body: Model)
	local torso, head = body:FindFirstChild("Torso") :: BasePart, body:FindFirstChild("Head") :: BasePart
	piece(body, torso, "Overalls", Vector3.new(2.04, 0.95, 1.05), CFrame.new(0, -0.54, 0), "5C422E")
	piece(body, torso, "Bib", Vector3.new(1.3, 0.75, 1.05), CFrame.new(0, 0.25, 0), "5C422E")
	piece(body, torso, "Pocket", Vector3.new(0.7, 0.42, 0.08), CFrame.new(0, 0.22, -0.54), "443020")
	for _, side in { -1, 1 } do
		piece(body, torso, "Strap", Vector3.new(0.24, 0.45, 1.07), CFrame.new(side * 0.52, 0.8, 0), "443020")
		piece(body, torso, "Button", Vector3.new(0.16, 0.16, 0.06), CFrame.new(side * 0.52, 0.56, -0.55), "F7C531")
	end
	hardHat(body)
	piece(body, head, "LampCase", Vector3.new(0.5, 0.46, 0.3), CFrame.new(0, 0.72, -0.72), "3A3A40")
	piece(body, head, "Lamp", Vector3.new(0.34, 0.3, 0.08), CFrame.new(0, 0.72, -0.9), "FFF3B0")
	local lamp = body:FindFirstChild("Lamp") :: BasePart
	lamp.Material = Enum.Material.Neon
end

-- Slanted yellow stripes across the chest, a belt, and goggles under the hard hat.
function WorkerGear.Wrecker(body: Model)
	local torso, head = body:FindFirstChild("Torso") :: BasePart, body:FindFirstChild("Head") :: BasePart
	piece(body, torso, "Band", Vector3.new(2.04, 0.5, 1.04), CFrame.new(0, 0.1, 0), "F4B400")
	for i = -2, 2 do
		piece(body, torso, "Stripe", Vector3.new(0.18, 0.56, 1.06), CFrame.new(i * 0.4, 0.1, 0) * CFrame.Angles(0, 0, math.rad(-28)), "26262C")
	end
	piece(body, torso, "Belt", Vector3.new(2.06, 0.24, 1.06), CFrame.new(0, -0.9, 0), "3B2A20")
	piece(body, torso, "Buckle", Vector3.new(0.4, 0.3, 0.08), CFrame.new(0, -0.9, -0.55), "C9CCD4")
	hardHat(body)
	piece(body, head, "Strap", Vector3.new(1.26, 0.16, 1.26), CFrame.new(0, 0.44, 0), "26262C")
	for _, side in { -1, 1 } do
		piece(body, head, "Goggle", Vector3.new(0.46, 0.34, 0.16), CFrame.new(side * 0.26, 0.44, -0.66), "26262C")
		piece(body, head, "Lens", Vector3.new(0.32, 0.2, 0.06), CFrame.new(side * 0.26, 0.44, -0.75), "F5802D")
	end
end

return WorkerGear
