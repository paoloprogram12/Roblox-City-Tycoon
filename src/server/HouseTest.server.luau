-- Testing only: a spot on the test plot where you can build a whole house by hand (see HouseBuild),
-- with a painting step at the end that real ones don't have yet. Like the test plot, it's only made in Studio.
--   * The green pad starts it over.
--   * The blue pad switches between the small house and the one with a porch.
--   * The orange pad finishes the step you're on, so you can jump to the one you want to try.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MapLayout = require(ReplicatedStorage.Shared.MapLayout)
local StepPad = require(script.Parent.StepPad)

if not RunService:IsStudio() then
	return
end
local HouseBuild = require(script.Parent.HouseBuild)
local HouseDoor = require(script.Parent.HouseDoor)

local GROUND = MapLayout.TEST_PLOT + Vector3.new(46, 1, -34) -- on top of the grass

local templates = ReplicatedStorage:WaitForChild("Buildings")
while not templates:GetAttribute("Ready") do
	task.wait() -- Placement is still loading the meshes
end

local site: Model? = nil
local level = 1
local function reset()
	if site then
		site:Destroy()
	end
	local house = templates[if level == 1 then "House" else "House2"]:Clone()
	house.Name = "TestHouse"
	house:PivotTo(CFrame.new(GROUND))
	HouseDoor.attach(house)
	house.Parent = workspace
	site = house
	HouseBuild.start(house, { paint = true })
end
reset()
-- Far enough away that you do not step on them while building.
StepPad.new("ResetHouse", GROUND + Vector3.new(-32, 0, -10), "RESET HOUSE", "6FBF2A", reset)
StepPad.new("SwitchHouse", GROUND + Vector3.new(-32, 0, 10), "SWITCH LEVEL", "3FA7E0", function()
	level = 3 - level
	reset()
end)
StepPad.new("SkipStep", GROUND + Vector3.new(-32, 0, 0), "SKIP STEP", "F27730", function()
	if site then
		HouseBuild.skip(site)
	end
end)
