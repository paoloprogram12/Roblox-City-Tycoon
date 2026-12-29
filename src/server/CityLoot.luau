-- What you get for smashing the city (see CitySmash): mostly materials, and a little bit of money.
--   Each piece you break yourself has a chance of 1 material.
--   When the whole building is down, there's a bit more for everyone who helped, by how much they did.
-- It should stay below what chopping, mining and rent bring in, or nobody would build a city.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CHANCE = 1 / 3 -- of a material, for a piece you broke
local MOST_PER_HIT = 3 -- however many pieces one hit breaks
local MATERIALS, PER_FLOOR = 2, 1 -- for a whole building, and for every floor after the first
local CASH, CASH_PER_FLOOR = 3, 1
-- How often each material comes up. Towers are mostly concrete and steel.
local SMALL = { Wood = 45, Stone = 35, Metal = 20 }
local TOWER = { Wood = 10, Stone = 50, Metal = 40 }

local rng = Random.new()

local CityLoot = {}

local function pick(data): string
	local weights = if data.small then SMALL else TOWER
	local at = rng:NextNumber(0, weights.Wood + weights.Stone + weights.Metal)
	if at < weights.Wood then
		return "Wood"
	end
	return if at < weights.Wood + weights.Stone then "Stone" else "Metal"
end

-- Gives `count` materials and `cash`, and shows it at `position`.
local function give(player: Player, data, count: number, cash: number, position: Vector3)
	local materials, stats = player:FindFirstChild("Materials"), player:FindFirstChild("leaderstats")
	if not materials or not stats or (count < 1 and cash < 1) then
		return
	end
	local gained: { [string]: number } = {}
	for _ = 1, count do
		local name = pick(data)
		local value = materials:FindFirstChild(name) :: IntValue?
		if value then
			value.Value += 1
			gained[name] = (gained[name] or 0) + 1
		end
	end
	local money = stats:FindFirstChild("Cash") :: IntValue?
	if money and cash > 0 then
		money.Value += cash
	end
	ReplicatedStorage.Remotes.CityFX:FireClient(player, "loot", position, gained, cash)
end

-- Remembers who did how much damage to a building.
function CityLoot.helped(data, player: Player, damage: number)
	data.helped = data.helped or {}
	data.helped[player] = (data.helped[player] or 0) + damage
end

-- A tower that falls on another building: whoever brought down the first one gets the credit.
function CityLoot.passOn(from, to, damage: number)
	local best, most = nil, 0
	for player, done in from.helped or {} do
		if done > most then
			best, most = player, done
		end
	end
	if best then
		CityLoot.helped(to, best, damage)
	end
end

-- One hit broke these pieces (their positions).
function CityLoot.broke(player: Player, data, positions: { Vector3 })
	local count = 0
	for i = 1, math.min(#positions, MOST_PER_HIT) do
		if rng:NextNumber() < CHANCE then
			count += 1
		end
	end
	if count > 0 then
		give(player, data, count, 0, positions[1])
	end
end

-- The whole building is down.
function CityLoot.cleared(data, position: Vector3)
	local total = 0
	for _, damage in data.helped or {} do
		total += damage
	end
	local more = #data.floors - 1
	for player, damage in data.helped or {} do
		if player.Parent == Players then
			local share = damage / total
			give(player, data, math.round((MATERIALS + more * PER_FLOOR) * share), math.round((CASH + more * CASH_PER_FLOOR) * share), position + Vector3.yAxis * 8)
		end
	end
	data.helped = nil
end

return CityLoot
