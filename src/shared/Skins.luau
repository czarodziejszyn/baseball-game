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

type BatStyle = {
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
	Material: Enum.Material?,
	Color: Color3?,
	Reflectance: number?,
	Stitches: Color3?,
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
		Material = Enum.Material.Wood,
		Color = rgb(120, 85, 50),
		Thickness = 0.6,
		Length = 4.4,
		Grip = rgb(200, 175, 125), -- twine
		Branch = true,
	},
	w1_wooden = { Material = Enum.Material.Wood, Color = rgb(205, 155, 95), Grip = rgb(30, 30, 30) },
	w1_aluminum = {
		Material = Enum.Material.Metal,
		Color = rgb(195, 200, 210),
		Reflectance = 0.2,
		Grip = rgb(40, 90, 200),
		Rings = { { At = 0.62, Color = rgb(40, 90, 200) } },
	},
	w1_spiked = {
		Material = Enum.Material.DiamondPlate,
		Color = rgb(80, 80, 92),
		Grip = rgb(35, 35, 35),
		Spikes = rgb(210, 210, 220),
	},
	w1_golden = {
		Material = Enum.Material.Foil,
		Color = rgb(255, 200, 40),
		Reflectance = 0.3,
		Grip = rgb(130, 20, 20),
		Sparkles = rgb(255, 230, 120),
	},

	-- World 2: Sandlot
	w2_slugger = {
		Material = Enum.Material.Wood,
		Color = rgb(150, 55, 35),
		Thickness = 0.82,
		Grip = rgb(240, 240, 240),
	},
	w2_titanium = {
		Material = Enum.Material.Metal,
		Color = rgb(150, 162, 178),
		Reflectance = 0.25,
		Grip = rgb(50, 50, 60),
		Rings = { { At = 0.7, Color = rgb(60, 60, 72) }, { At = 0.82, Color = rgb(60, 60, 72) } },
	},
	w2_thunder = {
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
		Material = Enum.Material.Glass,
		Color = rgb(170, 240, 255),
		Transparency = 0.2,
		Reflectance = 0.4,
		Grip = rgb(200, 200, 215),
		Sparkles = rgb(255, 255, 255),
	},

	-- World 3: Stadium
	w3_pro = {
		Material = Enum.Material.SmoothPlastic,
		Color = rgb(22, 22, 30),
		Grip = rgb(45, 45, 45),
		Rings = { { At = 0.62, Color = rgb(255, 200, 40) }, { At = 0.97, Color = rgb(255, 200, 40) } },
	},
	w3_plasma = {
		Material = Enum.Material.Glass,
		Color = rgb(210, 150, 255),
		Transparency = 0.55,
		Core = rgb(200, 80, 255),
		Grip = rgb(40, 20, 60),
		Light = rgb(200, 80, 255),
		Sparkles = rgb(220, 140, 255),
	},
	w3_cosmic = {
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
}

local BALL_STYLES: { [string]: BallStyle } = {
	w1_baseball = { Color = rgb(245, 243, 235), Stitches = rgb(200, 30, 30) },
	w1_tennis = { Material = Enum.Material.Fabric, Color = rgb(210, 240, 60), Stitches = rgb(250, 250, 240) },
	w1_glow = { Material = Enum.Material.Neon, Color = rgb(120, 255, 200), Light = rgb(120, 255, 200) },
	w1_comet = {
		Material = Enum.Material.Neon,
		Color = rgb(255, 140, 40),
		Fire = rgb(255, 120, 20),
		Trail = rgb(255, 110, 20),
	},
	w2_leather = { Material = Enum.Material.Leather, Color = rgb(150, 90, 50), Stitches = rgb(245, 230, 200) },
	w2_neon = {
		Material = Enum.Material.Neon,
		Color = rgb(255, 50, 200),
		Light = rgb(255, 50, 200),
		Sparkles = rgb(255, 150, 230),
	},
	w2_meteor = {
		Material = Enum.Material.Basalt,
		Color = rgb(110, 35, 20),
		Fire = rgb(255, 80, 0),
		Trail = rgb(255, 80, 0),
	},
	w3_plasmaball = {
		Material = Enum.Material.Neon,
		Color = rgb(180, 90, 255),
		Shell = rgb(220, 150, 255),
		Light = rgb(180, 90, 255),
		Sparkles = rgb(230, 180, 255),
	},
	w3_galaxy = {
		Material = Enum.Material.Neon,
		Color = rgb(35, 20, 95),
		Shell = rgb(120, 160, 255),
		Light = rgb(100, 120, 255),
		Sparkles = rgb(255, 255, 255),
		Trail = rgb(130, 110, 255),
	},
}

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
function Skins.BuildBall(def): Model
	local style: BallStyle = BALL_STYLES[def.Id] or {}
	local size = Skins.BALL_SIZE
	local model = Instance.new("Model")
	model.Name = "Ball"

	local ball = newPart({
		Name = "BallCore",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(size, size, size),
		Material = style.Material or Enum.Material.SmoothPlastic,
		Color = style.Color or def.Color,
		Reflectance = style.Reflectance or 0,
	})
	ball.Parent = model
	model.PrimaryPart = ball

	if style.Stitches then
		-- A baseball-style seam: a curve that wraps around the ball twice.
		local points = 28
		for i = 1, points do
			local t = (i / points) * math.pi * 2
			local dir = Vector3.new(
				math.cos(t) + 0.45 * math.cos(3 * t),
				math.sin(t) - 0.45 * math.sin(3 * t),
				1.1 * math.sin(2 * t)
			).Unit
			local t2 = t + 0.05
			local dir2 = Vector3.new(
				math.cos(t2) + 0.45 * math.cos(3 * t2),
				math.sin(t2) - 0.45 * math.sin(3 * t2),
				1.1 * math.sin(2 * t2)
			).Unit
			local position = dir * (size / 2)
			local stitch = newPart({
				Material = Enum.Material.SmoothPlastic,
				Color = style.Stitches,
				Size = Vector3.new(0.06, 0.05, 0.16),
			})
			stitch.CFrame = CFrame.lookAt(position, position + (dir2 - dir), dir)
			stitch.Parent = model
		end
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
		camera.CFrame = CFrame.lookAt(Vector3.new(1.2, 0.9, 2.6), Vector3.zero)
	end
end

return Skins
