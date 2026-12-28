-- The standing mesh parts are the drops. Keep the cut faces together until
-- the canopy hits, then release the same parts from their current transforms.
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Groups = require(script.Parent.CollisionGroups)

local TreeFall = {}

-- Keep the farthest log on this plot when the player chops near a boundary.
local function direction(ground, base, from, length)
	local delta = (base - from) * Vector3.new(1,0,1)
	local away = if delta.Magnitude > .01 then delta.Unit else Vector3.zAxis
	for turn = 0, 12 do
		for _,sign in {1,-1} do
			local dir = CFrame.Angles(0,sign*turn*math.pi/12,0)*away
			local tip = ground.CFrame:PointToObjectSpace(base + dir*length)
			if math.abs(tip.X) < ground.Size.X/2-2 and math.abs(tip.Z) < ground.Size.Z/2-2 then
				return dir
			end
		end
	end
	return away
end

local function shed(part, axis, away)
	-- A branch cluster breaks loose at the same point as its parent trunk.
	part.CollisionGroup = Groups.FALLING
	part.CanCollide = true
	part.Anchored = false
	part:SetNetworkOwner(nil)
	part.AssemblyLinearVelocity = away*2 + Vector3.new(0,-3,0)
	part.AssemblyAngularVelocity = axis*1.6
	TweenService:Create(part,TweenInfo.new(.55,Enum.EasingStyle.Quad,Enum.EasingDirection.In),{
		Size=part.Size*.08, Transparency=1,
	}):Play()
	Debris:AddItem(part,.6)
end

-- `by` is who chopped it: the player, or the body of someone working for them.
function TreeFall.start(tree, plot, player, from, fx, release, by)
	local base = tree:GetPivot()
	local logs, crowns = {}, {}
	local length = 0
	for _,part in tree:GetChildren() do
		if not part:IsA("BasePart") then continue end
		part.CanCollide, part.CanQuery, part.CanTouch = false,false,false
		if part:GetAttribute("TreePart") == "Log" then
			table.insert(logs,part)
			length += part.Size.Y
		else
			table.insert(crowns,part)
		end
	end

	local away = direction(plot.Ground,base.Position,from,length)
	local axis = Vector3.yAxis:Cross(away)
	local radius = tree.PrimaryPart.Size.X/2
	-- Rotate about the leading edge of the foot so the butt never sinks.
	local hinge = base.Position + away*radius
	local offset = base - hinge
	local impact = math.rad(84)
	local firstContact
	-- Approximate the lobes by spheres. The lowest lobe sets the break angle.
	for _,part in crowns do
		local center = part.Position - hinge
		local extent = math.min(part.Size.X,part.Size.Z,part.Size.Y)*.46
		local x,y = center:Dot(away), center.Y
		local angle = math.atan2(y,x) - math.asin(math.min(1,extent/math.sqrt(x*x+y*y)))
		if angle < impact then
			impact = math.max(math.rad(50),angle)
			firstContact = part
		end
	end
	fx:FireAllClients("fell",tree,by,away)
	local height = tree:GetExtentsSize().Y
	local angle, speed = 0,.44
	while angle < impact do
		local dt = math.min(RunService.Heartbeat:Wait(),.066)
		if not tree.Parent or plot:GetAttribute("OwnerUserId") ~= player.UserId then
			tree:Destroy()
			return
		end
		-- Angular acceleration of a pivoted rod, with drag to soften the fall.
		speed += (1.5*workspace.Gravity/height*math.sin(angle)-.48*speed)*dt
		angle = math.min(impact,angle+speed*dt)
		tree:PivotTo(CFrame.new(hinge)*CFrame.fromAxisAngle(axis,angle)*offset)
	end

	local center = if firstContact then firstContact.Position else tree:GetPivot().Position + away*length
	local hit = Vector3.new(center.X,base.Y,center.Z)
	fx:FireAllClients("land",hit,by,base.Position)
	for _,part in crowns do shed(part,axis,away) end
	tree.PrimaryPart = nil
	for _,part in logs do
		-- Transfer a damped fraction of the angular momentum, never a random launch.
		local velocity = axis:Cross(part.Position-hinge)*math.min(speed*.18,.85)
		release(part,velocity,axis*1.25)
	end
	Debris:AddItem(tree,.7)
end

return TreeFall
