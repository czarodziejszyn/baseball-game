--[[
	SwingMath
	The math behind the 3-click swing. Used by BOTH the client (to draw the bars)
	and the server (to decide how good the swing was), so they always agree.

	Click 1 - Power:  a bar goes up 0 -> 1 and back down to 0, over and over. You want to click when it's full.
	Click 2 - Vertical aim:   a horizontal line sweeps up and down over the ball. You want the middle.
	Click 3 - Horizontal aim: a vertical line sweeps left and right over the ball. You want the middle.

	Every stage's timer starts when the previous click happened.
]]

local Config = require(script.Parent.Config)

local SwingMath = {}

export type Params = {
	Token: number,
	Streak: number, -- current streak (just for display; speeds are already included)
	PowerSpeed: number,
	AimSpeed: number,
	PhaseV: number,
	PhaseH: number,
}

export type Evaluation = {
	Power: number, -- 0..1
	V: number, -- -1..1 (0 = center)
	H: number, -- -1..1 (0 = center)
	ContactDistance: number, -- 0..1
	PowerMultiplier: number,
	ContactMultiplier: number,
	Quality: number,
	PerfectPower: boolean,
	PerfectContact: boolean,
	Perfect: boolean, -- both perfect: continues the streak
	Label: string,
}

-- 0 -> 1, then snaps back to 0
function SwingMath.Sawtooth(x: number): number
	return x - math.floor(x)
end

-- Smoothly goes -1 -> 1 -> -1
function SwingMath.Triangle(x: number): number
	local f = x - math.floor(x)
	if f < 0.5 then
		return -1 + 4 * f
	end
	return 3 - 4 * f
end

-- Ping-pong 0 -> 1 -> 0. Starts empty at t = 0. Near the top, a slightly late click still gives ~full power.
function SwingMath.PowerAt(params: Params, t: number): number
	return (SwingMath.Triangle(t * params.PowerSpeed) + 1) / 2
end

function SwingMath.VerticalAt(params: Params, tSinceClick1: number): number
	return SwingMath.Triangle(tSinceClick1 * params.AimSpeed + params.PhaseV)
end

function SwingMath.HorizontalAt(params: Params, tSinceClick2: number): number
	return SwingMath.Triangle(tSinceClick2 * params.AimSpeed + params.PhaseH)
end

function SwingMath.PowerMultiplier(power: number): (number, boolean)
	local s = Config.Swing
	if power >= s.PerfectPowerThreshold then
		local t = math.clamp((power - s.PerfectPowerThreshold) / (1 - s.PerfectPowerThreshold), 0, 1)
		return s.PerfectPowerMin + (s.PerfectPowerMax - s.PerfectPowerMin) * t, true
	end
	return math.max(s.MinPowerMultiplier, power), false
end

function SwingMath.ContactMultiplier(contactDistance: number): (number, string)
	local s = Config.Swing
	if contactDistance <= s.PerfectContactRadius then
		local t = 1 - contactDistance / s.PerfectContactRadius
		return s.PerfectContactMin + (s.PerfectContactMax - s.PerfectContactMin) * t, "PERFECT"
	end
	-- Falls off linearly from 1.0 just outside the perfect ring to ContactFloor at the edge.
	local t = math.clamp((contactDistance - s.PerfectContactRadius) / (1 - s.PerfectContactRadius), 0, 1)
	local mult = 1 - t * (1 - s.ContactFloor)
	local label
	if contactDistance <= s.GreatContactRadius then
		label = "GREAT"
	elseif contactDistance <= s.GoodContactRadius then
		label = "GOOD"
	else
		label = "WEAK"
	end
	return mult, label
end

-- t1, t2, t3: seconds since the swing started at which the player clicked.
function SwingMath.Evaluate(params: Params, t1: number, t2: number, t3: number): Evaluation
	local power = SwingMath.PowerAt(params, t1)
	local v = SwingMath.VerticalAt(params, t2 - t1)
	local h = SwingMath.HorizontalAt(params, t3 - t2)
	local contactDistance = math.min(1, math.sqrt(v * v + h * h))

	local powerMult, perfectPower = SwingMath.PowerMultiplier(power)
	local contactMult, label = SwingMath.ContactMultiplier(contactDistance)
	local perfectContact = label == "PERFECT"
	-- "PERFECT" is only shown for a full perfect (power too); perfect contact with weaker power shows "GREAT".
	if perfectContact and not perfectPower then
		label = "GREAT"
	end

	return {
		Power = power,
		V = v,
		H = h,
		ContactDistance = contactDistance,
		PowerMultiplier = powerMult,
		ContactMultiplier = contactMult,
		Quality = powerMult * contactMult,
		PerfectPower = perfectPower,
		PerfectContact = perfectContact,
		Perfect = perfectPower and perfectContact,
		Label = label,
	}
end

-- Best possible swing quality (dead-center perfect, no streak).
function SwingMath.MaxQuality(): number
	return Config.Swing.PerfectPowerMax * Config.Swing.PerfectContactMax
end

-- How much faster the bars move at a given streak.
function SwingMath.StreakSpeedMultiplier(streak: number): number
	return 1 + math.min(streak * Config.Swing.StreakSpeedUpPerHit, Config.Swing.StreakSpeedUpMax)
end

-- Fixed result used by the Auto Swing gamepass.
function SwingMath.AutoEvaluation(): Evaluation
	local s = Config.Swing
	return {
		Power = s.AutoPowerMultiplier,
		V = 0.4,
		H = 0.3,
		ContactDistance = 0.5,
		PowerMultiplier = s.AutoPowerMultiplier,
		ContactMultiplier = s.AutoContactMultiplier,
		Quality = s.AutoPowerMultiplier * s.AutoContactMultiplier,
		PerfectPower = false,
		PerfectContact = false,
		Perfect = false,
		Label = "AUTO",
	}
end

return SwingMath
