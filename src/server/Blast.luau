-- Hits that reach further than what you aimed at: dynamite, and every tool from level 8 up.
-- Used for the city (CitySmash), your own buildings (Demolition), gathering and building.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FUSE = 0.9 -- seconds before dynamite goes off

local Blast = {}

-- To everyone: where, how far it reaches (studs) and the color of the ring. See client/AreaEffects.
local fx = Instance.new("RemoteEvent")
fx.Name = "AreaFX"
local remotes = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
remotes.Name = "Remotes"
remotes.Parent = ReplicatedStorage
fx.Parent = remotes

function Blast.ring(at: Vector3, reach: number, entry: any)
	fx:FireAllClients(at, reach, entry.glow or "FFFFFF")
end

function Blast.nearest(part: BasePart, to: Vector3): Vector3
	local half = part.Size / 2
	return part.CFrame:PointToWorldSpace(part.CFrame:PointToObjectSpace(to):Max(-half):Min(half))
end
local nearest = Blast.nearest

-- Is any of this part within `reach` of the spot?
function Blast.near(part: BasePart, at: Vector3, reach: number): boolean
	return (nearest(part, at) - at).Magnitude <= reach
end

-- Where a hit with this tool lands. Dynamite is stuck on first, and this waits until it goes off.
function Blast.wait(part: BasePart, root: BasePart, entry: any): Vector3
	local at = nearest(part, root.Position)
	if entry.fuse then
		local stick = Instance.new("Part")
		stick.Name = "Dynamite"
		stick.Shape = Enum.PartType.Cylinder
		stick.Size = Vector3.new(1.6, 0.55, 0.55)
		stick.Color, stick.Material = Color3.fromRGB(216, 65, 47), Enum.Material.SmoothPlastic
		stick.Anchored, stick.CanCollide, stick.CanQuery, stick.CanTouch = true, false, false, false
		stick.CFrame = CFrame.lookAt(at, root.Position) * CFrame.new(0, 0, -0.3) * CFrame.Angles(0, 0, math.rad(80))
		local spark = Instance.new("Sparkles")
		spark.SparkleColor = Color3.fromRGB(255, 200, 80)
		spark.Parent = stick
		stick.Parent = workspace
		task.wait(FUSE)
		stick:Destroy()
		local city = ReplicatedStorage.Remotes:FindFirstChild("CityFX") :: RemoteEvent?
		if city then
			city:FireAllClients("blast", at)
		end
	end
	Blast.ring(at, entry.blast, entry)
	return at
end

return Blast
