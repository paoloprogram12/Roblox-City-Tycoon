local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Style = require(ReplicatedStorage.Shared.UIStyle)
local Panel = require(script.Parent.Panel)
local Art = require(script.Parent.Artwork)
local create = Style.create
local colors = Style.Colors

local BuildMenu = {}
local holder, box
local onPick -- called with the building's name when an unlocked card is clicked

local function label(parent, text, y, size, color)
	return Style.text({
		Text = text,
		TextSize = size,
		TextColor3 = color or colors.White,
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.new(1, 0, 0, size + 6),
		Parent = parent,
	})
end

local function preview(card, name)
	local view = create("ViewportFrame", {
		Name = "Preview",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, if name == "Shack" then 25 else 38),
		Size = UDim2.fromOffset(178, 144),
		Ambient = Color3.fromRGB(190, 181, 176),
		LightDirection = Vector3.new(-1, -2, -2),
		LightColor = Color3.fromRGB(255, 242, 219),
		Parent = card,
	})
	local camera = create("Camera", {
		FieldOfView = 31,
		CFrame = CFrame.lookAt(Vector3.new(24, 15, 44), Vector3.zero),
		Parent = view,
	})
	view.CurrentCamera = camera
	if name == "Shack" then
		task.spawn(function()
			local source = ReplicatedStorage:WaitForChild("ShackPreview")
			local part = create("Part", {
				Anchored = true,
				CFrame = CFrame.Angles(0, math.pi, 0),
				Size = source.Size,
				Color = colors.White,
				Parent = view,
			})
			create("SpecialMesh", {
				MeshType = Enum.MeshType.FileMesh,
				MeshId = source.MeshId,
				TextureId = source.TextureID,
				Parent = part,
			})
		end)
		return
	end

	-- Muted silhouettes distinguish upcoming buildings without promising a final design.
	local function block(x, y, z, w, h, d, hex, tilt)
		create("Part", {
			Anchored = true,
			Size = Vector3.new(w, h, d),
			CFrame = CFrame.new(x, y, z) * CFrame.Angles(0, 0, math.rad(tilt or 0)),
			Color = Color3.fromHex(hex),
			Material = Enum.Material.SmoothPlastic,
			Parent = view,
		})
	end
	if name == "House" then
		block(0, -3, 0, 20, 13, 16, "856D5C")
		block(6, 6, -3, 3, 9, 4, "705846")
		for _, side in {-1, 1} do
			block(side * 5.5, 6, 0, 14, 2, 19, "50423D", -side * 31)
			block(side * 6, -2, 8, 4, 4, 0.5, "382D29")
		end
		block(0, -5, 8, 5, 9, 0.6, "493B34")
	else
		block(0, 0, 0, 17, 22, 13, "79665A")
		for floor = -1, 1 do
			block(0, floor * 7 + 4, 0, 19, 1, 15, "473A34")
			for column = -1, 1 do
				block(column * 5, floor * 7, 6.5, 3, 4, 0.5, "342C29")
			end
		end
	end
end

local function card(parent, name, index, locked)
	local frame = create("Frame", {
		Name = name,
		Position = UDim2.fromOffset(15 + (index - 1) * 192, 16),
		Size = UDim2.fromOffset(178, 244),
		Parent = parent,
	}, {
		Style.corner(14),
		Style.outline(3, if locked then Color3.fromHex("A78C78") else colors.Orange),
	})
	Art.fill(frame, if locked then "443531" else "73432A")
	label(frame, name, 8, 26, if locked then colors.Cream else colors.White)
	preview(frame, name)
	if locked then
		Art.icon(frame, "Lock", UDim2.fromOffset(89, 143), 52)
		label(frame, "Locked", 188, 23, colors.Cream)
	else
		local tag = create("Frame", {
			Name = "Price",
			Position = UDim2.fromOffset(37, 168),
			Size = UDim2.fromOffset(104, 36),
			Parent = frame,
		}, { Style.corner(10), Style.outline(3) })
		Art.fill(tag, "97DE29")
		label(tag, Style.formatMoney(50), 1, 28)
		label(frame, "+$1/s", 208, 22, Color3.fromHex("B1F52E"))

		-- Invisible button over the whole card: clicking it enters build mode.
		local pick = create("TextButton", {
			Name = "Pick",
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Parent = frame,
		})
		pick.Activated:Connect(function()
			if onPick then
				onPick(name)
			end
		end)
	end
end

function BuildMenu.close()
	holder.Visible = false
end

function BuildMenu.toggle()
	if holder.Visible then
		BuildMenu.close()
	else
		Panel.show(holder, box)
	end
end

function BuildMenu.start(pickCallback)
	onPick = pickCallback
	local body
	holder, box, body = Panel.create("BuildMenu", "BUILD", BuildMenu.close)
	local tray = create("Frame", {
		Name = "Buildings",
		Position = UDim2.fromOffset(24, 92),
		Size = UDim2.fromOffset(592, 276),
		Parent = body,
	}, { Style.corner(16), Style.outline(3) })
	Art.fill(tray, "3B2C26")
	card(tray, "Shack", 1, false)
	card(tray, "House", 2, true)
	card(tray, "Apartment", 3, true)
end

return BuildMenu
