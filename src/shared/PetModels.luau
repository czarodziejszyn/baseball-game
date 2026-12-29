--[[
	PetModels
	Builds the 3D look of every pet out of parts (no uploaded meshes). Used by:
	  - PetFollower (pets following players), PetReveal (the reveal pop-up), Panels (Pets inventory previews)

	Style: cute "chibi" pets - big head, big shiny eyes, stubby legs. Rarer pets are a bit bigger and get
	rarity effects (sparkles, glow, a spinning halo, orbiting orbs).

	To change a pet's look, edit its entry in LOOKS (keyed by pet Id, e.g. "w1_puppy").
	Body plans (Kind): "Quad" (four legs: dogs, cats, bears, dragons...), "Bird", "Crab", "Turtle", "Lizard".

	Model layout: the pet faces -Z, its feet are at Y = 0, and the invisible PrimaryPart "Root" is at the origin.
	All other parts are welded to Root (or to a pivot), so moving Root moves the whole pet.
	Animated pivots: welds named "AnimJoint" with attribute Anim = "Wag" (tail), "Flap" (wings, attribute Side),
	"Spin" (halo) and the original offset in attribute BaseC0. The model has attribute Flying = true for
	birds/winged pets, and Height (studs, for name tags).
]]

local Pets = require(script.Parent.Pets)

local PetModels = {}

local rgb = Color3.fromRGB
local BLACK = rgb(28, 24, 28)
local WHITE = rgb(250, 248, 245)
local PINK = rgb(255, 160, 185)
local GOLD = rgb(255, 200, 50)

-- Overall size, and how much bigger each rarity is
local BASE_SCALE = 0.85
local RARITY_SCALE = {
	Common = 1,
	Uncommon = 1,
	Rare = 1.05,
	Epic = 1.1,
	Legendary = 1.18,
	Mythical = 1.25,
	Secret = 1.32,
}

----------------------------------------------------------------------
-- Looks
----------------------------------------------------------------------

--[[
	Fields (all optional except Kind):
	  Main, Second (belly / muzzle), EarInner, Nose, Paws, TailColor, TailTip, EarTip, Material, Reflectance
	  Body (Vector3), Head (diameter), LegLen, LegD
	  Ears: "pointy" | "floppy" | "long" | "round" | "none"
	  Snout: "short" | "long" | "flat" | "horse" | "beak" | "none"
	  Tail: "stub" | "puff" | "long" | "fluffy" | "curl" | "dragon" | "ringed" | "none"
	  Pattern: "stripes" | "mask" | "spots" | "stars", PatternColor
	  Extras: { Mane = color, Horn = color, Wings = color, Horns = color, Spikes = color, Bun = true,
	            Popcorn = true, Cap = color, FoamFinger = color, Medal = true, Crown = true, Nemes = true,
	            Collar = color, Bandana = color, Whiskers = true, Flame = color, RainbowMane = true }
	  Bird-only: Beak ("short" | "hook" | "parrot"), Tufts, Crest = color, BigEyes, TailFeathers = color
]]
local LOOKS: { [string]: any } = {
	-- World 1: Backyard
	w1_puppy = {
		Kind = "Quad",
		Main = rgb(215, 175, 125),
		Second = rgb(245, 225, 195),
		Ears = "floppy",
		EarColor = rgb(150, 100, 65),
		Snout = "short",
		Tail = "curl",
		Pattern = "spots",
		PatternColor = rgb(150, 100, 65),
		Extras = { Collar = rgb(220, 50, 50) },
	},
	w1_kitten = {
		Kind = "Quad",
		Main = rgb(245, 190, 130),
		Second = rgb(255, 240, 220),
		Ears = "pointy",
		Snout = "flat",
		Tail = "long",
		Pattern = "stripes",
		PatternColor = rgb(215, 140, 80),
		Extras = { Whiskers = true },
	},
	w1_bunny = {
		Kind = "Quad",
		Main = rgb(248, 248, 248),
		Second = rgb(255, 235, 240),
		Ears = "long",
		Snout = "flat",
		Nose = PINK,
		Tail = "puff",
		LegLen = 0.4,
		Extras = { Whiskers = true },
	},
	w1_hamster = {
		Kind = "Quad",
		Main = rgb(235, 165, 85),
		Second = rgb(255, 240, 215),
		Body = Vector3.new(1.7, 1.45, 1.6),
		Head = 1.6,
		LegLen = 0.25,
		Ears = "round",
		Snout = "flat",
		Nose = PINK,
		Tail = "none",
	},
	w1_fox = {
		Kind = "Quad",
		Main = rgb(235, 115, 45),
		Second = rgb(255, 245, 235),
		Paws = rgb(50, 35, 30),
		Ears = "pointy",
		EarTip = rgb(50, 35, 30),
		Snout = "long",
		Tail = "fluffy",
		TailTip = WHITE,
	},
	w1_owl = {
		Kind = "Bird",
		Main = rgb(140, 100, 70),
		Second = rgb(225, 200, 160),
		Beak = "short",
		Tufts = true,
		BigEyes = rgb(255, 200, 40),
		Pattern = "spots",
		PatternColor = rgb(105, 72, 50),
	},
	w1_golden_retriever = {
		Kind = "Quad",
		Main = rgb(245, 190, 70),
		Second = rgb(255, 230, 160),
		Reflectance = 0.12,
		Ears = "floppy",
		EarColor = rgb(225, 160, 50),
		Snout = "long",
		Tail = "fluffy",
		TailTip = rgb(255, 225, 140),
		Extras = { Collar = rgb(40, 90, 200), Medal = true },
	},
	w1_unicorn_pup = {
		Kind = "Quad",
		Main = rgb(255, 240, 250),
		Second = rgb(255, 215, 240),
		LegLen = 0.8,
		LegD = 0.36,
		Ears = "pointy",
		EarInner = rgb(255, 170, 220),
		Snout = "horse",
		Nose = rgb(255, 170, 210),
		Tail = "fluffy",
		TailColor = rgb(170, 120, 255),
		TailTip = rgb(120, 220, 255),
		Paws = rgb(230, 190, 255),
		Extras = { Horn = rgb(255, 215, 120), RainbowMane = true },
	},
	w1_cosmic_corgi = {
		Kind = "Quad",
		Main = rgb(70, 40, 150),
		Second = rgb(200, 170, 255),
		Body = Vector3.new(1.55, 1.15, 2.1),
		LegLen = 0.32,
		Ears = "pointy",
		EarInner = rgb(255, 140, 230),
		Snout = "short",
		Tail = "puff",
		TailColor = rgb(200, 170, 255),
		Pattern = "stars",
		Extras = { Collar = rgb(90, 230, 255) },
	},

	-- World 2: Sandlot
	w2_lizard = {
		Kind = "Lizard",
		Main = rgb(120, 180, 80),
		Second = rgb(200, 225, 140),
		Pattern = "spots",
		PatternColor = rgb(80, 130, 55),
	},
	w2_crab = { Kind = "Crab", Main = rgb(225, 80, 60), Second = rgb(250, 170, 140) },
	w2_turtle = {
		Kind = "Turtle",
		Main = rgb(110, 170, 90), -- skin
		Second = rgb(90, 120, 60), -- shell
		PatternColor = rgb(60, 85, 40),
	},
	w2_parrot = {
		Kind = "Bird",
		Main = rgb(40, 195, 90),
		Second = rgb(250, 220, 60),
		Beak = "parrot",
		Crest = rgb(230, 50, 50),
		WingColor = rgb(40, 110, 230),
		TailFeathers = rgb(230, 50, 50),
	},
	w2_raccoon = {
		Kind = "Quad",
		Main = rgb(130, 130, 140),
		Second = rgb(225, 225, 230),
		Ears = "round",
		Snout = "short",
		Tail = "ringed",
		TailColor = rgb(130, 130, 140),
		TailTip = rgb(50, 50, 55),
		Pattern = "mask",
		PatternColor = rgb(45, 45, 50),
	},
	w2_desert_wolf = {
		Kind = "Quad",
		Main = rgb(205, 165, 115),
		Second = rgb(245, 225, 195),
		LegLen = 0.7,
		Ears = "pointy",
		Snout = "long",
		Tail = "fluffy",
		TailTip = rgb(150, 115, 80),
		Extras = { Bandana = rgb(200, 40, 40) },
	},
	w2_phoenix_chick = {
		Kind = "Bird",
		Main = rgb(255, 140, 30),
		Second = rgb(255, 220, 90),
		Beak = "short",
		Crest = rgb(255, 80, 20),
		WingColor = rgb(255, 90, 20),
		TailFeathers = rgb(255, 60, 20),
		Extras = { Flame = rgb(255, 120, 20) },
	},
	w2_sand_dragon = {
		Kind = "Quad",
		Main = rgb(225, 190, 120),
		Second = rgb(250, 230, 180),
		Ears = "none",
		Snout = "long",
		Tail = "dragon",
		TailTip = rgb(190, 140, 70),
		LegLen = 0.6,
		Extras = { Wings = rgb(200, 150, 80), Horns = rgb(120, 80, 50), Spikes = rgb(190, 140, 70) },
	},
	w2_pharaoh_cat = {
		Kind = "Quad",
		Main = rgb(40, 35, 45),
		Second = rgb(70, 60, 75),
		EarInner = rgb(255, 200, 60),
		Ears = "pointy",
		Snout = "flat",
		Nose = GOLD,
		Tail = "long",
		TailTip = GOLD,
		Extras = { Nemes = true, Collar = GOLD },
	},

	-- World 3: Stadium
	w3_hot_dog_pup = {
		Kind = "Quad",
		Main = rgb(185, 90, 55),
		Second = rgb(215, 130, 90),
		Body = Vector3.new(1.3, 1.1, 2.7),
		LegLen = 0.3,
		Ears = "floppy",
		EarColor = rgb(150, 70, 45),
		Snout = "long",
		Tail = "stub",
		Extras = { Bun = true },
	},
	w3_popcorn_bunny = {
		Kind = "Quad",
		Main = rgb(235, 195, 130), -- caramel, so the white popcorn stands out
		Second = rgb(250, 230, 190),
		Ears = "long",
		EarInner = rgb(235, 60, 60),
		Snout = "flat",
		Nose = rgb(235, 60, 60),
		Tail = "puff",
		LegLen = 0.4,
		Extras = { Popcorn = true },
	},
	w3_mascot_bear = {
		Kind = "Quad",
		Main = rgb(120, 80, 45),
		Second = rgb(200, 160, 115),
		Ears = "round",
		Snout = "short",
		Tail = "stub",
		Extras = { Cap = rgb(30, 60, 140) },
	},
	w3_foam_finger_fox = {
		Kind = "Quad",
		Main = rgb(235, 115, 45),
		Second = rgb(255, 245, 235),
		Paws = rgb(50, 35, 30),
		Ears = "pointy",
		EarTip = rgb(50, 35, 30),
		Snout = "long",
		Tail = "fluffy",
		TailTip = WHITE,
		Extras = { FoamFinger = rgb(40, 90, 255) },
	},
	w3_eagle = {
		Kind = "Bird",
		Main = rgb(95, 62, 40),
		Head = WHITE,
		Second = rgb(120, 85, 55),
		Beak = "hook",
		WingColor = rgb(80, 50, 32),
		TailFeathers = WHITE,
	},
	w3_mvp_tiger = {
		Kind = "Quad",
		Main = rgb(250, 145, 30),
		Second = rgb(255, 245, 230),
		Ears = "pointy",
		Snout = "flat",
		Tail = "long",
		TailTip = BLACK,
		Pattern = "stripes",
		PatternColor = rgb(40, 30, 30),
		Extras = { Whiskers = true, Medal = true },
	},
	w3_champion_lion = {
		Kind = "Quad",
		Main = rgb(240, 190, 90),
		Second = rgb(255, 230, 170),
		Ears = "round",
		Snout = "flat",
		Tail = "long",
		TailTip = rgb(170, 90, 40),
		Extras = { Mane = rgb(185, 100, 40), Crown = true },
	},
	w3_diamond_griffin = {
		Kind = "Quad",
		Main = rgb(160, 230, 255),
		Second = rgb(230, 250, 255),
		Material = Enum.Material.Glass,
		Reflectance = 0.3,
		HeadColor = WHITE,
		Ears = "none",
		Snout = "beak",
		Tail = "long",
		TailTip = rgb(120, 200, 255),
		Extras = { Wings = rgb(200, 240, 255) },
	},
	w3_grand_slam_dragon = {
		Kind = "Quad",
		Main = rgb(200, 25, 40),
		Second = rgb(250, 240, 225),
		Ears = "none",
		Snout = "long",
		Tail = "dragon",
		TailTip = GOLD,
		LegLen = 0.6,
		Extras = { Wings = rgb(150, 15, 30), Horns = GOLD, Spikes = GOLD, Flame = rgb(255, 140, 30), Crown = true },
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
-- Face
----------------------------------------------------------------------

-- Big shiny eyes (and cheeks) on a head centered at hc with radius r.
local function eyes(b: Builder, hc: Vector3, r: number, iris: Color3?, cheeks: boolean?)
	for _, side in { -1, 1 } do
		local dir = Vector3.new(side * 0.42, 0.12, -0.9).Unit
		local pos = hc + dir * r
		local look = facing(pos, dir)
		if iris then
			ell(b, Vector3.new(0.52, 0.52, 0.14), look, iris)
			ell(b, Vector3.new(0.3, 0.34, 0.14), look * CFrame.new(0, 0, -0.04), BLACK)
		else
			ell(b, Vector3.new(0.3, 0.4, 0.16), look, BLACK)
		end
		ball(b, 0.11, pos + dir * 0.07 + Vector3.new(-side * 0.04, 0.09, 0), WHITE)
		if cheeks then
			local cdir = Vector3.new(side * 0.62, -0.22, -0.75).Unit
			local cpos = hc + cdir * r
			ell(b, Vector3.new(0.28, 0.16, 0.08), facing(cpos, cdir), PINK, { Transparency = 0.25 })
		end
	end
end

----------------------------------------------------------------------
-- Extras (shared by body plans)
----------------------------------------------------------------------

-- Frame at `center` whose Z axis runs along `along`, with the wing "sheet" (Size = width, thickness, length)
-- standing up and facing mostly front/back, tilted back a bit - so wings read well from the front and
-- from behind (how you see pets following you).
local function wingFrame(center: Vector3, along: Vector3): CFrame
	local reference = Vector3.new(0, 1, 0.6).Unit
	local inPlane = (reference - along * along:Dot(reference)).Unit
	return CFrame.fromMatrix(center, inPlane, along:Cross(inPlane))
end

local function wings(b: Builder, at: Vector3, span: number, color: Color3, membrane: boolean)
	for _, side in { -1, 1 } do
		local base = at + Vector3.new(side * 0.2, 0, 0)
		local pv = pivot(b, "Wing", base, "Flap", side)
		local o = { anchor = pv }
		-- main wing sweeps up and back, a second layer below it
		local up = Vector3.new(side * math.cos(math.rad(38)), math.sin(math.rad(38)), 0.3).Unit
		local low = Vector3.new(side * math.cos(math.rad(12)), math.sin(math.rad(12)), 0.6).Unit
		ell(b, Vector3.new(0.85, 0.12, span), wingFrame(base + up * span * 0.5, up), color, o)
		ell(
			b,
			Vector3.new(0.65, 0.1, span * 0.8),
			wingFrame(base + low * span * 0.42 + Vector3.new(0, 0, 0.15), low),
			color:Lerp(WHITE, if membrane then 0.15 else 0.3),
			o
		)
		if membrane then
			-- bony leading edge with a claw at the tip
			cyl(b, base, base + up * span, 0.12, color:Lerp(BLACK, 0.3), o)
			ball(b, 0.16, base + up * span, color:Lerp(BLACK, 0.3), o)
		end
	end
end

local function flameCrest(b: Builder, top: Vector3, color: Color3)
	for i, dx in { -0.22, 0, 0.22 } do
		local h = if i == 2 then 0.6 else 0.42
		tri(b, 0.3, h, 0.12, CFrame.new(top + Vector3.new(dx, h / 2, 0.05)), color, { Material = Enum.Material.Neon })
	end
end

local function crown(b: Builder, hc: Vector3, r: number)
	local top = hc + Vector3.new(0, r * 0.88, 0.05)
	cyl(b, top, top + Vector3.new(0, 0.22, 0), r * 1.0, GOLD, { Material = Enum.Material.Foil, Reflectance = 0.3 })
	for k = 0, 4 do
		local a = k / 5 * math.pi * 2
		local pos = top + Vector3.new(math.cos(a) * r * 0.45, 0.35, math.sin(a) * r * 0.45)
		-- triangle faces outward (its plane is perpendicular to the outward direction)
		tri(
			b,
			0.22,
			0.3,
			0.06,
			CFrame.lookAt(pos, pos + Vector3.new(math.cos(a), 0, math.sin(a))),
			GOLD,
			{ Material = Enum.Material.Foil }
		)
		ball(
			b,
			0.1,
			pos + Vector3.new(0, 0.18, 0),
			if k % 2 == 0 then rgb(230, 30, 60) else rgb(60, 160, 255),
			{ Material = Enum.Material.Neon }
		)
	end
end

----------------------------------------------------------------------
-- Body plans
----------------------------------------------------------------------

local function quad(b: Builder)
	local L = b.look
	local main = L.Main
	local second = L.Second or main
	local extras = L.Extras or {}
	local legLen = L.LegLen or 0.55
	local legD = L.LegD or 0.42
	local body = L.Body or Vector3.new(1.5, 1.25, 1.9)
	local headD = L.Head or 1.55
	local r = headD / 2

	local bodyY = legLen + body.Y * 0.45
	local bc = Vector3.new(0, bodyY, 0.15)
	ell(b, body, CFrame.new(bc), main, { Name = "Body" })
	ell(b, body * Vector3.new(0.7, 0.72, 0.78), CFrame.new(bc + Vector3.new(0, -0.12, -0.28)), second)

	-- Legs with paws
	for _, x in { -body.X * 0.28, body.X * 0.28 } do
		for _, z in { -body.Z * 0.3, body.Z * 0.3 } do
			cyl(b, Vector3.new(x, bodyY, z + 0.15), Vector3.new(x, 0.12, z + 0.15), legD, main)
			ell(b, Vector3.new(legD * 1.25, 0.26, legD * 1.45), CFrame.new(x, 0.12, z + 0.08), L.Paws or second)
		end
	end

	-- Head
	local hc = Vector3.new(0, bodyY + body.Y * 0.42 + r * 0.55, -body.Z * 0.4)
	local headColor = L.HeadColor or main
	ell(b, Vector3.new(headD * 1.05, headD * 0.95, headD * 0.95), CFrame.new(hc), headColor, { Name = "Head" })

	-- Snout / muzzle / beak
	local snout = L.Snout or "short"
	local nose = L.Nose or BLACK
	if snout == "short" or snout == "long" or snout == "horse" then
		local size = if snout == "short"
			then Vector3.new(0.62, 0.45, 0.5)
			elseif snout == "long" then Vector3.new(0.55, 0.45, 0.85)
			else Vector3.new(0.75, 0.6, 0.9)
		local sp = hc + Vector3.new(0, -r * 0.32, -r * 0.78 - size.Z * 0.15)
		ell(b, size, CFrame.new(sp), if snout == "horse" then second else (L.Muzzle or second))
		ell(b, Vector3.new(0.26, 0.17, 0.16), CFrame.new(sp + Vector3.new(0, size.Y * 0.3, -size.Z * 0.46)), nose)
	elseif snout == "flat" then
		for _, side in { -1, 1 } do
			ball(b, 0.36, hc + Vector3.new(side * 0.15, -r * 0.38, -r * 0.82), second)
		end
		ell(b, Vector3.new(0.2, 0.14, 0.12), CFrame.new(hc + Vector3.new(0, -r * 0.2, -r * 0.97)), nose)
	elseif snout == "beak" then
		local bp = hc + Vector3.new(0, -r * 0.2, -r * 0.95)
		ell(b, Vector3.new(0.42, 0.36, 0.62), CFrame.new(bp) * CFrame.Angles(math.rad(12), 0, 0), GOLD)
		ball(b, 0.18, bp + Vector3.new(0, -0.14, -0.26), rgb(230, 170, 40))
	end

	eyes(b, hc, r, nil, snout ~= "beak")

	-- Ears
	local ears = L.Ears or "pointy"
	local earColor = L.EarColor or headColor
	local inner = L.EarInner or PINK
	for _, side in { -1, 1 } do
		if ears == "pointy" then
			local cf = CFrame.new(hc + Vector3.new(side * r * 0.55, r * 0.78, r * 0.05))
				* CFrame.Angles(0, 0, math.rad(-side * 18))
			tri(b, 0.6, 0.72, 0.14, cf, earColor)
			tri(b, 0.34, 0.44, 0.05, cf * CFrame.new(0, -0.08, -0.08), inner)
			if L.EarTip then
				tri(b, 0.22, 0.27, 0.16, cf * CFrame.new(0, 0.23, 0), L.EarTip)
			end
		elseif ears == "floppy" then
			ell(
				b,
				Vector3.new(0.3, 0.9, 0.6),
				CFrame.new(hc + Vector3.new(side * r * 0.95, -r * 0.05, r * 0.05))
					* CFrame.Angles(0, 0, math.rad(side * 14)),
				earColor
			)
		elseif ears == "long" then
			local cf = CFrame.new(hc + Vector3.new(side * r * 0.35, r * 1.35, r * 0.1))
				* CFrame.Angles(math.rad(-8), 0, math.rad(-side * 8))
			ell(b, Vector3.new(0.4, 1.4, 0.24), cf, earColor)
			ell(b, Vector3.new(0.22, 1.05, 0.08), cf * CFrame.new(0, -0.05, -0.1), inner)
		elseif ears == "round" then
			local cf = CFrame.new(hc + Vector3.new(side * r * 0.68, r * 0.72, r * 0.05))
			ell(b, Vector3.new(0.52, 0.52, 0.22), cf, earColor)
			ell(b, Vector3.new(0.3, 0.3, 0.08), cf * CFrame.new(0, 0, -0.1), inner)
		end
	end

	-- Tail (on an animated pivot so it can wag)
	local tailKind = L.Tail or "stub"
	local tailColor = L.TailColor or main
	local tb = Vector3.new(0, bodyY + body.Y * 0.15, bc.Z + body.Z * 0.48)
	if tailKind ~= "none" then
		local tp = pivot(b, "Tail", tb, "Wag")
		local o = { anchor = tp }
		if tailKind == "stub" then
			ball(b, 0.42, tb + Vector3.new(0, 0.08, 0.08), tailColor, o)
		elseif tailKind == "puff" then
			ball(b, 0.6, tb + Vector3.new(0, 0.05, 0.1), L.TailColor or WHITE, o)
		elseif tailKind == "curl" then
			for k, off in { Vector3.new(0, 0.2, 0.2), Vector3.new(0, 0.5, 0.3), Vector3.new(0, 0.72, 0.15) } do
				ball(b, 0.42 - k * 0.04, tb + off, tailColor, o)
			end
		elseif tailKind == "long" or tailKind == "dragon" then
			local count = if tailKind == "dragon" then 7 else 6
			local last = tb
			for k = 1, count do
				local pos = if tailKind == "dragon"
					then tb + Vector3.new(0, -k * 0.09, k * 0.28)
					else tb + Vector3.new(0, k * 0.16 + k * k * 0.025, k * 0.2)
				local d = if tailKind == "dragon" then 0.6 - k * 0.055 else 0.3 - k * 0.012
				cyl(b, last, pos, d, tailColor, o)
				ball(b, d, pos, tailColor, o)
				last = pos
			end
			if tailKind == "dragon" then
				-- spade lying flat, tip pointing back
				local spade = CFrame.new(last + Vector3.new(0, 0, 0.22)) * CFrame.Angles(math.rad(90), 0, 0)
				tri(b, 0.55, 0.55, 0.1, spade, L.TailTip or tailColor, o)
			elseif L.TailTip then
				ball(b, 0.42, last + Vector3.new(0, 0.05, 0.05), L.TailTip, o)
			end
		elseif tailKind == "fluffy" or tailKind == "ringed" then
			local dir = (Vector3.new(0, 0.55, 1)).Unit
			local center = tb + dir * 0.65
			local cf = CFrame.lookAt(center, center + dir)
			if tailKind == "fluffy" then
				ell(b, Vector3.new(0.6, 0.6, 1.35), cf, tailColor, o)
				if L.TailTip then
					ell(b, Vector3.new(0.48, 0.48, 0.5), cf * CFrame.new(0, 0, -0.62), L.TailTip, o)
				end
			else
				for k = 0, 4 do
					ell(
						b,
						Vector3.new(0.58, 0.58, 0.36),
						cf * CFrame.new(0, 0, 0.55 - k * 0.28),
						if k % 2 == 0 then tailColor else (L.TailTip or BLACK),
						o
					)
				end
			end
		end
	end

	-- Patterns
	local pattern = L.Pattern
	local pc = L.PatternColor or BLACK
	if pattern == "stripes" then
		for _, z in { -0.3, 0.02, 0.34 } do
			ell(b, Vector3.new(body.X * 1.02, body.Y * 1.02, 0.14), CFrame.new(bc + Vector3.new(0, 0, z * body.Z)), pc)
		end
		for _, side in { -1, 1 } do
			ell(
				b,
				Vector3.new(0.1, 0.32, 0.1),
				CFrame.new(hc + Vector3.new(side * 0.16, r * 0.72, -r * 0.62)) * CFrame.Angles(math.rad(-40), 0, 0),
				pc
			)
		end
	elseif pattern == "mask" then
		ell(b, Vector3.new(headD * 1.07, 0.34, headD * 0.99), CFrame.new(hc + Vector3.new(0, r * 0.12, 0)), pc)
	elseif pattern == "spots" then
		for _, spot in { Vector3.new(0.55, 0.35, -0.1), Vector3.new(-0.5, 0.45, 0.4), Vector3.new(0.2, 0.6, 0.55) } do
			local dir = spot.Unit
			local pos = bc + Vector3.new(dir.X * body.X * 0.5, dir.Y * body.Y * 0.5, dir.Z * body.Z * 0.5)
			ell(b, Vector3.new(0.45, 0.36, 0.1), facing(pos, dir), pc)
		end
	elseif pattern == "stars" then
		for _, dir in
			{
				Vector3.new(0.6, 0.5, -0.2),
				Vector3.new(-0.5, 0.6, 0.3),
				Vector3.new(0.2, 0.8, 0.5),
				Vector3.new(-0.7, 0.2, -0.3),
				Vector3.new(0.7, 0.1, 0.5),
				Vector3.new(-0.2, 0.85, -0.4),
			}
		do
			local u = dir.Unit
			ball(
				b,
				0.13,
				bc + Vector3.new(u.X * body.X * 0.5, u.Y * body.Y * 0.5, u.Z * body.Z * 0.5),
				WHITE,
				{ Material = Enum.Material.Neon }
			)
		end
		ball(b, 0.12, hc + Vector3.new(0.3, r * 0.85, 0.1), WHITE, { Material = Enum.Material.Neon })
	end

	-- Extras
	local neck = hc + Vector3.new(0, -r * 0.78, r * 0.2)
	if extras.Collar then
		ell(b, Vector3.new(headD * 0.72, 0.2, headD * 0.72), CFrame.new(neck), extras.Collar)
		ball(b, 0.22, neck + Vector3.new(0, -0.14, -headD * 0.36), GOLD, { Material = Enum.Material.Foil })
	end
	if extras.Medal then
		for _, side in { -1, 1 } do
			cyl(
				b,
				neck + Vector3.new(side * 0.3, 0.05, -0.1),
				neck + Vector3.new(side * 0.08, -0.45, -headD * 0.38),
				0.08,
				rgb(40, 90, 220)
			)
		end
		local mp = neck + Vector3.new(0, -0.52, -headD * 0.4)
		cyl(b, mp, mp + Vector3.new(0, 0, -0.08), 0.42, GOLD, { Material = Enum.Material.Foil, Reflectance = 0.3 })
	end
	if extras.Bandana then
		tri(
			b,
			0.9,
			0.55,
			0.06,
			CFrame.new(neck + Vector3.new(0, -0.2, -headD * 0.34)) * CFrame.Angles(0, 0, math.rad(180)),
			extras.Bandana
		)
	end
	if extras.Whiskers then
		for _, side in { -1, 1 } do
			for k = -1, 1 do
				local from = hc + Vector3.new(side * 0.22, -r * 0.35 + k * 0.06, -r * 0.9)
				cyl(
					b,
					from,
					from + Vector3.new(side * 0.55, k * 0.1, 0.05),
					0.03,
					if L.Main == WHITE then rgb(180, 180, 180) else WHITE
				)
			end
		end
	end
	if extras.Mane then
		ell(
			b,
			Vector3.new(headD * 1.55, headD * 1.5, 0.7),
			CFrame.new(hc + Vector3.new(0, -0.02, r * 0.45)),
			extras.Mane
		)
		for k = 0, 11 do
			local a = k / 12 * math.pi * 2
			ball(
				b,
				0.62,
				hc + Vector3.new(math.cos(a) * r * 1.02, math.sin(a) * r * 0.98, r * 0.25),
				extras.Mane:Lerp(rgb(120, 60, 20), (k % 2) * 0.2)
			)
		end
	end
	if extras.RainbowMane then
		local colors = {
			rgb(255, 90, 120),
			rgb(255, 180, 60),
			rgb(255, 240, 90),
			rgb(110, 230, 130),
			rgb(90, 180, 255),
			rgb(180, 120, 255),
		}
		for k, color in colors do
			local t = (k - 1) / (#colors - 1)
			ball(b, 0.42, hc + Vector3.new(0, r * (0.85 - t * 1.15), r * (0.2 + t * 0.9)), color)
		end
	end
	if extras.Horn then
		local base = hc + Vector3.new(0, r * 0.8, -r * 0.45)
		local dir = Vector3.new(0, 1, -0.35).Unit
		for k = 0, 3 do
			local d = 0.3 - k * 0.065
			cyl(
				b,
				base + dir * (k * 0.2),
				base + dir * (k * 0.2 + 0.22),
				d,
				extras.Horn,
				{ Material = Enum.Material.Foil, Reflectance = 0.25 }
			)
		end
	end
	if extras.Horns then
		for _, side in { -1, 1 } do
			local a = hc + Vector3.new(side * r * 0.45, r * 0.7, r * 0.25)
			local c = a + Vector3.new(side * 0.22, 0.45, 0.35)
			cyl(b, a, c, 0.2, extras.Horns)
			ball(b, 0.2, c, extras.Horns)
		end
	end
	if extras.Spikes then
		for k = -2, 2 do
			local pos = bc + Vector3.new(0, body.Y * 0.5 - 0.02, k * body.Z * 0.17)
			tri(
				b,
				0.3,
				0.32,
				0.08,
				CFrame.new(pos + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, math.rad(90), 0),
				extras.Spikes
			)
		end
	end
	if extras.Wings then
		wings(b, bc + Vector3.new(0, body.Y * 0.35, 0), 1.6, extras.Wings, b.look.Snout ~= "beak")
		b.model:SetAttribute("Flying", true)
	end
	if extras.Flame then
		flameCrest(b, hc + Vector3.new(0, r * 0.85, 0.1), extras.Flame)
	end
	if extras.Crown then
		crown(b, hc, r)
	end
	if extras.Bun then
		local bun = rgb(225, 170, 95)
		for _, side in { -1, 1 } do
			ell(
				b,
				-- bun halves cradle the lower half of the body
				Vector3.new(0.5, body.Y * 0.7, body.Z * 1.05),
				CFrame.new(bc + Vector3.new(side * (body.X * 0.42 + 0.05), -body.Y * 0.22, 0)),
				bun
			)
		end
		local top = bc.Y + body.Y * 0.5 + 0.02
		local last = nil
		for k = 0, 6 do
			local pos = Vector3.new(if k % 2 == 0 then -0.18 else 0.18, top, bc.Z - body.Z * 0.35 + k * body.Z * 0.115)
			if last then
				cyl(b, last, pos, 0.1, rgb(255, 210, 40))
			end
			last = pos
		end
	end
	if extras.Popcorn then
		-- fluffy white kernels with buttery bits on the head and back
		local kernels = {
			hc + Vector3.new(0, r * 1.0, 0.1),
			hc + Vector3.new(0.24, r * 0.92, -0.12),
			hc + Vector3.new(-0.26, r * 0.9, 0.15),
			hc + Vector3.new(0.05, r * 1.18, 0.02),
			bc + Vector3.new(-0.3, body.Y * 0.5, -0.2),
			bc + Vector3.new(0.25, body.Y * 0.52, 0.1),
			bc + Vector3.new(0, body.Y * 0.55, 0.45),
		}
		for k, pos in kernels do
			ball(b, 0.4, pos, WHITE)
			ball(b, 0.28, pos + Vector3.new(0.14, 0.05, -0.1), rgb(255, 250, 235))
			ball(
				b,
				0.16,
				pos + Vector3.new(-0.1, 0.14, -0.06),
				if k % 2 == 0 then rgb(255, 200, 60) else rgb(255, 225, 110)
			)
		end
	end
	if extras.Cap then
		local cap = extras.Cap
		ell(
			b,
			Vector3.new(headD * 0.92, headD * 0.55, headD * 0.92),
			CFrame.new(hc + Vector3.new(0, r * 0.55, 0.04)),
			cap
		)
		ell(b, Vector3.new(headD * 0.7, 0.08, 0.62), CFrame.new(hc + Vector3.new(0, r * 0.5, -r * 0.9)), cap)
		ball(b, 0.14, hc + Vector3.new(0, r * 1.08, 0.04), WHITE)
	end
	if extras.FoamFinger then
		local hand = bc + Vector3.new(body.X * 0.62, 0.35, -body.Z * 0.25)
		box(b, Vector3.new(0.35, 0.55, 0.6), CFrame.new(hand), extras.FoamFinger)
		cyl(b, hand + Vector3.new(0, 0.2, -0.18), hand + Vector3.new(0, 1.05, -0.18), 0.26, extras.FoamFinger)
		ball(b, 0.26, hand + Vector3.new(0, 1.05, -0.18), extras.FoamFinger)
		cyl(b, hand + Vector3.new(0, -0.3, 0), hand + Vector3.new(-0.3, -0.6, 0), 0.12, rgb(230, 230, 230))
	end
	if extras.Nemes then
		local gold, blue = GOLD, rgb(40, 80, 190)
		ell(
			b,
			Vector3.new(headD * 1.1, headD * 0.7, headD * 1.05),
			CFrame.new(hc + Vector3.new(0, r * 0.35, 0.06)),
			gold,
			{ Material = Enum.Material.Foil }
		)
		for _, y in { 0.45, 0.7 } do
			ell(b, Vector3.new(headD * 1.12, 0.08, headD * 1.07), CFrame.new(hc + Vector3.new(0, r * y, 0.06)), blue)
		end
		for _, side in { -1, 1 } do
			local flap = hc + Vector3.new(side * r * 0.98, -r * 0.35, 0.05)
			box(b, Vector3.new(0.2, 0.95, 0.55), CFrame.new(flap), gold, { Material = Enum.Material.Foil })
			for _, dy in { -0.25, 0.05, 0.35 } do
				box(b, Vector3.new(0.22, 0.08, 0.57), CFrame.new(flap + Vector3.new(0, dy, 0)), blue)
			end
		end
	end
end

local function bird(b: Builder)
	local L = b.look
	local main, second = L.Main, L.Second or L.Main
	local bc = Vector3.new(0, 1.0, 0.05)
	ell(b, Vector3.new(1.45, 1.55, 1.35), CFrame.new(bc), main, { Name = "Body" })
	ell(b, Vector3.new(1.05, 1.15, 0.9), CFrame.new(bc + Vector3.new(0, -0.1, -0.3)), second)
	if L.Pattern == "spots" then
		for _, p in { Vector3.new(-0.2, 0.1, -0.72), Vector3.new(0.2, -0.15, -0.7), Vector3.new(0, -0.35, -0.66) } do
			ell(b, Vector3.new(0.22, 0.12, 0.06), facing(bc + p, p), L.PatternColor or main)
		end
	end
	local headD = 1.35
	local r = headD / 2
	local hc = bc + Vector3.new(0, 1.0, -0.12)
	ell(b, Vector3.new(headD * 1.05, headD, headD), CFrame.new(hc), L.Head or main, { Name = "Head" })
	if L.BigEyes then
		-- owl face disc
		ell(b, Vector3.new(1.15, 0.8, 0.2), CFrame.new(hc + Vector3.new(0, 0.05, -r * 0.8)), second)
	end
	eyes(b, hc, r, L.BigEyes, false)

	local beakPos = hc + Vector3.new(0, -0.12, -r * 0.98)
	local beakColor = rgb(255, 190, 40)
	if L.Beak == "parrot" then
		ell(b, Vector3.new(0.42, 0.5, 0.42), CFrame.new(beakPos) * CFrame.Angles(math.rad(25), 0, 0), rgb(40, 40, 45))
		ball(b, 0.2, beakPos + Vector3.new(0, -0.22, -0.12), rgb(40, 40, 45))
	elseif L.Beak == "hook" then
		ell(b, Vector3.new(0.38, 0.34, 0.55), CFrame.new(beakPos) * CFrame.Angles(math.rad(15), 0, 0), beakColor)
		ball(b, 0.17, beakPos + Vector3.new(0, -0.16, -0.22), beakColor)
	else
		ell(b, Vector3.new(0.3, 0.26, 0.38), CFrame.new(beakPos) * CFrame.Angles(math.rad(20), 0, 0), beakColor)
	end

	if L.Tufts then
		for _, side in { -1, 1 } do
			tri(
				b,
				0.32,
				0.45,
				0.1,
				CFrame.new(hc + Vector3.new(side * r * 0.62, r * 0.85, 0)) * CFrame.Angles(0, 0, math.rad(-side * 20)),
				main
			)
		end
	end
	if L.Crest then
		if L.Extras and L.Extras.Flame then
			flameCrest(b, hc + Vector3.new(0, r * 0.85, 0.05), L.Crest)
		else
			for k = 0, 2 do
				ell(
					b,
					Vector3.new(0.14, 0.5, 0.3),
					CFrame.new(hc + Vector3.new(0, r * 0.95, 0.1 + k * 0.18))
						* CFrame.Angles(math.rad(25 + k * 15), 0, 0),
					L.Crest
				)
			end
		end
	end

	-- Wings (flap) on the sides of the body
	local wingColor = L.WingColor or main
	for _, side in { -1, 1 } do
		local at = bc + Vector3.new(side * 0.62, 0.35, 0.05)
		local pv = pivot(b, "Wing", at, "Flap", side)
		ell(
			b,
			Vector3.new(0.22, 1.05, 0.85),
			CFrame.new(at + Vector3.new(side * 0.12, -0.4, 0.05)) * CFrame.Angles(0, 0, math.rad(side * 8)),
			wingColor,
			{ anchor = pv }
		)
		ell(
			b,
			Vector3.new(0.18, 0.6, 0.6),
			CFrame.new(at + Vector3.new(side * 0.14, -0.85, 0.2)),
			wingColor:Lerp(BLACK, 0.15),
			{ anchor = pv }
		)
	end

	-- Tail feathers and feet
	local tailColor = L.TailFeathers or main
	local tp = pivot(b, "Tail", bc + Vector3.new(0, -0.45, 0.6), "Wag")
	for k = -1, 1 do
		ell(
			b,
			Vector3.new(0.28, 0.12, 0.85),
			CFrame.new(bc + Vector3.new(k * 0.2, -0.5, 0.95)) * CFrame.Angles(math.rad(25), math.rad(k * 12), 0),
			tailColor,
			{ anchor = tp }
		)
	end
	for _, side in { -1, 1 } do
		ell(b, Vector3.new(0.32, 0.14, 0.42), CFrame.new(side * 0.3, 0.1, -0.1), rgb(250, 170, 40))
		cyl(b, Vector3.new(side * 0.3, 0.15, 0), Vector3.new(side * 0.3, 0.45, 0.05), 0.12, rgb(250, 170, 40))
	end
	b.model:SetAttribute("Flying", true)
end

local function crab(b: Builder)
	local L = b.look
	local main, second = L.Main, L.Second or L.Main
	local bc = Vector3.new(0, 0.75, 0)
	ell(b, Vector3.new(2, 0.9, 1.45), CFrame.new(bc), main, { Name = "Body" })
	ell(b, Vector3.new(1.6, 0.5, 1.2), CFrame.new(bc + Vector3.new(0, -0.22, 0)), second)
	-- eye stalks
	for _, side in { -1, 1 } do
		local base = bc + Vector3.new(side * 0.3, 0.35, -0.5)
		local top = base + Vector3.new(side * 0.05, 0.55, -0.05)
		cyl(b, base, top, 0.14, main)
		ball(b, 0.34, top, WHITE)
		ball(b, 0.2, top + Vector3.new(0, 0.02, -0.12), BLACK)
		ball(b, 0.07, top + Vector3.new(-side * 0.03, 0.08, -0.2), WHITE)
	end
	ell(b, Vector3.new(0.3, 0.08, 0.05), CFrame.new(bc + Vector3.new(0, -0.02, -0.72)), rgb(120, 30, 30))
	-- claws (on wag pivots so they snap a little)
	for _, side in { -1, 1 } do
		local shoulder = bc + Vector3.new(side * 0.85, 0.05, -0.35)
		local claw = bc + Vector3.new(side * 1.25, 0.25, -0.95)
		cyl(b, shoulder, claw, 0.22, main)
		ell(b, Vector3.new(0.6, 0.5, 0.72), CFrame.new(claw), main)
		for _, dy in { 0.12, -0.1 } do
			ell(
				b,
				Vector3.new(0.16, 0.14, 0.55),
				CFrame.new(claw + Vector3.new(0, dy, -0.45)) * CFrame.Angles(math.rad(dy * 120), 0, 0),
				main:Lerp(BLACK, 0.1)
			)
		end
		-- legs
		for k = 0, 2 do
			local z = -0.2 + k * 0.35
			local hip = bc + Vector3.new(side * 0.8, -0.1, z)
			local knee = hip + Vector3.new(side * 0.45, 0.15, 0)
			local foot = Vector3.new(side * 1.45, 0.05, z + 0.05)
			cyl(b, hip, knee, 0.12, main)
			cyl(b, knee, foot, 0.1, main)
		end
	end
end

local function turtle(b: Builder)
	local L = b.look
	local skin, shell = L.Main, L.Second or L.Main
	ell(b, Vector3.new(1.9, 1.2, 2.1), CFrame.new(0, 0.8, 0.1), shell, { Name = "Body" })
	ell(b, Vector3.new(1.85, 0.35, 2.05), CFrame.new(0, 0.45, 0.1), rgb(235, 215, 160))
	-- shell plates
	for _, p in
		{
			Vector3.new(0, 1, 0),
			Vector3.new(0.55, 0.75, -0.35),
			Vector3.new(-0.55, 0.75, -0.35),
			Vector3.new(0.55, 0.75, 0.45),
			Vector3.new(-0.55, 0.75, 0.45),
			Vector3.new(0, 0.65, -0.75),
			Vector3.new(0, 0.65, 0.85),
		}
	do
		local dir = p.Unit
		local pos = Vector3.new(0, 0.8, 0.1) + Vector3.new(dir.X * 0.95, dir.Y * 0.6, dir.Z * 1.05)
		ell(b, Vector3.new(0.55, 0.5, 0.1), facing(pos, dir), L.PatternColor or shell:Lerp(BLACK, 0.3))
	end
	local hc = Vector3.new(0, 0.95, -1.25)
	cyl(b, Vector3.new(0, 0.7, -0.8), hc, 0.55, skin)
	ell(b, Vector3.new(0.95, 0.85, 0.95), CFrame.new(hc), skin, { Name = "Head" })
	eyes(b, hc, 0.45, nil, true)
	ell(b, Vector3.new(0.3, 0.05, 0.05), CFrame.new(hc + Vector3.new(0, -0.15, -0.45)), rgb(50, 70, 40))
	for _, x in { -0.75, 0.75 } do
		for _, z in { -0.55, 0.75 } do
			ell(b, Vector3.new(0.5, 0.55, 0.55), CFrame.new(x, 0.25, z), skin)
		end
	end
	local tp = pivot(b, "Tail", Vector3.new(0, 0.5, 1.15), "Wag")
	ell(b, Vector3.new(0.22, 0.2, 0.4), CFrame.new(0, 0.48, 1.3), skin, { anchor = tp })
end

local function lizard(b: Builder)
	local L = b.look
	local main, second = L.Main, L.Second or L.Main
	local bc = Vector3.new(0, 0.6, 0.1)
	ell(b, Vector3.new(1, 0.65, 1.9), CFrame.new(bc), main, { Name = "Body" })
	ell(b, Vector3.new(0.75, 0.35, 1.6), CFrame.new(bc + Vector3.new(0, -0.16, 0)), second)
	local hc = Vector3.new(0, 0.85, -1.15)
	ell(b, Vector3.new(1.05, 0.75, 1.15), CFrame.new(hc), main, { Name = "Head" })
	eyes(b, hc + Vector3.new(0, 0.12, 0), 0.5, nil, true)
	ell(b, Vector3.new(0.5, 0.05, 0.05), CFrame.new(hc + Vector3.new(0, -0.15, -0.56)), rgb(60, 90, 40))
	for _, side in { -1, 1 } do
		for _, z in { -0.55, 0.6 } do
			local hip = bc + Vector3.new(side * 0.42, -0.05, z)
			local foot = Vector3.new(side * 0.95, 0.08, z - 0.1)
			cyl(b, hip, foot, 0.2, main)
			ell(b, Vector3.new(0.35, 0.12, 0.35), CFrame.new(foot), main)
		end
	end
	if L.Pattern == "spots" then
		for _, p in { Vector3.new(0.2, 0.3, -0.3), Vector3.new(-0.25, 0.3, 0.2), Vector3.new(0.1, 0.32, 0.65) } do
			ell(b, Vector3.new(0.22, 0.06, 0.22), CFrame.new(bc + p), L.PatternColor or main)
		end
	end
	local tp = pivot(b, "Tail", bc + Vector3.new(0, -0.05, 0.9), "Wag")
	local last = bc + Vector3.new(0, -0.05, 0.9)
	for k = 1, 6 do
		local pos = bc + Vector3.new(math.sin(k * 0.6) * 0.15, -0.1 - k * 0.04, 0.9 + k * 0.3)
		local d = 0.42 - k * 0.055
		cyl(b, last, pos, d, main, { anchor = tp })
		ball(b, d, pos, main, { anchor = tp })
		last = pos
	end
end

local BODY_PLANS: { [string]: (Builder) -> () } = {
	Quad = quad,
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
		halo(b, color, 1.25)
	end
	if order >= Pets.RarityOrder.Secret then
		-- orbs circling the pet (on the spinning halo)
		local pv = b.pivots[#b.pivots].part
		for k = 0, 2 do
			local a = k / 3 * math.pi * 2
			ball(b, 0.3, Vector3.new(math.cos(a) * 1.5, 1.6, 0.1 + math.sin(a) * 1.5), Color3.fromHSV(k / 3, 0.6, 1), {
				Material = Enum.Material.Neon,
				anchor = pv,
			})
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
	return { Kind = "Quad", Main = def.Color, Second = def.Color:Lerp(WHITE, 0.5), Ears = "round", Snout = "short" }
end

--[[
	Builds a pet model. options.effects = rarity particles/lights/halo (off for UI previews, where particles
	don't render anyway). Returns the model (Root at the origin, feet at Y = 0, facing -Z).
]]
function PetModels.Build(def, options: { effects: boolean? }?): Model
	local look = LOOKS[def.Id] or defaultLook(def)
	local s = BASE_SCALE * (RARITY_SCALE[def.Rarity] or 1)
	local b = newBuilder(def.Name, s, look)
	local build = BODY_PLANS[look.Kind] or quad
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
