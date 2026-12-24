-- The sliding doors of the city's towers. They open for any player close by. Each player's own game
-- moves them, so they're smooth and cost the server nothing.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local EffectKit = require(script.Parent.EffectKit)

local NEAR = 11 -- studs from the middle of the doorway
local SLIDE = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
-- ProSoundEffects, licensed by Roblox for every experience.
local SOUND = { id = "rbxassetid://9116519119", volume = 0.25, length = 0.35, speed = 1.5 }

local CityDoors = {}
local doors: { [BasePart]: { closed: CFrame, open: boolean, middle: Vector3, slide: number } } = {}

local function add(part: Instance)
	local wall = part.Parent
	if not part:IsA("BasePart") or not wall or not wall:IsA("BasePart") then
		return
	end
	local slide = part:GetAttribute("Slide") or 0
	doors[part] = {
		closed = part.CFrame, open = false, slide = slide,
		-- The two doors meet at the edge of the wall.
		middle = wall.CFrame * Vector3.new(-math.sign(slide) * wall.Size.X / 2, -4, 0),
	}
end

local function someoneAt(position: Vector3): boolean
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and (root.Position - position).Magnitude < NEAR then
			return true
		end
	end
	return false
end

function CityDoors.start()
	CollectionService:GetInstanceAddedSignal("CityDoor"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("CityDoor"):Connect(function(part)
		doors[part :: BasePart] = nil
	end)
	for _, part in CollectionService:GetTagged("CityDoor") do
		add(part)
	end
	while true do
		for part, door in doors do
			local open = someoneAt(door.middle)
			if open ~= door.open and part.Anchored then
				door.open = open
				TweenService:Create(part, SLIDE, { CFrame = if open then door.closed * CFrame.new(door.slide, 0, 0) else door.closed }):Play()
				if part.Name == "DoorGlass" and door.slide > 0 and EffectKit.closeEnough(door.middle) then
					EffectKit.play(SOUND, door.middle)
				end
			end
		end
		task.wait(0.1)
	end
end

return CityDoors
