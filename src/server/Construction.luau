-- The server owns inventory, progress, transforms, and tool work.
local Players = game:GetService("Players")
local Storage = game:GetService("ReplicatedStorage")
local Tools = require(Storage.Shared.ToolCatalog)
local Reach = require(Storage.Shared.Reach)
local Kit = require(script.Parent.SiteKit)
local Grid = require(Storage.Shared.PlotGrid)
local HouseBuild = require(script.Parent.HouseBuild)
local Blast = require(script.Parent.Blast)
local Construction = {}
local sites, carrying, lastAction = {}, {}, {}

-- Effects: tell every client what just happened so they can play sounds, particles and
-- little animations (client/SiteEffects.luau). Purely cosmetic; never waited on.
local remotes = Storage:FindFirstChild("Remotes") or Instance.new("Folder")
remotes.Name = "Remotes"
remotes.Parent = Storage
local siteFX = Instance.new("RemoteEvent")
siteFX.Name = "SiteFX"
siteFX.Parent = remotes
local function fx(...)
	siteFX:FireAllClients(...)
end
-- How long the site props stay after the building finishes, so clients can pop them away.
local KIT_POP_TIME = 1.3
-- Blueprint look for pieces that haven't been set yet.
-- Active = the stage you're building now: soft blue glow with crisp outlines.
-- Next = later stages: plain faint glass with no glow or outlines, so the many
-- overlapping wall and roof planks don't pile up into a bright tangle.
local activeColor = Color3.fromRGB(55,150,205)
local nextColor = Color3.fromRGB(200,220,240)
local ACTIVE_TRANSPARENCY = .82 -- higher = less glow
local NEXT_TRANSPARENCY = .9
local activeEdge = Color3.fromRGB(150,230,255)
-- Blueprint pieces are drawn a hair smaller and lifted off the ground, so they never
-- share a surface with the grass or a neighboring plank (shared surfaces flicker).
-- The real size and position come back as soon as the piece is set.
local GHOST_SHRINK = Vector3.new(.06,.06,.06)
local GHOST_LIFT = Vector3.new(0,.05,0)

-- Pieces a player can carry per trip to the crate. Carrying more will be an upgrade:
-- set the player's "CarryCapacity" attribute (on the server) to raise it, e.g. to 3.
local DEFAULT_CARRY = 1
-- The first shack someone builds is quicker, so new players get going: fewer hits, and more per trip.
local FIRST_WORK, FIRST_CARRY = .5, 3
local WORK = 4 -- a section takes this many hits with the first tool, times its Work in the model

-- Drops everything the player is carrying (back into the crate).
local function returnPiece(player)
	local carry = carrying[player]
	if not carry then return end
	carrying[player] = nil
	carry.site:SetAttribute("Supplying",nil)
	carry.death:Disconnect()
	carry.equip:Disconnect()
	for _, piece in carry.pieces do piece:Destroy() end
	player:SetAttribute("Carrying",nil)
	player:SetAttribute("CarryCount",nil)
end

-- Uses up the top piece of the stack; the carry ends when the stack is empty.
local function useOne(player)
	local carry = carrying[player]
	if not carry then return end
	local piece = table.remove(carry.pieces)
	if piece then piece:Destroy() end
	if #carry.pieces == 0 then
		returnPiece(player)
	else
		player:SetAttribute("CarryCount",#carry.pieces)
	end
end

-- Empty slots of this material in the stage being built (so players never take
-- more than the stage can use).
local function openSlots(data, material)
	local open = 0
	for _, section in data.sections do
		if section.stage == data.stage and not section.done then
			for _, part in section.parts do
				if not part:GetAttribute("Set") and part:GetAttribute("Resource") == material then
					open += 1
				end
			end
		end
	end
	return open
end

-- What the pieces of the stage being built are called: "log" for a cabin's walls. nil = the usual
-- name for the material.
local function supplyName(data)
	for _, section in data.sections do
		if section.stage == data.stage then return section.folder:GetAttribute("Supply") end
	end
	return nil
end

-- Logs are stacked: one can only go on when the logs right under it are there.
local function findUnder(section, parts, origin)
	for _, part in section.parts do
		if part:GetAttribute("Kind") ~= "Log" then continue end
		local under = {}
		local at, half = origin:PointToObjectSpace(parts[part].target.Position), parts[part].size/2
		for _, other in section.parts do
			local there, size = origin:PointToObjectSpace(parts[other].target.Position), parts[other].size/2
			local gap = at-there
			if other ~= part and gap.Y > .3 and gap.Y < half.Y+size.Y+.1
				and math.abs(gap.X) < half.X+size.X-.1 and math.abs(gap.Z) < half.Z+size.Z-.1 then
				table.insert(under,other)
			end
		end
		parts[part].under = under
	end
end

local function waiting(item)
	for _, part in item.under or {} do
		if not part:GetAttribute("Set") then return true end
	end
	return false
end

-- `most` is what's left in your wheelbarrow, if it comes from there.
local function take(player, data, material, humanoid, root, most)
	humanoid:UnequipTools()
	local capacity = player:GetAttribute("CarryCapacity") or DEFAULT_CARRY
	local count = math.clamp(openSlots(data,material),1,math.max(capacity,if data.first then FIRST_CARRY else 1,1))
	count = math.min(count,most or count)
	local carry = {site=data.model, material=material, pieces=Kit.carry(root.Parent,material,count,supplyName(data))}
	carrying[player] = carry
	data.model:SetAttribute("Supplying",true)
	player:SetAttribute("Carrying",material)
	player:SetAttribute("CarryCount",count)
	carry.death = humanoid.Died:Connect(function() returnPiece(player) end)
	carry.equip = root.Parent.ChildAdded:Connect(function(child)
		if child:IsA("Tool") and carrying[player] == carry then humanoid:UnequipTools() end
	end)
end

local function ghost(part, active, item)
	part.Size = item.size - GHOST_SHRINK
	part.CFrame = item.target + GHOST_LIFT
	part.CanCollide = false
	part.CanQuery = active
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = if active then ACTIVE_TRANSPARENCY else NEXT_TRANSPARENCY
	part.TextureID = ""
	part.Material = if active then Enum.Material.Neon else Enum.Material.SmoothPlastic
	part.Color = if active then activeColor else nextColor
	-- Crisp edges so each slot of the current stage reads clearly through the glow.
	-- Removed once the piece is set (see Construction.interact).
	local edge = part:FindFirstChild("BlueprintOutline")
	if not active then
		if edge then edge:Destroy() end
		return
	end
	edge = edge or Instance.new("SelectionBox")
	edge.Name = "BlueprintOutline"
	edge.Adornee = part
	edge.SurfaceTransparency = 1
	edge.Color3 = activeEdge
	edge.LineThickness = .03
	edge.Transparency = .35
	edge.Parent = part
end

-- Turns a blueprint piece into the real thing, sitting loose until it's hammered.
local function setPiece(data, section, part)
	local item = data.parts[part]
	part:SetAttribute("Set",true)
	local edge = part:FindFirstChild("BlueprintOutline")
	if edge then edge:Destroy() end
	part.TextureID = item.texture
	if item.finish then item.finish.Parent = part end
	part.Color, part.Material, part.Transparency = item.color,item.material,item.transparency
	part.CastShadow = item.shadow
	part.Size = item.size
	part.CFrame = item.loose
	section.count += 1
end

local function nextSupply(data)
	for _, section in data.sections do
		if section.stage == data.stage then
			for _, part in section.parts do
				if not part:GetAttribute("Set") then return part:GetAttribute("Resource") end
			end
		end
	end
	return nil
end

-- Shows which slots of this stage can be filled now. The logs higher up stay faint until then.
local function showStage(data)
	for _, section in data.sections do
		if section.stage ~= data.stage or section.done then continue end
		for _, part in section.parts do
			local item = data.parts[part]
			if part:GetAttribute("Set") or not item.under then continue end
			local wait = waiting(item)
			if part:GetAttribute("Waiting") ~= wait then
				part:SetAttribute("Waiting",wait)
				ghost(part,not wait,item)
			end
		end
	end
end

local function advance(data)
	local stage = math.huge
	for _, section in data.sections do
		if not section.done then stage = math.min(stage,section.stage) end
	end
	local site = data.model
	if stage == math.huge then
		if data.decor then data.decor.Parent = site end
		local kit = site:FindFirstChild("SiteKit")
		fx("finish", site, kit, data.name, data.income)
		task.delay(KIT_POP_TIME, function()
			if kit and kit.Parent then kit:Destroy() end
		end)
		site:SetAttribute("Finished",true)
		if data.home == "Shack" then data.player:SetAttribute("HasBuilt",true) end
		site:SetAttribute("Stage",nil)
		sites[site] = nil
		return true
	end
	site:SetAttribute("Stage",stage)
	data.stage = stage
	site:SetAttribute("NextSupply",nextSupply(data))
	site:SetAttribute("SupplyName",supplyName(data))
	for _, section in data.sections do
		if not section.done and section.ghostStage ~= stage then
			section.ghostStage = stage
			for _, part in section.parts do
				if not part:GetAttribute("Set") then ghost(part,section.stage==stage,data.parts[part]) end
			end
		end
	end
	showStage(data)
	return false
end

local function fasten(data,section,power,player,target)
	section.work = math.min(section.goal,section.work+power)
	if section.goal-section.work < .001 then section.work = section.goal end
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
	fx("hit", section.folder, section.work, section.goal, player, target, power)
	if alpha < 1 then return string.format("Fastening  %d%%",math.round(alpha*100)) end
	fx("section", section.folder)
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
	if not data or data.player ~= player or not site:IsDescendantOf(workspace) or player:GetAttribute("Pushing") then return end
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
	if carry and carry.site ~= site then return "Return your supplies to the first crate" end
	if target == data.crate then
		local ok, why = Reach.check(root, target, Reach.CRATE)
		if not ok then return why end
		if carry then
			returnPiece(player)
			return "Returned to the crate"
		end
		local material = site:GetAttribute("NextSupply")
		if not material then return "Take out your building tool to fasten" end
		-- Effects go out first so clients can hide the piece the moment it reaches the hands.
		fx("take", target, player, material)
		take(player,data,material,humanoid,root)
		local count = #carrying[player].pieces
		local name = supplyName(data) or if material == "Metal" then "metal sheet" elseif material == "Stone" then "stone block" else "plank"
		return if count == 1 then "Carrying a " .. name else string.format("Carrying %d %ss",count,name)
	end
	local section = item.section
	if section.stage ~= data.stage or section.done then return end
	if section.count == #section.parts then
		if carry then return "Place what you’re carrying first" end
		local tool = character:FindFirstChildOfClass("Tool")
		local entry = tool and Tools.byId[tool:GetAttribute("ToolId")]
		if not entry or entry.side ~= "Build" then return "Take out your building tool" end
		-- You have to be right next to the section and facing it to hammer it.
		local ok, why = Reach.check(root, section.parts, Reach.HAMMER)
		if not ok then return why end
		lastAction[player] = now+Tools.cooldown(entry,.4)
		-- From level 8 one hit also reaches the other sections that are ready.
		local stage, more = data.stage, {}
		for _, other in if entry.count > 1 then data.sections else {} do
			if other ~= section and other.stage == stage and not other.done and other.count == #other.parts and #more < entry.count-1 then
				table.insert(more,other)
			end
		end
		if entry.count > 1 then Blast.ring(target.Position,8+entry.count,entry) end
		local said = fasten(data,section,entry.power,player,target)
		for _, other in more do
			if sites[site] and data.stage == stage then said = fasten(data,other,entry.power,player,other.parts[1]) end
		end
		return said
	end
	if target:GetAttribute("Set") then return "Fill the remaining slots" end
	if not carry then return "Pick up supplies at the crate" end
	if target:GetAttribute("Resource") ~= carry.material then return "Choose a matching slot" end
	if waiting(item) then return "Stack the logs under it first" end
	-- Like hammering: you have to be right next to the slot and facing it.
	local ok, why = Reach.check(root, target, Reach.PLACE)
	if not ok then return why end
	-- Where the piece was in the player's hands, so clients can fly it into the slot.
	local top = carry.pieces[#carry.pieces]
	local from = if top then top.CFrame else target.CFrame
	-- Effects go out first so clients can hide the held piece and the ghost before they change.
	fx("place", target, from, carry.material, player)
	useOne(player)
	setPiece(data, section, target)
	showStage(data)
	site:SetAttribute("NextSupply",nextSupply(data))
	section.folder:SetAttribute("Placed",section.count)
	if section.count == #section.parts then
		section.folder:SetAttribute("Ready",true)
		return if carrying[player] then "Section ready! Set your other pieces, then fasten it"
			else "Section ready! Take out your building tool"
	end
	return string.format("%s  %d / %d",section.folder.Name,section.count,#section.parts)
end

-- Houses are built in real steps (HouseBuild) instead of from a crate. The tape round the site is the
-- same, and the materials for each step stand where the crate would be.
local function startHouse(player,plot,model,building,x,z,w,d)
	local crate = Kit.create(model,plot,x,z,w,d)
	local pile = crate.CFrame*CFrame.new(-2,-crate.Size.Y/2,0)
	-- At a corner if there's room, so it isn't in the way of the door.
	if Grid.inside(plot.Ground,x,z-1,2,1) and not Grid.blocked(plot,x,z-1,2,1) then
		pile = Grid.center(plot.Ground,x,z-1,2,1)
	end
	local kit = model.SiteKit
	for _,prop in kit:GetChildren() do
		if prop.Name ~= "Post" and prop.Name ~= "PostCollider" and prop.Name ~= "Tape" then prop:Destroy() end
	end
	HouseBuild.start(model,{owner=player,pile=pile,finished=function()
		fx("finish",model,kit,building.name,nil)
		task.delay(KIT_POP_TIME,function()
			if kit.Parent then kit:Destroy() end
		end)
		model:SetAttribute("Finished",true)
	end})
end

function Construction.start(player,plot,model,building,x,z,w,d)
	if building.home == "House" then
		startHouse(player,plot,model,building,x,z,w,d)
		return
	end
	local first = building.home == "Shack" and not player:GetAttribute("HasBuilt")
	local data = {player=player,model=model,home=building.home,first=first,name=building.name,income=if building.home then nil else building.income,parts={},sections={},finished=0}
	for _,folder in model.Pieces:GetChildren() do
		local section = {folder=folder,stage=folder:GetAttribute("Stage"),goal=(folder:GetAttribute("Work") or 3)*WORK*(if first then FIRST_WORK else 1),
			parts=folder:GetChildren(),work=0,count=0}
		folder:SetAttribute("Placed",0)
		folder:SetAttribute("Progress",0)
		folder:SetAttribute("Work",section.goal)
		section.saved = table.clone(section.parts) -- the order a save counts them in
		table.sort(section.parts,function(a,b) return a.Name < b.Name end)
		table.insert(data.sections,section)
		for _,part in section.parts do
			-- Keep the blueprint neon until this specific board is delivered.
			local finish = part:FindFirstChildOfClass("SurfaceAppearance")
			if finish then finish.Parent = nil end
			data.parts[part] = {section=section,target=part.CFrame,size=part.Size,texture=part.TextureID,finish=finish,
				color=part.Color,material=part.Material,transparency=part.Transparency,shadow=part.CastShadow,
				loose=part.CFrame + Vector3.new(0,.08,0)}
		end
		findUnder(section,data.parts,model:GetPivot())
	end
	-- Decorations aren't built: they appear when the building is finished.
	data.decor = model:FindFirstChild("Decor")
	if data.decor then data.decor.Parent = nil end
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

-- Where a player's wheelbarrow can be filled: the crate or the pile of each building they're working on.
function Construction.supplies(player)
	local list = HouseBuild.supplies(player)
	for model,data in sites do
		if data.player == player and data.crate then table.insert(list,{site=model,position=data.crate.Position}) end
	end
	return list
end

-- For hired builders: everything of this player that's in place and only needs hammering. Each has
-- the building, the parts, whether it still needs it, and `hit(tool, who)`. `who` is the worker's body.
function Construction.loose(player)
	local list = HouseBuild.loose(player)
	for model,data in sites do
		if data.player ~= player then continue end
		for _,section in data.sections do
			if section.stage ~= data.stage or section.done or section.count < #section.parts then continue end
			table.insert(list,{model=model,parts=section.parts,
				needed=function() return sites[model] == data and not section.done end,
				hit=function(entry,who,target) fasten(data,section,entry.power,who,target) end})
		end
	end
	return list
end

-- The buildings this player is working on.
function Construction.open(player)
	local list = HouseBuild.open(player)
	for model,data in sites do
		if data.player == player then table.insert(list,model) end
	end
	return list
end

-- Takes pieces for the building `site` out of the wheelbarrow, `most` at a time. Returns how many
-- the player has in their hands now, or 0 and why not.
function Construction.takeFrom(player,site,most)
	if player:GetAttribute("Carrying") then return 0 end
	local data = sites[site]
	if not data then return HouseBuild.takeFrom(player,site,most) end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then return 0 end
	local material = site:GetAttribute("NextSupply")
	if not material then return 0, "Fasten what's there first" end
	take(player,data,material,humanoid,root,most)
	return #carrying[player].pieces
end

-- How far an unfinished building is, for a save: for each section which pieces are set ("0110"),
-- and how much it's been hammered.
function Construction.progress(model)
	local house = HouseBuild.progress(model)
	if house then return house end
	local data, saved = sites[model], {}
	for _,section in if data then data.sections else {} do
		if section.count > 0 then
			local set = {}
			for i,part in section.saved do set[i] = if part:GetAttribute("Set") then "1" else "0" end
			saved[section.folder.Name] = {set=table.concat(set),part=section.work/section.goal}
		end
	end
	return saved
end

-- Puts the pieces from a save back on a site that was just started.
function Construction.resume(model, saved)
	if HouseBuild.resume(model, saved) then return end
	local data = sites[model]
	while data and sites[model] do
		local stage, moved = data.stage, false
		for _,section in data.sections do
			local was = saved[section.folder.Name]
			if section.stage ~= stage or section.done or not was or #was.set ~= #section.parts then continue end
			for i,part in section.saved do
				if string.sub(was.set,i,i) == "1" and not part:GetAttribute("Set") then setPiece(data,section,part) end
			end
			section.folder:SetAttribute("Placed",section.count)
			if section.count < #section.parts then continue end
			section.folder:SetAttribute("Ready",true)
			-- Older saves counted hits, out of 3.
			section.work = section.goal*math.min(was.part or (was.work or 0)/3,1)
			section.folder:SetAttribute("Progress",section.work)
			local alpha = section.work/section.goal
			for _,part in section.parts do
				local item = data.parts[part]
				part.CFrame = item.loose:Lerp(item.target,alpha)
				if alpha == 1 then
					part.CanCollide, part.CanTouch = true,true
					part:SetAttribute("Fastened",true)
				end
			end
			if alpha == 1 then
				section.done, moved = true, true
				data.finished += 1
			end
		end
		model:SetAttribute("FinishedSections",data.finished)
		model:SetAttribute("NextSupply",nextSupply(data))
		showStage(data)
		-- The next stage only opens when this one is done.
		if not moved or advance(data) or data.stage == stage then return end
	end
end

Players.PlayerRemoving:Connect(function(player)
	returnPiece(player)
	lastAction[player]=nil
end)

return Construction
