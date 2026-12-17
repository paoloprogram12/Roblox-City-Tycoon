-- Collision groups:
--   "Characters"   every player's character.
--   "SiteBlockers" invisible walls around construction-site props. They block characters,
--                  but nothing in the "Default" group. Mouse clicks (raycasts) and the
--                  placement check (overlap queries) use "Default", so they pass straight
--                  through these walls and still reach the crate and the ground behind it.
-- (CanQuery = false doesn't work here: Roblox ignores it on parts that have CanCollide on.)
local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")

local CollisionGroups = {
	CHARACTERS = "Characters",
	SITE_BLOCKERS = "SiteBlockers",
}

for _, name in { CollisionGroups.CHARACTERS, CollisionGroups.SITE_BLOCKERS } do
	if not PhysicsService:IsCollisionGroupRegistered(name) then
		PhysicsService:RegisterCollisionGroup(name)
	end
end
PhysicsService:CollisionGroupSetCollidable(CollisionGroups.SITE_BLOCKERS, "Default", false)
PhysicsService:CollisionGroupSetCollidable(CollisionGroups.SITE_BLOCKERS, CollisionGroups.CHARACTERS, true)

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
