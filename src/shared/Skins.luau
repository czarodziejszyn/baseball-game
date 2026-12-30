--[[
	Skins
	Builds the 3D look of every bat and ball out of simple parts (no uploaded assets needed).
	Used for: the bat in the player's hand, the ball in flight, and the 3D previews in the shop.

	To change how an item looks, edit its entry in BAT_STYLES / BALL_STYLES (keyed by item Id from Worlds.luau).
	Items without a style get a plain look in their `Color`.

	Bat model layout: the bat lies along the +X axis, the knob is at X = 0, the tip at X = Length.
	The hands hold it at X = GRIP_X.
]]

local Skins = {}

-- All bats are built this much bigger than a real bat (simulator style, and easier to see).
Skins.BAT_SCALE = 1.5

Skins.GRIP_X = 0.35 * Skins.BAT_SCALE

-- Where the grip sits relative to the hand part: R15 hand, or the bottom of an R6 arm.
Skins.HAND_OFFSET_R15 = Vector3.new(0, -0.2, 0)
Skins.HAND_OFFSET_R6 = Vector3.new(0, -1, 0)

-- Bat orientation in the hand (rotation only; the hand offset is added on top):
-- Idle: bat pointing forward and down, slightly out to the side (not through the arm or legs).
Skins.GRIP_IDLE =
	CFrame.fromMatrix(Vector3.zero, Vector3.new(0.2009, -0.2210, -0.9544), Vector3.new(-0.6420, 0.7062, -0.2987))
-- Stance: bat pointing up and back toward the catcher, away from the body (solved for the Stance pose in BatterAnimator).
Skins.GRIP_STANCE =
	CFrame.fromMatrix(Vector3.zero, Vector3.new(0.4414, 0.2606, -0.8587), Vector3.new(-0.7394, -0.4366, -0.5125))
-- Swing: bat continues the direction of the arm (arms forward = bat forward).
Skins.GRIP_SWING = CFrame.Angles(0, 0, math.rad(-90))

local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

--[[
	Hit effects (see client/HitEffects.luau):
	  Bats decide the explosion where the bat meets the ball on a PERFECT hit (Kind + colors).
	  Balls decide the flame/trail behind the flying ball and the meteor-style explosion when it lands.
	Kinds: "Sparks", "Fire", "Electric", "Crystal", "Gold", "Plasma", "Cosmic"
]]
export type Fx = {
	Kind: string,
	Color: Color3, -- main color
	Color2: Color3, -- hot/bright color (center of flames, flash)
	Flame: boolean?, -- balls: real fire + smoke behind the ball (otherwise a glowing sparkle streak)
	Always: boolean?, -- balls: show the flame/trail on every hit, not only on PERFECT hits
}

type BatStyle = {
	Fx: Fx?,
	Material: Enum.Material?,
	Color: Color3?,
	Reflectance: number?,
	Transparency: number?,
	Length: number?,
	Thickness: number?,
	Grip: Color3?, -- handle tape color (every bat has tape; white if not set)
	Rings: { { At: number, Color: Color3, Neon: boolean? } }?, -- At = 0..1 along the bat
	Spikes: Color3?,
	Core: Color3?, -- glowing core inside a see-through barrel
	Branch: boolean?,
	Light: Color3?,
	Sparkles: Color3?,
}

type BallStyle = {
	Fx: Fx?,
	Material: Enum.Material?,
	Color: Color3?,
	Reflectance: number?,
	Stitches: Color3?, -- baseball seam with red V-stitches
	Seam: Color3?, -- smooth seam line (tennis ball)
	Core: Color3?, -- glowing core inside a glass ball
	Rocks: Color3?, -- rocky lumps on the surface
	Cracks: Color3?, -- glowing lava cracks
	Bands: Color3?, -- two crossing stripes around the ball
	Orbits: Color3?, -- atom-like rings orbiting the ball
	Stars: Color3?, -- tiny glowing star specks
	Ring: Color3?, -- tilted planet ring
	Light: Color3?,
	Sparkles: Color3?,
	Fire: Color3?,
	Shell: Color3?, -- see-through force field shell around the ball
	Trail: Color3?,
}

local rgb = Color3.fromRGB

local BAT_STYLES: { [string]: BatStyle } = {
	-- World 1: Backyard
	w1_twig = {
		Fx = { Kind = "Sparks", Color = rgb(255, 190, 90), Color2 = rgb(255, 245, 200) },
		Material = Enum.Material.Wood,
		Color = rgb(120, 85, 50),
		Thickness = 0.6,
		Length = 4.4,
		Grip = rgb(200, 175, 125), -- twine
		Branch = true,
	},
	w1_wooden = {
		Fx = { Kind = "Sparks", Color = rgb(255, 170, 50), Color2 = rgb(255, 240, 170) },
		Material = Enum.Material.Wood,
		Color = rgb(205, 155, 95),
		Grip = rgb(30, 30, 30),
	},
	w1_aluminum = {
		Fx = { Kind = "Sparks", Color = rgb(120, 190, 255), Color2 = rgb(235, 245, 255) },
		Material = Enum.Material.Metal,
		Color = rgb(195, 200, 210),
		Reflectance = 0.2,
		Grip = rgb(40, 90, 200),
		Rings = { { At = 0.62, Color = rgb(40, 90, 200) } },
	},
	w1_spiked = {
		Fx = { Kind = "Fire", Color = rgb(255, 90, 20), Color2 = rgb(255, 220, 90) },
		Material = Enum.Material.DiamondPlate,
		Color = rgb(80, 80, 92),
		Grip = rgb(35, 35, 35),
		Spikes = rgb(210, 210, 220),
	},
	w1_golden = {
		Fx = { Kind = "Gold", Color = rgb(255, 190, 30), Color2 = rgb(255, 245, 170) },
		Material = Enum.Material.Foil,
		Color = rgb(255, 200, 40),
		Reflectance = 0.3,
		Grip = rgb(130, 20, 20),
		Sparkles = rgb(255, 230, 120),
	},

	-- World 2: Sandlot
	w2_slugger = {
		Fx = { Kind = "Fire", Color = rgb(230, 60, 20), Color2 = rgb(255, 200, 80) },
		Material = Enum.Material.Wood,
		Color = rgb(150, 55, 35),
		Thickness = 0.82,
		Grip = rgb(240, 240, 240),
	},
	w2_titanium = {
		Fx = { Kind = "Sparks", Color = rgb(160, 200, 255), Color2 = rgb(255, 255, 255) },
		Material = Enum.Material.Metal,
		Color = rgb(150, 162, 178),
		Reflectance = 0.25,
		Grip = rgb(50, 50, 60),
		Rings = { { At = 0.7, Color = rgb(60, 60, 72) }, { At = 0.82, Color = rgb(60, 60, 72) } },
	},
	w2_thunder = {
		Fx = { Kind = "Electric", Color = rgb(80, 180, 255), Color2 = rgb(230, 250, 255) },
		Material = Enum.Material.SmoothPlastic,
		Color = rgb(30, 35, 60),
		Grip = rgb(255, 215, 0),
		Rings = {
			{ At = 0.66, Color = rgb(90, 190, 255), Neon = true },
			{ At = 0.78, Color = rgb(90, 190, 255), Neon = true },
			{ At = 0.9, Color = rgb(90, 190, 255), Neon = true },
		},
		Light = rgb(90, 190, 255),
		Sparkles = rgb(140, 210, 255),
	},
	w2_diamond = {
		Fx = { Kind = "Crystal", Color = rgb(140, 235, 255), Color2 = rgb(255, 255, 255) },
		Material = Enum.Material.Glass,
		Color = rgb(170, 240, 255),
		Transparency = 0.2,
		Reflectance = 0.4,
		Grip = rgb(200, 200, 215),
		Sparkles = rgb(255, 255, 255),
	},

	-- World 3: Stadium
	w3_pro = {
		Fx = { Kind = "Fire", Color = rgb(255, 170, 30), Color2 = rgb(255, 250, 210) },
		Material = Enum.Material.SmoothPlastic,
		Color = rgb(22, 22, 30),
		Grip = rgb(45, 45, 45),
		Rings = { { At = 0.62, Color = rgb(255, 200, 40) }, { At = 0.97, Color = rgb(255, 200, 40) } },
	},
	w3_plasma = {
		Fx = { Kind = "Plasma", Color = rgb(190, 70, 255), Color2 = rgb(245, 200, 255) },
		Material = Enum.Material.Glass,
		Color = rgb(210, 150, 255),
		Transparency = 0.55,
		Core = rgb(200, 80, 255),
		Grip = rgb(40, 20, 60),
		Light = rgb(200, 80, 255),
		Sparkles = rgb(220, 140, 255),
	},
	w3_cosmic = {
		Fx = { Kind = "Cosmic", Color = rgb(130, 80, 255), Color2 = rgb(255, 170, 255) },
		Material = Enum.Material.Neon,
		Color = rgb(55, 20, 115),
		Grip = rgb(20, 10, 40),
		Rings = {
			{ At = 0.68, Color = rgb(150, 220, 255), Neon = true },
			{ At = 0.86, Color = rgb(255, 150, 255), Neon = true },
		},
		Light = rgb(140, 90, 255),
		Sparkles = rgb(255, 255, 255),
	},
	w4_driftwood = {
		Fx = { Kind = "Sparks", Color = rgb(250, 220, 150), Color2 = rgb(255, 250, 230) },
		Material = Enum.Material.Wood,
		Color = rgb(196, 176, 146),
		Grip = rgb(40, 140, 170),
	},
	w4_coral = {
		Fx = { Kind = "Crystal", Color = rgb(255, 140, 120), Color2 = rgb(255, 230, 220) },
		Material = Enum.Material.SmoothPlastic,
		Color = rgb(255, 118, 96),
		Grip = rgb(250, 240, 230),
		Rings = { { At = 0.7, Color = rgb(255, 210, 190) }, { At = 0.86, Color = rgb(255, 210, 190) } },
	},
	w4_tsunami = {
		Fx = { Kind = "Electric", Color = rgb(60, 200, 255), Color2 = rgb(230, 250, 255) },
		Material = Enum.Material.Neon,
		Color = rgb(24, 120, 210),
		Grip = rgb(10, 40, 80),
		Rings = {
			{ At = 0.68, Color = rgb(200, 250, 255), Neon = true },
			{ At = 0.86, Color = rgb(120, 230, 255), Neon = true },
		},
		Light = rgb(80, 200, 255),
		Sparkles = rgb(230, 250, 255),
	},
}

local BALL_STYLES: { [string]: BallStyle } = {
	w1_baseball = {
		Color = rgb(248, 246, 238),
		Stitches = rgb(205, 30, 35),
		Fx = { Kind = "Fire", Color = rgb(255, 110, 20), Color2 = rgb(255, 220, 90), Flame = true },
	},
	w1_tennis = {
		Material = Enum.Material.Fabric,
		Color = rgb(210, 240, 60),
		Seam = rgb(250, 250, 240),
		Fx = { Kind = "Fire", Color = rgb(170, 240, 40), Color2 = rgb(250, 255, 170), Flame = true },
	},
	w1_glow = {
		Material = Enum.Material.Glass,
		Color = rgb(150, 255, 215),
		Core = rgb(90, 255, 190),
		Light = rgb(120, 255, 200),
		Fx = { Kind = "Sparks", Color = rgb(90, 255, 190), Color2 = rgb(220, 255, 240) },
	},
	w1_comet = {
		Material = Enum.Material.Neon,
		Color = rgb(255, 140, 40),
		Rocks = rgb(70, 45, 35),
		Fire = rgb(255, 120, 20),
		Trail = rgb(255, 110, 20),
		Fx = { Kind = "Fire", Color = rgb(255, 110, 20), Color2 = rgb(255, 230, 120), Flame = true, Always = true },
	},
	w2_leather = {
		Material = Enum.Material.Leather,
		Color = rgb(150, 90, 50),
		Stitches = rgb(245, 230, 200),
		Fx = { Kind = "Fire", Color = rgb(255, 130, 40), Color2 = rgb(255, 225, 150), Flame = true },
	},
	w2_neon = {
		Material = Enum.Material.Neon,
		Color = rgb(255, 50, 200),
		Bands = rgb(40, 10, 50),
		Light = rgb(255, 50, 200),
		Sparkles = rgb(255, 150, 230),
		Fx = { Kind = "Sparks", Color = rgb(255, 50, 200), Color2 = rgb(255, 200, 245), Always = true },
	},
	w2_meteor = {
		Material = Enum.Material.Basalt,
		Color = rgb(75, 30, 20),
		Rocks = rgb(50, 25, 20),
		Cracks = rgb(255, 110, 10),
		Fire = rgb(255, 80, 0),
		Trail = rgb(255, 80, 0),
		Light = rgb(255, 100, 20),
		Fx = { Kind = "Fire", Color = rgb(255, 70, 0), Color2 = rgb(255, 200, 60), Flame = true, Always = true },
	},
	w3_plasmaball = {
		Material = Enum.Material.Neon,
		Color = rgb(180, 90, 255),
		Shell = rgb(220, 150, 255),
		Orbits = rgb(240, 200, 255),
		Light = rgb(180, 90, 255),
		Sparkles = rgb(230, 180, 255),
		Fx = { Kind = "Plasma", Color = rgb(180, 80, 255), Color2 = rgb(245, 210, 255), Always = true },
	},
	w3_galaxy = {
		Material = Enum.Material.Neon,
		Color = rgb(35, 20, 95),
		Stars = rgb(255, 255, 255),
		Ring = rgb(150, 180, 255),
		Shell = rgb(120, 160, 255),
		Light = rgb(100, 120, 255),
		Sparkles = rgb(255, 255, 255),
		Trail = rgb(130, 110, 255),
		Fx = { Kind = "Cosmic", Color = rgb(120, 100, 255), Color2 = rgb(255, 190, 255), Always = true },
	},
	w4_beachball = {
		Color = rgb(250, 80, 70),
		Bands = rgb(255, 255, 255), -- beach-ball stripes
		Trail = rgb(255, 200, 120),
		Fx = { Kind = "Sparks", Color = rgb(255, 200, 80), Color2 = rgb(255, 255, 230) },
	},
	w4_pearl = {
		Material = Enum.Material.SmoothPlastic,
		Color = rgb(246, 242, 236),
		Reflectance = 0.35, -- pearly shine
		Light = rgb(255, 245, 235),
		Sparkles = rgb(255, 255, 255),
		Trail = rgb(240, 230, 255),
		Fx = { Kind = "Crystal", Color = rgb(240, 230, 255), Color2 = rgb(255, 255, 255), Always = true },
	},
	w4_sunstone = {
		Material = Enum.Material.Neon,
		Color = rgb(255, 170, 30),
		Light = rgb(255, 190, 60),
		Sparkles = rgb(255, 240, 160),
		Trail = rgb(255, 140, 20),
		Fx = { Kind = "Fire", Color = rgb(255, 150, 20), Color2 = rgb(255, 240, 150), Flame = true, Always = true },
	},
}

local DEFAULT_BAT_FX: Fx = { Kind = "Sparks", Color = rgb(255, 200, 60), Color2 = rgb(255, 250, 220) }
local DEFAULT_BALL_FX: Fx = { Kind = "Fire", Color = rgb(255, 110, 20), Color2 = rgb(255, 220, 90), Flame = true }

-- Effect settings for a bat / ball id (see the Fx type above).
function Skins.GetBatFx(id: string?): Fx
	local style = id and BAT_STYLES[id]
	return style and style.Fx or DEFAULT_BAT_FX
end

function Skins.GetBallFx(id: string?): Fx
	local style = id and BALL_STYLES[id]
	return style and style.Fx or DEFAULT_BALL_FX
end

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------

local function newPart(props): Part
	local p = Instance.new("Part")
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

-- Cylinder from x0 to x1 along the X axis (Roblox cylinders are aligned with X).
local function cylinder(x0: number, x1: number, diameter: number, props): Part
	local p = newPart(props)
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(x1 - x0, diameter, diameter)
	p.CFrame = CFrame.new((x0 + x1) / 2, 0, 0)
	return p
end

-- Welds every part to the root with an explicit offset (a classic Weld, not a WeldConstraint).
-- A WeldConstraint records the offset only once it becomes active in the world; the bat is built outside the world
-- and then jointed to the hand, so its parts ended up stuck somewhere else and only the handle was held.
-- A Weld's C0 is a plain property, so the parts stay exactly where they were built, on the server and client.
local function weldAll(model: Model, root: BasePart)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p ~= root then
			local weld = Instance.new("Weld")
			weld.Part0 = root
			weld.Part1 = p
			weld.C0 = root.CFrame:ToObjectSpace(p.CFrame)
			weld.Parent = p
		end
	end
end

local function addLight(parent: BasePart, color: Color3)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = 2
	light.Range = 8
	light.Parent = parent
end

local function addSparkles(parent: BasePart, color: Color3)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Sparkles"
	e.Texture = SPARKLE_TEXTURE
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.Rate = 8
	e.Lifetime = NumberRange.new(0.4, 0.8)
	e.Speed = NumberRange.new(0.5, 1.5)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Size = NumberSequence.new(0.3, 0)
	e.Parent = parent
end

----------------------------------------------------------------------
-- Bats
----------------------------------------------------------------------

function Skins.BuildBat(def): Model
	local style: BatStyle = BAT_STYLES[def.Id] or {}
	local length = (style.Length or 4.8) * Skins.BAT_SCALE
	local thick = (style.Thickness or 0.72) * Skins.BAT_SCALE
	local main = {
		Material = style.Material or Enum.Material.SmoothPlastic,
		Color = style.Color or def.Color,
		Reflectance = style.Reflectance or 0,
		Transparency = style.Transparency or 0,
	}

	local model = Instance.new("Model")
	model.Name = "BatModel"

	--[[
		Real baseball bat profile (fractions of the length), like a classic wooden bat:
		  small knob | thin taped handle 0 - 0.32 | long smooth taper 0.32 - 0.68 | thick barrel 0.68 - 0.985 | rounded end
		The barrel is about 3.5x as thick as the handle (a bit chunkier than a real bat so it reads well on screen).
		A twig (style.Branch) has the same shape, just shorter, with a little branch stub.
	]]
	local handleD = thick * 0.28
	local HANDLE_END, BARREL_START, BARREL_END = 0.32, 0.68, 0.985
	local function diameterAt(fraction: number): number
		if fraction >= BARREL_START then
			return thick
		elseif fraction <= HANDLE_END then
			return handleD
		end
		local t = (fraction - HANDLE_END) / (BARREL_START - HANDLE_END)
		t = t * t * (3 - 2 * t) -- smooth S-curve like a real taper
		return handleD + (thick - handleD) * t
	end

	-- Grip tape: every bat has it (white by default, like a classic bat; skins pick their own color)
	local tapeColor = style.Grip or Color3.fromRGB(245, 245, 240)
	local h, sat, v = tapeColor:ToHSV()
	-- the thin lines between the wraps: darker on light tape, lighter on dark tape
	local seamColor = Color3.fromHSV(h, sat, if v > 0.5 then v * 0.55 else math.min(v + 0.3, 1))

	-- Handle (the root part). Under the tape, so its color shows as the seams between the wraps.
	local handle = cylinder(0, length * HANDLE_END, handleD, {
		Name = "Handle",
		Material = Enum.Material.SmoothPlastic,
		Color = seamColor,
	})
	handle.Parent = model
	model.PrimaryPart = handle

	-- Tape wraps: slightly slanted bands with small gaps, like tape wound around the handle
	local knobD = handleD * 1.55
	local tapeFrom, tapeTo = knobD * 0.3, length * HANDLE_END
	local wraps = 11
	local pitch = (tapeTo - tapeFrom) / wraps
	for i = 1, wraps do
		local wrap = cylinder(-pitch * 0.43, pitch * 0.43, handleD * 1.1, {
			Name = "Tape",
			Material = Enum.Material.Fabric,
			Color = tapeColor,
		})
		wrap.CFrame = CFrame.new(tapeFrom + pitch * (i - 0.5), 0, 0) * CFrame.Angles(0, 0, math.rad(10))
		wrap.Parent = model
	end

	-- Taper: many short segments that get gradually thicker (looks smooth)
	local segments = 24
	for i = 1, segments do
		local f0 = HANDLE_END + (BARREL_START - HANDLE_END) * (i - 1) / segments
		local f1 = HANDLE_END + (BARREL_START - HANDLE_END) * i / segments
		cylinder(length * f0, length * f1 + 0.01, diameterAt((f0 + f1) / 2), main).Parent = model
	end

	-- Barrel (its middle is the sweet spot, see Worlds.ContactOffset)
	local barrel = cylinder(length * BARREL_START, length * BARREL_END, thick, main)
	barrel.Name = "Barrel"
	barrel.Parent = model

	-- Rounded end cap and knob: flattened spheres (SpecialMesh needs no uploaded asset)
	local function ellipsoid(x: number, lengthX: number, diameter: number, props)
		local p = newPart(props)
		p.Size = Vector3.new(lengthX, diameter, diameter)
		p.CFrame = CFrame.new(x, 0, 0)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
		p.Parent = model
		return p
	end
	ellipsoid(length * BARREL_END, thick * 0.4, thick * 0.98, main)
	-- Knob: a small rounded disc just a bit wider than the handle (right below the bottom hand)
	cylinder(-knobD * 0.08, knobD * 0.12, knobD, main).Parent = model
	ellipsoid(-knobD * 0.08, knobD * 0.28, knobD, main)
	cylinder(knobD * 0.12, knobD * 0.3, (knobD + handleD * 1.1) / 2, main).Parent = model

	if style.Core then
		local core = cylinder(length * 0.55, length * BARREL_END, thick * 0.45, {
			Material = Enum.Material.Neon,
			Color = style.Core,
		})
		core.Parent = model
	end

	for _, ring in style.Rings or {} do
		local x = length * ring.At
		local diameter = diameterAt(ring.At) * 1.06
		cylinder(x - 0.07 * Skins.BAT_SCALE, x + 0.07 * Skins.BAT_SCALE, diameter, {
			Material = if ring.Neon then Enum.Material.Neon else Enum.Material.SmoothPlastic,
			Color = ring.Color,
		}).Parent =
			model
	end

	if style.Spikes then
		local count = 12
		for i = 1, count do
			local x = length * (0.66 + 0.3 * ((i - 1) % 4) / 3)
			local angle = (i / count) * math.pi * 2 + ((i - 1) % 4) * 0.5
			local spike = newPart({
				Material = Enum.Material.Metal,
				Color = style.Spikes,
				Size = Vector3.new(0.09, 0.32, 0.09) * Skins.BAT_SCALE,
			})
			spike.CFrame = CFrame.new(x, 0, 0)
				* CFrame.Angles(angle, 0, 0)
				* CFrame.new(0, thick / 2 + 0.12 * Skins.BAT_SCALE, 0)
			spike.Parent = model
		end
	end

	if style.Branch then
		local stub = cylinder(-0.25 * Skins.BAT_SCALE, 0.25 * Skins.BAT_SCALE, thick * 0.55, main)
		stub.CFrame = CFrame.new(length * 0.55, thick * 0.35, 0) * CFrame.Angles(0, 0, math.rad(40))
		stub.Parent = model
	end

	if style.Light then
		addLight(barrel, style.Light)
	end
	if style.Sparkles then
		addSparkles(barrel, style.Sparkles)
	end

	weldAll(model, handle)
	return model
end

----------------------------------------------------------------------
-- Balls
----------------------------------------------------------------------

Skins.BALL_SIZE = 1.2

-- Returns a ball Model; its PrimaryPart is the ball itself (decorations are welded to it).
-- Move it with model.PrimaryPart.CFrame = ... (or model:PivotTo).
-- Point on a baseball/tennis seam (the classic curve that wraps around the ball), as a unit direction.
local function seamDir(t: number): Vector3
	return Vector3.new(
		math.cos(t) + 0.45 * math.cos(3 * t),
		math.sin(t) - 0.45 * math.sin(3 * t),
		1.1 * math.sin(2 * t)
	).Unit
end

-- A small bar lying on the ball surface: centered at `center`, pointing along `along`, with `normal` as its up.
local function surfaceBar(model: Model, center: Vector3, along: Vector3, normal: Vector3, size: Vector3, props)
	local bar = newPart(props)
	bar.Size = size -- X = width, Y = height off the surface, Z = length (along)
	bar.CFrame = CFrame.lookAt(center, center + along, normal)
	bar.Parent = model
	return bar
end

-- A circle of short segments around `axis` (through the ball center), at `radius`.
local function circle(model: Model, axis: CFrame, radius: number, thickness: number, segments: number, props)
	local segLen = 2 * math.pi * radius / segments * 1.08
	for i = 1, segments do
		local a = (i / segments) * math.pi * 2
		local offset = Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)
		local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
		local position = axis:PointToWorldSpace(offset)
		local seg = newPart(props)
		seg.Size = Vector3.new(thickness, thickness, segLen)
		seg.CFrame = CFrame.lookAt(position, position + axis:VectorToWorldSpace(tangent), axis.UpVector)
		seg.Parent = model
	end
end

-- Returns a ball Model; its PrimaryPart is the ball itself (decorations are welded to it).
-- Move it with model.PrimaryPart.CFrame = ... (or model:PivotTo).
function Skins.BuildBall(def): Model
	local style: BallStyle = BALL_STYLES[def.Id] or {}
	local size = Skins.BALL_SIZE
	local r = size / 2
	local model = Instance.new("Model")
	model.Name = "Ball"
	-- Same "random" details every time for the same ball (shop preview = ball in flight)
	local seed = 0
	for i = 1, #def.Id do
		seed = (seed * 31 + string.byte(def.Id, i)) % 1000003
	end
	local rng = Random.new(seed)

	local ball = newPart({
		Name = "BallCore",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(size, size, size),
		Material = style.Material or Enum.Material.SmoothPlastic,
		Color = style.Color or def.Color,
		Reflectance = style.Reflectance or 0,
		Transparency = if style.Core then 0.35 else 0,
	})
	ball.Parent = model
	model.PrimaryPart = ball

	-- Baseball seam: two rows of short slanted stitches forming Vs along the seam curve
	if style.Stitches then
		local count = 44
		for i = 1, count do
			local t = (i / count) * math.pi * 2
			local dir = seamDir(t)
			local tangent = (seamDir(t + 0.01) - seamDir(t - 0.01)).Unit
			local side = tangent:Cross(dir).Unit
			local p = dir * r
			for _, sign in { 1, -1 } do
				-- each half of the V leans back along the seam
				local along = (side * sign * 0.8 - tangent * 0.6).Unit
				local center = (p + side * sign * 0.055).Unit * (r + 0.005)
				surfaceBar(model, center, along, dir, Vector3.new(0.035, 0.03, 0.1), {
					Material = Enum.Material.SmoothPlastic,
					Color = style.Stitches,
				})
			end
		end
	end

	-- Tennis ball seam: one smooth line
	if style.Seam then
		local count = 56
		for i = 1, count do
			local t0, t1 = (i - 1) / count * math.pi * 2, i / count * math.pi * 2
			local a, b = seamDir(t0) * r, seamDir(t1) * r
			local dir = ((a + b) / 2).Unit
			surfaceBar(model, dir * (r + 0.004), b - a, dir, Vector3.new(0.07, 0.03, (b - a).Magnitude + 0.02), {
				Material = Enum.Material.SmoothPlastic,
				Color = style.Seam,
			})
		end
	end

	-- Glowing core inside a see-through glass ball, with a faint inner ring
	if style.Core then
		local core = newPart({
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * size * 0.6,
			Material = Enum.Material.Neon,
			Color = style.Core,
		})
		core.Parent = model
		circle(model, CFrame.Angles(math.rad(70), 0, math.rad(20)), r * 0.72, 0.05, 24, {
			Material = Enum.Material.Neon,
			Color = style.Core,
		})
	end

	-- Rocky lumps sticking out of the surface (comet / meteor)
	if style.Rocks then
		for _ = 1, 14 do
			local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)).Unit
			local s = rng:NextNumber(0.22, 0.4)
			local rock = newPart({
				Material = Enum.Material.Slate,
				Color = style.Rocks,
				Size = Vector3.new(s, s * rng:NextNumber(0.5, 0.8), s * rng:NextNumber(0.8, 1.2)),
			})
			rock.CFrame = CFrame.lookAt(dir * (r - s * 0.15), dir * 2)
				* CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), rng:NextNumber(0, 6))
			rock.Parent = model
		end
	end

	-- Glowing lava cracks: jagged lines across the surface
	if style.Cracks then
		for _ = 1, 4 do
			local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)).Unit
			local heading = dir:Cross(Vector3.new(rng:NextNumber(-1, 1), 1, rng:NextNumber(-1, 1))).Unit
			for _ = 1, 5 do
				local nextDir = (dir + heading * 0.28).Unit
				local a, b = dir * r, nextDir * r
				local mid = ((a + b) / 2).Unit
				surfaceBar(model, mid * (r + 0.005), b - a, mid, Vector3.new(0.05, 0.03, (b - a).Magnitude + 0.03), {
					Material = Enum.Material.Neon,
					Color = style.Cracks,
				})
				-- wander a bit like a real crack
				heading = (heading + mid:Cross(heading) * rng:NextNumber(-0.7, 0.7)).Unit
				heading = (heading - nextDir * heading:Dot(nextDir)).Unit
				dir = nextDir
			end
		end
	end

	-- Two crossing stripes around the ball
	if style.Bands then
		for _, axis in { CFrame.identity, CFrame.Angles(math.rad(90), 0, 0) } do
			circle(model, axis, r + 0.005, 0.07, 28, { Material = Enum.Material.SmoothPlastic, Color = style.Bands })
		end
	end

	-- Atom-like rings orbiting the ball
	if style.Orbits then
		for i, tilt in { 0, 60, 120 } do
			local axis = CFrame.Angles(0, math.rad(tilt), 0) * CFrame.Angles(math.rad(75), 0, 0)
			circle(model, axis, r * (1.45 + i * 0.05), 0.05, 30, {
				Material = Enum.Material.Neon,
				Color = style.Orbits,
			})
		end
	end

	-- Star specks
	if style.Stars then
		for _ = 1, 26 do
			local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)).Unit
			local star = newPart({
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * rng:NextNumber(0.05, 0.11),
				Material = Enum.Material.Neon,
				Color = if rng:NextNumber() < 0.3 then Color3.fromRGB(255, 170, 240) else style.Stars,
			})
			star.CFrame = CFrame.new(dir * r)
			star.Parent = model
		end
	end

	-- Tilted planet ring (two rows of segments for a wide flat look)
	if style.Ring then
		local axis = CFrame.Angles(math.rad(20), 0, math.rad(25))
		circle(model, axis, r * 1.45, 0.06, 36, { Material = Enum.Material.Neon, Color = style.Ring })
		circle(model, axis, r * 1.62, 0.05, 40, {
			Material = Enum.Material.Neon,
			Color = style.Ring:Lerp(Color3.new(1, 1, 1), 0.4),
			Transparency = 0.3,
		})
	end

	if style.Shell then
		local shell = newPart({
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * size * 1.3,
			Material = Enum.Material.ForceField,
			Color = style.Shell,
		})
		shell.Parent = model
	end

	if style.Light then
		addLight(ball, style.Light)
	end
	if style.Sparkles then
		addSparkles(ball, style.Sparkles)
	end
	if style.Fire then
		local fire = Instance.new("Fire")
		fire.Color = style.Fire
		fire.SecondaryColor = Color3.fromRGB(255, 220, 80)
		fire.Size = 2
		fire.Heat = 4
		fire.Parent = ball
	end

	ball:SetAttribute("TrailColor", style.Trail or style.Color or def.Color)
	weldAll(model, ball)
	return model
end

----------------------------------------------------------------------
-- Shop previews
----------------------------------------------------------------------

-- Fills a ViewportFrame with a 3D preview of a bat or ball.
function Skins.FillViewport(viewport: ViewportFrame, def, isBat: boolean)
	viewport:ClearAllChildren()
	local camera = Instance.new("Camera")
	camera.FieldOfView = 35
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	viewport.LightDirection = Vector3.new(-1, -1, -1)
	viewport.Ambient = Color3.fromRGB(170, 170, 170)

	if isBat then
		local bat = Skins.BuildBat(def)
		-- Tilt it diagonally so it fills the frame nicely
		bat:PivotTo(CFrame.Angles(0, 0, math.rad(28)))
		bat.Parent = viewport
		local boxCFrame, boxSize = bat:GetBoundingBox()
		local center = boxCFrame.Position
		-- Back off far enough for the whole bat to fit
		camera.CFrame = CFrame.lookAt(center + Vector3.new(0, 0.3, boxSize.Magnitude * 1.45), center)
	else
		local ball = Skins.BuildBall(def)
		ball.Parent = viewport
		camera.CFrame = CFrame.lookAt(Vector3.new(1.5, 1.1, 3.3), Vector3.zero) -- room for rings
	end
end

return Skins
