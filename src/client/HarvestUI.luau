-- Chopping and mining controls.
-- With an axe or pickaxe out, the tree / rock / ore you're looking at is outlined (on touch
-- screens: the closest one), if the tool can clear it, with a
-- hint above it ("Click to chop", "Move closer"...) and a health bar once it's been hit.
-- Clicking (or tapping) swings; the hit is sent to the server at the moment of impact.
-- (E stays free for picking up drops and for the construction site.)
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ResourceCatalog = require(ReplicatedStorage.Shared.ResourceCatalog)
local ToolCatalog = require(ReplicatedStorage.Shared.ToolCatalog)
local PlotGrid = require(ReplicatedStorage.Shared.PlotGrid)
local Reach = require(ReplicatedStorage.Shared.Reach)
local UIStyle = require(ReplicatedStorage.Shared.UIStyle)
local Aim = require(script.Parent.Aim)
local RoadWork = require(script.Parent.RoadWork)
local ToolSwing = require(script.Parent.ToolSwing)

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local harvestRemote = remotes:WaitForChild("Harvest") :: RemoteEvent

local LOOK_RANGE = 14 -- outline things this close, even if out of reach (to say "Move closer")
local SCAN_EVERY = 0.1
local MESSAGE_TIME = 1.4

local HarvestUI = {}

local target: Model? = nil
local targetReady = false
local message, messageUntil = nil, 0

------------------------------------------------------------------------------------------
-- Outline + hint
------------------------------------------------------------------------------------------

local highlight = Instance.new("Highlight")
highlight.Name = "HarvestTarget"
highlight.FillTransparency = 1
highlight.OutlineColor = Color3.fromRGB(255, 244, 214)
highlight.OutlineTransparency = 0.25
highlight.DepthMode = Enum.HighlightDepthMode.Occluded

-- The hint floats at this point (moved to whatever is targeted).
local anchor = Instance.new("Attachment")
anchor.Name = "HarvestHintAnchor"
anchor.Parent = workspace.Terrain

local hint = Instance.new("BillboardGui")
hint.Name = "HarvestHint"
hint.Size = UDim2.fromOffset(190, 46)
hint.AlwaysOnTop = true
hint.LightInfluence = 0
hint.Enabled = false
hint.ResetOnSpawn = false
local hintText = UIStyle.text({
	Text = "",
	TextSize = 20,
	Stroke = 2.5,
	Size = UDim2.new(1, 0, 0, 24),
	Parent = hint,
})
local bar = Instance.new("Frame")
bar.Name = "Health"
bar.AnchorPoint = Vector2.new(0.5, 0)
bar.Position = UDim2.new(0.5, 0, 0, 28)
bar.Size = UDim2.fromOffset(110, 12)
bar.BackgroundColor3 = Color3.fromRGB(45, 26, 20)
bar.Parent = hint
UIStyle.corner(6).Parent = bar
local stroke = Instance.new("UIStroke")
stroke.Thickness = 2
stroke.Color = Color3.fromRGB(45, 26, 20)
stroke.Parent = bar
local fill = Instance.new("Frame")
fill.Name = "Fill"
fill.BackgroundColor3 = Color3.fromRGB(151, 222, 41)
fill.Size = UDim2.fromScale(1, 1)
fill.Parent = bar
UIStyle.corner(6).Parent = fill

------------------------------------------------------------------------------------------
-- Finding what to hit
------------------------------------------------------------------------------------------

local function myResources(): Instance?
	local plot = PlotGrid.plotOf(player)
	return plot and plot:FindFirstChild("Resources")
end

-- The catalog entry of the gathering tool in hand (axe / pickaxe), if any.
local function gatherTool(): (Tool?, any)
	local character = player.Character
	local tool = character and character:FindFirstChildOfClass("Tool")
	local entry = tool and ToolCatalog.byId[tool:GetAttribute("ToolId")]
	if entry and entry.gathers then
		return tool, entry
	end
	return nil, nil
end

local function solidParts(model: Model): { BasePart }
	local list = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.CanCollide then
			table.insert(list, part)
		end
	end
	return list
end

local function scan()
	local _, entry = gatherTool()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local folder = myResources()
	if not entry or not root or not folder then
		target, targetReady = nil, false
		return
	end
	if Aim.active then
		-- Exactly what the dot is on, or nothing.
		target, targetReady = nil, false
		local model: Instance? = Aim.part()
		while model and model.Parent ~= folder do
			model = model.Parent
		end
		if not model or model:GetAttribute("Broken") or not entry.gathers[model:GetAttribute("Kind")] then
			return
		end
		local offset = ((model :: Model):GetPivot().Position - root.Position) * Vector3.new(1, 0, 1)
		if offset.Magnitude <= LOOK_RANGE + 6 then
			target = model :: Model
			targetReady = Reach.check(root, solidParts(model :: Model), Reach.HARVEST)
		end
		return
	end
	local best, bestScore, bestReady = nil, math.huge, false
	for _, model in folder:GetChildren() do
		local kind = model:GetAttribute("Kind")
		if not entry.gathers[kind] or model:GetAttribute("Broken") then
			continue
		end
		local offset = (model:GetPivot().Position - root.Position) * Vector3.new(1, 0, 1)
		local distance = offset.Magnitude
		if distance > LOOK_RANGE + 6 then
			continue
		end
		local ok = Reach.check(root, solidParts(model), Reach.HARVEST)
		-- Prefer things you can hit right now, then whatever is closest / most in front.
		local facing = if distance > 0.01 then root.CFrame.LookVector:Dot(offset.Unit) else 1
		local score = distance - facing * 3 + (if ok then 0 else 1000)
		if score < bestScore and (ok or distance <= LOOK_RANGE) then
			best, bestScore, bestReady = model, score, ok
		end
	end
	target, targetReady = best, bestReady
end

local function refreshHint()
	local current = target
	if not current or not current.Parent then
		highlight.Parent = nil
		hint.Enabled = false
		return
	end
	local kindName = current:GetAttribute("Kind")
	local kind = ResourceCatalog.kinds[kindName]
	-- Trees: outline just the trunk (outlining the leaves looks speckled).
	highlight.Adornee = if kindName == "Tree" and current.PrimaryPart then current.PrimaryPart else current
	highlight.Parent = player:FindFirstChildOfClass("PlayerGui")
	highlight.OutlineColor = if targetReady then Color3.fromRGB(255, 244, 214) else Color3.fromRGB(255, 170, 135)

	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local text
	if message and os.clock() < messageUntil then
		text = message
	elseif targetReady then
		text = "Click to " .. (if kind then kind.verb else "hit")
	elseif root then
		text = select(2, Reach.check(root, solidParts(current), Reach.HARVEST)) or ""
	end
	hintText.Text = text or ""

	local health = current:GetAttribute("Health") or 1
	local maxHealth = current:GetAttribute("MaxHealth") or 1
	bar.Visible = health < maxHealth
	fill.Size = UDim2.fromScale(math.clamp(health / maxHealth, 0, 1), 1)

	-- Above rocks; at head height on trees (not up in the leaves).
	local _, size = current:GetBoundingBox()
	local height = if kindName == "Tree" then 8 else size.Y + 2.5
	anchor.WorldPosition = current:GetPivot().Position + Vector3.new(0, height, 0)
	hint.Adornee = anchor
	hint.Parent = player:FindFirstChildOfClass("PlayerGui")
	hint.Enabled = true
end

------------------------------------------------------------------------------------------
-- Swinging
------------------------------------------------------------------------------------------

local function swing()
	local tool = gatherTool()
	if not tool then
		return
	end
	if RoadWork.swing() then
		return -- digging out a road
	end
	scan()
	local aimed, ready = target, targetReady
	if not ToolSwing.play() then
		return -- still mid-swing
	end
	if aimed and not ready then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			message, messageUntil = select(2, Reach.check(root, solidParts(aimed), Reach.HARVEST)), os.clock() + MESSAGE_TIME
		end
		return
	end
	if aimed then
		task.delay(ToolSwing.impact(), function()
			if aimed.Parent then
				harvestRemote:FireServer(aimed)
			end
		end)
	end
end

-- Fast tools keep going while you hold the button.
local holding: Tool? = nil

-- Tools move between the Backpack and the character; connect each axe/pickaxe only once.
local hooked: { [Tool]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local function watchTool(tool: Instance)
	if not tool:IsA("Tool") or hooked[tool] then
		return
	end
	local entry = ToolCatalog.byId[tool:GetAttribute("ToolId") or ""]
	if entry and entry.gathers then
		hooked[tool] = true
		tool.Activated:Connect(function()
			holding = tool
			swing()
		end)
		tool.Deactivated:Connect(function()
			holding = nil
		end)
	end
end

local function watchCharacter(character: Model)
	for _, child in character:GetChildren() do
		watchTool(child)
	end
	character.ChildAdded:Connect(watchTool)
end

function HarvestUI.start()
	-- Hide a prompt the moment it's used, so the next E press goes to the next item even
	-- before the server has answered.
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		local item = prompt.Parent
		if not item or not item:GetAttribute("Material") then
			return
		end
		prompt.Enabled = false
		task.delay(1.5, function()
			if item.Parent and not item:GetAttribute("Taken") then
				prompt.Enabled = true -- the server said no; let them try again
			end
		end)
	end)

	harvestRemote.OnClientEvent:Connect(function(text: string)
		message, messageUntil = text, os.clock() + MESSAGE_TIME
	end)
	if player.Character then
		watchCharacter(player.Character)
	end
	player.CharacterAdded:Connect(watchCharacter)

	local sinceScan = 0
	RunService.Heartbeat:Connect(function(deltaTime)
		local character = player.Character
		if holding and holding.Parent ~= character then
			holding = nil
		elseif holding and character and ToolSwing.keepsGoing() and not ToolSwing.isSwinging(character) then
			swing()
		end
		sinceScan += deltaTime
		if sinceScan >= SCAN_EVERY then
			sinceScan = 0
			scan()
		end
		refreshHint()
	end)
end

return HarvestUI
