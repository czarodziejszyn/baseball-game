--[[
	BatterAnimator
	Code-driven batting animation (no uploaded animation assets needed).

	How it works: every frame, right after Roblox plays the normal character animations (idle, walk...),
	we add extra rotations on top of three joints: the torso twist and both shoulders. It writes to the
	joints' `Transform`, so it works for:
	  - R15 and R6 characters
	  - classic Motor6D joints and Roblox's newer AnimationConstraint joints
	The bat itself is turned by changing its grip (bat over the shoulder -> bat along the arms).

	The batter stands side-on (facing across the plate, left shoulder toward the pitching machine).
	Poses:
	  Idle     - arms down, bat held pointing forward and down, away from the legs
	  Stance   - torso wound back, hands up at shoulder height in front of the right shoulder,
	             bat pointing up and back toward the catcher, clear of the head and arms
	  Contact  - torso square to the plate, arms out, bat flat across the plate (this is where it meets the ball)
	  Follow   - torso turned through toward the field, bat wrapped around

	TUNING: the POSES numbers are degrees (except grip).
	  yaw        = torso twist (negative = wound back toward the catcher, positive = turned toward the field)
	  arms       = how far the RIGHT arm is raised forward (0 = hanging down, 90 = straight forward)
	  inward     = how much the right arm angles toward the middle (so the hands meet on the bat)
	  leftArms / leftInward = the same for the left arm
	  grip       = -1 bat pointing forward/down (idle), 0 bat up and back (stance),
	               1 bat continuing the line of the arms (swing)
	Checked against a model of the default R15 rig: Stance hands ~0.6 studs apart with the bat at least 0.5 studs
	clear of the head, torso and arms (also during the whole swing), Contact hands ~0.35 studs apart with the
	bat's sweet spot at Worlds.ContactOffset.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Skins = require(Shared.Skins)
local Config = require(Shared.Config)

local BatterAnimator = {}

type Pose = { yaw: number, arms: number, inward: number, leftArms: number, leftInward: number, grip: number }

local POSES: { [string]: Pose } = {
	Idle = { yaw = 0, arms = 0, inward = 0, leftArms = 0, leftInward = 0, grip = -1 },
	Stance = { yaw = -30, arms = 80, inward = 25, leftArms = 80, leftInward = 60, grip = 0 },
	Contact = { yaw = 0, arms = 72, inward = 45, leftArms = 72, leftInward = 55, grip = 1 },
	Follow = { yaw = 100, arms = 85, inward = 30, leftArms = 85, leftInward = 50, grip = 1 },
}

-- Seconds at normal speed (the swing itself is played in slow motion around contact)
local STANCE_TIME = 0.25
local TO_CONTACT_TIME = 0.08 -- stance -> contact
local FOLLOW_TIME = 0.12 -- contact -> follow-through
local FOLLOW_HOLD = 0.4
local RETURN_TIME = 0.45

----------------------------------------------------------------------
-- Joints
----------------------------------------------------------------------

-- A joint we rotate. `frame` = orientation of the joint relative to its first part (C0 / Attachment0),
-- `rotation(pose)` = the extra rotation we want, expressed in that first part's space.
type JointInfo = {
	joint: Instance, -- Motor6D or AnimationConstraint
	frame: CFrame,
	rotation: (Pose) -> CFrame,
	lastWritten: CFrame?,
	lastBase: CFrame?,
}

type State = {
	pose: Pose,
	token: number,
	joints: { JointInfo }?,
}
local states: { [Model]: State } = setmetatable({}, { __mode = "k" }) :: any
local active: { [Model]: boolean } = {}
local loggedRig = false

local function findJoint(character: Model, name: string): (Instance?, CFrame?)
	for _, d in character:GetDescendants() do
		if d.Name == name then
			if d:IsA("Motor6D") then
				return d, d.C0.Rotation
			elseif d:IsA("AnimationConstraint") then
				local a0 = d.Attachment0
				return d, if a0 then a0.CFrame.Rotation else CFrame.identity
			end
		end
	end
	return nil, nil
end

local function armRotation(isRight: boolean): (Pose) -> CFrame
	return function(pose: Pose)
		local raise = if isRight then pose.arms else pose.leftArms
		local inward = if isRight then pose.inward else -pose.leftInward
		-- Raise the arm forward first (X), then angle it toward the middle (Y), so the hands meet.
		return CFrame.Angles(0, math.rad(inward), 0) * CFrame.Angles(math.rad(raise), 0, 0)
	end
end

local function twistRotation(pose: Pose): CFrame
	return CFrame.Angles(0, math.rad(pose.yaw), 0)
end

local function collectJoints(character: Model): { JointInfo }
	local list: { JointInfo } = {}
	local function add(name: string, rotation: (Pose) -> CFrame)
		local joint, frame = findJoint(character, name)
		if joint and frame then
			table.insert(list, { joint = joint, frame = frame, rotation = rotation })
		end
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local isR6 = humanoid ~= nil and humanoid.RigType == Enum.HumanoidRigType.R6
	if isR6 then
		add("RootJoint", twistRotation)
		add("Right Shoulder", armRotation(true))
		add("Left Shoulder", armRotation(false))
	else
		add("Waist", twistRotation)
		add("RightShoulder", armRotation(true))
		add("LeftShoulder", armRotation(false))
	end

	if not loggedRig and character == (Players.LocalPlayer.Character :: Model?) then
		loggedRig = true
		local names = {}
		for _, info in list do
			table.insert(names, info.joint.Name .. " (" .. info.joint.ClassName .. ")")
		end
		print(
			("[BatterAnimator] Rig: %s, joints found: %s"):format(
				if isR6 then "R6" else "R15",
				if #names > 0 then table.concat(names, ", ") else "NONE - batter can't be animated!"
			)
		)
	end
	return list
end

local function getState(character: Model): State
	local state = states[character]
	if not state then
		state = { pose = table.clone(POSES.Idle), token = 0, joints = nil }
		states[character] = state
	end
	return state
end

local function isIdle(pose: Pose): boolean
	return math.abs(pose.yaw) < 0.01 and math.abs(pose.arms) < 0.01 and math.abs(pose.leftArms) < 0.01
end

-- Runs every frame after Roblox's animations: adds our rotations on top of the animated joints.
local function applyJoints()
	for character in active do
		local state = states[character]
		if not state or not character.Parent then
			active[character] = nil
			continue
		end
		if not state.joints then
			state.joints = collectJoints(character)
		end
		local idle = isIdle(state.pose)
		for _, info in state.joints :: { JointInfo } do
			local joint = info.joint :: any
			local ok = pcall(function()
				local current: CFrame = joint.Transform
				-- If nothing animated this joint since our last write, reuse the clean value (don't stack rotations).
				local base = if info.lastWritten and current == info.lastWritten then info.lastBase else current
				if idle then
					joint.Transform = base
					info.lastWritten = nil
					info.lastBase = nil
				else
					local extra = info.frame:Inverse() * info.rotation(state.pose) * info.frame
					local written = extra * (base :: CFrame)
					joint.Transform = written
					info.lastWritten = written
					info.lastBase = base
				end
			end)
			if not ok then
				info.lastWritten = nil
			end
		end
		if idle then
			active[character] = nil
		end
	end
end

-- The bat grip isn't animated by Roblox, so we set its C0 directly.
local function applyGrip(character: Model, pose: Pose)
	local bat = character:FindFirstChild("BatModel")
	local grip = bat and bat:FindFirstChild("BatGrip", true)
	if grip and grip:IsA("Motor6D") then
		local offset = grip:GetAttribute("HandOffset")
		local hand = CFrame.new(if typeof(offset) == "Vector3" then offset else Skins.HAND_OFFSET_R15)
		local g = math.clamp(pose.grip, -1, 1)
		local rotation = if g < 0
			then Skins.GRIP_STANCE:Lerp(Skins.GRIP_IDLE, -g)
			else Skins.GRIP_STANCE:Lerp(Skins.GRIP_SWING, g)
		grip.C0 = hand * rotation
	end
end

local function setPose(character: Model, pose: Pose)
	local state = getState(character)
	state.pose = pose
	active[character] = true
	applyGrip(character, pose)
end

----------------------------------------------------------------------
-- Animation
----------------------------------------------------------------------

local function lerpPose(a: Pose, b: Pose, t: number): Pose
	return {
		yaw = a.yaw + (b.yaw - a.yaw) * t,
		arms = a.arms + (b.arms - a.arms) * t,
		inward = a.inward + (b.inward - a.inward) * t,
		leftArms = a.leftArms + (b.leftArms - a.leftArms) * t,
		leftInward = a.leftInward + (b.leftInward - a.leftInward) * t,
		grip = a.grip + (b.grip - a.grip) * t,
	}
end

-- Animates from the current pose to `target` over `duration` seconds. Returns false if interrupted.
local function animateTo(character: Model, target: Pose, duration: number, easing: ((number) -> number)?): boolean
	local state = getState(character)
	state.token += 1
	local token = state.token
	local from = table.clone(state.pose)
	local elapsed = 0
	while elapsed < duration do
		elapsed += RunService.Heartbeat:Wait()
		if state.token ~= token or not character.Parent then
			return false
		end
		local t = math.min(elapsed / duration, 1)
		setPose(character, lerpPose(from, target, if easing then easing(t) else t))
	end
	setPose(character, target)
	return true
end

local function easeOut(t: number): number
	return 1 - (1 - t) * (1 - t)
end

local function easeIn(t: number): number
	return t * t
end

local function easeInOut(t: number): number
	return if t < 0.5 then 2 * t * t else 1 - (-2 * t + 2) ^ 2 / 2
end

-- Step up to the plate: stance. Goes back to idle if no swing follows.
function BatterAnimator.Stance(character: Model?)
	if not character then
		return
	end
	task.spawn(function()
		if animateTo(character, POSES.Stance, STANCE_TIME, easeOut) then
			local token = getState(character).token
			task.delay(Config.Swing.MaxSwingDuration, function()
				if getState(character).token == token then
					animateTo(character, POSES.Idle, RETURN_TIME, easeInOut)
				end
			end)
		end
	end)
end

--[[
	Swing so that the bat reaches the Contact pose exactly `contactIn` seconds from now.
	The swing runs in slow motion (Config.Swing.SlowMoFactor) because contact happens during the slow-mo.
]]
function BatterAnimator.Swing(character: Model?, contactIn: number)
	if not character then
		return
	end
	task.spawn(function()
		local state = getState(character)
		local started = os.clock()
		local slow = 1 / Config.Swing.SlowMoFactor
		local toContact = TO_CONTACT_TIME * slow
		local swingStartIn = contactIn - toContact

		-- Make sure we're in the stance first (auto swings / other players may skip it)
		if math.abs(state.pose.yaw - POSES.Stance.yaw) > 1 or math.abs(state.pose.grip - POSES.Stance.grip) > 0.05 then
			animateTo(character, POSES.Stance, math.clamp(swingStartIn, 0.05, STANCE_TIME), easeOut)
		end
		local remaining = swingStartIn - (os.clock() - started)
		if remaining > 0 then
			task.wait(remaining)
		end

		-- Accelerate into contact, then carry through (both in slow motion)
		if not animateTo(character, POSES.Contact, toContact, easeIn) then
			return
		end
		if not animateTo(character, POSES.Follow, FOLLOW_TIME * slow, easeOut) then
			return
		end
		local token = getState(character).token
		task.wait(FOLLOW_HOLD)
		if getState(character).token == token then
			animateTo(character, POSES.Idle, RETURN_TIME, easeInOut)
		end
	end)
end

function BatterAnimator.Reset(character: Model?)
	if character then
		task.spawn(animateTo, character, POSES.Idle, RETURN_TIME, easeInOut)
	end
end

-- World position of the bat's sweet spot (middle of the barrel), or nil if the character has no bat.
function BatterAnimator.GetSweetSpot(character: Model?): Vector3?
	local bat = character and character:FindFirstChild("BatModel")
	local barrel = bat and bat:FindFirstChild("Barrel")
	if barrel and barrel:IsA("BasePart") then
		return barrel.Position
	end
	return nil
end

-- PreSimulation runs after Roblox has applied this frame's animations, so our rotations go on top.
RunService.PreSimulation:Connect(applyJoints)

return BatterAnimator
