-- Testing only: stations on the test plot for trying out ways to build, before there's a real
-- building that uses them. Like the test plot, it's only made in Studio.
--   Stone wall    left of where you arrive      (StoneWall)
--   Steel frame   further left, past the grass  (SteelFrame)
-- Each has a green pad that starts it over. The house has its own (HouseTest).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MapLayout = require(ReplicatedStorage.Shared.MapLayout)
local StepPad = require(script.Parent.StepPad)

if not RunService:IsStudio() then
	return
end
local SteelFrame = require(script.Parent.SteelFrame)
local StoneWall = require(script.Parent.StoneWall)

local function sign(at: Vector3, text: string)
	local post = Instance.new("Part")
	post.Name = "StationSign"
	post.Anchored, post.CanCollide, post.CanQuery, post.Transparency = true, false, false, 1
	post.Size, post.Position = Vector3.one, at
	local gui = Instance.new("BillboardGui")
	gui.Size, gui.MaxDistance = UDim2.fromScale(16, 3), 400
	gui.Parent = post
	local label = Instance.new("TextLabel")
	label.Size, label.BackgroundTransparency = UDim2.fromScale(1, 1), 1
	label.TextScaled, label.Font, label.Text = true, Enum.Font.FredokaOne, text
	label.TextColor3 = Color3.fromRGB(255, 226, 120)
	label.Parent = gui
	local outline = Instance.new("UIStroke")
	outline.Thickness, outline.Color = 3, Color3.fromHex("2E1B0E")
	outline.Parent = label
	post.Parent = workspace
end

local function station(name: string, at: Vector3, pad: Vector3, height: number, make: () -> Model)
	local current: Model? = nil
	local function reset()
		if current then
			current:Destroy()
		end
		current = make()
	end
	reset()
	StepPad.new("Reset" .. name:gsub(" ", ""), at + pad, "RESET " .. name:upper(), "6FBF2A", reset)
	sign(at + Vector3.yAxis * height, name:upper())
end

local STONE = MapLayout.TEST_PLOT + Vector3.new(-46, 1, -34)
station("Stone wall", STONE, Vector3.new(14, 0, -10), 13, function()
	return StoneWall.new(workspace, CFrame.new(STONE), 4, 3)
end)
local STEEL = MapLayout.TEST_PLOT + Vector3.new(-125, 0, -30)
station("Steel frame", STEEL, Vector3.new(18, 0, -14), 24, function()
	return SteelFrame.new(workspace, CFrame.new(STEEL))
end)
