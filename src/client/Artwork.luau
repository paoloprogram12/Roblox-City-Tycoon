-- Native illustrations and static tool previews share a 64-unit canvas.
local Style = require(game.ReplicatedStorage.Shared.UIStyle)
local ToolShapes = require(game.ReplicatedStorage.Shared.ToolShapes)
local ToolIcons = game.ReplicatedStorage.Shared:WaitForChild("ToolIcons")
local Art = {}

-- Keep the palette at the midpoint, with a soft falloff and no glossy band.
local SHADE = 0.05
function Art.fill(object, color)
	local base = Color3.fromHex(color)
	object.BackgroundColor3 = Color3.new(1, 1, 1)
	Style.create("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(base:Lerp(Color3.new(1, 1, 1), SHADE), base:Lerp(Color3.new(), SHADE)),
		Parent = object,
	})
	return object
end

local function piece(parent, x, y, w, h, radius, color, stroke, angle)
	local part = Style.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		Rotation = angle or 0,
		BorderSizePixel = 0,
		Parent = parent,
	}, {Style.corner(radius)})
	if stroke then Style.outline(stroke).Parent = part end
	-- Keep small icon facets crisp.
	part.BackgroundColor3 = Color3.fromHex(color)
	return part
end

local function previewTool(root, source)
	-- The focus and distance fit the projected mesh vertices at this angle and 12° FOV.
	local view = Style.create("ViewportFrame", {
		Name = "ToolPreview", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1),
		Ambient = Color3.fromRGB(201, 201, 210), LightColor = Color3.fromRGB(255, 248, 229),
		LightDirection = Vector3.new(0.5, -1, -0.8), Parent = root,
	})
	local mesh = source:Clone()
	mesh.CFrame = CFrame.Angles(0, 0, -math.rad(source:GetAttribute("Turn")))
		* CFrame.Angles(math.rad(9), math.rad(-10), 0) * CFrame.Angles(0, math.pi, 0)
	mesh.Parent = view
	view.CurrentCamera = Style.create("Camera", {
		FieldOfView = 12, Parent = view,
		CFrame = CFrame.new(source:GetAttribute("FocusX"), source:GetAttribute("FocusY"), source:GetAttribute("Distance")),
	})
end

function Art.icon(parent, id, position, size)
	local root = Style.create("Frame", {
		Name = id, BackgroundTransparency = 1, Position = position,
		AnchorPoint = Vector2.new(0.5,0.5), Size = UDim2.fromOffset(64,64), Parent = parent,
	}, {Style.create("UIScale", {Scale = size / 64})})
	local function draw(...)
		return piece(root, ...)
	end
	local silver = "ACA9BA"
	local honey = "D7842B"
	local shape = ToolShapes[id]
	local source = ToolIcons:FindFirstChild(if id == "Hammer" then "HammerAndNails" else id)
	if source then
		previewTool(root, source)
	elseif shape then
		-- Every outline first, then every fill, so no line crosses the tool.
		root.Rotation = shape.turn
		for _, stroke in {2.5, false} do
			for _, look in ipairs(shape) do
				draw(look[1],look[2],look[3],look[4],look[7],string.gsub(look[5],"*",""),stroke or nil,look[8])
			end
		end
	elseif id == "Buildings" then
		draw(32,39,42,36,4,"ECA355",3)
		draw(32,28,36,17,3,"ECA355")
		-- Both outlines first, then both fills, so no line crosses the top of the roof.
		for _, stroke in {3, false} do
			for _, side in {-1, 1} do
				draw(32+side*11.5,20,37,10,3,"C54B32",stroke or nil,side*38)
			end
		end
		draw(25,45,13,23,2,"894528",3)
		draw(43,40,12,13,2,"ABE1EA",3)
		draw(32,58,52,6,2,"F8D594",2)
	elseif id == "Roads" then
		root.Rotation = 24
		draw(32,32,39,54,5,"DDD6C8",3)
		draw(32,32,29,54,2,"525463")
		for _, y in {14,32,50} do draw(32,y,4,11,1,"FFCF58") end
	elseif id == "Menu" then
		for _, y in {15,32,49} do draw(32,y,46,9,4,"FFF0CA",2.5) end
	elseif id == "City" then
		-- Three towers with lit windows.
		draw(14,42,20,34,3,"C9B8F0",3)
		draw(50,38,20,42,3,"C9B8F0",3)
		draw(32,31,24,56,3,"F4ECFF",3)
		for _, y in {14,27,40} do
			for _, x in {27,37} do draw(x,y,5,7,1,"FFB83D") end
		end
		for _, spot in {{13,36},{13,48},{51,28},{51,40}} do draw(spot[1],spot[2],5,6,1,"7B5BC0") end
		draw(32,60,56,5,2,"F8D594",2)
	elseif id == "Brush" then
		root.Rotation = 32
		draw(32,43,12,34,5,"DA8539",3)
		draw(32,17,36,24,4,"FFCD71",3)
		draw(32,30,36,12,3,silver,3)
		for _, x in {24,32,40} do draw(x,11,3,12,1,"C77836") end
	elseif id == "Box" then
		draw(32,32,47,42,4,"FFCF58",3)
		draw(32,32,32,27,2,"84502D",2)
		for _, x in {9,55} do
			for _, y in {11,53} do draw(x,y,12,12,2,"FFF0CA",2) end
		end
	elseif id == "Erase" then
		root.Rotation = 38
		draw(32,32,33,53,6,"FF9370",3)
		draw(32,44,33,27,4,"FFEDC4",3)
		draw(32,33,33,9,2,silver,2)
	elseif id == "Lock" then
		draw(32,24,34,40,17,silver,3)
		draw(32,25,18,26,9, "41241B",2)
		draw(32,43,50,33,7, "FAC833",3)
		draw(32,41,12,12,6, "281511")
		draw(32,48,6,10,2, "281511")
	elseif id == "Lantern" then
		draw(32,12,17,19,9,"77442A",3)
		draw(32,12,8,10,4,"39261A")
		draw(32,37,36,41,5,"70401F",3)
		draw(32,36,27,30,4,"FFA92E",2)
		draw(32,36,19,23,4,"FFE767")
		draw(30,35,10,16,5,"FFF7BB")
		draw(32,18,42,10,4,"996139",3)
		draw(32,56,42,9,3,"77442A",3)
		draw(30,16,31,3,1,"D69852")
	elseif id == "Crate" then
		draw(32,33,52,49,4,"C67531",3)
		draw(32,33,39,36,1,"87451E",2)
		draw(32,33,8,36,1,"AD5B23")
		draw(32,33,8,52,2,"E59844",2,46)
		for _, x in {11,53} do
			for _, y in {14,52} do draw(x,y,4,4,2,silver,1) end
		end
	elseif id == "Wood" then
		root.Rotation = -22
		draw(32,32,55,29,3,honey,2)
		draw(11,32,14,29,3, "CA7326",1)
		draw(39,26,38,2,1, "C06316")
		draw(35,36,23,2,1, "A44C10")
		draw(11,32,8,15,4, "D67820",1)
	elseif id == "Brick" then
		for _, pos in {{18,42},{46,42},{32,23}} do
			draw(pos[1],pos[2],27,19,2, "DF6533",1.5)
			draw(pos[1],pos[2]-5,23,4,1, "FB9751")
		end
	elseif id == "Stone" then
		-- A small heap of grey rocks.
		for _, rock in {{20,44,26,20},{44,44,26,22},{32,26,28,22}} do
			draw(rock[1],rock[2],rock[3],rock[4],8, "8E93A3",2)
			draw(rock[1]-3,rock[2]-5,rock[3]-12,5,2, "B9BDC9")
		end
	elseif id == "Axe" then
		root.Rotation = 36
		-- Hickory handle with a shadow under the head.
		draw(26,34,12,59,4,"924815",3)
		draw(25,38,9,44,3,"D57B27")
		draw(23,41,3,32,1,"F7AC4A")
		draw(26,27,12,7,1,"763613")

		-- Forged cheek with a broad, polished cutting edge.
		draw(29,17,27,13,3,"554F61",3)
		draw(40,16,18,15,3,"554F61",3,-9)
		draw(41,20,18,14,3,"554F61",3,17)
		draw(50,18,10,25,4,"858093",3)
		draw(29,17,27,13,3,"554F61")
		draw(40,16,18,15,3,"777185",nil,-9)
		draw(41,20,18,14,3,"554F61",nil,17)
		draw(30,15,27,10,2,"858093")
		draw(40,15,17,13,2,"858093",nil,-9)
		draw(40,20,16,9,2,"858093",nil,17)
		draw(26,12,15,3,1,"C4BDCC")
		draw(50,18,10,25,4,"A69EAE")
		draw(51,17,8,22,3,"D8D2DE")
		draw(53,16,3,17,2,"F5F1FA")
		draw(18,17,5,12,2,"A69EAE")
		draw(18,14,5,5,2,"E5DFEA")
	elseif id == "Pickaxe" then
		root.Rotation = 35
		draw(32,35,12,57,4,"924815",3)
		draw(31,39,9,42,3,"D57B27")
		draw(29,41,3,32,1,"F7AC4A")
		draw(32,25,12,7,1,"763613")

		-- A shallow bend with one rounded end on each side.
		for _, side in {-1, 1} do
			local shoulder = 32 + side * 10
			local tip = 32 + side * 20
			draw(shoulder,16,21,11,6,"554F61",2.5,side*10)
			draw(tip,20,16,8,4,"554F61",2.5,side*28)
			draw(shoulder,16,21,11,6,"554F61",nil,side*10)
			draw(tip,20,16,8,4,"858093",nil,side*28)
			draw(shoulder,15,20,8,4,"A69EAE",nil,side*10)
			draw(tip,19,15,5,3,"C4BDCC",nil,side*28)
			draw(shoulder,13,14,3,2,"E5DFEA",nil,side*10)
		end
		-- Raised socket where the handle meets the head.
		draw(32,15,15,16,3,"554F61",2)
		draw(32,13,15,12,3,"858093")
		draw(32,10,13,5,2,"C4BDCC")
	elseif id == "Key" then
		draw(32,39,12,40,3,"F6AE29",3)
		draw(39,53,19,10,2,"F6AE29",3)
		draw(38,41,17,8,2,"F6AE29",3)
		draw(32,39,12,39,2,"FAC833")
		draw(30,41,4,29,2,"FFEF91")
		draw(32,18,32,31,15,"FAC833",3)
		draw(32,17,14,13,7,"8E1F14",3)
		draw(23,9,10,4,2,"FFF1A6",nil,-38)
	elseif id == "Crowbar" then
		root.Rotation = 30
		-- A continuous outline around the bend and the flared pry end.
		local function profile(stroke)
			draw(25,37,11,44,4,"92291C",stroke)
			draw(25,57,14,11,3,"777185",stroke)
			draw(25,17,11,18,3,"777185",stroke)
			draw(33,11,25,11,3,"777185",stroke,5)
			draw(44,14,12,12,2,"777185",stroke,28)
		end
		profile(2.8)
		profile(nil)
		draw(24,37,8,31,2,"DF442B")
		draw(22,37,3,25,1,"FF966C")
		draw(25,22,11,4,1,"554F61")
		draw(23,14,6,11,2,"C4BDCC")
		draw(32,9,22,6,2,"D8D2DE",nil,5)
		draw(31,8,15,2,1,"F5F1FA",nil,5)
		draw(44,13,12,9,2,"C4BDCC",nil,28)
		draw(49,16,3,12,1,"F5F1FA",nil,28)
		draw(47,15,7,3,1,"2E1B0E",nil,28)
		draw(25,57,14,6,2,"C4BDCC")
		draw(25,61,14,3,1,"F5F1FA")
	elseif id == "Steel" or id == "Metal" then
		root.Rotation = -18
		draw(32,32,52,32,4,silver,2)
		draw(32,22,48,10,2, "DEDDE5")
		draw(15,37,17,22,3, "7F7C8B",1)
	elseif id == "PowerDrill" or id == "NailGun" then
		draw(40,43,13,31,4, "564D5A",2,12)
		draw(14,23,22,7,2,silver,2)
		draw(22,23,11,16,3, "544A58",2)
		draw(41,23,32,24,5, "F59027",2)
		if id == "NailGun" then
			draw(24,40,10,32,2,silver,2,-27)
		else
			draw(38,55,27,10,3, "F59027",2)
		end
	elseif id == "WreckingBall" then
		draw(32,13,9,24,4,silver,2)
		draw(32,38,44,44,22, "686377",3)
		draw(23,29,11,6,3,silver,nil,-36)
	elseif id == "Mailbox" then
		draw(30,50,9,24,2,"D7842B",3)
		draw(33,29,50,28,10,"D9D9E2",3)
		draw(19,30,20,25,9,"B4B4C2",2)
		draw(18,30,10,3,1,"6E6C7C")
		draw(42,18,4,24,1,"C9402E",2.5)
		draw(48,9,16,11,2,"E63F2B",2.5)
	elseif id == "Wrench" then
		draw(32,37,10,43,5, "F8C4A3")
		draw(32,16,25,25,13, "F8C4A3")
		draw(32,8,12,18,4, "A52B1A")
		draw(32,52,5,5,3, "AD3020")
	elseif id == "Sledgehammer" then
		root.Rotation = 32
		draw(32,39,12,48,4,"98491E",3)
		draw(32,17,52,22,3,"676170",3)
		draw(32,17,13,22,2,"E44B1C")
	else
		-- One forged head with a broad crown and a recessed neck.
		root.Rotation = 33
		draw(32,40,16,46,4,"924815",3)
		draw(30,42,11,37,3,"D57B27")
		draw(28,41,4,32,2,"EE9A3A")
		draw(32,26,16,8,2,"6D3415")

		-- Overlap the two cheeks with the crown for a continuous silhouette.
		draw(32,14,49,18,6,"554F61",3)
		draw(14,18,14,20,4,"554F61",3)
		draw(50,18,14,20,4,"554F61",3)
		draw(32,13,48,16,5,"A69EAE")
		draw(14,17,13,20,3,"858093")
		draw(50,17,13,20,3,"858093")
		draw(32,10,41,12,4,"C4BDCC")
		draw(32,7,36,4,2,"E5DFEA")
		draw(11,16,5,17,2,"D8D2DE")
		draw(53,18,6,17,2,"655F72")
		draw(32,19,26,5,2,"777185")
	end
	return root
end

return Art
