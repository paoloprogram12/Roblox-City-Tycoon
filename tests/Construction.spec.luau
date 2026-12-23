-- Run in the Studio server command bar during Play on a fresh Rojo build.
local storage = game.ReplicatedStorage
local construction = require(game.ServerScriptService.Server.Construction)
local grid = require(storage.Shared.PlotGrid)
local catalog = require(storage.Shared.BuildingCatalog)
local plot = workspace.Plots.Plot1
assert(workspace.Baseplate.Position.Y == -10 and plot.Ground.Position.Y == .5)

local function test(level, container, framed)
	local building = (if framed then catalog.framedShacks else catalog.shacks)[level]
	local template = storage.Buildings[building.model]
	local site = template:Clone()
	local rotation = level
	local width, depth = grid.footprint(template, rotation)
	site:PivotTo(grid.pivotFor(plot.Ground,template,5,5,rotation))
	site.Parent = container
	local targets = {}
	local sections = site.Pieces:GetChildren()
	assert(#sections == level*4 + (if framed then 1 else 0))
	for _,section in sections do
		if section:GetAttribute("Stage") == 1 then assert(#section:GetChildren()==6) end
		for _,part in section:GetChildren() do
			assert((part.MeshSize-part.Size).Magnitude < .01,part.Name)
			targets[part] = part.CFrame
		end
	end
	local character = Instance.new("Model",container)
	local root = Instance.new("Part",character)
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	local humanoid = Instance.new("Humanoid")
	humanoid.RequiresNeck = false
	humanoid.Parent = character
	local owner = {Character=character,SetAttribute=function(_,k,v) character:SetAttribute(k,v) end,
		GetAttribute=function(_,k) return character:GetAttribute(k) end}
	construction.start(owner,plot,site,building,5,5,width,depth)
	local crate = site.SiteKit.Crate
	local kit = site.SiteKit
	local counts = {}
	for _,prop in kit:GetChildren() do
		counts[prop.Name] = (counts[prop.Name] or 0) + 1
		if prop.Name:match("Collider$") then
			assert(prop.CanCollide and prop.CollisionGroup == "SiteBlockers" and prop.Transparency == 1)
		else
			assert(not prop.CanCollide and prop.CanQuery == (prop == crate))
		end
	end
	assert(counts.Tape == 4 and counts.Post == 4 and counts.Crate == 1)
	assert(counts.PostCollider == 4 and counts.WorktableCollider == 1 and counts.CrateCollider == 1)
	assert(counts.Worktable == 1 and counts.HardHat == 1)
	local hatBase = kit.HardHat.Position.Y - kit.HardHat.Size.Y/2
	assert(math.abs(hatBase - (plot.Ground.Position.Y + plot.Ground.Size.Y/2 + 2.61)) < .001)
	local function act(target)
		root.CFrame = target.CFrame
		return construction.interact(owner,site,target)
	end
	root.CFrame = crate.CFrame
	assert(not construction.interact({Character=character},site,crate))
	assert(not character:GetAttribute("Carrying"))
	act(crate)
	assert(character.CarriedPiece:FindFirstChildOfClass("SurfaceAppearance"))
	assert(character:GetAttribute("Carrying")=="Wood")
	task.wait(.18)
	act(crate)
	assert(not character:GetAttribute("Carrying"))
	task.wait(.18)
	table.sort(sections,function(a,b)
		if a:GetAttribute("Stage")==b:GetAttribute("Stage") then return a.Name<b.Name end
		return a:GetAttribute("Stage")<b:GetAttribute("Stage")
	end)
	local count = 0
	for index,section in sections do
		assert(site:GetAttribute("Stage")==section:GetAttribute("Stage"))
		local parts = section:GetChildren()
		table.sort(parts,function(a,b) return a.Name<b.Name end)
		for i,part in parts do
			if part:GetAttribute("Set") then continue end -- came with its panel
			-- Up to 3 pieces per trip: only go back to the crate when out of the right material.
			local need = part:GetAttribute("Resource")
			if character:GetAttribute("Carrying") and character:GetAttribute("Carrying") ~= need then
				act(crate)
				task.wait(.18)
			end
			if not character:GetAttribute("Carrying") then
				act(crate)
				assert(character:GetAttribute("CarryCount") >= 1 and character:GetAttribute("CarryCount") <= 3)
				task.wait(.18)
			end
			assert(character:GetAttribute("Carrying")==need,part.Name)
			local before = character:GetAttribute("CarryCount")
			act(part)
			assert(part:GetAttribute("Set"))
			assert(character:GetAttribute("CarryCount")==(if before==1 then nil else before-1))
			if part:GetAttribute("Resource") == "Wood" then
				assert(part.Timber.ColorMap ~= "" and part.Timber.Color == part.Color)
			end
			assert(section:GetAttribute("Placed")>=i and not part.CanCollide)
			assert((section:GetAttribute("Ready")==true)==(section:GetAttribute("Placed")==#parts))
			assert((part.CFrame.Position-targets[part].Position-Vector3.new(0,.08,0)).Magnitude<.001)
			count+=1 -- trips, not boards
			task.wait(.18)
		end
		-- Leftover pieces for another section go back before hammering.
		if character:GetAttribute("Carrying") then
			act(crate)
			task.wait(.18)
		end
		local tool = Instance.new("Tool")
		tool.RequiresHandle=false
		tool:SetAttribute("ToolId","HammerAndNails")
		tool.Parent=character
		for hit=1,3 do
			act(parts[1])
			assert(section:GetAttribute("Progress")==hit)
			task.wait(.43)
		end
		tool:Destroy()
		assert(site:GetAttribute("FinishedSections")==index)
		for _,part in parts do
			assert(part:GetAttribute("Fastened") and part.CanCollide and part.CFrame:FuzzyEq(targets[part]),part.Name)
		end
	end
	assert(site:GetAttribute("Finished"))
	task.wait(1.5) -- the site props stay briefly so clients can pop them away
	assert(not site:FindFirstChild("SiteKit"))
	return count
end

for _,framed in {false,true} do for level=1,3 do
	task.spawn(function()
		local container=Instance.new("Folder",workspace)
		container.Name="TestShack"..level
		local ok,result=pcall(test,level,container,framed)
		container:Destroy()
		print("Shack test",framed,level,ok,result)
		assert(ok,result)
	end)
end end
