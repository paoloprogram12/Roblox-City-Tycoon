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

Toolbox.start()
BuildMenu.start()
HUD.start(function()
	Toolbox.close()
	BuildMenu.toggle()
end)
ToolBelt.start({
	onBuckle = function()
		BuildMenu.close()
		Toolbox.toggle()
	end,
	onLockedPouch = function()
		BuildMenu.close()
		Toolbox.open()
	end,
})
