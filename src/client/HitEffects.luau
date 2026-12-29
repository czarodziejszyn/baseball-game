--[[
	HitEffects
	Skin-dependent effects for a hit (client-side only, built from parts and particles, no uploaded assets):
	  Contact(...)      - explosion where the bat meets the ball on a PERFECT hit. Looks depend on the BAT (Skins Fx).
	  AttachFlight(...) - flame / glowing streak behind the flying ball. Looks depend on the BALL.
	                      Shown on PERFECT hits, and on every hit for balls with Fx.Always (comet, meteor...).
	  Landing(...)      - meteor-style impact where the ball lands (PERFECT hits; smaller for Fx.Always balls).

	The Fx settings (Kind, colors) for every bat and ball are in Skins.luau (look for `Fx =`).
	TUNING: the sizes / counts below.
]]

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Skins = require(Shared.Skins)

type Fx = Skins.Fx

local HitEffects = {}

local TEX_SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local TEX_FIRE = "rbxasset://textures/particles/fire_main.dds"
local TEX_SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local folder: Folder? = nil
local rng = Random.new()

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------

local function getFolder(): Folder
	if not folder or not folder.Parent then
		local f = Instance.new("Folder")
		f.Name = "HitEffects"
		f.Parent = workspace
		folder = f
	end
	return folder :: Folder
end

local function part(props, lifetime: number): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = getFolder()
	Debris:AddItem(p, lifetime)
	return p
end

local function tween(instance: Instance, time: number, goal, style: Enum.EasingStyle?, direction: Enum.EasingDirection?)
	local t = TweenService:Create(
		instance,
		TweenInfo.new(time, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
		goal
	)
	t:Play()
	return t
end

local function randomDir(): Vector3
	return Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)).Unit
end

local function colors(a: Color3, b: Color3): ColorSequence
	return ColorSequence.new(a, b)
end

-- One-shot particle burst at a position. `props` are ParticleEmitter properties.
local function burst(position: Vector3, count: number, props)
	local holder = part({ Size = Vector3.one * 0.2, Position = position, Transparency = 1 }, 4)
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.Texture = TEX_SPARK
	e.LightEmission = 1
	e.SpreadAngle = Vector2.new(180, 180)
	for k, v in props do
		(e :: any)[k] = v
	end
	e.Parent = holder
	e:Emit(count)
	return e
end

-- Neon sphere that grows and fades.
local function flashBall(position: Vector3, color: Color3, fromSize: number, toSize: number, time: number)
	local p = part({
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * fromSize,
		Position = position,
		Material = Enum.Material.Neon,
		Color = color,
	}, time + 0.1)
	tween(p, time, { Size = Vector3.one * toSize, Transparency = 1 })
	return p
end

-- Flat neon ring-disc that expands (axis = the direction it faces).
local function shockwave(cf: CFrame, color: Color3, toSize: number, time: number)
	local p = part({
		Shape = Enum.PartType.Cylinder, -- flat along X
		Size = Vector3.new(0.12, 1, 1),
		CFrame = cf,
		Material = Enum.Material.Neon,
		Color = color,
		Transparency = 0.2,
	}, time + 0.1)
	tween(p, time, { Size = Vector3.new(0.12, toSize, toSize), Transparency = 1 })
end

-- Bright light that fades out.
local function lightFlash(position: Vector3, color: Color3, range: number, time: number)
	local holder = part({ Size = Vector3.one * 0.2, Position = position, Transparency = 1 }, time + 0.1)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = 8
	light.Parent = holder
	tween(light, time, { Brightness = 0 })
end

-- Anime-style speed lines shooting out from the impact.
local function impactLines(position: Vector3, color: Color3, count: number, length: number)
	for _ = 1, count do
		local dir = randomDir()
		local p = part({
			Size = Vector3.new(0.12, 0.12, length * 0.3),
			CFrame = CFrame.lookAt(position + dir * 1, position + dir * 2),
			Material = Enum.Material.Neon,
			Color = color,
		}, 0.45)
		local endCf = CFrame.lookAt(position + dir * length * 0.8, position + dir * (length * 0.8 + 1))
		tween(p, 0.35, { CFrame = endCf, Size = Vector3.new(0.04, 0.04, length * 0.6), Transparency = 1 })
	end
end

-- A jagged lightning bolt from `from` to `to`, flickering then fading.
local function bolt(from: Vector3, to: Vector3, color: Color3, thickness: number)
	local points = { from }
	local steps = 6
	local dir = to - from
	local side = dir:Cross(randomDir()).Unit
	local up = dir:Cross(side).Unit
	for i = 1, steps - 1 do
		local t = i / steps
		local jitter = side * rng:NextNumber(-1, 1) + up * rng:NextNumber(-1, 1)
		table.insert(points, from + dir * t + jitter * dir.Magnitude * 0.12)
	end
	table.insert(points, to)
	local segments = {}
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local seg = part({
			Size = Vector3.new(thickness, thickness, (b - a).Magnitude + thickness),
			CFrame = CFrame.lookAt((a + b) / 2, b),
			Material = Enum.Material.Neon,
			Color = color,
		}, 0.6)
		table.insert(segments, seg)
	end
	task.spawn(function()
		for flicker = 1, 3 do
			task.wait(0.05)
			for _, seg in segments do
				seg.Transparency = if flicker % 2 == 1 then 0.7 else 0
			end
		end
		for _, seg in segments do
			if seg.Parent then
				tween(seg, 0.25, { Transparency = 1 })
			end
		end
	end)
end

-- Small pieces (shards, coins) flying out from the impact, spinning and fading.
local function debrisOut(position: Vector3, count: number, distance: number, makeProps: () -> any)
	for _ = 1, count do
		local dir = randomDir()
		local p = part(makeProps(), 0.9)
		p.CFrame = CFrame.new(position) * CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0)
		local goal = CFrame.new(position + dir * distance * rng:NextNumber(0.6, 1.2))
			* CFrame.Angles(rng:NextNumber(-8, 8), rng:NextNumber(-8, 8), rng:NextNumber(-8, 8))
		tween(p, 0.8, { CFrame = goal, Transparency = 1 })
	end
end

----------------------------------------------------------------------
-- Contact explosion (PERFECT hit), by bat Fx.Kind
----------------------------------------------------------------------

local CONTACT: { [string]: (Vector3, Fx) -> () } = {}

CONTACT.Sparks = function(position, fx)
	flashBall(position, fx.Color2, 1, 8, 0.3)
	impactLines(position, fx.Color2, 14, 12)
	burst(position, 90, {
		Color = colors(fx.Color2, fx.Color),
		Speed = NumberRange.new(25, 55),
		Lifetime = NumberRange.new(0.3, 0.7),
		Size = NumberSequence.new(0.8, 0),
		Drag = 4,
	})
end

CONTACT.Fire = function(position, fx)
	flashBall(position, fx.Color2, 1, 6, 0.25)
	-- a cluster of fireballs that swell and fade
	for _ = 1, 7 do
		local offset = randomDir() * rng:NextNumber(0.5, 2.5)
		local color = fx.Color:Lerp(fx.Color2, rng:NextNumber(0, 0.6))
		local p = flashBall(position + offset, color, 1.5, rng:NextNumber(5, 9), rng:NextNumber(0.45, 0.7))
		p.Material = Enum.Material.Neon
	end
	burst(position, 40, {
		Texture = TEX_FIRE,
		Color = colors(fx.Color2, fx.Color),
		Speed = NumberRange.new(8, 22),
		Lifetime = NumberRange.new(0.4, 0.8),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 2.5),
			NumberSequenceKeypoint.new(0.4, 4.5),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Drag = 3,
	})
	burst(position, 18, {
		Texture = TEX_SMOKE,
		LightEmission = 0,
		Color = colors(Color3.fromRGB(90, 80, 75), Color3.fromRGB(40, 40, 40)),
		Transparency = NumberSequence.new(0.3, 1),
		Speed = NumberRange.new(4, 10),
		Lifetime = NumberRange.new(1, 1.6),
		Size = NumberSequence.new(3, 8),
		Drag = 2,
	})
	burst(position, 50, {
		Color = colors(fx.Color2, fx.Color),
		Speed = NumberRange.new(30, 60),
		Lifetime = NumberRange.new(0.4, 0.9),
		Size = NumberSequence.new(0.45, 0),
		Acceleration = Vector3.new(0, -30, 0),
	})
end

CONTACT.Electric = function(position, fx)
	flashBall(position, fx.Color2, 1, 7, 0.25)
	for _ = 1, 9 do
		bolt(position, position + randomDir() * rng:NextNumber(6, 11), fx.Color, 0.16)
	end
	for _ = 1, 4 do
		bolt(position, position + randomDir() * rng:NextNumber(3, 5), fx.Color2, 0.1)
	end
	burst(position, 70, {
		Color = colors(fx.Color2, fx.Color),
		Speed = NumberRange.new(30, 60),
		Lifetime = NumberRange.new(0.2, 0.5),
		Size = NumberSequence.new(0.6, 0),
	})
end

CONTACT.Crystal = function(position, fx)
	flashBall(position, fx.Color2, 1, 7, 0.3)
	debrisOut(position, 22, 11, function()
		local long = rng:NextNumber(0.6, 1.3)
		return {
			Size = Vector3.new(0.22, 0.22, long),
			Material = if rng:NextNumber() < 0.5 then Enum.Material.Neon else Enum.Material.Glass,
			Color = fx.Color:Lerp(fx.Color2, rng:NextNumber()),
			Reflectance = 0.3,
			Transparency = 0.1,
		}
	end)
	burst(position, 60, {
		Color = colors(fx.Color2, fx.Color),
		Speed = NumberRange.new(15, 40),
		Lifetime = NumberRange.new(0.5, 1),
		Size = NumberSequence.new(0.7, 0),
		Rotation = NumberRange.new(0, 360),
	})
end

CONTACT.Gold = function(position, fx)
	flashBall(position, fx.Color2, 1, 8, 0.3)
	impactLines(position, fx.Color, 10, 10)
	debrisOut(position, 20, 10, function()
		return {
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.12, 0.6, 0.6),
			Material = Enum.Material.Foil,
			Color = fx.Color,
			Reflectance = 0.4,
		}
	end)
	burst(position, 80, {
		Color = colors(fx.Color2, fx.Color),
		Speed = NumberRange.new(15, 45),
		Lifetime = NumberRange.new(0.5, 1.1),
		Size = NumberSequence.new(0.8, 0),
		Acceleration = Vector3.new(0, -20, 0),
	})
end

CONTACT.Plasma = function(position, fx)
	local sphere = part({
		Shape = Enum.PartType.Ball,
		Size = Vector3.one,
		Position = position,
		Material = Enum.Material.ForceField,
		Color = fx.Color,
	}, 0.7)
	tween(sphere, 0.55, { Size = Vector3.one * 14, Transparency = 1 })
	flashBall(position, fx.Color2, 1, 5, 0.3)
	for _ = 1, 6 do
		bolt(position, position + randomDir() * rng:NextNumber(5, 8), fx.Color2, 0.12)
	end
	burst(position, 70, {
		Color = colors(fx.Color2, fx.Color),
		Speed = NumberRange.new(10, 35),
		Lifetime = NumberRange.new(0.5, 1),
		Size = NumberSequence.new(0.9, 0),
	})
end

CONTACT.Cosmic = function(position, fx)
	-- Implosion, then a burst of stars and two tilted rings
	local core = part({
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 7,
		Position = position,
		Material = Enum.Material.Neon,
		Color = Color3.fromRGB(20, 10, 40),
		Transparency = 0.4,
	}, 0.3)
	tween(core, 0.15, { Size = Vector3.one * 0.4 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.delay(0.12, function()
		flashBall(position, fx.Color2, 1, 9, 0.35)
		shockwave(CFrame.new(position) * CFrame.Angles(0, 0, math.rad(60)), fx.Color, 18, 0.5)
		shockwave(CFrame.new(position) * CFrame.Angles(0, math.rad(90), math.rad(-40)), fx.Color2, 14, 0.5)
		burst(position, 120, {
			Color = colors(Color3.new(1, 1, 1), fx.Color2),
			Speed = NumberRange.new(15, 50),
			Lifetime = NumberRange.new(0.5, 1.2),
			Size = NumberSequence.new(0.6, 0),
			Rotation = NumberRange.new(0, 360),
			Drag = 2,
		})
	end)
end

-- Explosion where the bat met the ball. Call only for PERFECT hits (normal hits keep the simple flash).
function HitEffects.Contact(position: Vector3, batId: string?)
	local fx = Skins.GetBatFx(batId)
	lightFlash(position, fx.Color, 30, 0.6)
	local effect = CONTACT[fx.Kind] or CONTACT.Sparks
	effect(position, fx)
end

----------------------------------------------------------------------
-- Flight: flame / streak behind the ball
----------------------------------------------------------------------

-- Adds the flight effect to a flying ball (removed with the ball). `perfect` makes it much bigger.
-- Returns true if it added one.
function HitEffects.AttachFlight(ball: BasePart, ballId: string?, perfect: boolean): boolean
	local fx = Skins.GetBallFx(ballId)
	if not perfect and not fx.Always then
		return false
	end
	local scale = if perfect then 1 else 0.6

	-- Emitted in world space, so the particles stay behind as the ball flies = a tail
	local main = Instance.new("ParticleEmitter")
	main.Name = "FlightFx"
	main.LightEmission = 1
	main.SpreadAngle = Vector2.new(25, 25)
	main.Speed = NumberRange.new(0.5, 2)
	if fx.Flame then
		main.Texture = TEX_FIRE
		main.Rate = 140 * scale
		main.Lifetime = NumberRange.new(0.35, 0.6)
		main.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 2.6 * scale),
			NumberSequenceKeypoint.new(0.3, 3.2 * scale),
			NumberSequenceKeypoint.new(1, 0),
		})
		main.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, fx.Color2),
			ColorSequenceKeypoint.new(0.4, fx.Color),
			ColorSequenceKeypoint.new(1, fx.Color:Lerp(Color3.new(0.2, 0, 0), 0.6)),
		})
		main.Transparency = NumberSequence.new(0.1, 1)
		main.RotSpeed = NumberRange.new(-90, 90)
		main.Rotation = NumberRange.new(0, 360)

		local smoke = Instance.new("ParticleEmitter")
		smoke.Name = "FlightSmoke"
		smoke.Texture = TEX_SMOKE
		smoke.Rate = 35 * scale
		smoke.Lifetime = NumberRange.new(0.8, 1.3)
		smoke.Speed = NumberRange.new(0.5, 1.5)
		smoke.Size = NumberSequence.new(1.5 * scale, 5 * scale)
		smoke.Color = colors(Color3.fromRGB(70, 60, 55), Color3.fromRGB(30, 30, 30))
		smoke.Transparency = NumberSequence.new(0.55, 1)
		smoke.RotSpeed = NumberRange.new(-40, 40)
		smoke.Parent = ball
	else
		main.Texture = TEX_SPARK
		main.Rate = 110 * scale
		main.Lifetime = NumberRange.new(0.4, 0.8)
		main.Size = NumberSequence.new(1.6 * scale, 0)
		main.Color = colors(fx.Color2, fx.Color)
		main.Rotation = NumberRange.new(0, 360)
	end
	main.Parent = ball

	-- Embers / stars flicking off the ball
	local embers = Instance.new("ParticleEmitter")
	embers.Name = "FlightEmbers"
	embers.Texture = TEX_SPARK
	embers.LightEmission = 1
	embers.Rate = 40 * scale
	embers.Lifetime = NumberRange.new(0.5, 1)
	embers.Speed = NumberRange.new(2, 6)
	embers.SpreadAngle = Vector2.new(180, 180)
	embers.Size = NumberSequence.new(0.45 * scale, 0)
	embers.Color = colors(fx.Color2, fx.Color)
	embers.Parent = ball

	local light = Instance.new("PointLight")
	light.Name = "FlightLight"
	light.Color = fx.Color
	light.Range = 18 * scale
	light.Brightness = 3
	light.Parent = ball
	return true
end

-- Colors for the ball's trail (the ribbon behind it), so it matches the flame.
function HitEffects.TrailColors(ballId: string?): (Color3, Color3)
	local fx = Skins.GetBallFx(ballId)
	return fx.Color2, fx.Color
end

----------------------------------------------------------------------
-- Landing: meteor-style impact
----------------------------------------------------------------------

-- Returns true if it played (PERFECT hits, or smaller on every hit for Fx.Always balls).
function HitEffects.Landing(position: Vector3, ballId: string?, perfect: boolean): boolean
	local fx = Skins.GetBallFx(ballId)
	if not perfect and not fx.Always then
		return false
	end
	local scale = if perfect then 1 else 0.5
	local ground = Vector3.new(position.X, position.Y - Skins.BALL_SIZE / 2, position.Z)

	flashBall(ground, fx.Color2, 2, 16 * scale, 0.35)
	lightFlash(ground + Vector3.new(0, 3, 0), fx.Color, 60 * scale, 1)
	-- Shockwave along the ground (cylinder axis pointing up)
	shockwave(
		CFrame.new(ground + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		fx.Color,
		36 * scale,
		0.6
	)

	-- Scorched crater with a glowing center that cools down
	local craterSize = 11 * scale
	local crater = part({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.1, craterSize, craterSize),
		CFrame = CFrame.new(ground + Vector3.new(0, 0.06, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Material = Enum.Material.Slate,
		Color = Color3.fromRGB(45, 35, 30),
	}, 5)
	local lava = part({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.1, craterSize * 0.55, craterSize * 0.55),
		CFrame = CFrame.new(ground + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Material = Enum.Material.Neon,
		Color = fx.Color,
	}, 5)
	tween(lava, 2.5, { Transparency = 1, Size = Vector3.new(0.1, craterSize * 0.3, craterSize * 0.3) })
	task.delay(3.5, function()
		if crater.Parent then
			tween(crater, 1.2, { Transparency = 1 })
		end
	end)

	-- Rocks thrown out of the crater (real physics, client-only)
	for _ = 1, math.floor(12 * scale) do
		local s = rng:NextNumber(0.5, 1.2) * (0.6 + 0.4 * scale)
		local hot = rng:NextNumber() < 0.35
		local rock = Instance.new("Part")
		rock.Size = Vector3.new(s, s * rng:NextNumber(0.6, 1), s * rng:NextNumber(0.7, 1.1))
		rock.Material = if hot then Enum.Material.Neon else Enum.Material.Slate
		rock.Color = if hot then fx.Color else Color3.fromRGB(60, 50, 45)
		rock.CanQuery = false
		rock.CanTouch = false
		rock.CastShadow = false
		rock.CFrame = CFrame.new(ground + Vector3.new(0, 1, 0))
			* CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0)
		local angle = rng:NextNumber(0, math.pi * 2)
		local out = rng:NextNumber(12, 26) * scale
		rock.AssemblyLinearVelocity =
			Vector3.new(math.cos(angle) * out, rng:NextNumber(25, 45) * scale, math.sin(angle) * out)
		rock.AssemblyAngularVelocity = randomDir() * 10
		rock.Parent = getFolder()
		Debris:AddItem(rock, 2.5)
	end

	-- Fire column and a big smoke cloud
	local flameColor = if fx.Flame then fx.Color else fx.Color:Lerp(fx.Color2, 0.3)
	burst(ground + Vector3.new(0, 1, 0), math.floor(45 * scale), {
		Texture = if fx.Flame then TEX_FIRE else TEX_SPARK,
		Color = colors(fx.Color2, flameColor),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(35, 35),
		Speed = NumberRange.new(15 * scale, 35 * scale),
		Lifetime = NumberRange.new(0.5, 1),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 3 * scale),
			NumberSequenceKeypoint.new(0.4, 5 * scale),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Drag = 2,
	})
	burst(ground + Vector3.new(0, 1, 0), math.floor(25 * scale), {
		Texture = TEX_SMOKE,
		LightEmission = 0,
		Color = colors(Color3.fromRGB(110, 100, 90), Color3.fromRGB(50, 50, 50)),
		Transparency = NumberSequence.new(0.25, 1),
		Speed = NumberRange.new(6 * scale, 16 * scale),
		Lifetime = NumberRange.new(1.5, 2.5),
		Size = NumberSequence.new(4 * scale, 12 * scale),
		Drag = 1.5,
		RotSpeed = NumberRange.new(-30, 30),
	})
	burst(ground + Vector3.new(0, 1, 0), math.floor(60 * scale), {
		Color = colors(fx.Color2, fx.Color),
		Speed = NumberRange.new(20, 50),
		Lifetime = NumberRange.new(0.6, 1.2),
		Size = NumberSequence.new(0.6, 0),
		Acceleration = Vector3.new(0, -40, 0),
	})
	return true
end

return HitEffects
