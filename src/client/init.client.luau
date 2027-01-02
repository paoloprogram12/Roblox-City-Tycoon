-- Client entry point: starts all of the game's UI.
-- Each piece lives in its own ModuleScript next to this file.
local StarterGui = game:GetService("StarterGui")

-- Hide Roblox's default backpack bar; our tool belt replaces it.
-- (This can fail for a moment while Roblox's own UI loads, so retry a few times.)
for _ = 1, 10 do
	local ok = pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Backpack, false)
	if ok then
		break
	end
	task.wait(0.5)
end

local HUD = require(script.HUD)
local Toolbox = require(script.Toolbox)
local ToolBelt = require(script.ToolBelt)

local BuildMenu = require(script.BuildMenu)
local MainMenu = require(script.MainMenu)
local BuildMode = require(script.BuildMode)
local RoadMode = require(script.RoadMode)
local TenantUI = require(script.TenantUI)
local ShopUI = require(script.ShopUI)
local HiringUI = require(script.HiringUI)
task.spawn(function()
	require(script.AreaEffects) -- rings from tools that hit several things at once
	require(script.CartUI).start() -- your wheelbarrow
end)
require(script.CarryPose) -- arms-out pose for anyone carrying construction pieces
require(script.SiteEffects) -- sounds, particles and animations for building
require(script.HarvestEffects) -- trees falling, rocks bursting, materials flying to you

Toolbox.start()
BuildMode.init()
RoadMode.init()
BuildMenu.start(function(buildingId)
	-- Picking a building in the menu switches to the overhead build camera.
	BuildMenu.close()
	Toolbox.close()
	BuildMode.start(buildingId)
end, function(roadId)
	BuildMenu.close()
	Toolbox.close()
	RoadMode.start(roadId)
end)
local buildButton = HUD.start(function()
	MainMenu.close()
	Toolbox.close()
	TenantUI.close()
	ShopUI.close()
	HiringUI.close()
	BuildMenu.toggle()
end)
-- the hub and your plot
task.spawn(MainMenu.start, buildButton, function()
	BuildMenu.close()
	Toolbox.close()
	TenantUI.close()
	ShopUI.close()
	HiringUI.close()
end)
ToolBelt.start({
	onBuckle = function()
		MainMenu.close()
		BuildMenu.close()
		TenantUI.close()
		ShopUI.close()
		HiringUI.close()
		Toolbox.toggle()
	end,
	onLockedPouch = function()
		MainMenu.close()
		BuildMenu.close()
		TenantUI.close()
		ShopUI.close()
		HiringUI.close()
		Toolbox.open()
	end,
})

-- Messages from the server, like the rent you got while you were away.
task.spawn(function()
	local notice = game:GetService("ReplicatedStorage"):WaitForChild("Remotes"):WaitForChild("Notice") :: RemoteEvent
	notice.OnClientEvent:Connect(HUD.toast)
end)
task.spawn(require(script.CameraView).start) -- V cycles third person, shift lock, first person
task.spawn(require(script.Sprint).start) -- hold Shift
task.spawn(require(script.Mountains).start) -- round the edge of the map
task.spawn(require(script.ConstructionUI).start)
task.spawn(require(script.DemolitionUI).start) -- tearing down your own buildings
task.spawn(require(script.CitySmashUI).start) -- smashing the city's buildings
task.spawn(require(script.CityDoors).start) -- the towers' sliding doors
task.spawn(require(script.RoadWork).start) -- digging and packing the roads you painted
task.spawn(require(script.WallWork).start) -- raising walls (only on the test plot for now)
task.spawn(require(script.HouseWork).start) -- the other steps of building a house
task.spawn(require(script.PaintWork).start) -- painting your buildings
task.spawn(require(script.StoneWork).start) -- laying stone blocks (test plot)
task.spawn(require(script.SteelWork).start) -- the crane and steel frames (test plot)
task.spawn(require(script.HarvestUI).start) -- chopping and mining with the axe and pickaxe
-- choosing who lives in your buildings
task.spawn(TenantUI.start, function()
	MainMenu.close()
	BuildMenu.close()
	ShopUI.close()
	HiringUI.close()
	Toolbox.close()
end)
-- the vendor and his shop
task.spawn(ShopUI.start, function()
	MainMenu.close()
	BuildMenu.close()
	Toolbox.close()
	TenantUI.close()
	HiringUI.close()
end)
-- the hiring office
task.spawn(HiringUI.start, function()
	MainMenu.close()
	BuildMenu.close()
	Toolbox.close()
	TenantUI.close()
	ShopUI.close()
end)
