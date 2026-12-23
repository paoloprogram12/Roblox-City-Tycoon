-- Shift is for sprinting (client/Sprint), so turn off Roblox's own shift lock, which uses the same
-- key. Ours is on V (client/CameraView). Only the server is allowed to change this.
local Players = game:GetService("Players")

local function turnOff(player: Player)
	player.DevEnableMouseLock = false
end
Players.PlayerAdded:Connect(turnOff)
for _, player in Players:GetPlayers() do
	turnOff(player)
end
