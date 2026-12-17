-- The server owns inventory, progress, transforms, and tool work.
local Players = game:GetService("Players")
local Storage = game:GetService("ReplicatedStorage")
local Tools = require(Storage.Shared.ToolCatalog)
local Kit = require(script.Parent.SiteKit)
local Construction = {}
local sites, carrying, lastAction = {}, {}, {}
local activeColor = Color3.fromRGB(43,225,255)
local nextColor = Color3.fromRGB(175,205,236)

local function returnPiece(player)
	local carry = carrying[player]
	if not carry then return end
	carrying[player] = nil
	carry.site:SetAttribute("Supplying",nil)
	carry.death:Disconnect()
	carry.equip:Disconnect()
	carry.part:Destroy()
	player:SetAttribute("Carrying",nil)
end

local function take(player, data, material, humanoid, root)
	humanoid:UnequipTools()
	local carry = {site=data.model, material=material, part=Kit.carry(root,material)}
	carrying[player] = carry
	data.model:SetAttribute("Supplying",true)
	player:SetAttribute("Carrying",material)
	carry.death = humanoid.Died:Connect(function() returnPiece(player) end)
	carry.equip = root.Parent.ChildAdded:Connect(function(child)
		if child:IsA("Tool") and carrying[player] == carry then humanoid:UnequipTools() end
	end)
end

local function ghost(part, active)
	part.CanCollide = false
	part.CanQuery = active
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = if active then .86 else .983
	part.TextureID = ""
	part.Material = Enum.Material.Neon
	part.Color = if active then activeColor else nextColor
	local outline = part:FindFirstChild("Outline") or Instance.new("SelectionBox")
	outline.Name = "Outline"
	outline.Adornee = part
	outline.Color3 = part.Color
	outline.LineThickness = if active then .037 else .011
	outline.Transparency = if active then .14 else .8
	outline.Parent = part
end

local function advance(data)
	local stage = math.huge
	for _, section in data.sections do
		if not section.done then stage = math.min(stage,section.stage) end
	end
	local site = data.model
	if stage == math.huge then
		site.SiteKit:Destroy()
		site:SetAttribute("Finished",true)
		site:SetAttribute("Stage",nil)
		sites[site] = nil
		return true
	end
	site:SetAttribute("Stage",stage)
	data.stage = stage
	for _, section in data.sections do
		if not section.done and section.ghostStage ~= stage then
			section.ghostStage = stage
			for _, part in section.parts do
				if not part:GetAttribute("Set") then ghost(part,section.stage==stage) end
			end
		end
	end
	return false
end

local function nextSupply(data)
	for _, section in data.sections do
		if section.stage == data.stage then
			for _, part in section.parts do
				if not part:GetAttribute("Set") then return part:GetAttribute("Resource") end
			end
		end
	end
end

local function near(root,part,limit)
	local localPoint = part.CFrame:PointToObjectSpace(root.Position)
	local half = part.Size/2
	local nearest = localPoint:Max(-half):Min(half)
	return (localPoint-nearest).Magnitude <= limit
end

local function fasten(data,section,power)
	section.work = math.min(section.goal,section.work+power)
	section.folder:SetAttribute("Progress",section.work)
	local alpha = section.work/section.goal
	for _,part in section.parts do
		local item = data.parts[part]
		part.CFrame = item.loose:Lerp(item.target,alpha)
		if alpha == 1 then
			part.CFrame = item.target
			part.CanCollide = true
			part.CanTouch = true
			part:SetAttribute("Fastened",true)
		end
	end
	if alpha < 1 then return string.format("Fastening  %d / %d",section.work,section.goal) end
	section.done = true
	data.finished += 1
	data.model:SetAttribute("FinishedSections",data.finished)
	if advance(data) then
		return data.name .. " built!"
	end
	return string.format("Section secured!  %d / %d",data.finished,#data.sections)
end

function Construction.interact(player,site,target)
	local data = sites[site]
	if not data or data.player ~= player or not site:IsDescendantOf(workspace) then return end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then return end
	local item = data.parts[target]
	if target ~= data.crate and not item then return end
	local now = os.clock()
	if now < (lastAction[player] or 0) then return end
	lastAction[player] = now+.16
	local carry = carrying[player]
	if carry and carry.site ~= site then return "Return your piece to its crate" end
	if target == data.crate then
		if not near(root,target,9) then return "Move closer to the crate" end
		if carry then
			returnPiece(player)
			return "Piece returned"
		end
		local material = nextSupply(data)
		if not material then return "Equip your hammer to fasten" end
		take(player,data,material,humanoid,root)
		return "Carrying " .. material
	end
	local section = item.section
	if section.stage ~= data.stage or section.done then return end
	if not near(root,target,if data.stage==3 then 17 else 11) then return "Move closer" end
	if section.count == #section.parts then
		if carry then return "Set your piece first" end
		local tool = character:FindFirstChildOfClass("Tool")
		local entry = tool and Tools.byId[tool:GetAttribute("ToolId")]
		if not entry or entry.side ~= "Build" then return "Equip your hammer" end
		lastAction[player] = now+.4
		return fasten(data,section,entry.power)
	end
	if target:GetAttribute("Set") then return "Fill the remaining outlines" end
	if not carry then return "Take a piece from the crate" end
	if target:GetAttribute("Resource") ~= carry.material then return "Choose a matching outline" end
	returnPiece(player)
	target.Outline:Destroy()
	target:SetAttribute("Set",true)
	target.TextureID = item.texture
	target.Color, target.Material, target.Transparency = item.color,item.material,0
	target.CastShadow = true
	target.CFrame = item.loose
	section.count += 1
	section.folder:SetAttribute("Placed",section.count)
	if section.count == #section.parts then
		section.folder:SetAttribute("Ready",true)
		return "Section ready! Equip your hammer"
	end
	return string.format("%s  %d / %d",section.folder.Name,section.count,#section.parts)
end

function Construction.start(player,plot,model,building,x,z,w,d)
	local data = {player=player,model=model,name=building.name,parts={},sections={},finished=0}
	for _,folder in model.Pieces:GetChildren() do
		local section = {folder=folder,stage=folder:GetAttribute("Stage"),goal=folder:GetAttribute("Work") or 6,
			parts=folder:GetChildren(),work=0,count=0}
		folder:SetAttribute("Placed",0)
		folder:SetAttribute("Progress",0)
		table.sort(section.parts,function(a,b) return a.Name < b.Name end)
		table.insert(data.sections,section)
		for i,part in section.parts do
			data.parts[part] = {section=section,target=part.CFrame,texture=part.TextureID,
				color=part.Color,material=part.Material,
				loose=part.CFrame*CFrame.new(0,.105,0)*CFrame.Angles(0,math.rad(.85*(-1)^i),.008)}
		end
	end
	table.sort(data.sections,function(a,b) return a.folder.Name < b.folder.Name end)
	model:SetAttribute("TotalSections",#data.sections)
	model:SetAttribute("FinishedSections",0)
	sites[model]=data
	data.crate=Kit.create(model,plot,x,z,w,d)
	advance(data)
	model.Destroying:Connect(function()
		sites[model]=nil
		if carrying[player] and carrying[player].site == model then returnPiece(player) end
	end)
end

Players.PlayerRemoving:Connect(function(player)
	returnPiece(player)
	lastAction[player]=nil
end)

return Construction
