-- Look at a slot, a section or the crate and click (or press E). On touch screens: tap it, or
-- use the button, which picks the nearest one.
local Players = game:GetService("Players")
local Storage = game:GetService("ReplicatedStorage")
local Input = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Style = require(Storage.Shared.UIStyle)
local Tools = require(Storage.Shared.ToolCatalog)
local Reach = require(Storage.Shared.Reach)
local Art = require(script.Parent.Artwork)
local Aim = require(script.Parent.Aim)
local ToolSwing = require(script.Parent.ToolSwing)
local HUD = require(script.Parent.HUD)
local BuildMode = require(script.Parent.BuildMode)
local DemolitionUI = require(script.Parent.DemolitionUI)
local RoadWork = require(script.Parent.RoadWork)
local WallWork = require(script.Parent.WallWork)
local HouseWork = require(script.Parent.HouseWork)
local StoneWork = require(script.Parent.StoneWork)
local player = Players.LocalPlayer
-- Buildings with a frame section get an extra stage for it.
local stageNames = {"Floor","Walls","Roof"}
local framedStageNames = {"Floor","Frame","Walls","Roof"}
local standStageNames = {"Frame","Counter","Roof"}
local cabinStageNames = {"Floor","Low logs","Middle logs","Top logs","Roof","Door & windows"}
local officeStageNames = {"Floor","Frame","Walls","Roof","Doors & desk"}
local bigOfficeStageNames = {"Floor","Frame","Stairs & second floor","Walls","Upper frame","Upper walls","Roof edge","Roof","Doors, desk & railing"}
local function stageName(site, stage)
	local pieces = site.Pieces
	local names = if pieces:FindFirstChild("WallsLow") then cabinStageNames
		elseif pieces:FindFirstChild("Counter") then standStageNames
		elseif pieces:FindFirstChild("SecondFloor") then bigOfficeStageNames
		elseif pieces:FindFirstChild("Desk") then officeStageNames
		elseif pieces:FindFirstChild("Frame") then framedStageNames
		else stageNames
	return names[stage] or "Finishing"
end
-- Some slots are hidden behind other pieces (roof battens, the ridge from the ground). The dot
-- reaches an open slot this far behind whatever is in the way.
local BEHIND = 12
local CartUI = require(script.Parent.CartUI)
local ConstructionUI = {}

-- The build tool (hammer, nail gun...) in the player's hand, if any.
local function buildTool(): Tool?
	local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
	local entry = tool and Tools.byId[tool:GetAttribute("ToolId")]
	return if entry and entry.side == "Build" then tool else nil
end

local function distance(root, part)
	local pos = part.CFrame:PointToObjectSpace(root.Position)
	local h = part.Size/2
	return (pos-pos:Max(-h):Min(h)).Magnitude
end

function ConstructionUI.start()
	local remote = Storage:WaitForChild("Remotes"):WaitForChild("BuildPiece")
	remote.OnClientEvent:Connect(HUD.toast)
	local gui = Style.screen("ConstructionUI",3)
	local bar = Style.create("Frame",{
		Name="Progress", BackgroundColor3=Style.Colors.Panel, Visible=false,
		AnchorPoint=Vector2.new(.5,1), Position=UDim2.new(.5,0,1,-12),
		Size=UDim2.fromOffset(580,76), Parent=gui,
	},{Style.corner(16),Style.outline(3)})
	local scale = Style.autoScale(bar)
	Art.fill(bar,"553020")
	Art.icon(bar,"HammerAndNails",UDim2.fromOffset(36,37),54)
	local track = Style.create("Frame",{
		Size=UDim2.fromOffset(215,8),Position=UDim2.fromOffset(73,56),
		BackgroundColor3=Style.Colors.Outline,Parent=bar,
	},{Style.corner(4),Style.outline(2)})
	local progress = Style.create("Frame",{
		BackgroundColor3=Style.Colors.Gold,BorderSizePixel=0,Parent=track,
	},{Style.corner(4)})
	local title = Style.text({
		TextSize=19, TextColor3=Style.Colors.Cream,
		Position=UDim2.fromOffset(68,2), Size=UDim2.fromOffset(224,30), Parent=bar,
	})
	local details = Style.text({
		TextSize=16, Position=UDim2.fromOffset(68,27),
		Size=UDim2.fromOffset(224,24), Parent=bar,
	})
	local action = Style.create("TextButton",{
		Name="Action", Text="", BackgroundColor3=Style.Colors.Orange,
		AnchorPoint=Vector2.new(.5,.5), Position=UDim2.fromOffset(436,38), Size=UDim2.fromOffset(265,52),Parent=bar,
	},{Style.corner(10),Style.outline(2)})
	Style.pressable(action)
	local caption = Style.text({TextSize=19,Size=UDim2.fromScale(1,1),Parent=action})
	local focus = Instance.new("Highlight")
	focus.Name = "ConstructionTarget"
	focus.FillTransparency = .78
	focus.OutlineColor = Color3.fromRGB(255,229,127)
	focus.FillColor = Style.Colors.Gold
	focus.Parent = workspace
	local current, target
	local targetReady = false -- is `target` a section waiting to be hammered?
	-- Swing the hammer; the hit reaches the server when the hammer comes down.
	-- Returns false when there's no build tool in hand.
	local function hammer(site, part)
		if not buildTool() then return false end
		if ToolSwing.play() and site and part then
			task.delay(ToolSwing.impact(), function() remote:FireServer(site,part) end)
		end
		return true
	end
	local function send()
		if CartUI.wantsE() then return end -- E is for the wheelbarrow
		if not bar.Visible or not target or BuildMode.isActive() then return end
		if targetReady and hammer(current,target) then return end
		remote:FireServer(current,target)
	end
	action.Activated:Connect(send)
	Input.InputBegan:Connect(function(input,processed)
		if not processed and input.KeyCode == Enum.KeyCode.E then send() end
	end)
	local function click(pos,held)
		if BuildMode.isActive() then return end
		local part
		if Aim.active then
			part = Aim.part()
		else
			-- Click positions leave out the top bar, like ScreenPointToRay does.
			local ray = workspace.CurrentCamera:ScreenPointToRay(pos.X,pos.Y)
			local params = RaycastParams.new()
			params.FilterDescendantsInstances = {player.Character}
			local hit = workspace:Raycast(ray.Origin,ray.Direction*150,params)
			part = hit and hit.Instance
		end
		local model = part and part:FindFirstAncestorOfClass("Model")
		-- Swinging at a finished building demolishes it, unless there's a section to hammer.
		if not targetReady and buildTool() and (WallWork.swing() or HouseWork.swing() or StoneWork.swing() or RoadWork.swing()) then return end
		if not targetReady and DemolitionUI.click(part,held) then return end
		local onSite = model and model:GetAttribute("Stage") and model:GetAttribute("OwnerUserId")==player.UserId
		-- With a hammer in hand every click is a swing. It hits the clicked section,
		-- or the highlighted one if the click landed somewhere else.
		if buildTool() then
			if onSite and part.Parent:GetAttribute("Ready") then
				hammer(model,part)
			elseif targetReady then
				hammer(current,target)
			else
				hammer()
			end
			return
		end
		if Aim.active then
			send()
		elseif onSite then
			remote:FireServer(model,part)
		end
	end
	-- Fast tools keep going while you hold the button. Axes and pickaxes do that in HarvestUI.
	local holding
	Input.InputBegan:Connect(function(input,processed)
		if not processed and input.UserInputType == Enum.UserInputType.MouseButton1 then
			holding = player.Character and player.Character:FindFirstChildOfClass("Tool")
			click(input.Position)
		end
	end)
	Input.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then holding = nil end
	end)
	RunService.Heartbeat:Connect(function()
		local character = player.Character
		if not holding then return end
		local entry = Tools.byId[holding:GetAttribute("ToolId")]
		if holding.Parent ~= character or not entry or entry.gathers then
			holding = nil
		elseif ToolSwing.keepsGoing() and not ToolSwing.isSwinging(character) then
			click(Input:GetMouseLocation()-game:GetService("GuiService"):GetGuiInset(),true)
		end
	end)
	Input.TouchTapInWorld:Connect(function(pos,processed)
		if not processed then click(pos) end
	end)
	local function update()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local carry = player:GetAttribute("Carrying")
		local closest = 32
		current,target,targetReady = nil,nil,false
		if root and not BuildMode.isActive() and not player:GetAttribute("Pushing") then
			for _, plot in workspace.Plots:GetChildren() do
				if plot:GetAttribute("OwnerUserId") ~= player.UserId then continue end
				for _, site in plot.Buildings:GetChildren() do
					if not site:GetAttribute("Stage") or not site:FindFirstChild("SiteKit") then continue end
					if carry and not site:GetAttribute("Supplying") then continue end
					local dist = (root.Position-site:GetPivot().Position).Magnitude
					if dist < closest then closest,current = dist,site end
				end
			end
		end
		bar.Visible = current ~= nil
		focus.Enabled = false
		if not current then return end
		local crate = current.SiteKit:FindFirstChild("Crate")
		if not crate or not current:FindFirstChild("Pieces") then return end
		local stage = current:GetAttribute("Stage")
		local finished, total = current:GetAttribute("FinishedSections"), current:GetAttribute("TotalSections")
		progress.Size = UDim2.fromScale(finished / math.max(total,1),1)
		title.Text = stageName(current,stage) .. "   •   " .. finished .. "/" .. total .. " sections"
		local best = math.huge
		local ready = false
		local remaining
		local aimed, far
		if Aim.active then aimed,far = Aim.part() end
		local onCrate = aimed ~= nil and (aimed == crate or aimed.Name == "CrateCollider")
		if Aim.active and carry and not onCrate then
			local slots = {}
			for _,section in current.Pieces:GetChildren() do
				if section:GetAttribute("Stage") ~= stage then continue end
				for _,part in section:GetChildren() do
					if not part:GetAttribute("Set") and not part:GetAttribute("Waiting") and part:GetAttribute("Resource")==carry then table.insert(slots,part) end
				end
			end
			local slot, slotFar = Aim.among(slots)
			if slot and (slot == aimed or (slotFar-far <= BEHIND and Reach.check(root, slot, Reach.PLACE))) then aimed = slot end
		end
		for _,section in current.Pieces:GetChildren() do
			if section:GetAttribute("Stage") ~= stage then continue end
			for _,part in section:GetChildren() do
				if part:GetAttribute("Fastened") then continue end
				if not part:GetAttribute("Set") then remaining = true end
				local canSet = carry and not part:GetAttribute("Set") and not part:GetAttribute("Waiting") and part:GetAttribute("Resource")==carry
				local canHit = not carry and section:GetAttribute("Ready")
				if Aim.active and part ~= aimed then continue end -- only what you're looking at
				if canSet or canHit then
					-- Prefer the slot or section you're facing and can reach; otherwise the nearest.
					local reachable = if canSet then Reach.check(root, part, Reach.PLACE)
						else Reach.check(root, section:GetChildren(), Reach.HAMMER)
					local dist = distance(root,part) + (if reachable then 0 else 1000)
					if dist < best then best,target,ready = dist,part,canHit end
				end
			end
		end
		local material = carry or current:GetAttribute("NextSupply")
		local supply = current:GetAttribute("SupplyName") or if material == "Metal" then "metal sheet" elseif material == "Stone" then "stone block" else "plank"
		local verb
		if Aim.active and not onCrate and not target then
			-- Not looking at anything useful: say what to look for.
			local anyReady = false
			for _,section in current.Pieces:GetChildren() do
				if section:GetAttribute("Stage")==stage and section:GetAttribute("Ready") and not section:GetChildren()[1]:GetAttribute("Fastened") then anyReady = true end
			end
			caption.Text = "Look at " .. (if carry then "a glowing slot" elseif anyReady then "the loose " .. (if supply == "log" then "logs" else "boards") else "the crate")
			details.Text = if carry then "Place your " .. supply .. " there" elseif anyReady then "Fasten them" else "Grab a " .. supply
			bar.Position = UDim2.new(.5,0,1,-18-108*scale.Scale)
			return
		end
		if onCrate or not target or (not Aim.active and ready and remaining and distance(root,crate)<distance(root,target) and not player.Character:FindFirstChildOfClass("Tool")) then
			target = crate
			verb = (if carry then "Return " else "Take ") .. supply
		elseif ready then
			targetReady = true
			verb = "Fasten  " .. math.round(100*target.Parent:GetAttribute("Progress")/target.Parent:GetAttribute("Work")) .. "%"
		else
			local left = player:GetAttribute("CarryCount") or 1
			verb = "Set " .. supply .. (if left > 1 then "  (" .. left .. " left)" else "")
		end
		local touch = Input.PreferredInput == Enum.PreferredInput.Touch
		caption.Text = (if touch then "" else "[E]  ") .. verb
		-- The hint matches what the server will say: move closer / face it, else what to do.
		details.Text = if target==crate then (select(2, Reach.check(root, crate, Reach.CRATE)) or (if carry then "Press E to put it back" else "Press E to take"))
			elseif ready and not buildTool() then "Take out your building tool"
			elseif ready then (select(2, Reach.check(root, target.Parent:GetChildren(), Reach.HAMMER)) or "Click or press E to swing")
			else (select(2, Reach.check(root, target, Reach.PLACE)) or string.format("%s  %d/%d",target.Parent.Name:gsub("(%l)(%u)", "%1 %2"),target.Parent:GetAttribute("Placed"),#target.Parent:GetChildren()))
		focus.Adornee = target
		focus.Enabled = true
		bar.Position = UDim2.new(.5,0,1,-18-108*scale.Scale)
	end
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		-- Aiming has to feel instant; picking the nearest one is slower and can wait.
		if elapsed >= (if Aim.active then .03 else .1) then elapsed=0 update() end
	end)
end

return ConstructionUI
