-- Creates each player's stats when they join.
--   leaderstats (shown in Roblox's built-in player list): Cash, Income
--   Materials (shown in the Toolbox): Wood, Stone, Metal, gathered by clearing your plot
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
	addValue(materials, "Stone", 0)
	addValue(materials, "Metal", 0)
	materials.Parent = player
end

Players.PlayerAdded:Connect(setUpStats)

-- In case a player joined before this script started running
for _, player in Players:GetPlayers() do
	setUpStats(player)
end
