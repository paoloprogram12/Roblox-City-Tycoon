-- Takes players to the hub or to their own plot when they ask for it in the menu (client/MainMenu).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapLayout = require(ReplicatedStorage.Shared.MapLayout)

local COOLDOWN = 2
local HEIGHT = 4 -- above the ground, so nobody lands inside it
local SIDEWALK = 2.5 -- from the plot's front edge to the middle of the sidewalk

-- Where you arrive, looking the way you'll want to go. nil and a message if you can't.
local places: { [string]: (Player) -> (CFrame?, string?) } = {}

function places.Hub()
	return CFrame.lookAt(Vector3.new(0, HEIGHT, 8), Vector3.new(0, HEIGHT, 0)), nil
end

-- On the sidewalk in front of your plot, facing it.
function places.Plot(player)
	for _, plot in workspace.Plots:GetChildren() do
		local number = plot:GetAttribute("Number") -- the test plot has none
		if number and plot:GetAttribute("OwnerUserId") == player.UserId then
			local front = MapLayout.plots[number].cframe * CFrame.new(0, HEIGHT, -MapLayout.PLOT / 2 - SIDEWALK)
			return front * CFrame.Angles(0, math.pi, 0), nil
		end
	end
	return nil, "You don't have a plot yet"
end

local travel = Instance.new("RemoteFunction")
travel.Name = "Travel"
travel.Parent = ReplicatedStorage:WaitForChild("Remotes")

local nextTrip: { [Player]: number } = {}

-- Returns a message to show, or nil and where you'll arrive.
travel.OnServerInvoke = function(player: Player, id: any): (string?, CFrame?)
	local place = if typeof(id) == "string" then places[id] else nil
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not place or not humanoid or humanoid.Health <= 0 then
		return nil
	end
	local now = os.clock()
	if now < (nextTrip[player] or 0) then
		return "Slow down!"
	end
	local spot, problem = place(player)
	if not spot then
		return problem
	end
	nextTrip[player] = now + COOLDOWN
	pcall(player.RequestStreamAroundAsync, player, spot.Position, 3)
	if character.Parent and humanoid.Health > 0 then
		character:PivotTo(spot)
	end
	return nil, spot
end

Players.PlayerRemoving:Connect(function(player)
	nextTrip[player] = nil
end)
