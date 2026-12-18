-- The "carrying an armful" arm pose, shared by the client (which poses the arms, see
-- CarryPose.luau) and the server (which puts the carried stack where the hands end up,
-- see SiteKit.carry). Keeping the numbers in one place keeps the two in sync.
local CarryRig = {}

CarryRig.SHOULDER_PITCH = math.rad(70) -- arms raised forward
CarryRig.SHOULDER_IN = math.rad(18) -- hands angled in toward the middle of the stack
CarryRig.ELBOW_BEND = math.rad(35) -- forearms tilted up to cradle the stack

-- side = 1 for the right arm, -1 for the left.
function CarryRig.shoulderPose(side: number): CFrame
	return CFrame.Angles(0, side * CarryRig.SHOULDER_IN, 0) * CFrame.Angles(CarryRig.SHOULDER_PITCH, 0, 0)
end

function CarryRig.elbowPose(): CFrame
	return CFrame.Angles(CarryRig.ELBOW_BEND, 0, 0)
end

local function attachment(part: Instance?, name: string): CFrame?
	local found = part and part:FindFirstChild(name)
	return if found and found:IsA("Attachment") then found.CFrame else nil
end

-- Where the right hand's grip point ends up, relative to the UpperTorso, once the arms
-- are posed. Works out the arm chain from the rig's attachments, so it fits any
-- avatar's proportions. R15 only; returns nil for other rigs.
function CarryRig.handPosition(character: Model): Vector3?
	local torso = character:FindFirstChild("UpperTorso")
	local upper = character:FindFirstChild("RightUpperArm")
	local lower = character:FindFirstChild("RightLowerArm")
	local hand = character:FindFirstChild("RightHand")
	local shoulder0 = attachment(torso, "RightShoulderRigAttachment")
	local shoulder1 = attachment(upper, "RightShoulderRigAttachment")
	local elbow0 = attachment(upper, "RightElbowRigAttachment")
	local elbow1 = attachment(lower, "RightElbowRigAttachment")
	local wrist0 = attachment(lower, "RightWristRigAttachment")
	local wrist1 = attachment(hand, "RightWristRigAttachment")
	local grip = attachment(hand, "RightGripAttachment")
	if not (shoulder0 and shoulder1 and elbow0 and elbow1 and wrist0 and wrist1 and grip) then
		return nil
	end
	-- Each joint: child part = parent part * Attachment0 * Transform * Attachment1:Inverse()
	local upperArm = shoulder0 * CarryRig.shoulderPose(1) * shoulder1:Inverse()
	local lowerArm = upperArm * elbow0 * CarryRig.elbowPose() * elbow1:Inverse()
	local handPart = lowerArm * wrist0 * wrist1:Inverse()
	return (handPart * grip).Position
end

return CarryRig
