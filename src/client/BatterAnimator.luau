--[[
	BatterAnimator
	Code-driven batting animation (no uploaded animation assets needed).
	Works by rotating the character's joints (R15): Waist (torso twist), both shoulders (arms up),
	and the bat grip (bat on the shoulder -> bat along the arms).

	Poses:
	  Idle     - arms down, bat resting on the shoulder
	  Stance   - torso wound back to the right, arms up, bat ready
	  Follow   - torso turned through to the left after the swing
	Everyone's client animates everyone's batter locally (from server events), so it's smooth for all.
	R6 characters only get the bat movement.

	Tuning: change the POSES numbers (degrees). yaw = torso twist (negative = turned right),
	arms = how far the arms are raised forward (90 = straight forward), grip = 0 bat on shoulder, 1 bat along arms.
]]

local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Skins = require(Shared.Skins)
local Config = require(Shared.Config)

local BatterAnimator = {}

type Pose = { yaw: number, arms: number, grip: number }

local POSES: { [string]: Pose } = {
	Idle = { yaw = 0, arms = 0, grip = 0 },
	Stance = { yaw = -50, arms = 70, grip = 1 },
	Follow = { yaw = 85, arms = 95, grip = 1 },
}

-- Seconds
local STANCE_TIME = 0.2
local SWING_TIME = 0.16 -- wind-up to follow-through (contact happens in the middle)
local FOLLOW_HOLD = 0.35
local RETURN_TIME = 0.4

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
			-- Left arm angles slightly inward so both hands come together near the bat.
			local inward = if name == "Left" then math.rad(-25) * (pose.arms / 90) else 0
			shoulder.C0 = original(state, shoulder) * CFrame.Angles(math.rad(pose.arms), inward, 0)
		end
	end
	local bat = character:FindFirstChild("BatModel")
	local grip = bat and bat:FindFirstChild("BatGrip", true)
	if grip and grip:IsA("Motor6D") then
		grip.C0 = Skins.GRIP_IDLE:Lerp(Skins.GRIP_SWING, math.clamp(pose.grip, 0, 1))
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

-- Swing so that the bat passes the middle (contact) `contactIn` seconds from now.
function BatterAnimator.Swing(character: Model?, contactIn: number)
	if not character then
		return
	end
	task.spawn(function()
		local state = getState(character)
		local started = os.clock()
		-- The bat passes the middle ~40% into the swing (yaw crosses 0), so start a bit before contact.
		local swingStartIn = contactIn - SWING_TIME * 0.4
		-- Make sure we're in the stance first (auto swings / other players may skip it)
		if state.pose.arms < POSES.Stance.arms - 1 then
			animateTo(character, POSES.Stance, math.clamp(swingStartIn, 0.05, STANCE_TIME), easeOut)
		end
		local remaining = swingStartIn - (os.clock() - started)
		if remaining > 0 then
			task.wait(remaining)
		end
		if not animateTo(character, POSES.Follow, SWING_TIME) then
			return
		end
		task.wait(FOLLOW_HOLD)
		if getState(character).pose.yaw == POSES.Follow.yaw then
			animateTo(character, POSES.Idle, RETURN_TIME, easeInOut)
		end
	end)
end

function BatterAnimator.Reset(character: Model?)
	if character then
		task.spawn(animateTo, character, POSES.Idle, RETURN_TIME, easeInOut)
	end
end

return BatterAnimator
