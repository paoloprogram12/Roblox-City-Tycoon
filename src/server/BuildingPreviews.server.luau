-- Keep the card available even when the lot is outside streaming range.
local storage = game:GetService("ReplicatedStorage")
local mesh = storage:WaitForChild("Buildings"):WaitForChild("StarterShack"):WaitForChild("ShackMesh")
local preview = mesh:Clone()
preview.Name = "ShackPreview"
preview.Parent = game:GetService("ReplicatedStorage")
