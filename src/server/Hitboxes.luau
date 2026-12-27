-- Gives every building piece, tree, rock and ore a hitbox that hugs its shape.
-- Models that come in through Rojo only get a plain box round each piece. On anything slanted, like
-- a roof board, the box's corners stick out and you'd stand on thin air. Roblox can work out the
-- real shape from the mesh, so this does that for the templates once, when the server starts.
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GIVE_UP = 15 -- seconds; anything not ready by then keeps its box
local RESOURCES = { "Oaks", "Stones", "IronOre" } -- folders in ReplicatedStorage.Shared

local HOLLOW = { DoorFrame = true, WindowFrame = true } -- these keep the hole in the middle, and so does anything with Boxes (see Structure)

local Hitboxes = {}

local ready = false

-- Waits until the templates are done. Call this before copying lots of them.
function Hitboxes.wait()
	while not ready do
		task.wait()
	end
end

local function boxed(thing: Instance): boolean
	return thing:IsA("MeshPart") and thing.CollisionFidelity == Enum.CollisionFidelity.Box and thing.MeshId ~= ""
		and not thing:FindFirstAncestorWhichIsA("Accessory") -- leave players' clothes alone
end

local function run()
	local places = { ReplicatedStorage:WaitForChild("Buildings") }
	for _, name in RESOURCES do
		table.insert(places, ReplicatedStorage.Shared:WaitForChild(name))
	end
	table.insert(places, workspace) -- display models, and anything copied before this is done

	-- One snug copy of each mesh.
	local snug: { [string]: MeshPart } = {}
	local asked: { [string]: boolean } = {}
	local waiting, failed = 0, 0
	for _, place in places do
		for _, part in place:GetDescendants() do
			if not boxed(part) or asked[part.MeshId] then
				continue
			end
			local id = part.MeshId
			asked[id] = true
			local shape = if HOLLOW[part:GetAttribute("Kind")] or part:GetAttribute("Boxes")
				then Enum.CollisionFidelity.PreciseConvexDecomposition
				else Enum.CollisionFidelity.Hull
			waiting += 1
			task.spawn(function()
				local ok, made = pcall(AssetService.CreateMeshPartAsync, AssetService, Content.fromUri(id), {
					CollisionFidelity = shape,
				})
				if ok then
					snug[id] = made
				else
					failed += 1
				end
				waiting -= 1
			end)
		end
	end
	local giveUpAt = os.clock() + GIVE_UP
	while waiting > 0 and os.clock() < giveUpAt do
		task.wait()
	end
	if failed + waiting > 0 then
		warn(`{failed + waiting} meshes kept their box hitbox`)
	end

	for _, place in places do
		for _, part in place:GetDescendants() do
			local source = boxed(part) and snug[part.MeshId]
			if source then
				local size = part.Size
				source.TextureID = part.TextureID -- ApplyMesh copies this too
				part:ApplyMesh(source)
				part.Size = size
				if part:GetAttribute("Kind") == "Grass" then
					part.CanCollide = false -- you walk through grass, not on it
				end
			end
		end
	end
end

task.spawn(function()
	local ok, problem = pcall(run)
	if not ok then
		warn("Hitboxes: " .. tostring(problem))
	end
	ready = true -- never hold the game up
end)

return Hitboxes
