-- Collision groups:
--   "Characters"   every player's character.
--   "SiteBlockers" invisible walls around construction-site props. They block characters,
--                  but nothing in the "Default" group. Mouse clicks (raycasts) and the
--                  placement check (overlap queries) use "Default", so they pass straight
--                  through these walls and still reach the crate and the ground behind it.
--   "Drops"        dropped materials and flying debris: they land on the ground and on each
--                  other, but players walk straight through them instead of tripping on loot.
--   "Ground"       each plot's ground and the baseplate (collides like "Default").
--   "Falling"      loose crowns and temporary fragments only collide with ground.
--   "Logs"         collectible trunk sections rest against the ground and one another.
--   "Rubble"       boards from a collapsing building: they hit the ground, each other and what's
--                  still standing, but never trap or shove a player.
--   "Tenants"      NPCs: they walk on the ground and round walls and trees, but never block players.
-- (CanQuery = false doesn't work here: Roblox ignores it on parts that have CanCollide on.)
local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")

local CollisionGroups = {
	CHARACTERS = "Characters",
	SITE_BLOCKERS = "SiteBlockers",
	DROPS = "Drops",
	GROUND = "Ground",
	FALLING = "Falling",
	LOGS = "Logs",
	RUBBLE = "Rubble",
	TENANTS = "Tenants",
}

for _, name in CollisionGroups do
	if not PhysicsService:IsCollisionGroupRegistered(name) then
		PhysicsService:RegisterCollisionGroup(name)
	end
end
PhysicsService:CollisionGroupSetCollidable(CollisionGroups.SITE_BLOCKERS, "Default", false)
PhysicsService:CollisionGroupSetCollidable(CollisionGroups.SITE_BLOCKERS, CollisionGroups.CHARACTERS, true)
PhysicsService:CollisionGroupSetCollidable(CollisionGroups.DROPS, CollisionGroups.CHARACTERS, false)
PhysicsService:CollisionGroupSetCollidable(CollisionGroups.DROPS, CollisionGroups.SITE_BLOCKERS, false)
for _, other in { "Default", CollisionGroups.CHARACTERS, CollisionGroups.SITE_BLOCKERS, CollisionGroups.DROPS, CollisionGroups.FALLING } do
	PhysicsService:CollisionGroupSetCollidable(CollisionGroups.FALLING, other, false)
	PhysicsService:CollisionGroupSetCollidable(CollisionGroups.LOGS, other, false)
end
PhysicsService:CollisionGroupSetCollidable(CollisionGroups.GROUND, CollisionGroups.SITE_BLOCKERS, false)
for _, other in { CollisionGroups.CHARACTERS, CollisionGroups.SITE_BLOCKERS, CollisionGroups.DROPS, CollisionGroups.FALLING, CollisionGroups.LOGS } do
	PhysicsService:CollisionGroupSetCollidable(CollisionGroups.RUBBLE, other, false)
end

for _, other in { CollisionGroups.CHARACTERS, CollisionGroups.TENANTS, CollisionGroups.DROPS, CollisionGroups.FALLING, CollisionGroups.LOGS, CollisionGroups.RUBBLE } do
	PhysicsService:CollisionGroupSetCollidable(CollisionGroups.TENANTS, other, false)
end

-- The ground: the baseplate and every plot's Ground part (plots are copied at start-up).
local function markGround(instance: Instance)
	if instance:IsA("BasePart") and instance.Name == "Ground" then
		instance.CollisionGroup = CollisionGroups.GROUND
	end
end
local baseplate = workspace:FindFirstChild("Baseplate")
if baseplate and baseplate:IsA("BasePart") then
	baseplate.CollisionGroup = CollisionGroups.GROUND
end
local plots = workspace:WaitForChild("Plots")
for _, descendant in plots:GetDescendants() do
	markGround(descendant)
end
plots.DescendantAdded:Connect(markGround)

local function setGroup(instance: Instance)
	if instance:IsA("BasePart") then
		instance.CollisionGroup = CollisionGroups.CHARACTERS
	end
end

local function onCharacter(character: Model)
	for _, descendant in character:GetDescendants() do
		setGroup(descendant)
	end
	character.DescendantAdded:Connect(setGroup) -- accessories, tools, carried pieces
end

local function onPlayer(player: Player)
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		onCharacter(player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	onPlayer(player)
end

return CollisionGroups
