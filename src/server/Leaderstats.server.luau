-- Creates each player's stats when they join.
--   leaderstats (shown in Roblox's built-in player list): Cash, Income
--   Materials (not shown there; our own HUD will show them later): Wood, Brick, Steel
local Players = game:GetService("Players")

local STARTING_CASH = 50 -- enough to build the first Shack

local function addValue(parent: Instance, name: string, startValue: number)
	local value = Instance.new("IntValue")
	value.Name = name
	value.Value = startValue
	value.Parent = parent
	return value
end

local function setUpStats(player: Player)
	-- Roblox only shows this folder in the player list if it is named exactly "leaderstats"
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	addValue(leaderstats, "Cash", STARTING_CASH)
	addValue(leaderstats, "Income", 0) -- dollars per second from all standing buildings
	leaderstats.Parent = player

	local materials = Instance.new("Folder")
	materials.Name = "Materials"
	addValue(materials, "Wood", 0)
	addValue(materials, "Brick", 0)
	addValue(materials, "Steel", 0)
	materials.Parent = player
end

Players.PlayerAdded:Connect(setUpStats)

-- In case a player joined before this script started running
for _, player in Players:GetPlayers() do
	setUpStats(player)
end
