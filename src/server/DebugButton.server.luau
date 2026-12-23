-- Debug only: a button in the middle of the spawn that gives free materials on every step.
-- It is only made while testing in Studio, so it never appears in the published game.
local RunService = game:GetService("RunService")

local StepPad = require(script.Parent.StepPad)

if not RunService:IsStudio() then
	return
end

local AMOUNT = 25 -- of each material, per step

local spawnPad = workspace:FindFirstChildWhichIsA("SpawnLocation") or workspace:WaitForChild("SpawnLocation")
local ground = spawnPad.Position + Vector3.new(0, spawnPad.Size.Y / 2, 0)

StepPad.new("DebugButton", ground, "DEBUG: +" .. AMOUNT .. " materials", "F27730", function(player)
	local materials = player:FindFirstChild("Materials")
	for _, value in if materials then materials:GetChildren() else {} do
		if value:IsA("IntValue") then
			value.Value += AMOUNT
		end
	end
end)
