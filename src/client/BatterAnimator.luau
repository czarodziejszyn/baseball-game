--[[
	BatterAnimator
	Code-driven batting animation (no uploaded animation assets needed).
	Works by rotating the character's joints (R15): Waist (torso twist), both shoulders (arms),
	and the bat grip (bat up behind the head -> bat along the arms).

	The batter stands side-on (facing across the plate, left shoulder toward the pitching machine).
	Poses:
	  Idle     - arms down, bat resting up along the arm
	  Stance   - torso wound back, hands up near the shoulder, bat up behind the head
	  Contact  - torso square to the plate, arms out, bat flat across the plate (this is where it meets the ball)
	  Follow   - torso turned through toward the field, bat wrapped around
	Everyone's client animates everyone's batter locally (from server events).
	R6 characters only get the bat movement.

	TUNING: the POSES numbers are degrees (except grip).
	  yaw        = torso twist (negative = wound back toward the catcher, positive = turned toward the field)
	  arms       = how far the RIGHT arm is raised forward (0 = hanging down, 90 = straight forward)
	  inward     = how much the right arm angles toward the middle (so the hands meet on the bat)
	  leftArms / leftInward = the same for the left arm
	  grip       = -1 bat resting up along the forearm (idle), 0 bat up over the shoulder (stance),
	               1 bat continuing the line of the arms (swing)
	The numbers were checked with a model of the default R15 rig: in Stance the hands are ~0.7 studs apart,
	at Contact ~0.35 studs apart with the sweet spot at Worlds.ContactOffset.
]]

local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Skins = require(Shared.Skins)
local Config = require(Shared.Config)

local BatterAnimator = {}

type Pose = { yaw: number, arms: number, inward: number, leftArms: number, leftInward: number, grip: number }

local POSES: { [string]: Pose } = {
	Idle = { yaw = 0, arms = 0, inward = 0, leftArms = 0, leftInward = 0, grip = -1 },
	Stance = { yaw = -30, arms = 35, inward = 45, leftArms = 50, leftInward = 75, grip = 0 },
	Contact = { yaw = 0, arms = 72, inward = 45, leftArms = 72, leftInward = 55, grip = 1 },
	Follow = { yaw = 100, arms = 85, inward = 30, leftArms = 85, leftInward = 50, grip = 1 },
}

-- Seconds at normal speed (the swing itself is played in slow motion around contact)
local STANCE_TIME = 0.25
local TO_CONTACT_TIME = 0.08 -- stance -> contact
local FOLLOW_TIME = 0.12 -- contact -> follow-through
local FOLLOW_HOLD = 0.4
local RETURN_TIME = 0.45

type State = {
	pose: Pose,
	originals: { [Motor6D]: CFrame },
	token: number,
}
local states: { [Model]: State } = setmetatable({}, { __mode = "k" }) :: any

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

local function findJoint(character: Model, partName: string, jointName: string): Motor6D?
	local p = character:FindFirstChild(partName)
	local joint = p and p:FindFirstChild(jointName)
	if joint and joint:IsA("Motor6D") then
		return joint
	end
	return nil
end

local function getState(character: Model): State
	local state = states[character]
	if not state then
		state = { pose = table.clone(POSES.Idle), originals = {}, token = 0 }
		states[character] = state
	end
	return state
end

local function original(state: State, joint: Motor6D): CFrame
	local c0 = state.originals[joint]
	if not c0 then
		c0 = joint.C0
		state.originals[joint] = c0
	end
	return c0
end

local function apply(character: Model, pose: Pose)
	local state = getState(character)
	state.pose = pose

	local waist = findJoint(character, "UpperTorso", "Waist")
	if waist then
		waist.C0 = original(state, waist) * CFrame.Angles(0, math.rad(pose.yaw), 0)
	end
	for _, name in { "Right", "Left" } do
		local shoulder = findJoint(character, name .. "UpperArm", name .. "Shoulder")
		if shoulder then
			-- First raise the arm forward (X), then angle it toward the middle (Y), so the hands meet.
			local isRight = name == "Right"
			local raise = if isRight then pose.arms else pose.leftArms
			local inward = math.rad(if isRight then pose.inward else -pose.leftInward)
			shoulder.C0 = original(state, shoulder) * CFrame.Angles(0, inward, 0) * CFrame.Angles(math.rad(raise), 0, 0)
		end
	end
	local bat = character:FindFirstChild("BatModel")
	local grip = bat and bat:FindFirstChild("BatGrip", true)
	if grip and grip:IsA("Motor6D") then
		local g = math.clamp(pose.grip, -1, 1)
		grip.C0 = if g < 0
			then Skins.GRIP_STANCE:Lerp(Skins.GRIP_IDLE, -g)
			else Skins.GRIP_STANCE:Lerp(Skins.GRIP_SWING, g)
	end
end

-- Animates from the current pose to `target` over `duration` seconds. Returns false if interrupted.
local function animateTo(character: Model, target: Pose, duration: number, easing: ((number) -> number)?): boolean
	local state = getState(character)
	state.token += 1
	local token = state.token
	local from = table.clone(state.pose)
	local elapsed = 0
	while elapsed < duration do
		elapsed += RunService.RenderStepped:Wait()
		if state.token ~= token or not character.Parent then
			return false
		end
		local t = math.min(elapsed / duration, 1)
		apply(character, lerpPose(from, target, if easing then easing(t) else t))
	end
	apply(character, target)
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

return BatterAnimator
