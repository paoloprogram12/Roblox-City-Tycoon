-- Gives each joining player a free plot, and frees it when they leave.
-- The plot itself is built in src/workspace/Plots/Plot.model.json.
local Players = game:GetService("Players")
local plotsFolder = workspace:WaitForChild("Plots")

Players.PlayerAdded:Connect(function(player)
	for _, plot in plotsFolder:GetChildren() do
		if plot:GetAttribute("OwnerUserId") == 0 then
			plot:SetAttribute("OwnerUserId", player.UserId)
			break
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	for _, plot in plotsFolder:GetChildren() do
		if plot:GetAttribute("OwnerUserId") == player.UserId then
			plot:SetAttribute("OwnerUserId", 0)
		end
	end
end)
