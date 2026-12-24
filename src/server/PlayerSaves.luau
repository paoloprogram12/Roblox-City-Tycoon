-- Keeps each player's save in a DataStore. What's in a save is decided in Cities.server.
--
--   * A save is locked while a server uses it, so two servers can never overwrite each other
--     (when someone hops from one to another, the new one waits for the old one to finish).
--   * If a save can't be read, nothing is ever written: a bad connection can't erase a city.
--   * Studio has its own saves, so testing never touches a real player's. If Studio isn't allowed to
--     use DataStores, saves only last until you press Stop.
--     (Turn it on in Game Settings > Security > Enable Studio Access to API Services.)
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")

local NAME = if RunService:IsStudio() then "Cities_Studio" else "Cities"
local TRIES = 5
local LOCK_WAIT = 5 -- seconds between tries while another server has the save
local LOCK_GIVE_UP = if RunService:IsStudio() then 0 else 40 -- after this the other server must have crashed
local LOCK_OLD = 300 -- a lock nobody renewed for this long doesn't count
local BIGGEST = 3900000 -- letters; Roblox's limit is 4 million

local PlayerSaves = {}
PlayerSaves.onlyMemory = false

local server = HttpService:GenerateGUID(false)
local store = nil
local memory: { [string]: string } = {}

local function keyOf(userId: number): string
	return "Player_" .. userId
end

local function blocked(problem: string): boolean
	return string.find(problem, "API access is not enabled", 1, true) ~= nil
		or string.find(problem, "not allowed", 1, true) ~= nil
		or string.find(problem, "StudioAccessToApis", 1, true) ~= nil
		or string.find(problem, "must publish", 1, true) ~= nil
end

local function useMemory(problem: string)
	if not PlayerSaves.onlyMemory then
		PlayerSaves.onlyMemory = true
		warn("Saves only last until you press Stop. To keep them, turn on Game Settings > Security > Enable Studio Access to API Services. (" .. problem .. ")")
	end
end

-- change(old) returns what to write, or nil to write nothing. Returns false if Roblox didn't answer.
local function update(userId: number, change: (any) -> any): boolean
	local key = keyOf(userId)
	for try = 1, TRIES do
		if PlayerSaves.onlyMemory then
			local old = memory[key]
			local new = change(if old then HttpService:JSONDecode(old) else nil)
			if new then
				memory[key] = HttpService:JSONEncode(new)
			end
			return true
		end
		local ok, problem = pcall(function()
			store = store or DataStoreService:GetDataStore(NAME)
			store:UpdateAsync(key, function(old)
				local new = change(old)
				if new == nil then
					return nil
				end
				return new, { userId }
			end)
		end)
		if ok then
			return true
		elseif RunService:IsStudio() and blocked(tostring(problem)) then
			useMemory(tostring(problem))
			continue
		end
		warn(`Save of {userId}, try {try}: {problem}`)
		task.wait(2 ^ try / 2)
	end
	return false
end

-- Reads and locks a player's save. Returns true and the save (nil for a new player), or false.
function PlayerSaves.load(player: Player): (boolean, any)
	local started = os.clock()
	while player.Parent do
		local found, taken = nil, false
		local force = os.clock() - started >= LOCK_GIVE_UP
		local ok = update(player.UserId, function(old)
			local lock = old and old.lock
			taken = lock ~= nil and lock.server ~= server and os.time() - lock.at < LOCK_OLD and not force
			if taken then
				return nil
			end
			found = old and old.city
			return { city = found, lock = { server = server, at = os.time() } }
		end)
		if not ok then
			return false, nil
		elseif not taken then
			return true, found
		end
		task.wait(LOCK_WAIT)
	end
	return false, nil
end

-- Writes a save. `done` also unlocks it, when the player leaves. False if it couldn't be written.
function PlayerSaves.save(userId: number, city: any, done: boolean): boolean
	if #HttpService:JSONEncode(city or {}) > BIGGEST then
		warn(`The save of {userId} is too big`)
		return false
	end
	local lost = false
	local ok = update(userId, function(old)
		local lock = old and old.lock
		lost = lock ~= nil and lock.server ~= server
		if lost then
			return nil -- another server has it now, and theirs is newer
		end
		return { city = city, lock = if done then nil else { server = server, at = os.time() } }
	end)
	return ok and not lost
end

return PlayerSaves
