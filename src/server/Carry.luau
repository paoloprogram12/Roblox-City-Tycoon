-- Carrying one big thing in both hands: a bucket, a board, a stone block. Used by everything you
-- build by hand (HouseBuild, StoneWall), and for paint (Paint). The arms are posed by client/CarryPose, which goes by the
-- player's "Carrying" attribute.
local Players = game:GetService("Players")

local C = {
	pine = Color3.fromRGB(214, 180, 128),
	board = Color3.fromRGB(226, 198, 150),
	wet = Color3.fromRGB(104, 104, 108),
	metal = Color3.fromRGB(150, 155, 165),
	orange = Color3.fromRGB(230, 126, 50),
	white = Color3.fromRGB(245, 245, 245),
	glass = Color3.fromRGB(150, 205, 230),
	door = Color3.fromRGB(150, 84, 54),
	shingle = Color3.fromRGB(78, 84, 98),
	drywall = Color3.fromRGB(238, 238, 234),
	oak = Color3.fromRGB(176, 122, 76),
	stone = Color3.fromRGB(150, 146, 138),
}

local Carry = {}

-- What everyone has in their hands: { site, item, model, load, count }. `site` is whatever it's for.
Carry.holding = {} :: { [Player]: any }
local holding = Carry.holding

function Carry.body(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and humanoid.Health > 0 then
		return root :: BasePart, humanoid
	end
	return nil, nil
end
local body = Carry.body

-- What each thing looks like in your hands.
local ITEMS = {
	Bucket = { { Vector3.new(1.3, 1.5, 1.5), CFrame.Angles(0, 0, math.pi / 2), C.orange, "Cylinder" }, { Vector3.new(0.1, 1.3, 1.3), CFrame.new(0, 0.62, 0) * CFrame.Angles(0, 0, math.pi / 2), C.wet, "Cylinder" } },
	Trowel = { { Vector3.new(2.6, 0.15, 0.9), CFrame.new(0, -0.5, -0.6), C.metal }, { Vector3.new(0.25, 0.25, 1.6), CFrame.new(0, -0.1, 0), C.orange } },
	Stud = { { Vector3.new(6.5, 0.6, 0.6), CFrame.new(0, -0.3, 0), C.pine } },
	Panel = { { Vector3.new(5.5, 4, 0.2), CFrame.new(0, 0.3, 0), C.drywall } },
	Planks = { { Vector3.new(5, 0.2, 1), CFrame.new(0, -0.3, -0.2), C.oak }, { Vector3.new(5, 0.2, 1), CFrame.new(0.2, -0.08, -0.2), C.oak }, { Vector3.new(5, 0.2, 1), CFrame.new(-0.1, 0.14, -0.2), C.oak } },
	Board = { { Vector3.new(6, 4, 0.25), CFrame.new(0, 0.3, 0), C.board } },
	Corner = { { Vector3.new(0.6, 6, 0.6), CFrame.new(0, 0.6, 0), C.white } },
	Truss = { { Vector3.new(8, 0.5, 0.5), CFrame.new(0, -0.3, 0), C.pine }, { Vector3.new(0.5, 2, 0.5), CFrame.new(0, 0.9, 0), C.pine } },
	Post = { { Vector3.new(0.6, 5.5, 0.6), CFrame.new(0, 0.6, 0), C.white } },
	Beam = { { Vector3.new(6.5, 0.45, 0.6), CFrame.new(0, -0.3, 0), C.white } },
	Rafter = { { Vector3.new(5, 0.4, 0.4), CFrame.new(0, -0.3, 0), C.pine } },
	Rail = { { Vector3.new(5.5, 0.3, 0.3), CFrame.new(0, 1.2, 0), C.white }, { Vector3.new(5.5, 0.3, 0.3), CFrame.new(0, -0.4, 0), C.white }, { Vector3.new(0.3, 1.6, 0.3), CFrame.new(-1.8, 0.4, 0), C.white }, { Vector3.new(0.3, 1.6, 0.3), CFrame.new(1.8, 0.4, 0), C.white } },
	Shingles = { { Vector3.new(2, 0.2, 1.6), CFrame.new(0, -0.3, 0), C.shingle }, { Vector3.new(2, 0.2, 1.6), CFrame.new(0.1, -0.08, 0), C.shingle }, { Vector3.new(2, 0.2, 1.6), CFrame.new(-0.05, 0.14, 0.05), C.shingle } },
	Window = { { Vector3.new(3.4, 3.4, 0.25), CFrame.new(0, 0.3, 0), C.white }, { Vector3.new(2.8, 2.8, 0.35), CFrame.new(0, 0.3, 0), C.glass } },
	Door = { { Vector3.new(3, 5.4, 0.3), CFrame.new(0, 0.3, 0), C.door } },
	Mortar = { { Vector3.new(1.4, 0.2, 1.1), CFrame.new(0, -0.5, -0.5), C.metal }, { Vector3.new(1.1, 0.4, 0.8), CFrame.new(0, -0.2, -0.5), C.wet }, { Vector3.new(0.25, 0.25, 1.4), CFrame.new(0, -0.4, 0.5), C.orange } },
	Block = { { Vector3.new(2.6, 1.4, 1.5), CFrame.new(0, 0, -0.1), C.stone } },
	HalfBlock = { { Vector3.new(1.4, 1.4, 1.5), CFrame.new(0, 0, -0.1), C.stone } },
	PaintCan = { { Vector3.new(1.8, 1.8, 1.8), CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(205, 208, 214), "Cylinder" }, { Vector3.new(0.8, 1.86, 1.86), CFrame.Angles(0, 0, math.pi / 2), C.orange, "Cylinder" } },
	Roller = { { Vector3.new(1.8, 0.7, 0.7), CFrame.new(0, 0.6, -0.8), C.white, "Cylinder" }, { Vector3.new(0.2, 0.2, 1.8), CFrame.new(0, 0.2, 0) * CFrame.Angles(math.rad(25), 0, 0), C.orange } },
}

-- `again` puts the tool back in your hand that you had before you picked this up.
function Carry.drop(player: Player, again: boolean?)
	local held = holding[player]
	if not held then
		return
	end
	holding[player] = nil
	for _, connection in held.connections do
		connection:Disconnect()
	end
	held.model:Destroy()
	player:SetAttribute("Carrying", nil)
	player:SetAttribute("Load", nil)
	player:SetAttribute("CarryCount", nil)
	local _, humanoid = body(player)
	if again and humanoid and held.tool and held.tool.Parent == player:FindFirstChild("Backpack") then
		humanoid:EquipTool(held.tool)
	end
end

-- Uses up one of the things in your hands.
function Carry.use(player: Player, again: boolean?)
	local held = holding[player]
	if not held or held.count <= 1 then
		Carry.drop(player, again)
		return
	end
	for _, piece in held.model:GetChildren() do
		if piece:GetAttribute("Number") == held.count then
			piece:Destroy()
		end
	end
	held.count -= 1
	player:SetAttribute("CarryCount", held.count)
end

-- `color` is what it is made of, if that isn't the usual. `count` is how many of them.
function Carry.take(player: Player, site, item: string, load: number?, color: Color3?, count: number?)
	local root, humanoid = body(player)
	if not root or not humanoid or player:GetAttribute("Carrying") then
		return
	end
	local tool = (player.Character :: Model):FindFirstChildOfClass("Tool")
	humanoid:UnequipTools()
	local model = Instance.new("Model")
	model.Name = "CarriedItem"
	local looks = {}
	for number = 1, count or 1 do
		for _, look in ITEMS[item] do
			table.insert(looks, { look[1], CFrame.new(0, (number - 1) * 0.22, -(number - 1) * 0.32) * look[2], look[3], look[4], number })
		end
	end
	for _, look in looks do
		local new = Instance.new("Part")
		new.Name = "Piece"
		new:SetAttribute("Number", look[5])
		new.CanTouch = false
		new.TopSurface, new.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		new.Material = Enum.Material.SmoothPlastic
		new.Size, new.CFrame, new.Color = look[1], root.CFrame * CFrame.new(0, 0.2, -2.1) * look[2], color or look[3]
		if look[4] then
			new.Shape = Enum.PartType[look[4] :: any]
		end
		new.Anchored, new.CanCollide, new.CanQuery, new.Massless = false, false, false, true
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = root, new
		weld.Parent = new
		new.Parent = model
	end
	model.Parent = root.Parent
	holding[player] = {
		site = site, item = item, model = model, load = load, count = count or 1, tool = tool,
		connections = {
			humanoid.Died:Connect(function()
				Carry.drop(player)
			end),
			(root.Parent :: Instance).ChildAdded:Connect(function(child)
				if child:IsA("Tool") then
					task.defer(humanoid.UnequipTools, humanoid)
				end
			end),
		},
	}
	player:SetAttribute("Load", load)
	player:SetAttribute("CarryCount", if (count or 1) > 1 then count else nil)
	player:SetAttribute("Carrying", item)
end

-- Takes away everything people are carrying for this site.
function Carry.clear(site)
	for player, held in holding do
		if held.site == site then
			Carry.drop(player)
		end
	end
end

Players.PlayerRemoving:Connect(Carry.drop)

return Carry
