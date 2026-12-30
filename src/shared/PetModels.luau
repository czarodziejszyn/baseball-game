--[[
	PetModels
	Builds the 3D look of every pet out of parts (no uploaded meshes). Used by:
	  - PetFollower (pets following players), PetReveal (the reveal pop-up), Panels (Pets inventory previews)

	Style: realistic proportions and details - head on a neck, chest/belly/hips, jointed legs with paws and
	toes (or hooves), muzzles with nose, nostrils, mouth and jaw, eyes with iris, pupil, highlight and eyelid,
	fur textures, ruffs, tufts and coat markings. Rarer pets are a bit bigger and get rarity effects
	(sparkles, glow, a spinning halo, orbiting orbs).

	To change a pet's look, edit its entry in LOOKS (keyed by pet Id, e.g. "w1_puppy").
	Body plans (Kind): "Quad" (four legs, shaped by a Species preset: dog, cat, bigcat, fox, wolf, bear,
	raccoon, horse, dragon, corgi, dachshund), "Rabbit", "Rodent", "Bird", "Crab", "Turtle", "Lizard".

	Model layout: the pet faces -Z, its feet are at Y = 0, and the invisible PrimaryPart "Root" is at the origin.
	All other parts are welded to Root (or to a pivot), so moving Root moves the whole pet.
	Animated pivots: welds named "AnimJoint" with attribute Anim = "Wag" (tail), "Flap" (wings, attribute Side),
	"Spin" (halo) and the original offset in attribute BaseC0. The model has attribute Flying = true for
	birds/winged pets, and Height (studs, for name tags).
]]

local Pets = require(script.Parent.Pets)

local PetModels = {}

local rgb = Color3.fromRGB
local BLACK = rgb(22, 18, 20)
local WHITE = rgb(250, 248, 245)
local PINK = rgb(235, 150, 160)
local GOLD = rgb(255, 200, 50)
local NOSE = rgb(35, 28, 30)

-- Overall size, and how much bigger each rarity is
local BASE_SCALE = 0.95
local RARITY_SCALE = {
	Common = 1,
	Uncommon = 1,
	Rare = 1.05,
	Epic = 1.1,
	Legendary = 1.16,
	Mythical = 1.22,
	Secret = 1.28,
}

----------------------------------------------------------------------
-- Species presets (proportions for four-legged pets, in studs before scaling)
----------------------------------------------------------------------

local SPECIES: { [string]: any } = {
	dog = {
		LegLen = 1,
		BodyLen = 2.1,
		BodyH = 0.9,
		BodyW = 0.8,
		Head = 0.8,
		Muzzle = 0.36,
		MuzzleW = 0.4,
		MuzzleTilt = 0.16,
		Neck = 0.45,
		NeckAngle = 35,
		Iris = rgb(110, 70, 35),
		Ears = "floppy",
		Tail = "dog",
		Paw = "paw",
	},
	cat = {
		LegLen = 0.85,
		BodyLen = 1.85,
		BodyH = 0.75,
		BodyW = 0.66,
		Head = 0.72,
		Muzzle = 0.16,
		MuzzleW = 0.36,
		Neck = 0.3,
		NeckAngle = 30,
		Iris = rgb(150, 200, 60),
		Slit = true,
		Ears = "pointy",
		Tail = "cat",
		Paw = "paw",
		CatFace = true,
	},
	bigcat = {
		LegLen = 1,
		BodyLen = 2.3,
		BodyH = 0.95,
		BodyW = 0.85,
		Head = 0.9,
		Muzzle = 0.28,
		MuzzleW = 0.5,
		Neck = 0.35,
		NeckAngle = 40,
		Iris = rgb(230, 170, 50),
		Ears = "round",
		Tail = "cat",
		Paw = "paw",
		CatFace = true,
	},
	fox = {
		LegLen = 0.9,
		BodyLen = 1.95,
		BodyH = 0.78,
		BodyW = 0.68,
		Head = 0.7,
		Muzzle = 0.46,
		MuzzleW = 0.3,
		MuzzleTilt = 0.18,
		Neck = 0.42,
		NeckAngle = 35,
		Iris = rgb(225, 150, 40),
		Slit = true,
		Ears = "pointy",
		EarSize = 1.35,
		Tail = "brush",
		Paw = "paw",
	},
	wolf = {
		LegLen = 1.15,
		BodyLen = 2.2,
		BodyH = 0.92,
		BodyW = 0.78,
		Head = 0.82,
		Muzzle = 0.48,
		MuzzleW = 0.38,
		MuzzleTilt = 0.16,
		Neck = 0.48,
		NeckAngle = 35,
		Iris = rgb(220, 170, 60),
		Ears = "pointy",
		EarSize = 1.1,
		Tail = "brush",
		Paw = "paw",
	},
	bear = {
		LegLen = 0.78,
		BodyLen = 2.2,
		BodyH = 1.15,
		BodyW = 1.05,
		Head = 0.95,
		Muzzle = 0.42,
		MuzzleW = 0.48,
		Neck = 0.3,
		NeckAngle = 55,
		Iris = rgb(60, 35, 20),
		Ears = "round",
		Tail = "stub",
		Paw = "claw",
		LegW = 0.3,
	},
	raccoon = {
		LegLen = 0.65,
		BodyLen = 1.8,
		BodyH = 0.9,
		BodyW = 0.85,
		Head = 0.75,
		Muzzle = 0.36,
		MuzzleW = 0.28,
		Neck = 0.28,
		NeckAngle = 45,
		Iris = rgb(40, 25, 20),
		Ears = "round",
		Tail = "ringed",
		Paw = "claw",
	},
	horse = {
		LegLen = 1.35,
		BodyLen = 2.1,
		BodyH = 0.95,
		BodyW = 0.76,
		Head = 0.6,
		Muzzle = 0.62,
		MuzzleW = 0.34,
		Neck = 0.85,
		NeckAngle = 28,
		MuzzleTilt = 0.45,
		Iris = rgb(50, 30, 25),
		Ears = "pointy",
		EarSize = 0.8,
		Tail = "horse",
		Paw = "hoof",
		LegW = 0.15,
	},
	dragon = {
		LegLen = 0.85,
		BodyLen = 2.3,
		BodyH = 0.95,
		BodyW = 0.95,
		Head = 0.72,
		Muzzle = 0.62,
		MuzzleW = 0.42,
		Neck = 0.75,
		NeckAngle = 30,
		Iris = rgb(255, 200, 40),
		Slit = true,
		Ears = "none",
		Tail = "dragon",
		Paw = "claw",
		Teeth = true,
		Scales = true,
		LegW = 0.24,
	},
	corgi = {
		LegLen = 0.5,
		BodyLen = 2.05,
		BodyH = 0.85,
		BodyW = 0.8,
		Head = 0.74,
		Muzzle = 0.34,
		MuzzleW = 0.36,
		MuzzleTilt = 0.16,
		Neck = 0.35,
		NeckAngle = 40,
		Iris = rgb(100, 60, 30),
		Ears = "pointy",
		EarSize = 1.35,
		Tail = "puff",
		Paw = "paw",
	},
	dachshund = {
		LegLen = 0.42,
		BodyLen = 2.6,
		BodyH = 0.72,
		BodyW = 0.66,
		Head = 0.7,
		Muzzle = 0.44,
		MuzzleW = 0.34,
		MuzzleTilt = 0.16,
		Neck = 0.4,
		NeckAngle = 40,
		Iris = rgb(90, 50, 25),
		Ears = "floppy",
		EarSize = 1.25,
		Tail = "dog",
		Paw = "paw",
	},
}

----------------------------------------------------------------------
-- Looks
----------------------------------------------------------------------

--[[
	Common fields: Kind, Species (Quad only), Main (coat), Second (belly / chest / muzzle), MuzzleColor, Jaw,
	EarColor, EarInner, EarTip, Socks (lower legs), TailColor, TailTip, Nose, Iris, Material, Reflectance
	Any Species field can be overridden per pet (e.g. LegLen, Ears, Tail).
	Pattern: "stripes" | "spots" | "mask" | "blaze" | "saddle", PatternColor
	Fluffy = chest ruff and feathering, Whiskers = true
	Extras: { Mane, RainbowMane, Horn, Horns, Spikes, Wings, Flame, Crown, Collar, Medal, Bandana,
	          Cap, FoamFinger, Nemes, Bun, Popcorn, BirdHead }
	Bird fields: Beak ("short" | "hook" | "parrot"), Upright (owl), Tufts, Crest, WingColor, TailFeathers,
	             Legs, FacialDisc, Chick (fluffy baby bird)
]]
local LOOKS: { [string]: any } = {
	-- World 1: Backyard
	w1_puppy = {
		Kind = "Quad",
		Species = "dog",
		LegLen = 0.85,
		Head = 0.82,
		Main = rgb(205, 160, 110),
		Second = rgb(245, 228, 200),
		EarColor = rgb(140, 95, 60),
		Pattern = "spots",
		PatternColor = rgb(140, 95, 60),
		Extras = { Collar = rgb(210, 45, 45) },
	},
	w1_kitten = {
		Kind = "Quad",
		Species = "cat",
		Main = rgb(235, 170, 105),
		Second = rgb(255, 240, 220),
		Pattern = "stripes",
		PatternColor = rgb(170, 95, 45),
		Whiskers = true,
	},
	w1_bunny = { Kind = "Rabbit", Main = rgb(245, 243, 240), Second = rgb(255, 250, 248), EarInner = PINK, Nose = PINK },
	w1_hamster = {
		Kind = "Rodent",
		Main = rgb(225, 150, 75),
		Second = rgb(255, 245, 225),
		EarInner = PINK,
		Nose = PINK,
	},
	w1_fox = {
		Kind = "Quad",
		Species = "fox",
		Main = rgb(215, 105, 40),
		Second = rgb(252, 248, 240),
		Socks = rgb(45, 32, 28),
		EarTip = rgb(45, 32, 28),
		EarInner = rgb(250, 240, 230),
		TailTip = WHITE,
		Whiskers = true,
		Fluffy = true,
	},
	w1_owl = {
		Kind = "Bird",
		Upright = true,
		Main = rgb(135, 98, 68),
		Second = rgb(225, 205, 170),
		WingColor = rgb(115, 82, 56),
		Beak = "short",
		Tufts = true,
		FacialDisc = rgb(210, 185, 150),
		Iris = rgb(255, 175, 30),
		Pattern = "spots",
		PatternColor = rgb(95, 66, 45),
		Legs = rgb(210, 190, 150),
	},
	w1_golden_retriever = {
		Kind = "Quad",
		Species = "dog",
		LegLen = 1.05,
		Main = rgb(235, 175, 75),
		Second = rgb(250, 215, 140),
		EarColor = rgb(215, 150, 60),
		Tail = "brush",
		TailTip = rgb(250, 210, 130),
		Fluffy = true,
		Reflectance = 0.06,
		Extras = { Collar = rgb(40, 90, 200), Medal = true },
	},
	w1_unicorn_pup = {
		Kind = "Quad",
		Species = "horse",
		Main = rgb(252, 246, 252),
		Second = rgb(255, 230, 245),
		MuzzleColor = rgb(255, 225, 240),
		EarInner = rgb(255, 180, 220),
		Nose = rgb(230, 160, 200),
		Socks = rgb(245, 225, 255),
		TailColor = rgb(190, 140, 255),
		Iris = rgb(120, 70, 160),
		Extras = { Horn = rgb(255, 215, 120), RainbowMane = true },
	},
	w1_cosmic_corgi = {
		Kind = "Quad",
		Species = "corgi",
		Main = rgb(75, 45, 160),
		Second = rgb(215, 195, 255),
		EarInner = rgb(255, 150, 235),
		Socks = rgb(215, 195, 255),
		TailColor = rgb(215, 195, 255),
		Pattern = "stars",
		Iris = rgb(120, 220, 255),
		Fluffy = true,
		Extras = { Collar = rgb(90, 230, 255) },
	},

	-- World 2: Sandlot
	w2_lizard = {
		Kind = "Lizard",
		Main = rgb(115, 170, 75),
		Second = rgb(205, 225, 150),
		PatternColor = rgb(75, 120, 50),
		Iris = rgb(230, 180, 40),
	},
	w2_crab = { Kind = "Crab", Main = rgb(215, 70, 50), Second = rgb(250, 180, 150) },
	w2_turtle = {
		Kind = "Turtle",
		Main = rgb(110, 160, 85), -- skin
		Second = rgb(95, 120, 60), -- shell
		PatternColor = rgb(150, 140, 80), -- scute rims
		Iris = rgb(130, 90, 40),
	},
	w2_parrot = {
		Kind = "Bird",
		Main = rgb(35, 185, 80),
		Second = rgb(230, 210, 60),
		Head = rgb(35, 185, 80),
		WingColor = rgb(35, 100, 220),
		TailFeathers = rgb(220, 45, 45),
		Beak = "parrot",
		Crest = rgb(225, 45, 45),
		Iris = rgb(250, 240, 200),
		Legs = rgb(120, 110, 120),
		LongTail = true,
	},
	w2_raccoon = {
		Kind = "Quad",
		Species = "raccoon",
		Main = rgb(130, 128, 135),
		Second = rgb(225, 222, 225),
		MuzzleColor = rgb(230, 228, 230),
		TailColor = rgb(135, 132, 138),
		TailTip = rgb(45, 42, 48),
		Socks = rgb(60, 58, 62),
		Pattern = "mask",
		PatternColor = rgb(40, 38, 42),
		Whiskers = true,
	},
	w2_desert_wolf = {
		Kind = "Quad",
		Species = "wolf",
		Main = rgb(200, 160, 110),
		Second = rgb(245, 228, 200),
		TailTip = rgb(140, 105, 70),
		EarInner = rgb(235, 210, 180),
		Fluffy = true,
		Extras = { Bandana = rgb(195, 40, 40) },
	},
	w2_phoenix_chick = {
		Kind = "Bird",
		Chick = true,
		Main = rgb(255, 135, 30),
		Second = rgb(255, 215, 90),
		WingColor = rgb(250, 90, 20),
		TailFeathers = rgb(255, 60, 20),
		Beak = "short",
		Crest = rgb(255, 80, 20),
		Iris = rgb(255, 230, 120),
		Legs = rgb(255, 170, 50),
		Extras = { Flame = rgb(255, 120, 20) },
	},
	w2_sand_dragon = {
		Kind = "Quad",
		Species = "dragon",
		Main = rgb(215, 180, 115),
		Second = rgb(245, 225, 175),
		TailTip = rgb(175, 130, 70),
		Extras = { Wings = rgb(190, 140, 80), Horns = rgb(110, 75, 45), Spikes = rgb(170, 125, 65) },
	},
	w2_pharaoh_cat = {
		Kind = "Quad",
		Species = "cat",
		LegLen = 1,
		Main = rgb(38, 34, 42),
		Second = rgb(58, 52, 64),
		EarInner = rgb(200, 150, 60),
		Nose = rgb(60, 50, 55),
		Iris = rgb(255, 200, 40),
		TailTip = GOLD,
		Extras = { Nemes = true, Collar = GOLD },
	},

	-- World 3: Stadium
	w3_hot_dog_pup = {
		Kind = "Quad",
		Species = "dachshund",
		Main = rgb(160, 80, 45),
		Second = rgb(200, 125, 80),
		EarColor = rgb(125, 60, 35),
		Extras = { Bun = true },
	},
	w3_popcorn_bunny = {
		Kind = "Rabbit",
		Main = rgb(225, 185, 125),
		Second = rgb(250, 232, 200),
		EarInner = rgb(230, 70, 60),
		Nose = rgb(220, 80, 80),
		Extras = { Popcorn = true },
	},
	w3_mascot_bear = {
		Kind = "Quad",
		Species = "bear",
		Main = rgb(120, 80, 45),
		Second = rgb(195, 155, 110),
		MuzzleColor = rgb(195, 155, 110),
		Extras = { Cap = rgb(30, 60, 140) },
	},
	w3_foam_finger_fox = {
		Kind = "Quad",
		Species = "fox",
		Main = rgb(215, 105, 40),
		Second = rgb(252, 248, 240),
		Socks = rgb(45, 32, 28),
		EarTip = rgb(45, 32, 28),
		EarInner = rgb(250, 240, 230),
		TailTip = WHITE,
		Whiskers = true,
		Extras = { FoamFinger = rgb(40, 90, 255) },
	},
	w3_eagle = {
		Kind = "Bird",
		Main = rgb(90, 58, 38),
		Second = rgb(110, 75, 50),
		Head = WHITE,
		WingColor = rgb(75, 48, 30),
		TailFeathers = WHITE,
		Beak = "hook",
		Iris = rgb(240, 200, 60),
		Legs = rgb(250, 200, 50),
	},
	w3_mvp_tiger = {
		Kind = "Quad",
		Species = "bigcat",
		Main = rgb(240, 135, 30),
		Second = rgb(252, 245, 232),
		MuzzleColor = rgb(252, 245, 232),
		Pattern = "stripes",
		PatternColor = rgb(35, 25, 25),
		TailTip = BLACK,
		Whiskers = true,
		Extras = { Medal = true },
	},
	w3_champion_lion = {
		Kind = "Quad",
		Species = "bigcat",
		Main = rgb(225, 175, 90),
		Second = rgb(245, 220, 165),
		MuzzleColor = rgb(245, 220, 165),
		Tail = "lion",
		TailTip = rgb(120, 65, 30),
		Whiskers = true,
		Extras = { Mane = rgb(165, 90, 35), Crown = true },
	},
	w3_diamond_griffin = {
		Kind = "Quad",
		Species = "bigcat",
		Main = rgb(165, 225, 250),
		Second = rgb(225, 245, 255),
		Material = Enum.Material.Glass,
		Reflectance = 0.25,
		Tail = "lion",
		TailTip = rgb(110, 190, 250),
		Extras = { Wings = rgb(205, 240, 255), BirdHead = WHITE },
	},
	w3_grand_slam_dragon = {
		Kind = "Quad",
		Species = "dragon",
		Main = rgb(190, 25, 40),
		Second = rgb(245, 225, 195),
		TailTip = GOLD,
		Extras = { Wings = rgb(140, 15, 30), Horns = GOLD, Spikes = GOLD, Flame = rgb(255, 140, 30), Crown = true },
	},

	-- World 4: Beach
	w4_sand_crab = { Kind = "Crab", Main = rgb(235, 140, 70), Second = rgb(252, 210, 160) },
	w4_beach_pup = {
		Kind = "Quad",
		Species = "dog",
		Main = rgb(222, 180, 105),
		Second = rgb(248, 232, 200),
		EarColor = rgb(190, 140, 75),
		Extras = { Cap = rgb(30, 170, 200) },
	},
	w4_sea_turtle = {
		Kind = "Turtle",
		Main = rgb(120, 175, 150),
		Second = rgb(40, 120, 110),
		PatternColor = rgb(200, 200, 140),
		Iris = rgb(60, 40, 30),
	},
	w4_seagull = {
		Kind = "Bird",
		Main = rgb(240, 242, 244),
		Second = WHITE,
		Head = WHITE,
		WingColor = rgb(150, 160, 172),
		TailFeathers = rgb(60, 64, 70),
		Beak = "short",
		Iris = rgb(240, 220, 120),
		Legs = rgb(250, 170, 60),
	},
	w4_surf_otter = {
		Kind = "Rodent",
		Main = rgb(128, 88, 58),
		Second = rgb(220, 190, 150),
		EarInner = rgb(100, 70, 45),
		Nose = rgb(40, 30, 25),
	},
	w4_pelican = {
		Kind = "Bird",
		Upright = true,
		Main = rgb(246, 242, 232),
		Second = WHITE,
		Head = WHITE,
		WingColor = rgb(200, 196, 186),
		TailFeathers = rgb(90, 90, 96),
		Beak = "hook",
		Iris = rgb(60, 120, 200),
		Legs = rgb(250, 180, 60),
	},
	w4_golden_iguana = {
		Kind = "Lizard",
		Main = rgb(236, 186, 50),
		Second = rgb(252, 228, 140),
		PatternColor = rgb(200, 140, 30),
		Iris = rgb(200, 60, 40),
	},
	w4_tide_dragon = {
		Kind = "Quad",
		Species = "dragon",
		Main = rgb(30, 160, 195),
		Second = rgb(200, 240, 240),
		TailTip = rgb(240, 250, 255),
		Extras = { Wings = rgb(20, 110, 160), Horns = rgb(230, 245, 250), Spikes = rgb(120, 220, 230) },
	},
	w4_pearl_pegasus = {
		Kind = "Quad",
		Species = "horse",
		Main = rgb(250, 246, 252),
		Second = rgb(255, 255, 255),
		Reflectance = 0.2,
		TailTip = rgb(200, 170, 250),
		Extras = { Wings = rgb(255, 250, 255), Crown = true },
	},
}

----------------------------------------------------------------------
-- Builder
----------------------------------------------------------------------

type Builder = {
	model: Model,
	root: Part,
	s: number,
	joints: { { part: BasePart, anchor: BasePart } },
	pivots: { { part: BasePart, anim: string, side: number } },
	look: any,
	-- filled in by the body plan:
	snout: Vector3?,
	headCenter: Vector3?,
	haloRadius: number?,
}

local function newBuilder(name: string, s: number, look): Builder
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.one * 0.2
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CFrame = CFrame.identity
	root.Parent = model
	model.PrimaryPart = root
	return { model = model, root = root, s = s, joints = {}, pivots = {}, look = look }
end

-- Scales a local position / frame by the pet size.
local function P(b: Builder, v: Vector3): Vector3
	return v * b.s
end
local function CF(b: Builder, cf: CFrame): CFrame
	return cf.Rotation + cf.Position * b.s
end

local function newPart(b: Builder, props, anchor: BasePart?): Part
	local p = Instance.new("Part")
	p.Anchored = false
	p.Massless = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = b.look.Material or Enum.Material.SmoothPlastic
	p.Reflectance = b.look.Reflectance or 0
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = b.model
	table.insert(b.joints, { part = p, anchor = anchor or b.root })
	return p
end

type Opts = { Material: Enum.Material?, Reflectance: number?, Transparency: number?, anchor: BasePart?, Name: string? }

local function apply(p: Part, opts: Opts?)
	if opts then
		if opts.Material then
			p.Material = opts.Material
		end
		if opts.Reflectance then
			p.Reflectance = opts.Reflectance
		end
		if opts.Transparency then
			p.Transparency = opts.Transparency
		end
		if opts.Name then
			p.Name = opts.Name
		end
	end
end

-- Ellipsoid (a part with a sphere mesh that stretches to the part's size).
local function ell(b: Builder, size: Vector3, cf: CFrame, color: Color3, opts: Opts?): Part
	local p = newPart(b, { Size = P(b, size), CFrame = CF(b, cf), Color = color }, opts and opts.anchor)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	apply(p, opts)
	return p
end

local function ball(b: Builder, d: number, pos: Vector3, color: Color3, opts: Opts?): Part
	local p = newPart(b, {
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * d * b.s,
		CFrame = CFrame.new(P(b, pos)),
		Color = color,
	}, opts and opts.anchor)
	apply(p, opts)
	return p
end

local function box(b: Builder, size: Vector3, cf: CFrame, color: Color3, opts: Opts?): Part
	local p = newPart(b, { Size = P(b, size), CFrame = CF(b, cf), Color = color }, opts and opts.anchor)
	apply(p, opts)
	return p
end

-- Cylinder between two (unscaled) points.
local function cyl(b: Builder, a: Vector3, c: Vector3, d: number, color: Color3, opts: Opts?): Part
	local pa, pc = P(b, a), P(b, c)
	local dir = pc - pa
	local cf = if math.abs(dir.Unit.Y) > 0.999
		then CFrame.new((pa + pc) / 2) * CFrame.Angles(0, 0, math.rad(90))
		else CFrame.lookAt((pa + pc) / 2, pc) * CFrame.Angles(0, math.rad(90), 0)
	local p = newPart(b, {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(dir.Magnitude, d * b.s, d * b.s),
		CFrame = cf,
		Color = color,
	}, opts and opts.anchor)
	apply(p, opts)
	return p
end

-- Isosceles triangle in the XY plane of `cf` (apex toward +Y), made of two wedges.
local function tri(b: Builder, width: number, height: number, thick: number, cf: CFrame, color: Color3, opts: Opts?)
	for _, side in { -1, 1 } do
		local w = Instance.new("WedgePart")
		w.Anchored = false
		w.Massless = true
		w.CanCollide = false
		w.CanQuery = false
		w.CanTouch = false
		w.CastShadow = false
		w.Material = b.look.Material or Enum.Material.SmoothPlastic
		w.Color = color
		w.Size = P(b, Vector3.new(thick, height, width / 2))
		-- the wedge's tall side (+Z) points at the middle of the triangle
		w.CFrame = CF(b, cf * CFrame.new(side * width / 4, 0, 0) * CFrame.Angles(0, math.rad(-side * 90), 0))
		if opts and opts.Material then
			w.Material = opts.Material
		end
		w.Parent = b.model
		table.insert(b.joints, { part = w, anchor = (opts and opts.anchor) or b.root })
	end
end

-- Invisible pivot (tail base, wing root...) that can be animated; parts attached with opts.anchor = pivot.
local function pivot(b: Builder, name: string, pos: Vector3, anim: string?, side: number?): Part
	local p = newPart(b, { Name = name, Size = Vector3.one * 0.1, CFrame = CFrame.new(P(b, pos)), Transparency = 1 })
	if anim then
		table.insert(b.pivots, { part = p, anim = anim, side = side or 1 })
	end
	return p
end

local function finish(b: Builder): Model
	local animated = {}
	for _, info in b.pivots do
		animated[info.part] = info
	end
	for _, j in b.joints do
		local weld = Instance.new("Weld")
		weld.Part0 = j.anchor
		weld.Part1 = j.part
		weld.C0 = j.anchor.CFrame:ToObjectSpace(j.part.CFrame)
		local info = animated[j.part]
		if info then
			weld.Name = "AnimJoint"
			weld:SetAttribute("Anim", info.anim)
			weld:SetAttribute("Side", info.side)
			weld:SetAttribute("BaseC0", weld.C0)
		end
		weld.Parent = j.part
	end
	local _, size = b.model:GetBoundingBox()
	b.model:SetAttribute("Height", size.Y)
	return b.model
end

-- Frame at `pos` whose front (-Z) faces `dir` (safe when dir is straight up/down).
local function facing(pos: Vector3, dir: Vector3): CFrame
	local up = if math.abs(dir.Unit.Y) > 0.99 then Vector3.new(0, 0, -1) else Vector3.yAxis
	return CFrame.lookAt(pos, pos + dir, up)
end

----------------------------------------------------------------------
-- Anatomy helpers
----------------------------------------------------------------------

local GLOSS = { Material = Enum.Material.SmoothPlastic, Reflectance = 0.25 }
local PLAIN = { Material = Enum.Material.SmoothPlastic }

local function withAnchor(opts: Opts?, anchor: BasePart?): Opts?
	if not anchor then
		return opts
	end
	local o = table.clone(opts or {})
	o.anchor = anchor
	return o
end

-- Ellipsoid stretched between two points (its Z axis along a -> c): limbs, necks, tail segments.
local function limb(b: Builder, a: Vector3, c: Vector3, width: number, depth: number, color: Color3, opts: Opts?): Part
	local dir = c - a
	return ell(
		b,
		Vector3.new(width, depth, dir.Magnitude * 1.15 + math.min(width, depth) * 0.4),
		facing((a + c) / 2, dir),
		color,
		opts
	)
end

-- A chain of limbs through points with tapering thickness (tails, long necks).
local function chain(
	b: Builder,
	points: { Vector3 },
	fromD: number,
	toD: number,
	color: Color3,
	opts: Opts?,
	tipColor: Color3?
)
	for i = 1, #points - 1 do
		local t = (i - 1) / math.max(#points - 2, 1)
		local d = fromD + (toD - fromD) * t
		local c = if tipColor and i >= #points - 2 then tipColor else color
		limb(b, points[i], points[i + 1], d, d, c, opts)
	end
end

-- A realistic eye looking along `dir`: dark eyeball, colored iris, pupil (round or slit), highlight, eyelid.
local function eye(b: Builder, pos: Vector3, dir: Vector3, size: number, iris: Color3, slit: boolean?, lid: Color3?)
	local cf = facing(pos, dir)
	ell(b, Vector3.new(size, size * 0.86, size * 0.5), cf, rgb(25, 20, 18), GLOSS)
	ell(b, Vector3.new(size * 0.8, size * 0.72, size * 0.2), cf * CFrame.new(0, 0, -size * 0.17), iris, GLOSS)
	if slit then
		ell(b, Vector3.new(size * 0.16, size * 0.64, size * 0.2), cf * CFrame.new(0, 0, -size * 0.21), BLACK, GLOSS)
	else
		ell(b, Vector3.new(size * 0.42, size * 0.42, size * 0.2), cf * CFrame.new(0, 0, -size * 0.21), BLACK, GLOSS)
	end
	ball(b, size * 0.17, (cf * CFrame.new(-size * 0.16, size * 0.18, -size * 0.3)).Position, WHITE, GLOSS)
	if lid then
		ell(b, Vector3.new(size * 1.2, size * 0.38, size * 0.6), cf * CFrame.new(0, size * 0.5, -size * 0.02), lid)
	end
end

-- Pointy ear (triangle with thickness, inner color, optional dark tip), standing at `base`.
local function pointyEar(
	b: Builder,
	base: Vector3,
	side: number,
	w: number,
	h: number,
	color: Color3,
	inner: Color3,
	tip: Color3?
)
	local cf = CFrame.new(base + Vector3.new(0, h * 0.42, 0))
		* CFrame.Angles(0, math.rad(-side * 22), 0)
		* CFrame.Angles(math.rad(-10), 0, math.rad(-side * 12))
	tri(b, w, h, w * 0.14, cf, color)
	tri(b, w * 0.6, h * 0.72, w * 0.06, cf * CFrame.new(0, -h * 0.1, -w * 0.06), inner)
	ell(b, Vector3.new(w * 0.36, h * 0.3, w * 0.08), cf * CFrame.new(0, -h * 0.3, -w * 0.09), WHITE:Lerp(inner, 0.3))
	if tip then
		tri(b, w * 0.36, h * 0.32, w * 0.16, cf * CFrame.new(0, h * 0.34, 0), tip)
	end
end

-- Spots / patches lying on an ellipsoid surface (center, half-sizes) at fixed directions.
local function patches(
	b: Builder,
	center: Vector3,
	half: Vector3,
	dirs: { Vector3 },
	size: number,
	color: Color3,
	opts: Opts?
)
	for i, d in dirs do
		local u = d.Unit
		local pos = center + Vector3.new(u.X * half.X, u.Y * half.Y, u.Z * half.Z)
		local s = size * (0.75 + (i % 3) * 0.2)
		ell(b, Vector3.new(s, s * 0.75, s * 0.18), facing(pos, u), color, opts)
	end
end

-- Flame crest of neon triangles on top of a head.
local function flameCrest(b: Builder, top: Vector3, color: Color3, size: number)
	for i, dx in { -0.5, 0, 0.5 } do
		local h = (if i == 2 then 0.6 else 0.42) * size
		tri(b, 0.3 * size, h, 0.1 * size, CFrame.new(top + Vector3.new(dx * 0.4 * size, h / 2, 0.05)), color, {
			Material = Enum.Material.Neon,
		})
	end
end

local function crown(b: Builder, top: Vector3, r: number)
	cyl(b, top, top + Vector3.new(0, r * 0.32, 0), r * 1.35, GOLD, { Material = Enum.Material.Foil, Reflectance = 0.3 })
	for k = 0, 4 do
		local a = k / 5 * math.pi * 2
		local pos = top + Vector3.new(math.cos(a) * r * 0.6, r * 0.48, math.sin(a) * r * 0.6)
		-- triangle faces outward
		tri(b, r * 0.32, r * 0.42, r * 0.08, CFrame.lookAt(pos, pos + Vector3.new(math.cos(a), 0, math.sin(a))), GOLD, {
			Material = Enum.Material.Foil,
		})
		ball(
			b,
			r * 0.14,
			pos + Vector3.new(0, r * 0.26, 0),
			if k % 2 == 0 then rgb(230, 30, 60) else rgb(60, 160, 255),
			{
				Material = Enum.Material.Neon,
			}
		)
	end
end

-- Frame at `center` whose Z axis runs along `along`, with the wing "sheet" (Size = width, thickness, length)
-- standing up and facing mostly front/back, tilted back a bit - so wings read well from the front and
-- from behind (how you see pets following you).
local function wingFrame(center: Vector3, along: Vector3): CFrame
	local reference = Vector3.new(0, 1, 0.6).Unit
	local inPlane = (reference - along * along:Dot(reference)).Unit
	return CFrame.fromMatrix(center, inPlane, along:Cross(inPlane))
end

--[[
	Big wings on the back: feathered (griffin) or a bat-like membrane with finger bones (dragons).
	Each wing is on a "Flap" pivot.
]]
local function backWings(b: Builder, at: Vector3, span: number, color: Color3, membrane: boolean)
	for _, side in { -1, 1 } do
		local base = at + Vector3.new(side * 0.18, 0, 0)
		local pv = pivot(b, "Wing", base, "Flap", side)
		local o = { anchor = pv }
		local arm = Vector3.new(side * math.cos(math.rad(40)), math.sin(math.rad(40)), 0.25).Unit
		local elbow = base + arm * span * 0.45
		local boneColor = color:Lerp(BLACK, 0.35)
		if membrane then
			-- arm bone, then 4 finger bones fanning out, with membrane panels between them
			limb(b, base, elbow, 0.14, 0.14, boneColor, o)
			local tips = {}
			for k = 0, 3 do
				local angle = math.rad(55 - k * 28)
				local dir = Vector3.new(side * math.cos(angle), math.sin(angle), 0.3 + k * 0.25).Unit
				local tip = elbow + dir * span * (0.65 - k * 0.06)
				limb(b, elbow, tip, 0.07, 0.07, boneColor, o)
				ball(b, 0.08, tip, boneColor, o)
				table.insert(tips, tip)
			end
			table.insert(tips, base + Vector3.new(side * 0.1, -0.15, span * 0.35))
			for k = 1, #tips - 1 do
				local mid = (elbow + tips[k] + tips[k + 1]) / 3
				local along = ((tips[k] + tips[k + 1]) / 2 - elbow).Unit
				local width = (tips[k] - tips[k + 1]).Magnitude
				ell(
					b,
					Vector3.new(width * 0.9, 0.05, span * 0.62),
					wingFrame(mid, along),
					color,
					withAnchor({ Transparency = 0.05 }, pv)
				)
			end
		else
			-- feathered: covert layer + long primary feathers
			limb(b, base, elbow, 0.32, 0.18, color, o)
			ell(b, Vector3.new(0.7, 0.1, span * 0.7), wingFrame(base + arm * span * 0.38, arm), color, o)
			for k = 0, 4 do
				local angle = math.rad(48 - k * 14)
				local dir = Vector3.new(side * math.cos(angle), math.sin(angle), 0.35 + k * 0.15).Unit
				local len = span * (0.62 - k * 0.04)
				ell(
					b,
					Vector3.new(0.24, 0.05, len),
					facing(elbow + dir * len * 0.45, dir),
					color:Lerp(WHITE, 0.12 * k),
					o
				)
			end
		end
	end
	b.model:SetAttribute("Flying", true)
end

----------------------------------------------------------------------
-- Markings that lie flush on the skin
----------------------------------------------------------------------

-- An ellipsoid of the body: frame + half sizes (in unscaled pet space).
type Shape = { cf: CFrame, h: Vector3 }

-- The same ellipsoid `limb` builds between a and c.
local function limbShape(a: Vector3, c: Vector3, width: number, depth: number): Shape
	local dir = c - a
	local length = dir.Magnitude * 1.15 + math.min(width, depth) * 0.4
	return { cf = facing((a + c) / 2, dir), h = Vector3.new(width, depth, length) / 2 }
end

--[[
	Where a ray from `origin` (inside the body) along `dir` leaves the body, made of several ellipsoids.
	Returns the skin point and the outward surface normal there.
]]
local function surfaceHit(shapes: { Shape }, origin: Vector3, dir: Vector3): (Vector3, Vector3)
	local bestT, best = 0, nil
	for _, e in shapes do
		local o = e.cf:PointToObjectSpace(origin) / e.h
		local d = e.cf:VectorToObjectSpace(dir) / e.h
		local a = d:Dot(d)
		local bq = 2 * o:Dot(d)
		local cq = o:Dot(o) - 1
		local disc = bq * bq - 4 * a * cq
		if disc >= 0 then
			local t = (-bq + math.sqrt(disc)) / (2 * a)
			if t > bestT then
				bestT, best = t, e
			end
		end
	end
	local point = origin + dir * bestT
	if not best then
		return point, dir.Unit
	end
	local lp = best.cf:PointToObjectSpace(point)
	local normal = best.cf:VectorToWorldSpace(lp / (best.h * best.h)).Unit
	return point, normal
end

-- A thin patch lying on the skin at `point` (normal `n`), long side along `along`. It only sticks out a hair,
-- and being short and flat its ends dip under the curved skin, so it looks painted on.
local function skinPatch(
	b: Builder,
	point: Vector3,
	n: Vector3,
	along: Vector3,
	length: number,
	width: number,
	color: Color3
)
	local t = along - n * along:Dot(n)
	if t.Magnitude < 1e-4 then
		t = n:Cross(Vector3.new(0, 0, 1))
	end
	local cf = CFrame.fromMatrix(point - n * 0.013, t.Unit, n)
	ell(b, Vector3.new(length, 0.032, width), cf, color)
end

--[[
	A stripe painted around the body at z0: from one side over the back to the other side (not the belly),
	slightly wavy and thinner toward its ends.
]]
local function bodyStripe(
	b: Builder,
	shapes: { Shape },
	center: Vector3,
	z0: number,
	width: number,
	color: Color3,
	wave: number
)
	local steps = 9
	local points = {}
	for i = 0, steps do
		local a = math.rad(-25 + 230 * i / steps)
		local origin = Vector3.new(center.X, center.Y, z0 + wave * math.sin(a * 3))
		local p, n = surfaceHit(shapes, origin, Vector3.new(math.cos(a), math.sin(a), 0))
		points[i] = { p = p, n = n, a = a }
	end
	for i = 0, steps - 1 do
		local p0, p1 = points[i], points[i + 1]
		local mid = (p0.p + p1.p) / 2
		local _, n = surfaceHit(
			shapes,
			Vector3.new(center.X, center.Y, mid.Z),
			(mid - Vector3.new(center.X, center.Y, mid.Z)).Unit
		)
		local fromTop = math.abs(math.deg((p0.a + p1.a) / 2) - 90) / 115
		local w = width * (1 - fromTop * 0.65)
		skinPatch(b, mid, n, p1.p - p0.p, (p1.p - p0.p).Magnitude * 1.2, w, color)
	end
end

----------------------------------------------------------------------
-- Four-legged pets
----------------------------------------------------------------------

-- Which way each part of the skeleton is (filled in by quadruped, used by the extras).
type Frame4 = {
	hc: Vector3, -- head center
	H: number, -- head size
	neckBase: Vector3,
	neckDir: Vector3,
	spineY: number,
	Bx: number,
	By: number,
	Bz: number,
	chest: Vector3,
	snout: Vector3, -- nose tip
}

local function quadruped(b: Builder)
	local S = b.look
	local main = S.Main
	local second = S.Second or main
	local L, Bz, By, Bx = S.LegLen, S.BodyLen, S.BodyH, S.BodyW
	local H = S.Head
	local M, Mw = S.Muzzle, S.MuzzleW
	local lower = S.Socks or main
	local legW = S.LegW or Bx * 0.22
	local extras = S.Extras or {}

	-- Torso: chest, belly and hips, with a lighter underside and chest
	local spineY = L + By * 0.5
	local chest = Vector3.new(0, spineY + 0.03, -Bz * 0.25)
	local hips = Vector3.new(0, spineY + 0.02, Bz * 0.27)
	ell(b, Vector3.new(Bx, By * 1.05, Bz * 0.56), CFrame.new(chest), main, { Name = "Body" })
	ell(b, Vector3.new(Bx * 0.93, By * 0.95, Bz * 0.52), CFrame.new(hips), main)
	ell(b, Vector3.new(Bx * 0.86, By * 0.84, Bz * 0.62), CFrame.new(0, spineY - By * 0.03, 0), main)
	ell(b, Vector3.new(Bx * 0.64, By * 0.42, Bz * 0.74), CFrame.new(0, spineY - By * 0.3, -Bz * 0.05), second)
	ell(
		b,
		Vector3.new(Bx * 0.62, By * 0.78, Bz * 0.22),
		CFrame.new(chest + Vector3.new(0, -By * 0.08, -Bz * 0.2)),
		second
	)
	if S.Scales then
		-- belly plates
		for k = 0, 5 do
			local z = -Bz * 0.38 + k * Bz * 0.15
			ell(
				b,
				Vector3.new(Bx * 0.55, 0.06, Bz * 0.11),
				CFrame.new(0, spineY - By * 0.47, z),
				second:Lerp(BLACK, 0.08)
			)
		end
	end

	-- Neck and head
	local theta = math.rad(S.NeckAngle)
	local neckDir = Vector3.new(0, math.cos(theta), -math.sin(theta))
	local neckBase = Vector3.new(0, spineY + By * 0.2, -Bz * 0.4)
	local hc = neckBase + neckDir * (S.Neck + H * 0.3)
	limb(b, neckBase - neckDir * 0.1, hc - neckDir * H * 0.12, Bx * 0.6, Bx * 0.68, main)
	if S.Fluffy then
		-- chest ruff
		for k = -1, 1 do
			local pos = chest + Vector3.new(k * Bx * 0.18, -By * 0.3, -Bz * 0.3)
			ell(
				b,
				Vector3.new(Bx * 0.22, By * 0.36, Bx * 0.14),
				CFrame.new(pos) * CFrame.Angles(math.rad(20), 0, math.rad(k * 10)),
				second
			)
		end
	end

	local headColor = main
	local snoutTip
	if extras.BirdHead then
		-- Griffin: an eagle head on a lion body, with a feather ruff
		local headC = extras.BirdHead
		ell(b, Vector3.new(H * 0.85, H * 0.85, H * 1.0), CFrame.new(hc), headC, { Name = "Head" })
		for k = 0, 7 do
			local a = k / 8 * math.pi * 2
			local pos = hc - neckDir * H * 0.35 + Vector3.new(math.cos(a) * H * 0.4, math.sin(a) * H * 0.3, H * 0.1)
			ell(
				b,
				Vector3.new(H * 0.3, H * 0.12, H * 0.45),
				facing(pos, Vector3.new(math.cos(a), math.sin(a) - 0.4, 0.6)),
				headC
			)
		end
		local beakBase = hc + Vector3.new(0, -H * 0.05, -H * 0.42)
		ell(
			b,
			Vector3.new(H * 0.36, H * 0.34, H * 0.6),
			facing(beakBase + Vector3.new(0, -0.02, -H * 0.22), Vector3.new(0, -0.3, -1)),
			GOLD,
			PLAIN
		)
		ell(
			b,
			Vector3.new(H * 0.16, H * 0.24, H * 0.2),
			CFrame.new(beakBase + Vector3.new(0, -H * 0.22, -H * 0.48)),
			rgb(220, 160, 30),
			PLAIN
		)
		snoutTip = beakBase + Vector3.new(0, 0, -H * 0.5)
		for _, side in { -1, 1 } do
			local dir = Vector3.new(side * 0.75, 0.15, -0.65).Unit
			eye(
				b,
				hc + Vector3.new(dir.X * H * 0.4, H * 0.12, dir.Z * H * 0.45),
				dir,
				H * 0.2,
				S.Iris or rgb(230, 170, 40),
				false,
				headC
			)
		end
	else
		ell(b, Vector3.new(H * 0.88, H * 0.8, H * 0.95), CFrame.new(hc), headColor, { Name = "Head" })
		if S.CatFace then
			for _, side in { -1, 1 } do
				ell(
					b,
					Vector3.new(H * 0.42, H * 0.36, H * 0.38),
					CFrame.new(hc + Vector3.new(side * H * 0.26, -H * 0.16, -H * 0.18)),
					headColor
				)
			end
		end
		-- Muzzle with jaw, mouth line, nose and nostrils
		local mdir = Vector3.new(0, -(S.MuzzleTilt or 0.28), -1).Unit
		local mlen = M + Mw * 0.3
		local mc = hc + Vector3.new(0, -H * 0.1, 0) + mdir * (H * 0.3 + mlen * 0.45)
		local mcf = facing(mc, mdir)
		ell(b, Vector3.new(Mw, Mw * 0.78, mlen), mcf, S.MuzzleColor or main)
		ell(b, Vector3.new(Mw * 0.8, Mw * 0.34, mlen * 0.86), mcf * CFrame.new(0, -Mw * 0.33, 0.03), S.Jaw or second)
		ell(
			b,
			Vector3.new(Mw * 0.84, Mw * 0.05, mlen * 0.8),
			mcf * CFrame.new(0, -Mw * 0.2, 0.02),
			rgb(60, 40, 40),
			PLAIN
		)
		local nose = (mcf * CFrame.new(0, Mw * 0.2, -mlen * 0.47)).Position
		snoutTip = nose
		if S.CatFace then
			-- small triangular nose and whisker pads
			tri(
				b,
				Mw * 0.38,
				Mw * 0.26,
				0.05,
				facing(nose + Vector3.new(0, 0.01, -0.02), mdir) * CFrame.Angles(0, 0, math.pi),
				S.Nose or PINK,
				PLAIN
			)
			for _, side in { -1, 1 } do
				ball(
					b,
					Mw * 0.46,
					(mcf * CFrame.new(side * Mw * 0.2, -Mw * 0.05, -mlen * 0.3)).Position,
					S.MuzzleColor or second
				)
			end
		else
			ell(b, Vector3.new(Mw * 0.55, Mw * 0.36, 0.14), facing(nose, mdir), S.Nose or NOSE, GLOSS)
			for _, side in { -1, 1 } do
				ball(b, Mw * 0.1, nose + Vector3.new(side * Mw * 0.11, -Mw * 0.05, -0.06), BLACK, PLAIN)
			end
		end
		if S.Teeth then
			for _, side in { -1, 1 } do
				for k = 0, 2 do
					local pos = (mcf * CFrame.new(side * Mw * 0.36, -Mw * 0.26, -mlen * 0.35 + k * mlen * 0.2)).Position
					tri(
						b,
						0.06,
						0.1,
						0.03,
						facing(pos, Vector3.new(side, 0, 0)) * CFrame.Angles(0, 0, math.pi),
						WHITE,
						PLAIN
					)
				end
			end
		end
		if S.Whiskers then
			for _, side in { -1, 1 } do
				for k = -1, 1 do
					local from = (mcf * CFrame.new(side * Mw * 0.3, -Mw * 0.08 + k * 0.03, -mlen * 0.3)).Position
					cyl(
						b,
						from,
						from + Vector3.new(side * H * 0.55, k * 0.08 - 0.03, 0.08),
						0.02,
						rgb(240, 240, 240),
						PLAIN
					)
				end
			end
		end
		-- Eyes
		for _, side in { -1, 1 } do
			local dir = Vector3.new(side * 0.5, 0.1, -0.86).Unit
			local pos = hc + Vector3.new(dir.X * H * 0.4, H * 0.08, dir.Z * H * 0.43)
			eye(b, pos, dir, H * (S.EyeSize or 0.2), S.Iris, S.Slit, headColor)
		end
		-- Ears
		local earKind = S.Ears
		local f = S.EarSize or 1
		for _, side in { -1, 1 } do
			local ep = hc + Vector3.new(side * H * 0.27, H * 0.33, H * 0.1)
			if earKind == "pointy" then
				pointyEar(b, ep, side, H * 0.4 * f, H * 0.52 * f, S.EarColor or headColor, S.EarInner or PINK, S.EarTip)
			elseif earKind == "floppy" then
				local ear = S.EarColor or headColor
				local c = ep + Vector3.new(side * H * 0.16, -H * 0.3 * f, 0.02)
				ell(
					b,
					Vector3.new(0.07, H * 0.62 * f, H * 0.34),
					CFrame.new(c) * CFrame.Angles(math.rad(-8), 0, math.rad(side * 16)),
					ear
				)
				ell(
					b,
					Vector3.new(0.09, H * 0.24, H * 0.3),
					CFrame.new(ep + Vector3.new(side * H * 0.08, -H * 0.02, 0.02)),
					ear
				)
			elseif earKind == "round" then
				local cf = CFrame.new(ep + Vector3.new(side * H * 0.06, H * 0.02, 0))
					* CFrame.Angles(0, math.rad(-side * 15), 0)
				ell(b, Vector3.new(H * 0.3, H * 0.28, 0.1), cf, S.EarColor or headColor)
				ell(b, Vector3.new(H * 0.18, H * 0.16, 0.04), cf * CFrame.new(0, -0.01, -0.05), S.EarInner or second)
			end
		end
	end

	-- Legs: upper leg, lower leg, pastern and paw (or hoof)
	local function foot(pos: Vector3)
		if S.Paw == "hoof" then
			cyl(b, pos + Vector3.new(0, -0.04, 0), pos + Vector3.new(0, 0.16, 0), legW * 1.3, rgb(70, 60, 55), PLAIN)
			ell(b, Vector3.new(legW * 1.5, legW * 0.7, legW * 1.5), CFrame.new(pos + Vector3.new(0, 0.22, 0)), lower)
		else
			ell(
				b,
				Vector3.new(legW * 1.35, legW * 0.6, legW * 1.6),
				CFrame.new(pos + Vector3.new(0, 0.02, -legW * 0.2)),
				lower
			)
			for k = -1, 1 do
				local toe = pos + Vector3.new(k * legW * 0.34, 0.03, -legW * 0.85)
				ball(b, legW * 0.42, toe, lower)
				if S.Paw == "claw" then
					ell(
						b,
						Vector3.new(legW * 0.12, legW * 0.12, legW * 0.35),
						facing(toe + Vector3.new(0, -0.02, -legW * 0.25), Vector3.new(0, -0.4, -1)),
						rgb(235, 225, 200),
						PLAIN
					)
				end
			end
		end
	end
	local thighs: { Shape } = {}
	for _, side in { -1, 1 } do
		local x = side * Bx * 0.31
		-- front leg
		local shoulder = Vector3.new(x, spineY, -Bz * 0.3)
		local elbow = Vector3.new(x, L * 0.62, -Bz * 0.28)
		local wrist = Vector3.new(x, L * 0.2, -Bz * 0.31)
		local paw = Vector3.new(x, 0.06, -Bz * 0.34)
		limb(b, shoulder + Vector3.new(0, 0.05, 0), elbow, Bx * 0.34, Bx * 0.4, main)
		limb(b, elbow, wrist, legW, legW, if S.Socks then lower else main)
		limb(b, wrist, paw + Vector3.new(0, 0.05, -0.02), legW * 0.85, legW * 0.85, lower)
		foot(paw)
		-- hind leg: a big thigh, a gentle bend at the knee and the hock, and a near-vertical foot
		local hip = Vector3.new(x, spineY + 0.03, Bz * 0.3)
		local stifle = Vector3.new(x, L * 0.52, Bz * 0.26)
		local hock = Vector3.new(x, L * 0.24, Bz * 0.35)
		local hpaw = Vector3.new(x, 0.06, Bz * 0.33)
		limb(b, hip + Vector3.new(0, 0.08, 0), stifle, Bx * 0.44, Bx * 0.56, main)
		table.insert(thighs, limbShape(hip + Vector3.new(0, 0.08, 0), stifle, Bx * 0.44, Bx * 0.56))
		limb(b, stifle, hock, legW * 1.3, legW * 1.4, if S.Socks then lower else main) -- muscular lower thigh
		limb(b, hock, hpaw + Vector3.new(0, 0.05, 0), legW * 0.85, legW * 0.85, lower)
		foot(hpaw)
		if S.Fluffy then
			-- feathering behind the front legs
			ell(
				b,
				Vector3.new(legW * 0.5, L * 0.35, legW * 0.9),
				CFrame.new(elbow + Vector3.new(0, -L * 0.12, legW * 0.5)) * CFrame.Angles(math.rad(-15), 0, 0),
				main:Lerp(WHITE, 0.1)
			)
		end
	end

	-- Tail (on an animated pivot so it can wag)
	local tailKind = S.Tail
	local tailColor = S.TailColor or main
	local tb = Vector3.new(0, spineY + By * 0.25, Bz * 0.5)
	if tailKind ~= "none" then
		local tp = pivot(b, "Tail", tb, "Wag")
		local o = { anchor = tp }
		if tailKind == "stub" then
			ell(b, Vector3.new(0.2, 0.2, 0.26), CFrame.new(tb + Vector3.new(0, 0.02, 0.08)), tailColor, o)
		elseif tailKind == "puff" then
			ball(b, Bx * 0.45, tb + Vector3.new(0, 0.02, 0.08), tailColor, o)
		elseif tailKind == "dog" then
			local pts = {}
			for k = 0, 5 do
				table.insert(pts, tb + Vector3.new(0, 0.07 * k + 0.012 * k * k, 0.17 * k - 0.008 * k * k))
			end
			chain(b, pts, Bx * 0.2, Bx * 0.08, tailColor, o, S.TailTip)
		elseif tailKind == "cat" or tailKind == "lion" then
			local pts = {}
			for k = 0, 8 do
				local up = if k > 4 then 0.1 * (k - 4) ^ 1.4 else -0.04 * k
				table.insert(pts, tb + Vector3.new(0, up, 0.19 * k * (1 - k / 28)))
			end
			chain(b, pts, Bx * 0.16, Bx * 0.1, tailColor, o, if tailKind == "cat" then S.TailTip else nil)
			if tailKind == "lion" then
				ell(
					b,
					Vector3.new(0.26, 0.32, 0.3),
					CFrame.new(pts[#pts] + Vector3.new(0, 0.1, 0.02)),
					S.TailTip or tailColor,
					o
				)
			end
		elseif tailKind == "brush" or tailKind == "ringed" then
			for k = 1, 6 do
				local pos = tb + Vector3.new(0, -0.06 * k + 0.012 * k * k, 0.2 * k)
				local w = Bx * (0.26 + 0.16 * math.sin(math.pi * k / 7))
				local color = if tailKind == "ringed"
					then (if k % 2 == 0 then (S.TailTip or BLACK) else tailColor)
					else (if k >= 6 and S.TailTip then S.TailTip else tailColor)
				ell(b, Vector3.new(w, w * 0.95, 0.42), facing(pos, Vector3.new(0, -0.25 + 0.06 * k, 1)), color, o)
			end
		elseif tailKind == "horse" then
			for k = -2, 2 do
				local to = tb + Vector3.new(k * 0.06, -L * 0.85, 0.32 + math.abs(k) * 0.04)
				limb(b, tb + Vector3.new(k * 0.03, 0, 0.05), to, 0.09, 0.13, tailColor:Lerp(WHITE, (k + 2) * 0.06), o)
			end
		elseif tailKind == "dragon" then
			local pts = {}
			for k = 0, 9 do
				table.insert(pts, tb + Vector3.new(math.sin(k * 0.55) * 0.12, -0.05 * k, 0.26 * k))
			end
			chain(b, pts, Bx * 0.5, Bx * 0.12, tailColor, o)
			local last = pts[#pts]
			tri(
				b,
				0.45,
				0.45,
				0.06,
				CFrame.new(last + Vector3.new(0, 0, 0.2)) * CFrame.Angles(math.rad(90), 0, 0),
				S.TailTip or tailColor,
				o
			)
			if extras.Spikes then
				for k = 1, 8, 2 do
					tri(
						b,
						0.18,
						0.2,
						0.04,
						CFrame.new(pts[k] + Vector3.new(0, Bx * 0.22, 0)) * CFrame.Angles(0, math.rad(90), 0),
						extras.Spikes,
						o
					)
				end
			end
		end
	end

	-- Coat patterns
	local pc = S.PatternColor or BLACK
	-- the body and head as ellipsoids, to paint markings exactly on the skin
	local bodyShapes: { Shape } = {
		{ cf = CFrame.new(chest), h = Vector3.new(Bx, By * 1.05, Bz * 0.56) / 2 },
		{ cf = CFrame.new(hips), h = Vector3.new(Bx * 0.93, By * 0.95, Bz * 0.52) / 2 },
		{ cf = CFrame.new(0, spineY - By * 0.03, 0), h = Vector3.new(Bx * 0.86, By * 0.84, Bz * 0.62) / 2 },
	}
	local headShapes: { Shape } = { { cf = CFrame.new(hc), h = Vector3.new(H * 0.88, H * 0.8, H * 0.95) / 2 } }
	local bodyCenter = Vector3.new(0, spineY, 0)
	if S.Pattern == "stripes" then
		local count = if S.Species == "bigcat" then 8 else 6
		for k = 0, count - 1 do
			local z = -Bz * 0.4 + k * Bz * 0.8 / (count - 1)
			bodyStripe(b, bodyShapes, bodyCenter, z, Bx * (if S.Species == "bigcat" then 0.1 else 0.08), pc, 0.04)
		end
		-- stripes on the outside of the thighs
		for _, thigh in thighs do
			local center = thigh.cf.Position
			local side = if center.X > 0 then 1 else -1
			for k = -1, 1, 2 do
				local p, n = surfaceHit({ thigh }, center + Vector3.new(0, k * 0.12, 0), Vector3.new(side, 0, 0))
				skinPatch(b, p, n, Vector3.new(0, 0.3 * k, -1), Bx * 0.32, Bx * 0.07, pc)
			end
		end
		-- forehead stripes
		for _, dx in { -0.35, 0, 0.35 } do
			local p, n = surfaceHit(headShapes, hc, Vector3.new(dx, 0.8, -0.55).Unit)
			skinPatch(b, p, n, Vector3.new(0, 1, 0.4), H * 0.22, H * 0.045, pc)
		end
	elseif S.Pattern == "spots" then
		-- irregular patches (two overlapping blobs each), flush with the skin
		for i, d in
			{
				Vector3.new(0.75, 0.55, -0.35),
				Vector3.new(-0.65, 0.7, 0.45),
				Vector3.new(0.15, 1, 0.55),
			}
		do
			local p, n = surfaceHit(bodyShapes, bodyCenter, d.Unit)
			local size = Bx * (0.42 + (i % 2) * 0.12)
			skinPatch(b, p, n, Vector3.new(0, 0, 1), size, size * 0.75, pc)
			local p2, n2 = surfaceHit(bodyShapes, bodyCenter, (d + Vector3.new(0.1, -0.15, 0.25)).Unit)
			skinPatch(b, p2, n2, Vector3.new(0.3, 0, 1), size * 0.7, size * 0.55, pc)
		end
		-- patch around one eye, painted on the head
		local p, n = surfaceHit(headShapes, hc, Vector3.new(0.55, 0.25, -0.8).Unit)
		skinPatch(b, p, n, Vector3.new(0, 1, 0), H * 0.36, H * 0.32, pc)
	elseif S.Pattern == "mask" then
		ell(b, Vector3.new(H * 0.92, H * 0.24, H * 0.93), CFrame.new(hc + Vector3.new(0, H * 0.07, -0.01)), pc)
	elseif S.Pattern == "stars" then
		for _, d in
			{
				Vector3.new(0.6, 0.5, -0.2),
				Vector3.new(-0.5, 0.6, 0.3),
				Vector3.new(0.2, 0.8, 0.5),
				Vector3.new(-0.7, 0.2, -0.3),
				Vector3.new(0.7, 0.1, 0.5),
				Vector3.new(-0.2, 0.85, -0.4),
			}
		do
			local u = d.Unit
			ball(
				b,
				0.09,
				Vector3.new(u.X * Bx * 0.5, spineY + u.Y * By * 0.5, u.Z * Bz * 0.45),
				WHITE,
				{ Material = Enum.Material.Neon }
			)
		end
	end

	-- Extras
	local neckMid = neckBase + neckDir * (S.Neck * 0.45)
	local neckFrame = facing(neckMid, neckDir)
	if extras.Collar then
		ell(b, Vector3.new(Bx * 0.72, Bx * 0.8, 0.12), neckFrame, extras.Collar, PLAIN)
		ball(
			b,
			0.14,
			(neckFrame * CFrame.new(0, -Bx * 0.42, -0.02)).Position + Vector3.new(0, -0.08, 0),
			GOLD,
			{ Material = Enum.Material.Foil }
		)
	end
	if extras.Medal then
		local mp = chest + Vector3.new(0, By * 0.05, -Bz * 0.3)
		for _, side in { -1, 1 } do
			cyl(
				b,
				neckMid + Vector3.new(side * Bx * 0.3, 0, 0),
				mp + Vector3.new(side * 0.05, 0.1, 0),
				0.05,
				rgb(40, 90, 220),
				PLAIN
			)
		end
		cyl(b, mp, mp + Vector3.new(0, 0, -0.06), 0.3, GOLD, { Material = Enum.Material.Foil, Reflectance = 0.3 })
	end
	if extras.Bandana then
		tri(
			b,
			Bx * 0.85,
			Bx * 0.55,
			0.05,
			facing(neckMid + Vector3.new(0, -Bx * 0.2, -Bx * 0.3), Vector3.new(0, -0.3, -1))
				* CFrame.Angles(0, 0, math.pi),
			extras.Bandana,
			PLAIN
		)
	end
	if extras.Mane then
		local mane = extras.Mane
		limb(b, neckBase - neckDir * 0.05, hc - neckDir * H * 0.05, Bx * 0.95, Bx * 1.05, mane)
		for ring = 0, 1 do
			local count = 12 - ring * 2
			for k = 0, count - 1 do
				local a = k / count * math.pi * 2
				local radius = H * (0.55 + ring * 0.18)
				local pos = hc
					+ Vector3.new(math.cos(a) * radius, math.sin(a) * radius * 0.95, H * (0.18 + ring * 0.15))
				local out = Vector3.new(math.cos(a), math.sin(a), 0.5)
				ell(
					b,
					Vector3.new(H * 0.3, H * 0.3, H * 0.5),
					facing(pos, out),
					mane:Lerp(rgb(90, 45, 20), ring * 0.25 + (k % 2) * 0.1)
				)
			end
		end
	end
	if extras.RainbowMane then
		local colors = {
			rgb(255, 110, 140),
			rgb(255, 180, 80),
			rgb(255, 235, 110),
			rgb(120, 225, 140),
			rgb(100, 180, 255),
			rgb(180, 130, 255),
		}
		for k, color in colors do
			local t = (k - 1) / (#colors - 1)
			local pos = hc + Vector3.new(0, H * 0.3, H * 0.1) - neckDir * (t * (S.Neck + H * 0.3))
			ell(
				b,
				Vector3.new(0.12, 0.35, 0.32),
				CFrame.new(pos + Vector3.new(0, 0.05, 0.05))
					* CFrame.Angles(math.rad(-30), 0, math.rad(if k % 2 == 0 then 12 else -12)),
				color
			)
		end
		ell(
			b,
			Vector3.new(0.28, 0.18, 0.3),
			CFrame.new(hc + Vector3.new(0, H * 0.38, -H * 0.3)) * CFrame.Angles(math.rad(-30), 0, 0),
			colors[1]
		)
	end
	if extras.Horn then
		local base = hc + Vector3.new(0, H * 0.36, -H * 0.25)
		local dir = Vector3.new(0, 1, -0.45).Unit
		for k = 0, 4 do
			local d = 0.16 - k * 0.028
			cyl(
				b,
				base + dir * (k * 0.13),
				base + dir * (k * 0.13 + 0.14),
				d,
				extras.Horn,
				{ Material = Enum.Material.Foil, Reflectance = 0.25 }
			)
			cyl(
				b,
				base + dir * (k * 0.13 + 0.06),
				base + dir * (k * 0.13 + 0.085),
				d * 1.08,
				extras.Horn:Lerp(BLACK, 0.15),
				PLAIN
			)
		end
	end
	if extras.Horns then
		for _, side in { -1, 1 } do
			local a = hc + Vector3.new(side * H * 0.22, H * 0.3, H * 0.2)
			local bpt = a + Vector3.new(side * 0.12, 0.22, 0.25)
			local c = bpt + Vector3.new(side * 0.02, 0.05, 0.28)
			limb(b, a, bpt, 0.13, 0.13, extras.Horns, PLAIN)
			limb(b, bpt, c, 0.08, 0.08, extras.Horns, PLAIN)
		end
	end
	if extras.Spikes then
		for k = 0, 7 do
			local t = k / 7
			local pos = if t < 0.4
				then neckBase + neckDir * (S.Neck * (1 - t / 0.4)) + Vector3.new(0, 0, Bx * 0.25)
				else Vector3.new(0, spineY + By * 0.5, -Bz * 0.4 + (t - 0.4) / 0.6 * Bz * 0.85)
			tri(
				b,
				0.22,
				0.24,
				0.04,
				CFrame.new(pos + Vector3.new(0, 0.08, 0)) * CFrame.Angles(0, math.rad(90), 0),
				extras.Spikes
			)
		end
	end
	if extras.Wings then
		backWings(b, Vector3.new(0, spineY + By * 0.4, -Bz * 0.15), 1.7, extras.Wings, extras.BirdHead == nil)
	end
	local headTop = hc + Vector3.new(0, H * 0.38, 0)
	if extras.Flame then
		flameCrest(b, headTop + Vector3.new(0, 0, H * 0.15), extras.Flame, H)
	end
	if extras.Crown then
		crown(b, headTop + Vector3.new(0, 0.02, 0), H * 0.35)
	end
	if extras.Cap then
		local cap = extras.Cap
		ell(b, Vector3.new(H * 0.9, H * 0.5, H * 0.92), CFrame.new(hc + Vector3.new(0, H * 0.3, 0.02)), cap, PLAIN)
		ell(
			b,
			Vector3.new(H * 0.66, 0.05, H * 0.5),
			CFrame.new(hc + Vector3.new(0, H * 0.27, -H * 0.6)) * CFrame.Angles(math.rad(8), 0, 0),
			cap,
			PLAIN
		)
		ball(b, 0.08, hc + Vector3.new(0, H * 0.56, 0.02), WHITE, PLAIN)
	end
	if extras.FoamFinger then
		local hand = Vector3.new(Bx * 0.62, spineY + By * 0.1, -Bz * 0.3)
		box(b, Vector3.new(0.22, 0.38, 0.42), CFrame.new(hand), extras.FoamFinger, PLAIN)
		limb(
			b,
			hand + Vector3.new(0, 0.15, -0.1),
			hand + Vector3.new(0, 0.75, -0.1),
			0.16,
			0.16,
			extras.FoamFinger,
			PLAIN
		)
		cyl(b, hand + Vector3.new(0, -0.2, 0), hand + Vector3.new(-0.15, -0.5, 0.05), 0.07, rgb(230, 230, 230), PLAIN)
	end
	if extras.Nemes then
		local gold, blue = GOLD, rgb(40, 80, 190)
		ell(
			b,
			Vector3.new(H * 0.96, H * 0.62, H * 1.0),
			CFrame.new(hc + Vector3.new(0, H * 0.18, 0.04)),
			gold,
			{ Material = Enum.Material.Foil }
		)
		for _, y in { 0.22, 0.38 } do
			ell(b, Vector3.new(H * 0.98, 0.04, H * 1.02), CFrame.new(hc + Vector3.new(0, H * y, 0.04)), blue, PLAIN)
		end
		for _, side in { -1, 1 } do
			local flap = hc + Vector3.new(side * H * 0.46, -H * 0.3, 0.02)
			box(b, Vector3.new(0.1, H * 0.75, H * 0.42), CFrame.new(flap), gold, { Material = Enum.Material.Foil })
			for _, dy in { -0.2, 0.0, 0.2 } do
				box(b, Vector3.new(0.12, 0.05, H * 0.44), CFrame.new(flap + Vector3.new(0, dy * H, 0)), blue, PLAIN)
			end
		end
	end
	if extras.Bun then
		local bun = rgb(225, 170, 95)
		for _, side in { -1, 1 } do
			ell(
				b,
				Vector3.new(0.34, By * 0.62, Bz * 1.05),
				CFrame.new(side * (Bx * 0.44 + 0.04), spineY - By * 0.22, 0),
				bun,
				PLAIN
			)
		end
		local last = nil
		for k = 0, 8 do
			local pos =
				Vector3.new(if k % 2 == 0 then -0.12 else 0.12, spineY + By * 0.5 + 0.01, -Bz * 0.38 + k * Bz * 0.095)
			if last then
				cyl(b, last, pos, 0.07, rgb(255, 205, 40), PLAIN)
			end
			last = pos
		end
	end
	b.snout = snoutTip
	b.headCenter = hc
	b.haloRadius = math.max(Bz * 0.62, 1.1)
end

----------------------------------------------------------------------
-- Rabbit (crouching), rodent (hamster)
----------------------------------------------------------------------

local function popcorn(b: Builder, spots: { Vector3 }, scale: number)
	for k, pos in spots do
		ball(b, 0.22 * scale, pos, WHITE, PLAIN)
		ball(b, 0.16 * scale, pos + Vector3.new(0.08, 0.04, -0.06) * scale, rgb(255, 250, 235), PLAIN)
		ball(
			b,
			0.09 * scale,
			pos + Vector3.new(-0.06, 0.08, -0.03) * scale,
			if k % 2 == 0 then rgb(255, 200, 60) else rgb(255, 225, 110),
			PLAIN
		)
	end
end

local function rabbit(b: Builder)
	local S = b.look
	local main, second = S.Main, S.Second or S.Main
	-- body hunched over big haunches
	ell(
		b,
		Vector3.new(0.9, 0.85, 1.35),
		CFrame.new(0, 0.62, 0.1) * CFrame.Angles(math.rad(-12), 0, 0),
		main,
		{ Name = "Body" }
	)
	ell(b, Vector3.new(0.62, 0.5, 0.9), CFrame.new(0, 0.42, -0.1), second)
	for _, side in { -1, 1 } do
		ell(b, Vector3.new(0.42, 0.62, 0.72), CFrame.new(side * 0.33, 0.45, 0.38), main)
		ell(b, Vector3.new(0.22, 0.12, 0.72), CFrame.new(side * 0.32, 0.06, 0.2), second) -- long hind foot
		-- short front legs
		limb(b, Vector3.new(side * 0.2, 0.55, -0.42), Vector3.new(side * 0.2, 0.06, -0.5), 0.16, 0.16, main)
		ell(b, Vector3.new(0.18, 0.1, 0.26), CFrame.new(side * 0.2, 0.05, -0.58), second)
	end
	local hc = Vector3.new(0, 1.08, -0.5)
	limb(b, Vector3.new(0, 0.8, -0.3), hc, 0.48, 0.5, main)
	ell(b, Vector3.new(0.6, 0.56, 0.68), CFrame.new(hc), main, { Name = "Head" })
	for _, side in { -1, 1 } do
		ball(b, 0.28, hc + Vector3.new(side * 0.1, -0.14, -0.3), second)
		local dir = Vector3.new(side * 0.8, 0.15, -0.58).Unit
		eye(b, hc + Vector3.new(dir.X * 0.27, 0.06, dir.Z * 0.3), dir, 0.16, S.Iris or rgb(60, 35, 25), false, main)
		-- long ears, tilted back
		local base = hc + Vector3.new(side * 0.12, 0.25, 0.1)
		local cf = CFrame.new(base + Vector3.new(side * 0.06, 0.36, 0.14))
			* CFrame.Angles(math.rad(22), math.rad(-side * 12), math.rad(-side * 10))
		ell(b, Vector3.new(0.22, 0.85, 0.08), cf, main)
		ell(b, Vector3.new(0.13, 0.66, 0.04), cf * CFrame.new(0, -0.02, -0.045), S.EarInner or PINK)
		for k = -1, 1 do
			local from = hc + Vector3.new(side * 0.12, -0.14 + k * 0.025, -0.38)
			cyl(b, from, from + Vector3.new(side * 0.36, k * 0.05, 0.06), 0.015, rgb(235, 235, 235), PLAIN)
		end
	end
	tri(
		b,
		0.1,
		0.07,
		0.03,
		facing(hc + Vector3.new(0, -0.06, -0.43), Vector3.new(0, 0, -1)) * CFrame.Angles(0, 0, math.pi),
		S.Nose or PINK,
		PLAIN
	)
	local tp = pivot(b, "Tail", Vector3.new(0, 0.6, 0.72), "Wag")
	ball(b, 0.3, Vector3.new(0, 0.62, 0.8), WHITE, { anchor = tp })
	if S.Extras and S.Extras.Popcorn then
		popcorn(b, {
			hc + Vector3.new(0, 0.3, 0.05),
			hc + Vector3.new(0.12, 0.26, -0.1),
			Vector3.new(-0.15, 1.02, 0.05),
			Vector3.new(0.18, 0.98, 0.3),
			Vector3.new(0, 1.0, 0.55),
			Vector3.new(-0.12, 0.92, 0.7),
		}, 1)
	end
	b.snout = hc + Vector3.new(0, -0.06, -0.43)
	b.headCenter = hc
	b.haloRadius = 0.95
end

local function rodent(b: Builder)
	local S = b.look
	local main, second = S.Main, S.Second or S.Main
	ell(b, Vector3.new(1.05, 0.85, 1.25), CFrame.new(0, 0.48, 0.08), main, { Name = "Body" })
	ell(b, Vector3.new(0.8, 0.55, 0.95), CFrame.new(0, 0.32, -0.08), second)
	local hc = Vector3.new(0, 0.68, -0.45)
	ell(b, Vector3.new(0.78, 0.66, 0.68), CFrame.new(hc), main, { Name = "Head" })
	for _, side in { -1, 1 } do
		ell(b, Vector3.new(0.34, 0.3, 0.32), CFrame.new(hc + Vector3.new(side * 0.25, -0.14, -0.12)), second) -- cheek pouch
		local dir = Vector3.new(side * 0.62, 0.2, -0.76).Unit
		eye(b, hc + Vector3.new(dir.X * 0.33, 0.08, dir.Z * 0.3), dir, 0.15, BLACK, false, nil)
		local ec = CFrame.new(hc + Vector3.new(side * 0.24, 0.3, 0.08)) * CFrame.Angles(0, math.rad(-side * 20), 0)
		ell(b, Vector3.new(0.24, 0.24, 0.06), ec, main)
		ell(b, Vector3.new(0.15, 0.15, 0.03), ec * CFrame.new(0, 0, -0.035), S.EarInner or PINK)
		-- tiny pink paws
		ell(b, Vector3.new(0.14, 0.1, 0.2), CFrame.new(side * 0.2, 0.05, -0.45), PINK, PLAIN)
		ell(b, Vector3.new(0.16, 0.1, 0.26), CFrame.new(side * 0.28, 0.05, 0.4), PINK, PLAIN)
		for k = -1, 1 do
			local from = hc + Vector3.new(side * 0.1, -0.1 + k * 0.025, -0.33)
			cyl(b, from, from + Vector3.new(side * 0.36, k * 0.05, 0.04), 0.014, rgb(240, 240, 240), PLAIN)
		end
	end
	ell(b, Vector3.new(0.22, 0.16, 0.18), CFrame.new(hc + Vector3.new(0, -0.1, -0.3)), second)
	ell(b, Vector3.new(0.08, 0.06, 0.05), CFrame.new(hc + Vector3.new(0, -0.06, -0.38)), S.Nose or PINK, GLOSS)
	b.snout = hc + Vector3.new(0, -0.06, -0.38)
	b.headCenter = hc
	b.haloRadius = 0.9
end

----------------------------------------------------------------------
-- Birds
----------------------------------------------------------------------

local function bird(b: Builder)
	local S = b.look
	local main, second = S.Main, S.Second or S.Main
	local wingColor = S.WingColor or main
	local legs = S.Legs or rgb(230, 170, 50)
	local upright = S.Upright or S.Chick
	local tilt = if upright then 8 else 32
	local bc = Vector3.new(0, if S.Chick then 0.62 else 0.95, 0.05)
	local bodySize = if S.Chick
		then Vector3.new(0.95, 0.95, 1.0)
		elseif upright then Vector3.new(1.0, 1.3, 0.95)
		else Vector3.new(0.85, 0.95, 1.4)
	local bodyCf = CFrame.new(bc) * CFrame.Angles(math.rad(tilt), 0, 0)
	ell(b, bodySize, bodyCf, main, { Name = "Body" })
	ell(b, bodySize * Vector3.new(0.75, 0.78, 0.55), bodyCf * CFrame.new(0, -0.05, -bodySize.Z * 0.24), second)
	if S.Pattern == "spots" then
		for k = 0, 5 do
			local pos = (bodyCf * CFrame.new((k % 3 - 1) * 0.18, -0.3 + (k // 3) * 0.25, -bodySize.Z * 0.47)).Position
			tri(
				b,
				0.1,
				0.08,
				0.02,
				facing(pos, Vector3.new(0, -0.1, -1)) * CFrame.Angles(0, 0, math.pi),
				S.PatternColor or main,
				PLAIN
			)
		end
	end
	if S.Chick then
		-- downy fluff
		for k = 0, 7 do
			local a = k / 8 * math.pi * 2
			local pos = bc + Vector3.new(math.cos(a) * 0.42, math.sin(a) * 0.42, 0.1)
			ell(
				b,
				Vector3.new(0.22, 0.22, 0.3),
				facing(pos, Vector3.new(math.cos(a), math.sin(a), 0.3)),
				main:Lerp(second, (k % 2) * 0.4)
			)
		end
	end

	-- Head on a short neck
	local headD = if S.Chick then 0.68 elseif upright then 0.8 else 0.6
	local hc = if upright
		then bc + Vector3.new(0, bodySize.Y * 0.5 + headD * 0.28, -0.05)
		else bc + Vector3.new(0, 0.68, -0.48)
	local headColor = S.Head or main
	if not upright then
		limb(b, bc + Vector3.new(0, 0.3, -0.3), hc, 0.42, 0.45, headColor)
	end
	ell(b, Vector3.new(headD * 0.9, headD * 0.9, headD), CFrame.new(hc), headColor, { Name = "Head" })
	if S.FacialDisc then
		for _, side in { -1, 1 } do
			ell(
				b,
				Vector3.new(headD * 0.46, headD * 0.5, 0.1),
				facing(hc + Vector3.new(side * headD * 0.19, 0.02, -headD * 0.36), Vector3.new(side * 0.25, 0, -1)),
				S.FacialDisc
			)
		end
	end
	-- Eyes: facing forward for owls, to the sides for other birds
	for _, side in { -1, 1 } do
		local dir = if S.FacialDisc
			then Vector3.new(side * 0.2, 0.05, -1).Unit
			else Vector3.new(side * 0.75, 0.15, -0.6).Unit
		local size = headD * (if S.FacialDisc then 0.3 elseif S.Chick then 0.24 else 0.2)
		local pos = if S.FacialDisc
			then hc + Vector3.new(side * headD * 0.19, 0.04, -headD * 0.42)
			else hc + Vector3.new(dir.X * headD * 0.42, headD * 0.1, dir.Z * headD * 0.45)
		eye(b, pos, dir, size, S.Iris or rgb(40, 30, 20), false, nil)
	end
	-- Beak: upper and lower mandible
	local beakColor = if S.Beak == "parrot" then rgb(45, 42, 48) else rgb(250, 190, 40)
	local beakBase = hc + Vector3.new(0, -headD * 0.06, -headD * 0.45)
	if S.Beak == "parrot" then
		ell(
			b,
			Vector3.new(headD * 0.36, headD * 0.45, headD * 0.42),
			facing(beakBase + Vector3.new(0, -0.02, -0.08), Vector3.new(0, -0.8, -1)),
			beakColor,
			PLAIN
		)
		ell(
			b,
			Vector3.new(headD * 0.12, headD * 0.22, headD * 0.12),
			CFrame.new(beakBase + Vector3.new(0, -headD * 0.3, -headD * 0.22)),
			beakColor,
			PLAIN
		)
		ell(
			b,
			Vector3.new(headD * 0.26, headD * 0.16, headD * 0.24),
			CFrame.new(beakBase + Vector3.new(0, -headD * 0.24, -0.02)),
			rgb(80, 78, 85),
			PLAIN
		)
	elseif S.Beak == "hook" then
		ell(
			b,
			Vector3.new(headD * 0.3, headD * 0.28, headD * 0.62),
			facing(beakBase + Vector3.new(0, -0.02, -headD * 0.2), Vector3.new(0, -0.35, -1)),
			beakColor,
			PLAIN
		)
		ell(
			b,
			Vector3.new(headD * 0.12, headD * 0.2, headD * 0.14),
			CFrame.new(beakBase + Vector3.new(0, -headD * 0.2, -headD * 0.46)),
			beakColor:Lerp(BLACK, 0.1),
			PLAIN
		)
		ell(
			b,
			Vector3.new(headD * 0.22, headD * 0.1, headD * 0.4),
			CFrame.new(beakBase + Vector3.new(0, -headD * 0.16, -headD * 0.12)),
			beakColor:Lerp(WHITE, 0.2),
			PLAIN
		)
	else
		ell(
			b,
			Vector3.new(headD * 0.22, headD * 0.18, headD * 0.34),
			facing(beakBase + Vector3.new(0, -0.02, -headD * 0.08), Vector3.new(0, -0.6, -1)),
			beakColor,
			PLAIN
		)
	end
	if S.Tufts then
		for _, side in { -1, 1 } do
			tri(
				b,
				headD * 0.22,
				headD * 0.36,
				0.04,
				CFrame.new(hc + Vector3.new(side * headD * 0.3, headD * 0.5, 0.02))
					* CFrame.Angles(0, 0, math.rad(-side * 20)),
				main
			)
		end
	end
	if S.Crest then
		if S.Extras and S.Extras.Flame then
			flameCrest(b, hc + Vector3.new(0, headD * 0.4, 0.05), S.Crest, headD * 1.2)
		else
			for k = 0, 3 do
				ell(
					b,
					Vector3.new(0.08, headD * 0.45, headD * 0.18),
					CFrame.new(hc + Vector3.new(0, headD * 0.45, 0.04 + k * 0.08))
						* CFrame.Angles(math.rad(25 + k * 14), 0, 0),
					S.Crest
				)
			end
		end
	end

	-- Folded wings: covert feathers + long primaries, on Flap pivots
	for _, side in { -1, 1 } do
		local shoulder = (bodyCf * CFrame.new(side * bodySize.X * 0.42, bodySize.Y * 0.22, -bodySize.Z * 0.15)).Position
		local pv = pivot(b, "Wing", shoulder, "Flap", side)
		local o = { anchor = pv }
		local back = bodyCf:VectorToWorldSpace(Vector3.new(side * 0.15, -0.55, 1)).Unit
		ell(
			b,
			Vector3.new(0.14, bodySize.Y * 0.55, bodySize.Z * 0.7),
			facing(shoulder + back * bodySize.Z * 0.3, back) * CFrame.Angles(0, 0, 0),
			wingColor,
			o
		)
		for k = 0, 3 do
			local dir = bodyCf:VectorToWorldSpace(Vector3.new(side * 0.12, -0.5 - k * 0.06, 1)).Unit
			local len = bodySize.Z * (0.75 - k * 0.05)
			ell(
				b,
				Vector3.new(0.05, 0.16, len),
				facing(shoulder + dir * len * 0.55 + Vector3.new(side * 0.03 * k, -0.05 * k, 0), dir),
				wingColor:Lerp(BLACK, 0.06 * k),
				o
			)
		end
	end

	-- Tail fan
	local tailBase = (bodyCf * CFrame.new(0, -bodySize.Y * 0.2, bodySize.Z * 0.42)).Position
	local tp = pivot(b, "Tail", tailBase, "Wag")
	local count = if S.LongTail then 3 else 5
	for k = 0, count - 1 do
		local spread = (k - (count - 1) / 2) * (if S.LongTail then 0.08 else 0.18)
		local len = if S.LongTail then 1.3 - math.abs(spread) * 2 elseif S.Chick then 0.3 else 0.7
		local dir = Vector3.new(spread, -0.45, 1).Unit
		ell(
			b,
			Vector3.new(0.16, 0.04, len),
			facing(tailBase + dir * len * 0.45, dir),
			S.TailFeathers or main,
			{ anchor = tp }
		)
	end

	-- Legs with toes and talons
	for _, side in { -1, 1 } do
		local hip = bc + Vector3.new(side * 0.18, -bodySize.Y * 0.35, 0.05)
		local ankle = Vector3.new(side * 0.18, 0.06, 0)
		cyl(b, hip, ankle, 0.07, legs, PLAIN)
		for k = -1, 1 do
			local toe = ankle + Vector3.new(k * 0.09, -0.02, -0.2)
			limb(b, ankle, toe, 0.05, 0.05, legs, PLAIN)
			ball(b, 0.045, toe + Vector3.new(0, -0.01, -0.03), rgb(50, 45, 45), PLAIN)
		end
		limb(b, ankle, ankle + Vector3.new(0, -0.02, 0.13), 0.045, 0.045, legs, PLAIN)
	end
	b.snout = beakBase
	b.headCenter = hc
	b.haloRadius = 0.95
	b.model:SetAttribute("Flying", true)
end

----------------------------------------------------------------------
-- Crab, turtle, lizard
----------------------------------------------------------------------

local function crab(b: Builder)
	local S = b.look
	local main, second = S.Main, S.Second or S.Main
	local shell = { Material = Enum.Material.SmoothPlastic, Reflectance = 0.08 }
	local bc = Vector3.new(0, 0.6, 0)
	ell(
		b,
		Vector3.new(1.7, 0.62, 1.3),
		CFrame.new(bc),
		main,
		{ Name = "Body", Material = shell.Material, Reflectance = shell.Reflectance }
	)
	ell(b, Vector3.new(1.45, 0.35, 1.1), CFrame.new(bc + Vector3.new(0, -0.18, 0)), second, PLAIN)
	-- bumps on the carapace and a serrated front rim
	for _, p in
		{
			Vector3.new(0.3, 0.3, 0),
			Vector3.new(-0.3, 0.3, 0),
			Vector3.new(0, 0.31, 0.25),
			Vector3.new(0.45, 0.24, 0.3),
			Vector3.new(-0.45, 0.24, 0.3),
		}
	do
		ball(b, 0.12, bc + p, main:Lerp(WHITE, 0.15), shell)
	end
	for k = -3, 3 do
		local pos = bc + Vector3.new(k * 0.2, 0.05, -0.62 + math.abs(k) * 0.05)
		tri(
			b,
			0.12,
			0.1,
			0.03,
			facing(pos, Vector3.new(k * 0.1, 0, -1)) * CFrame.Angles(math.rad(-80), 0, 0),
			main,
			shell
		)
	end
	-- eye stalks
	for _, side in { -1, 1 } do
		local base = bc + Vector3.new(side * 0.2, 0.2, -0.5)
		local top = base + Vector3.new(side * 0.05, 0.38, -0.06)
		limb(b, base, top, 0.08, 0.08, main, shell)
		eye(b, top, Vector3.new(side * 0.4, 0.2, -1).Unit, 0.16, BLACK, false, nil)
	end
	ell(b, Vector3.new(0.3, 0.14, 0.1), CFrame.new(bc + Vector3.new(0, -0.05, -0.63)), second:Lerp(BLACK, 0.2), PLAIN)
	-- claws: arm, wrist, big claw with a fixed and a movable finger
	for _, side in { -1, 1 } do
		local shoulder = bc + Vector3.new(side * 0.7, -0.05, -0.35)
		local elbow = shoulder + Vector3.new(side * 0.35, 0.12, -0.25)
		local wrist = elbow + Vector3.new(-side * 0.08, 0.05, -0.35)
		limb(b, shoulder, elbow, 0.17, 0.17, main, shell)
		limb(b, elbow, wrist, 0.2, 0.2, main, shell)
		local palm = wrist + Vector3.new(0, 0.02, -0.25)
		ell(b, Vector3.new(0.34, 0.3, 0.5), CFrame.new(palm), main, shell)
		local fixed = palm + Vector3.new(side * 0.02, -0.07, -0.48)
		limb(b, palm + Vector3.new(0, -0.06, -0.15), fixed, 0.1, 0.12, main:Lerp(BLACK, 0.1), shell)
		local moving = palm + Vector3.new(side * 0.02, 0.15, -0.45)
		limb(b, palm + Vector3.new(0, 0.08, -0.15), moving, 0.09, 0.11, main:Lerp(BLACK, 0.1), shell)
		for k = 1, 3 do
			ball(b, 0.04, palm + Vector3.new(side * 0.02, -0.02, -0.2 - k * 0.07), WHITE, PLAIN) -- teeth
		end
		-- 4 walking legs, 3 segments each
		for k = 0, 3 do
			local z = -0.2 + k * 0.22
			local hip = bc + Vector3.new(side * 0.65, -0.08, z)
			local knee = hip + Vector3.new(side * 0.4, 0.2, 0.02 * k)
			local ankle = knee + Vector3.new(side * 0.3, -0.35, 0.05 * k)
			local tip = Vector3.new(ankle.X + side * 0.1, 0.02, ankle.Z + 0.05)
			limb(b, hip, knee, 0.09, 0.09, main, shell)
			limb(b, knee, ankle, 0.08, 0.08, main, shell)
			limb(b, ankle, tip, 0.05, 0.05, main:Lerp(BLACK, 0.15), shell)
		end
	end
	b.snout = bc + Vector3.new(0, 0, -0.65)
	b.headCenter = bc + Vector3.new(0, 0.3, -0.5)
	b.haloRadius = 1.25
end

local function turtle(b: Builder)
	local S = b.look
	local skin, shellColor = S.Main, S.Second or S.Main
	local rim = S.PatternColor or shellColor:Lerp(WHITE, 0.3)
	local shell = { Material = Enum.Material.SmoothPlastic, Reflectance = 0.06 }
	local sc = Vector3.new(0, 0.72, 0.05)
	local half = Vector3.new(0.9, 0.58, 1.02)
	ell(
		b,
		half * 2,
		CFrame.new(sc),
		shellColor,
		{ Name = "Body", Material = shell.Material, Reflectance = shell.Reflectance }
	)
	ell(b, Vector3.new(1.75, 0.3, 1.95), CFrame.new(0, 0.42, 0.05), rgb(225, 205, 150), PLAIN) -- plastron
	-- scutes: a row of 5 down the middle and 4 on each side, with light rims; marginal plates around the edge
	local function scute(dir: Vector3, size: number)
		local u = dir.Unit
		local pos = sc + Vector3.new(u.X * half.X, u.Y * half.Y, u.Z * half.Z)
		ell(b, Vector3.new(size * 1.12, size, 0.05), facing(pos, u), rim, shell)
		ell(
			b,
			Vector3.new(size * 0.92, size * 0.8, 0.07),
			facing(pos + u * 0.01, u),
			shellColor:Lerp(BLACK, 0.12),
			shell
		)
	end
	for k = -2, 2 do
		scute(Vector3.new(0, 1, k * 0.42), 0.42)
	end
	for _, side in { -1, 1 } do
		for k = -1.5, 1.5 do
			scute(Vector3.new(side * 0.9, 0.85, k * 0.5), 0.38)
		end
	end
	for k = 0, 15 do
		local a = k / 16 * math.pi * 2
		local pos = Vector3.new(math.cos(a) * half.X * 0.98, 0.5, 0.05 + math.sin(a) * half.Z * 0.98)
		ell(b, Vector3.new(0.26, 0.12, 0.1), facing(pos, Vector3.new(math.cos(a), -0.2, math.sin(a))), rim, shell)
	end
	-- head on a neck, with a beak-like mouth
	local hc = Vector3.new(0, 0.82, -1.2)
	limb(b, Vector3.new(0, 0.6, -0.75), hc, 0.38, 0.36, skin)
	ell(b, Vector3.new(0.5, 0.44, 0.62), CFrame.new(hc), skin, { Name = "Head" })
	ell(b, Vector3.new(0.34, 0.06, 0.3), CFrame.new(hc + Vector3.new(0, -0.1, -0.2)), skin:Lerp(BLACK, 0.35), PLAIN)
	for _, side in { -1, 1 } do
		local dir = Vector3.new(side * 0.7, 0.2, -0.7).Unit
		eye(b, hc + Vector3.new(dir.X * 0.22, 0.07, dir.Z * 0.24), dir, 0.13, S.Iris or rgb(120, 80, 40), false, skin)
		ball(b, 0.03, hc + Vector3.new(side * 0.05, 0.0, -0.32), BLACK, PLAIN)
	end
	patches(
		b,
		hc,
		Vector3.new(0.25, 0.22, 0.3),
		{ Vector3.new(0.2, 1, 0.1), Vector3.new(-0.3, 0.9, 0.4), Vector3.new(0.4, 0.8, 0.5) },
		0.1,
		skin:Lerp(rgb(250, 230, 120), 0.4)
	)
	-- scaly legs with claws
	for _, side in { -1, 1 } do
		for _, z in { -0.6, 0.6 } do
			local top = Vector3.new(side * 0.68, 0.45, z)
			local bottom = Vector3.new(side * 0.85, 0.08, z + (if z < 0 then -0.12 else 0.1))
			limb(b, top, bottom, 0.3, 0.34, skin)
			patches(
				b,
				(top + bottom) / 2,
				Vector3.new(0.15, 0.18, 0.17),
				{ Vector3.new(side, 0.3, 0), Vector3.new(side, -0.4, 0.3) },
				0.08,
				skin:Lerp(rgb(250, 230, 120), 0.3)
			)
			for k = -1, 1 do
				ball(b, 0.05, bottom + Vector3.new(k * 0.08, -0.04, -0.15), rgb(230, 220, 190), PLAIN)
			end
		end
	end
	local tp = pivot(b, "Tail", Vector3.new(0, 0.5, 1.05), "Wag")
	limb(b, Vector3.new(0, 0.5, 1.0), Vector3.new(0, 0.4, 1.35), 0.14, 0.14, skin, { anchor = tp })
	b.snout = hc + Vector3.new(0, 0, -0.32)
	b.headCenter = hc
	b.haloRadius = 1.2
end

local function lizard(b: Builder)
	local S = b.look
	local main, second = S.Main, S.Second or S.Main
	local skin = { Material = Enum.Material.SmoothPlastic, Reflectance = 0.05 }
	local bc = Vector3.new(0, 0.48, 0.1)
	ell(
		b,
		Vector3.new(0.8, 0.5, 1.7),
		CFrame.new(bc),
		main,
		{ Name = "Body", Material = skin.Material, Reflectance = skin.Reflectance }
	)
	ell(b, Vector3.new(0.62, 0.28, 1.5), CFrame.new(bc + Vector3.new(0, -0.13, 0)), second, skin)
	-- neck and a wedge-shaped head
	local hc = Vector3.new(0, 0.62, -1.12)
	limb(b, bc + Vector3.new(0, 0.05, -0.7), hc, 0.45, 0.38, main, skin)
	ell(b, Vector3.new(0.56, 0.36, 0.7), CFrame.new(hc), main, { Name = "Head", Material = skin.Material })
	ell(b, Vector3.new(0.42, 0.22, 0.42), CFrame.new(hc + Vector3.new(0, -0.04, -0.35)), main, skin)
	ell(b, Vector3.new(0.44, 0.03, 0.55), CFrame.new(hc + Vector3.new(0, -0.08, -0.25)), main:Lerp(BLACK, 0.4), PLAIN)
	for _, side in { -1, 1 } do
		local dir = Vector3.new(side * 0.85, 0.3, -0.4).Unit
		eye(b, hc + Vector3.new(side * 0.22, 0.1, -0.05), dir, 0.15, S.Iris or rgb(230, 180, 40), true, main)
		ball(b, 0.03, hc + Vector3.new(side * 0.06, 0.0, -0.58), BLACK, PLAIN)
	end
	-- dorsal crest
	for k = 0, 8 do
		local z = -1.0 + k * 0.26
		local y = if z < -0.6 then 0.78 else 0.72
		tri(b, 0.12, 0.14, 0.02, CFrame.new(0, y, z) * CFrame.Angles(0, math.rad(90), 0), main:Lerp(BLACK, 0.2), skin)
	end
	-- splayed legs with elbows and five toes
	for _, side in { -1, 1 } do
		for _, z in { -0.5, 0.6 } do
			local hip = bc + Vector3.new(side * 0.35, -0.02, z)
			local elbow = Vector3.new(side * 0.75, 0.42, z + 0.05)
			local foot = Vector3.new(side * 0.85, 0.04, z - 0.1)
			limb(b, hip, elbow, 0.18, 0.2, main, skin)
			limb(b, elbow, foot, 0.13, 0.13, main, skin)
			for k = -2, 2 do
				local angle = math.rad(k * 28)
				local toe = foot + Vector3.new(math.sin(angle) * 0.2 + side * 0.05, -0.02, -math.cos(angle) * 0.2)
				limb(b, foot, toe, 0.035, 0.035, main, skin)
				ball(b, 0.05, toe, main:Lerp(WHITE, 0.2), skin)
			end
		end
	end
	if S.PatternColor then
		patches(b, bc, Vector3.new(0.4, 0.25, 0.85), {
			Vector3.new(0.3, 1, -0.5),
			Vector3.new(-0.4, 1, 0.1),
			Vector3.new(0.5, 0.9, 0.5),
			Vector3.new(-0.2, 1, 0.7),
			Vector3.new(0.6, 0.7, -0.1),
			Vector3.new(-0.6, 0.7, -0.4),
		}, 0.16, S.PatternColor, skin)
	end
	local tp = pivot(b, "Tail", bc + Vector3.new(0, 0, 0.8), "Wag")
	local pts = {}
	for k = 0, 9 do
		table.insert(pts, bc + Vector3.new(math.sin(k * 0.5) * 0.18, -0.04 - k * 0.035, 0.8 + k * 0.26))
	end
	chain(b, pts, 0.42, 0.06, main, withAnchor(skin, tp))
	b.snout = hc + Vector3.new(0, 0, -0.6)
	b.headCenter = hc
	b.haloRadius = 1.25
end

local BODY_PLANS: { [string]: (Builder) -> () } = {
	Quad = quadruped,
	Rabbit = rabbit,
	Rodent = rodent,
	Bird = bird,
	Crab = crab,
	Turtle = turtle,
	Lizard = lizard,
}

----------------------------------------------------------------------
-- Rarity effects
----------------------------------------------------------------------

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"

local function halo(b: Builder, color: Color3, radius: number)
	local pv = pivot(b, "Halo", Vector3.new(0, 0.06, 0.1), "Spin")
	local segments = 20
	for i = 1, segments do
		local a = i / segments * math.pi * 2
		local pos = Vector3.new(math.cos(a) * radius, 0.06, 0.1 + math.sin(a) * radius)
		local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
		box(
			b,
			Vector3.new(0.12, 0.06, 2 * math.pi * radius / segments * 1.1),
			CFrame.lookAt(pos, pos + tangent),
			color,
			{
				Material = Enum.Material.Neon,
				anchor = pv,
				Transparency = if i % 2 == 0 then 0.15 else 0.45,
			}
		)
	end
	return pv
end

local function addEffects(b: Builder, def)
	local order = Pets.RarityOrder[def.Rarity]
	local color = Pets.RarityColor[def.Rarity]
	local extras = b.look.Extras or {}
	local aura = pivot(b, "Aura", Vector3.new(0, 1.1, 0.1))

	if order >= Pets.RarityOrder.Rare then
		local e = Instance.new("ParticleEmitter")
		e.Name = "RaritySparkles"
		e.Texture = SPARKLE
		e.LightEmission = 1
		e.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
		e.Size = NumberSequence.new(0.25 * b.s, 0)
		e.Lifetime = NumberRange.new(0.6, 1.2)
		e.Speed = NumberRange.new(0.5, 1.5)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Rate = ({ [3] = 3, [4] = 6, [5] = 9, [6] = 12, [7] = 16 })[order] or 4
		e.Parent = aura
	end
	if order >= Pets.RarityOrder.Epic then
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = 6 + order
		light.Brightness = 0.8
		light.Parent = aura
	end
	if order >= Pets.RarityOrder.Legendary then
		halo(b, color, b.haloRadius or 1.25)
	end
	if order >= Pets.RarityOrder.Secret then
		-- orbs circling the pet (on the spinning halo)
		local pv = b.pivots[#b.pivots].part
		local radius = (b.haloRadius or 1.25) + 0.3
		for k = 0, 2 do
			local a = k / 3 * math.pi * 2
			ball(
				b,
				0.26,
				Vector3.new(math.cos(a) * radius, 1.8, 0.1 + math.sin(a) * radius),
				Color3.fromHSV(k / 3, 0.6, 1),
				{
					Material = Enum.Material.Neon,
					anchor = pv,
				}
			)
		end
	end
	if extras.Flame then
		local fire = Instance.new("ParticleEmitter")
		fire.Name = "PetFlame"
		fire.Texture = FIRE
		fire.LightEmission = 1
		fire.Color = ColorSequence.new(Color3.fromRGB(255, 230, 120), extras.Flame)
		fire.Size = NumberSequence.new(0.7 * b.s, 0)
		fire.Lifetime = NumberRange.new(0.3, 0.6)
		fire.Speed = NumberRange.new(1, 2.5)
		fire.EmissionDirection = Enum.NormalId.Top
		fire.Rate = 18
		fire.Parent = aura
	end
	if b.look.Pattern == "stars" then
		local stars = Instance.new("ParticleEmitter")
		stars.Name = "PetStars"
		stars.Texture = SPARKLE
		stars.LightEmission = 1
		stars.Color = ColorSequence.new(Color3.fromRGB(180, 220, 255), Color3.fromRGB(255, 150, 255))
		stars.Size = NumberSequence.new(0.3 * b.s, 0)
		stars.Lifetime = NumberRange.new(1, 1.6)
		stars.Speed = NumberRange.new(0.3, 0.8)
		stars.SpreadAngle = Vector2.new(180, 180)
		stars.Rate = 8
		stars.Parent = aura
	end
end

----------------------------------------------------------------------
-- Public
----------------------------------------------------------------------

-- Fallback look for pets without an entry (a simple dog in the pet's color).
local function defaultLook(def)
	return { Kind = "Quad", Species = "dog", Main = def.Color, Second = def.Color:Lerp(WHITE, 0.5) }
end

-- The pet's look with its species preset filled in, and fur texture for furry/feathered pets.
local function resolveLook(def)
	local look = table.clone(LOOKS[def.Id] or defaultLook(def))
	if look.Kind == "Quad" then
		for k, v in SPECIES[look.Species or "dog"] or SPECIES.dog do
			if look[k] == nil then
				look[k] = v
			end
		end
	end
	if look.Material == nil and look.Kind ~= "Crab" and look.Kind ~= "Turtle" and look.Kind ~= "Lizard" then
		look.Material = Enum.Material.Fabric
	end
	return look
end

--[[
	Builds a pet model. options.effects = rarity particles/lights/halo (off for UI previews, where particles
	don't render anyway). Returns the model (Root at the origin, feet at Y = 0, facing -Z).
]]
function PetModels.Build(def, options: { effects: boolean? }?): Model
	local look = resolveLook(def)
	local s = BASE_SCALE * (RARITY_SCALE[def.Rarity] or 1)
	local b = newBuilder(def.Name, s, look)
	local build = BODY_PLANS[look.Kind] or quadruped
	build(b)
	if not options or options.effects ~= false then
		addEffects(b, def)
	end
	return finish(b)
end

-- Fills a ViewportFrame with a pet (3/4 front view). Returns the model so the caller can spin it.
function PetModels.FillViewport(viewport: ViewportFrame, def): Model
	viewport:ClearAllChildren()
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	viewport.LightDirection = Vector3.new(-0.6, -1, -0.8)
	viewport.Ambient = Color3.fromRGB(175, 175, 180)
	viewport.LightColor = Color3.fromRGB(255, 250, 240)

	local model = PetModels.Build(def, { effects = false })
	model.Parent = viewport
	local cf, size = model:GetBoundingBox()
	local distance = size.Magnitude * 1.55
	local center = cf.Position
	camera.CFrame = CFrame.lookAt(center + Vector3.new(distance * 0.5, distance * 0.28, -distance * 0.85), center)
	return model
end

return PetModels
