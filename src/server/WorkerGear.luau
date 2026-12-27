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

-- The hard hat from the construction sites, and stripes on the vest.
function WorkerGear.Builder(body: Model)
	local torso, head = body:FindFirstChild("Torso") :: BasePart, body:FindFirstChild("Head") :: BasePart
	piece(body, torso, "StripeLow", Vector3.new(2.04, 0.2, 1.04), CFrame.new(0, -0.45, 0), "F8E45C")
	for _, side in { -1, 1 } do
		piece(body, torso, "StripeUp", Vector3.new(0.2, 1.36, 1.04), CFrame.new(side * 0.6, 0.33, 0), "F8E45C")
	end
	piece(body, torso, "Belt", Vector3.new(2.06, 0.24, 1.06), CFrame.new(0, -0.9, 0), "6B4022")
	local templates = ReplicatedStorage:WaitForChild("Buildings")
	while not templates:GetAttribute("Ready") do
		task.wait() -- Placement is still loading the meshes
	end
	local hat = templates.SiteKit.HardHat:Clone()
	hat.Name, hat.Size = "HardHat", hat.Size * 0.86
	attach(body, head, hat, CFrame.new(0, 0.62, 0))
end

return WorkerGear
