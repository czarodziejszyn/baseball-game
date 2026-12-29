--[[
	Themes
	Decorates each world around the playing field (the field itself, zones, markers and walls are built in init).
	One function per Theme.Style in Worlds.luau:
	  Backyard - suburban yard: mowed lawn, family house, wooden fences, neighbor houses, trees, swing set, BBQ, pool
	  Sandlot  - dusty lot: chain-link backstop and fences, snack shack, bleachers, poles and wires, water tower, old cars
	  Stadium  - ballpark: checkerboard grass, foul territory, grandstands with a crowd, press box, dugouts,
	             ad boards, light towers, jumbotron, warning track, foul poles

	Layout (relative to the world origin, studs): field is X = -75..75, the plate area is Z = -45..20 and the
	field runs toward +Z. Keep X = 75..100 clear on both sides (zone signs and distance markers stand there),
	and don't put anything tall over the field or the batting area (the cameras look through there).
	Details are dense near the plate and sparse far away (Props.steps) to keep the part count reasonable.
]]

local Props = require(script.Parent.Props)

local Themes = {}

export type Context = {
	model: Model,
	origin: Vector3,
	half: number, -- half the field width
	wallZ: number,
	mapLength: number,
	world: any,
	rng: Random,
	battingArea: BasePart,
	endWall: BasePart,
	mapEnd: BasePart,
	sign: (
		parent: Instance,
		cframe: CFrame,
		size: Vector3,
		color: Color3,
		text: string,
		textColor: Color3?
	) -> BasePart,
}

local OUTER_WIDTH = 370 -- ground beyond the field on each side (worlds are 900 studs apart)
local rgb = Color3.fromRGB

----------------------------------------------------------------------
-- Shared pieces
----------------------------------------------------------------------

-- Ground around the field (both sides and behind the plate area).
local function outerGround(ctx: Context, material: Enum.Material, color: Color3)
	local props = { Name = "OuterGround", Material = material, Color = color }
	for _, side in { -1, 1 } do
		Props.strip(
			ctx.model,
			ctx.origin,
			side * (ctx.half + OUTER_WIDTH / 2),
			-0.5,
			-200,
			ctx.mapLength + 60,
			OUTER_WIDTH,
			1,
			props
		)
	end
	Props.strip(ctx.model, ctx.origin, 0, -0.5, -200, -45, ctx.half * 2, 1, props)
end

-- Mowing pattern: light see-through stripes lying on the grass.
local function mowStripes(ctx: Context, stripeWidth: number, zStart: number, zEnd: number, strength: number)
	local count = math.floor(ctx.half * 2 / stripeWidth)
	for i = 0, count - 1, 2 do
		local x = -ctx.half + (i + 0.5) * stripeWidth
		Props.strip(ctx.model, ctx.origin, x, 0.02, zStart, zEnd, stripeWidth, 0.04, {
			Name = "MowStripe",
			Color = rgb(255, 255, 255),
			Transparency = 1 - strength,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
	end
end

-- Stripes across the field (combined with mowStripes = checkerboard).
local function crossStripes(ctx: Context, step: number, zStart: number, zEnd: number, strength: number)
	local z = zStart
	while z + step <= zEnd do
		Props.part({
			Name = "MowStripe",
			Size = Vector3.new(ctx.half * 2, 0.04, step),
			CFrame = CFrame.new(ctx.origin + Vector3.new(0, 0.025, z + step / 2)),
			Color = rgb(255, 255, 255),
			Transparency = 1 - strength,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = ctx.model,
		})
		z += step * 2
	end
end

local function at(ctx: Context, x: number, y: number, z: number): Vector3
	return ctx.origin + Vector3.new(x, y, z)
end

-- Frame standing at (x, z) facing `lookAt` (both relative to the origin).
local function facing(ctx: Context, x: number, z: number, lookX: number, lookZ: number): CFrame
	return CFrame.lookAt(at(ctx, x, 0, z), at(ctx, lookX, 0, lookZ))
end

-- The world's name on a board (front = the side facing the field).
local function worldSign(ctx: Context, position: Vector3, size: Vector3, color: Color3)
	return ctx.sign(
		ctx.model,
		CFrame.new(position) * CFrame.Angles(0, math.rad(180), 0),
		size,
		color,
		("World %d: %s"):format(ctx.world.Id, ctx.world.Name)
	)
end

----------------------------------------------------------------------
-- Backyard
----------------------------------------------------------------------

local function swingSet(ctx: Context, cf: CFrame)
	local metal = { Material = Enum.Material.Metal, Color = rgb(200, 60, 50) }
	local topY = 8
	for _, x in { -5, 5 } do
		local top = (cf * CFrame.new(x, topY, 0)).Position
		Props.cylinder(ctx.model, (cf * CFrame.new(x, 0, -3)).Position, top, 0.4, metal)
		Props.cylinder(ctx.model, (cf * CFrame.new(x, 0, 3)).Position, top, 0.4, metal)
	end
	Props.cylinder(
		ctx.model,
		(cf * CFrame.new(-5.5, topY, 0)).Position,
		(cf * CFrame.new(5.5, topY, 0)).Position,
		0.45,
		metal
	)
	for _, x in { -2.5, 2.5 } do
		for _, dx in { -0.8, 0.8 } do
			Props.cylinder(
				ctx.model,
				(cf * CFrame.new(x + dx, topY, 0)).Position,
				(cf * CFrame.new(x + dx, 2, 0)).Position,
				0.08,
				{
					Material = Enum.Material.Metal,
					Color = rgb(160, 160, 165),
					CastShadow = false,
				}
			)
		end
		Props.part({
			Size = Vector3.new(2, 0.2, 0.9),
			CFrame = cf * CFrame.new(x, 2, 0),
			Color = rgb(40, 40, 45),
			Parent = ctx.model,
		})
	end
end

local function grill(ctx: Context, base: Vector3)
	local black = { Material = Enum.Material.Metal, Color = rgb(30, 30, 32) }
	for _, deg in { 0, 120, 240 } do
		local a = math.rad(deg)
		Props.cylinder(
			ctx.model,
			base + Vector3.new(math.cos(a) * 1, 0, math.sin(a) * 1),
			base + Vector3.new(0, 2.6, 0),
			0.15,
			black
		)
	end
	Props.ball(ctx.model, base + Vector3.new(0, 3, 0), 2.2, black)
	Props.post(
		ctx.model,
		base + Vector3.new(0, 4, 0),
		0.4,
		0.3,
		{ Material = Enum.Material.Wood, Color = rgb(120, 80, 50) }
	)
end

local function lawnChair(ctx: Context, cf: CFrame, color: Color3)
	Props.part({ Size = Vector3.new(2, 0.3, 2), CFrame = cf * CFrame.new(0, 1.3, 0), Color = color, Parent = ctx.model })
	Props.part({
		Size = Vector3.new(2, 2.2, 0.3),
		CFrame = cf * CFrame.new(0, 2.4, 1) * CFrame.Angles(math.rad(-15), 0, 0),
		Color = color,
		Parent = ctx.model,
	})
	for _, x in { -0.9, 0.9 } do
		for _, z in { -0.9, 0.9 } do
			Props.post(ctx.model, (cf * CFrame.new(x, 0, z)).Position, 1.2, 0.15, {
				Material = Enum.Material.Metal,
				Color = rgb(220, 220, 225),
			})
		end
	end
end

function Themes.Backyard(ctx: Context)
	local rng = ctx.rng
	local half = ctx.half
	local lawn = ctx.world.Theme.Grass

	-- Lawn everywhere (also on the plate area), mowed in stripes
	ctx.battingArea.Material = Enum.Material.Grass
	ctx.battingArea.Color = ctx.world.Theme.Grass2
	outerGround(ctx, Enum.Material.Grass, lawn:Lerp(rgb(120, 150, 60), 0.3))
	mowStripes(ctx, 10, -45, ctx.wallZ, 0.1)

	-- Family house behind the plate area, with a wooden deck and flower beds
	local houseCf = facing(ctx, 0, -74, 0, 0)
	Props.house(ctx.model, houseCf, 70, 28, rgb(236, 226, 200), rgb(70, 72, 82), rng, 2)
	worldSign(ctx, at(ctx, 0, 13.5, -59.6), Vector3.new(36, 6, 0.5), rgb(40, 50, 70))
	Props.part({
		Name = "Deck",
		Size = Vector3.new(44, 0.6, 10),
		CFrame = CFrame.new(at(ctx, 0, 0.3, -55)),
		Material = Enum.Material.WoodPlanks,
		Color = rgb(165, 115, 75),
		Parent = ctx.model,
	})
	for _, x in Props.steps(-22, 22, 4, 99, 4) do
		Props.part({
			Size = Vector3.new(0.35, 3, 0.35),
			CFrame = CFrame.new(at(ctx, x, 1.8, -50.2)),
			Material = Enum.Material.Wood,
			Color = rgb(240, 240, 235),
			Parent = ctx.model,
		})
	end
	for _, x in { -13, 13 } do -- railing with a gap for the steps in the middle
		Props.part({
			Size = Vector3.new(18, 0.3, 0.4),
			CFrame = CFrame.new(at(ctx, x, 3.2, -50.2)),
			Material = Enum.Material.Wood,
			Color = rgb(240, 240, 235),
			Parent = ctx.model,
		})
	end
	Props.flowerBed(ctx.model, CFrame.new(at(ctx, -30, 0, -58)), 12, rng)
	Props.flowerBed(ctx.model, CFrame.new(at(ctx, 30, 0, -58)), 12, rng)
	grill(ctx, at(ctx, -17, 0.6, -54))
	lawnChair(ctx, facing(ctx, 8, -54, 8, 0), rgb(50, 120, 200))
	lawnChair(ctx, facing(ctx, 12, -54, 10, 0), rgb(220, 70, 60))

	-- Garden shed, swing set and a kiddie pool on the sides of the plate area
	Props.house(ctx.model, facing(ctx, -63, -36, -40, -36), 10, 12, rgb(150, 60, 50), rgb(60, 60, 65), rng, 1)
	swingSet(ctx, facing(ctx, 62, -36, 62, 0))
	Props.disc(ctx.model, at(ctx, 63, 1, -14), 9, 1, { Color = rgb(80, 160, 230) })
	Props.disc(ctx.model, at(ctx, 63, 1.05, -14), 8, 0.1, {
		Material = Enum.Material.Glass,
		Color = rgb(120, 200, 240),
		Transparency = 0.3,
	})

	-- Wooden privacy fences on both sides
	for _, side in { -1, 1 } do
		Props.woodFence(ctx.model, ctx.origin, side * half, -90, ctx.mapLength, 6, rgb(170, 125, 85))
	end

	-- Trees and bushes outside the fences, neighbor houses further out
	for _, side in { -1, 1 } do
		for _, z in Props.steps(-60, ctx.mapLength, 28, 700, 160) do
			if rng:NextNumber() < 0.85 then
				local x = side * rng:NextNumber(106, 122)
				local base = at(ctx, x, 0, z + rng:NextNumber(-8, 8))
				if rng:NextNumber() < 0.25 then
					Props.poplar(ctx.model, base, rng:NextNumber(0.9, 1.1), rng)
				else
					Props.tree(ctx.model, base, rng:NextNumber(0.9, 1.2), rng)
				end
			end
			if z < 700 and rng:NextNumber() < 0.5 then
				Props.bush(ctx.model, at(ctx, side * rng:NextNumber(80, 84), 0, z + 10), 1, rng)
			end
		end
		local colors = { rgb(230, 220, 190), rgb(190, 210, 225), rgb(225, 200, 190), rgb(210, 225, 200) }
		for i, z in Props.steps(-40, math.min(ctx.mapLength, 800), 95, 800, 95) do
			local x = side * 160
			Props.house(
				ctx.model,
				facing(ctx, x, z, 0, z),
				rng:NextNumber(28, 36),
				22,
				colors[(i % #colors) + 1],
				rgb(80, 75, 80):Lerp(rgb(120, 60, 50), rng:NextNumber()),
				rng,
				rng:NextInteger(1, 2)
			)
		end
	end

	-- End of the yard: the wall is a tall wooden fence
	ctx.endWall.Material = Enum.Material.WoodPlanks
	ctx.mapEnd.Material = Enum.Material.WoodPlanks
end

----------------------------------------------------------------------
-- Sandlot
----------------------------------------------------------------------

local function snackShack(ctx: Context, cf: CFrame)
	local m = ctx.model
	local red = rgb(180, 60, 45)
	Props.part({
		Name = "SnackShack",
		Size = Vector3.new(26, 10, 12),
		CFrame = cf * CFrame.new(0, 5, 0),
		Material = Enum.Material.WoodPlanks,
		Color = red,
		Parent = m,
	})
	Props.part({
		Size = Vector3.new(28, 0.6, 14),
		CFrame = cf * CFrame.new(0, 10.3, 0),
		Color = rgb(60, 60, 65),
		Parent = m,
	})
	-- serving window with a counter and a striped awning
	Props.part({
		Size = Vector3.new(14, 4, 0.3),
		CFrame = cf * CFrame.new(0, 5.5, -6),
		Color = rgb(20, 20, 22),
		Parent = m,
	})
	Props.part({
		Size = Vector3.new(15, 0.4, 1.6),
		CFrame = cf * CFrame.new(0, 3.4, -6.6),
		Material = Enum.Material.Wood,
		Color = rgb(200, 170, 120),
		Parent = m,
	})
	for i = 0, 7 do
		Props.part({
			Size = Vector3.new(2, 0.2, 3.5),
			CFrame = cf * CFrame.new(-7 + i * 2 + 1, 8.2, -7.4) * CFrame.Angles(math.rad(20), 0, 0),
			Color = if i % 2 == 0 then rgb(240, 240, 240) else rgb(200, 40, 40),
			Parent = m,
		})
	end
	-- picnic tables in front
	for _, x in { -16, 16 } do
		local t = cf * CFrame.new(x, 0, -10)
		Props.part({
			Size = Vector3.new(6, 0.3, 3),
			CFrame = t * CFrame.new(0, 2.6, 0),
			Material = Enum.Material.Wood,
			Color = rgb(150, 110, 70),
			Parent = m,
		})
		for _, z in { -2.3, 2.3 } do
			Props.part({
				Size = Vector3.new(6, 0.3, 1),
				CFrame = t * CFrame.new(0, 1.5, z),
				Material = Enum.Material.Wood,
				Color = rgb(150, 110, 70),
				Parent = m,
			})
		end
		for _, dx in { -2.5, 2.5 } do
			Props.part({
				Size = Vector3.new(0.3, 2.6, 5),
				CFrame = t * CFrame.new(dx, 1.3, 0),
				Material = Enum.Material.Wood,
				Color = rgb(130, 95, 60),
				Parent = m,
			})
		end
	end
end

local function waterTower(ctx: Context, base: Vector3)
	local m = ctx.model
	local metal = { Material = Enum.Material.Metal, Color = rgb(150, 160, 170) }
	local legH = 40
	for _, dx in { -10, 10 } do
		for _, dz in { -10, 10 } do
			Props.cylinder(m, base + Vector3.new(dx * 1.3, 0, dz * 1.3), base + Vector3.new(dx, legH, dz), 1.2, metal)
		end
	end
	for _, y in { 14, 28 } do
		Props.cylinder(m, base + Vector3.new(-11, y, -11), base + Vector3.new(11, y, 11), 0.5, metal)
		Props.cylinder(m, base + Vector3.new(11, y, -11), base + Vector3.new(-11, y, 11), 0.5, metal)
	end
	Props.post(
		m,
		base + Vector3.new(0, legH, 0),
		16,
		30,
		{ Material = Enum.Material.Metal, Color = rgb(185, 195, 205) }
	)
	Props.ball(
		m,
		base + Vector3.new(0, legH + 12, 0),
		26,
		{ Material = Enum.Material.Metal, Color = rgb(160, 170, 180) }
	)
	Props.disc(m, base + Vector3.new(0, legH + 0.5, 0), 33, 0.6, metal) -- catwalk
end

function Themes.Sandlot(ctx: Context)
	local rng = ctx.rng
	local half = ctx.half
	local dust = ctx.world.Theme.Dirt

	outerGround(ctx, Enum.Material.Ground, rgb(185, 160, 115))
	mowStripes(ctx, 15, 20, ctx.wallZ, 0.05)

	-- Worn dirt patches on the near field
	for _ = 1, 30 do
		local d = rng:NextNumber(4, 13)
		Props.disc(ctx.model, at(ctx, rng:NextNumber(-half + 8, half - 8), 0.04, rng:NextNumber(25, 450)), d, 0.05, {
			Material = Enum.Material.Ground,
			Color = dust:Lerp(rgb(200, 170, 120), rng:NextNumber(0, 0.5)),
			CanCollide = false,
			CastShadow = false,
		})
	end

	-- Chain-link backstop behind the plate area, side fences along the field
	Props.chainLinkX(ctx.model, ctx.origin, -44, -half, half, 16)
	for _, side in { -1, 1 } do
		Props.chainLink(ctx.model, ctx.origin, side * half, -44, ctx.mapLength, 8)
	end

	-- Snack shack behind the backstop, with the world sign on its roof
	snackShack(ctx, facing(ctx, 0, -64, 0, 0))
	worldSign(ctx, at(ctx, 0, 15, -63), Vector3.new(34, 6, 0.6), rgb(60, 45, 35))
	for _, x in { -14, 14 } do
		Props.post(
			ctx.model,
			at(ctx, x, 10.6, -63.5),
			2,
			0.4,
			{ Material = Enum.Material.Metal, Color = rgb(80, 80, 85) }
		)
	end

	-- Wooden bleachers on both sides near the plate
	for _, side in { -1, 1 } do
		Props.bleachers(ctx.model, ctx.origin, side * 103, side, 5, 65, 5, {
			Material = Enum.Material.WoodPlanks,
			Color = rgb(175, 165, 145),
		}, rgb(120, 120, 125))
	end

	-- Parking lot with old cars (left), telephone poles with wires (right)
	Props.strip(ctx.model, ctx.origin, -150, 0.02, -70, 40, 70, 0.05, {
		Material = Enum.Material.Asphalt,
		Color = rgb(70, 70, 72),
	})
	for i = 0, 6 do
		Props.part({
			Size = Vector3.new(12, 0.06, 0.4),
			CFrame = CFrame.new(at(ctx, -150, 0.06, -60 + i * 14)),
			Color = rgb(230, 230, 220),
			Parent = ctx.model,
		})
	end
	local carColors = { rgb(170, 60, 50), rgb(60, 100, 150), rgb(200, 180, 120), rgb(80, 120, 80) }
	for i, z in { -53, -39, -11, 17 } do
		Props.car(ctx.model, facing(ctx, -150, z, -100, z), carColors[i], i % 2 == 1)
	end
	local lastA, lastB = nil, nil
	for _, z in Props.steps(-40, math.min(ctx.mapLength, 900), 70, 900, 70) do
		local a, b = Props.telephonePole(ctx.model, at(ctx, 135, 0, z))
		if lastA and lastB then
			local wire = { Color = rgb(25, 25, 25), CastShadow = false }
			Props.cylinder(ctx.model, lastA, a, 0.08, wire)
			Props.cylinder(ctx.model, lastB, b, 0.08, wire)
		end
		lastA, lastB = a, b
	end
	waterTower(ctx, at(ctx, -230, 0, 330))

	-- Junk: tire piles and barrels along the fences, dry trees further out
	for _, side in { -1, 1 } do
		for _, z in Props.steps(80, math.min(ctx.mapLength, 800), 110, 800, 110) do
			if rng:NextNumber() < 0.5 then
				Props.tires(ctx.model, at(ctx, side * rng:NextNumber(104, 112), 0, z), rng:NextInteger(2, 4))
			else
				Props.barrel(ctx.model, at(ctx, side * rng:NextNumber(104, 112), 0, z), rgb(90, 100, 110))
			end
		end
		for _, z in Props.steps(-30, ctx.mapLength, 60, 900, 250) do
			if rng:NextNumber() < 0.7 then
				Props.tree(
					ctx.model,
					at(ctx, side * rng:NextNumber(170, 260), 0, z + rng:NextNumber(-20, 20)),
					rng:NextNumber(0.9, 1.3),
					rng,
					true
				)
			end
		end
	end

	ctx.endWall.Material = Enum.Material.WoodPlanks
	ctx.mapEnd.Material = Enum.Material.WoodPlanks
end

----------------------------------------------------------------------
-- Stadium
----------------------------------------------------------------------

local SPONSORS = {
	"HOMERUN COLA",
	"SLUGGER SPORTS",
	"BIG HIT BURGERS",
	"SPEEDY SNEAKERS",
	"GOLDEN GLOVE BANK",
	"FASTBALL PIZZA",
	"GRAND SLAM GYM",
	"CURVEBALL CANDY",
}

local SHIRTS = {
	rgb(200, 40, 40),
	rgb(30, 60, 140),
	rgb(240, 240, 240),
	rgb(250, 200, 40),
	rgb(40, 40, 45),
	rgb(60, 140, 220),
	rgb(40, 130, 70),
}
local SKIN = { rgb(255, 220, 185), rgb(230, 180, 140), rgb(190, 130, 90), rgb(130, 85, 60), rgb(90, 60, 45) }

local TIERS = 14
local TIER_DEPTH = 3
local TIER_RISE = 1.8
local STANDS_FRONT = 100 -- x of the front wall of the side stands

-- Side grandstand running along Z (side = -1 left, 1 right).
local function sideStands(ctx: Context, side: number, seatColor: Color3)
	local back = STANDS_FRONT + TIERS * TIER_DEPTH
	for i = 0, TIERS - 1 do
		local x0 = STANDS_FRONT + i * TIER_DEPTH
		local height = (i + 1) * TIER_RISE
		Props.strip(ctx.model, ctx.origin, side * (x0 + back) / 2, height / 2, -45, ctx.wallZ, back - x0, height, {
			Name = "Stand",
			Material = Enum.Material.Concrete,
			Color = rgb(150, 150, 155),
		})
		-- a row of seats on the front edge of every step
		Props.strip(ctx.model, ctx.origin, side * (x0 + 1.9), height + 0.45, -45, ctx.wallZ, 0.9, 0.9, {
			Name = "Seats",
			Color = if i % 5 == 4 then rgb(235, 235, 235) else seatColor,
		})
	end
	-- tall back wall
	Props.strip(ctx.model, ctx.origin, side * (back + 1), 16, -45, ctx.wallZ, 2, 32, {
		Name = "StandBack",
		Material = Enum.Material.Concrete,
		Color = rgb(120, 122, 130),
	})
	-- padded front wall with ad boards
	Props.strip(ctx.model, ctx.origin, side * (STANDS_FRONT - 0.5), 2.5, -45, ctx.wallZ, 1, 5, {
		Name = "FrontWall",
		Material = Enum.Material.Fabric,
		Color = ctx.world.Theme.Wall,
	})
	for i, z in Props.steps(-20, math.min(ctx.wallZ - 30, 500), 40, 500, 40) do
		local board = ctx.sign(
			ctx.model,
			CFrame.lookAt(at(ctx, side * (STANDS_FRONT - 1.1), 2.5, z), at(ctx, 0, 2.5, z)),
			Vector3.new(16, 3.6, 0.2),
			if i % 2 == 0 then rgb(250, 250, 250) else rgb(20, 30, 60),
			SPONSORS[(i + (if side == 1 then 3 else 0)) % #SPONSORS + 1],
			if i % 2 == 0 then rgb(200, 30, 40) else rgb(255, 210, 60)
		)
		board.Material = Enum.Material.SmoothPlastic
	end
end

-- Fans on the side stands near the plate.
local function crowd(ctx: Context, side: number, zStart: number, zEnd: number)
	local rng = ctx.rng
	local z = zStart
	while z <= zEnd do
		for i = 0, 9 do
			if rng:NextNumber() < 0.55 then
				local x = side * (STANDS_FRONT + i * TIER_DEPTH + 2.3)
				local y = (i + 1) * TIER_RISE
				Props.part({
					Name = "Fan",
					Size = Vector3.new(1, 1.5, 1.2),
					CFrame = CFrame.new(at(ctx, x, y + 0.9, z + rng:NextNumber(-0.3, 0.3))),
					Color = SHIRTS[rng:NextInteger(1, #SHIRTS)],
					CastShadow = false,
					Parent = ctx.model,
				})
				Props.ball(ctx.model, at(ctx, x, y + 2.05, z), 0.9, {
					Color = SKIN[rng:NextInteger(1, #SKIN)],
					CastShadow = false,
				})
			end
		end
		z += 2.8
	end
end

-- Grandstand behind home plate (rising toward -Z), with a press box on top.
local function backStands(ctx: Context, seatColor: Color3)
	local front = -50
	local width = 2 * STANDS_FRONT
	for i = 0, TIERS - 1 do
		local z0 = front - i * TIER_DEPTH
		local zBack = front - TIERS * TIER_DEPTH
		local height = (i + 1) * TIER_RISE
		Props.part({
			Name = "Stand",
			Size = Vector3.new(width, height, z0 - zBack),
			CFrame = CFrame.new(at(ctx, 0, height / 2, (z0 + zBack) / 2)),
			Material = Enum.Material.Concrete,
			Color = rgb(150, 150, 155),
			Parent = ctx.model,
		})
		Props.part({
			Name = "Seats",
			Size = Vector3.new(width, 0.9, 0.9),
			CFrame = CFrame.new(at(ctx, 0, height + 0.45, z0 - 1.9)),
			Color = seatColor,
			Parent = ctx.model,
		})
	end
	local topY = TIERS * TIER_RISE
	local pressZ = front - TIERS * TIER_DEPTH - 4
	Props.part({
		Name = "PressBox",
		Size = Vector3.new(70, 12, 10),
		CFrame = CFrame.new(at(ctx, 0, topY + 6, pressZ)),
		Material = Enum.Material.Concrete,
		Color = rgb(225, 225, 230),
		Parent = ctx.model,
	})
	Props.part({
		Size = Vector3.new(64, 4, 0.3),
		CFrame = CFrame.new(at(ctx, 0, topY + 4.5, pressZ + 5.05)),
		Material = Enum.Material.Glass,
		Color = rgb(40, 60, 80),
		Reflectance = 0.3,
		Parent = ctx.model,
	})
	worldSign(ctx, at(ctx, 0, topY + 9.5, pressZ + 5.2), Vector3.new(40, 4.5, 0.4), ctx.world.Theme.Wall)
	-- Backstop net in front of the stands
	Props.chainLinkX(ctx.model, ctx.origin, -47, -ctx.half, ctx.half, 22)
end

local function dugout(ctx: Context, side: number, zStart: number, zEnd: number)
	local color = ctx.world.Theme.Wall
	local x = side * 90
	local length = zEnd - zStart
	local zMid = (zStart + zEnd) / 2
	Props.part({
		Size = Vector3.new(1, 7, length),
		CFrame = CFrame.new(at(ctx, side * 96, 3.5, zMid)),
		Material = Enum.Material.Concrete,
		Color = color,
		Parent = ctx.model,
	})
	Props.part({
		Size = Vector3.new(13, 0.8, length + 1),
		CFrame = CFrame.new(at(ctx, x, 7.2, zMid)),
		Color = color,
		Parent = ctx.model,
	})
	for _, z in { zStart, zEnd } do
		Props.part({
			Size = Vector3.new(13, 7, 0.8),
			CFrame = CFrame.new(at(ctx, x, 3.5, z)),
			Material = Enum.Material.Concrete,
			Color = color,
			Parent = ctx.model,
		})
	end
	Props.part({
		Size = Vector3.new(2, 1.6, length - 2),
		CFrame = CFrame.new(at(ctx, side * 94, 0.8, zMid)),
		Material = Enum.Material.Wood,
		Color = rgb(150, 110, 70),
		Parent = ctx.model,
	})
	Props.rail(
		ctx.model,
		ctx.origin,
		side * 84,
		3,
		zStart,
		zEnd,
		0.3,
		{ Material = Enum.Material.Metal, Color = rgb(200, 200, 205) }
	)
end

local function lightTower(ctx: Context, base: Vector3, aimAt: Vector3)
	local metal = { Material = Enum.Material.Metal, Color = rgb(110, 115, 125) }
	Props.post(ctx.model, base, 28, 1.4, metal)
	local top = base + Vector3.new(0, 28, 0)
	local frame = CFrame.lookAt(top + Vector3.new(0, 4, 0), aimAt)
	Props.part({ Size = Vector3.new(14, 8, 1), CFrame = frame, Color = rgb(60, 62, 70), Parent = ctx.model })
	for row = 0, 2 do
		for col = 0, 4 do
			Props.part({
				Name = "Lamp",
				Size = Vector3.new(2, 1.8, 0.4),
				CFrame = frame * CFrame.new(-5.2 + col * 2.6, -2.4 + row * 2.4, -0.6),
				Material = Enum.Material.Neon,
				Color = rgb(255, 250, 230),
				CastShadow = false,
				Parent = ctx.model,
			})
		end
	end
end

local function jumbotron(ctx: Context, center: Vector3)
	local m = ctx.model
	local frame = CFrame.lookAt(center, Vector3.new(ctx.origin.X, center.Y, center.Z)) -- faces the field
	for _, dz in { -20, 20 } do
		local leg = frame * CFrame.new(dz, 0, 2)
		Props.post(m, Vector3.new(leg.X, ctx.origin.Y, leg.Z), center.Y - ctx.origin.Y, 2, {
			Material = Enum.Material.Metal,
			Color = rgb(60, 62, 70),
		})
	end
	Props.part({ Size = Vector3.new(64, 36, 3), CFrame = frame, Color = rgb(25, 25, 30), Parent = m })
	local screen = Props.part({
		Name = "Screen",
		Size = Vector3.new(60, 30, 0.4),
		CFrame = frame * CFrame.new(0, 1, -1.6),
		Color = rgb(10, 20, 45),
		Material = Enum.Material.Neon,
		Parent = m,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.LightInfluence = 0
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 12
	gui.Parent = screen
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = rgb(255, 220, 70)
	label.Text = ("WORLD %d\n%s\nHIT IT OUT!"):format(ctx.world.Id, string.upper(ctx.world.Name))
	label.Parent = gui
	Props.part({
		Size = Vector3.new(64, 4, 3.2),
		CFrame = frame * CFrame.new(0, -16, 0),
		Color = ctx.world.Theme.Wall,
		Parent = m,
	})
end

function Themes.Stadium(ctx: Context)
	local theme = ctx.world.Theme
	local seatColor = theme.Wall:Lerp(rgb(40, 90, 200), 0.5)

	outerGround(ctx, Enum.Material.Concrete, rgb(175, 175, 180))
	-- Checkerboard mowing on the field near the plate, stripes further out
	mowStripes(ctx, 15, 20, ctx.wallZ, 0.09)
	crossStripes(ctx, 15, 20, math.min(ctx.wallZ, 700), 0.07)

	-- Foul territory grass between the field and the stands, chalk lines on the field edges
	for _, side in { -1, 1 } do
		Props.strip(
			ctx.model,
			ctx.origin,
			side * (ctx.half + STANDS_FRONT) / 2,
			-0.48,
			-45,
			ctx.wallZ,
			STANDS_FRONT - ctx.half,
			1,
			{
				Name = "FoulTerritory",
				Material = Enum.Material.Grass,
				Color = theme.Grass2,
			}
		)
		Props.strip(ctx.model, ctx.origin, side * (ctx.half - 0.3), 0.03, -45, ctx.wallZ, 0.5, 0.06, {
			Name = "ChalkLine",
			Color = rgb(250, 250, 250),
			CanCollide = false,
		})
	end

	-- Warning track in front of the outfield wall, padded wall with a yellow top line, foul poles
	Props.strip(ctx.model, ctx.origin, 0, 0.03, ctx.wallZ - 16, ctx.wallZ - 1.5, ctx.half * 2, 0.06, {
		Name = "WarningTrack",
		Material = Enum.Material.Ground,
		Color = theme.Dirt,
		CanCollide = false,
	})
	ctx.endWall.Material = Enum.Material.Fabric
	Props.part({
		Size = Vector3.new(ctx.half * 2, 0.6, 3.2),
		CFrame = ctx.endWall.CFrame * CFrame.new(0, ctx.endWall.Size.Y / 2 + 0.3, 0),
		Color = rgb(255, 210, 40),
		Parent = ctx.model,
	})
	for _, side in { -1, 1 } do
		Props.post(ctx.model, at(ctx, side * (ctx.half - 1), 0, ctx.wallZ - 2), 70, 1, { Color = rgb(255, 215, 40) })
	end

	-- Grandstands: both sides along the whole field, and behind home plate
	for _, side in { -1, 1 } do
		sideStands(ctx, side, seatColor)
		crowd(ctx, side, -30, 160)
		dugout(ctx, side, -36, -14)
		for _, z in Props.steps(0, math.min(ctx.wallZ, 1600), 320, 1600, 320) do
			lightTower(ctx, at(ctx, side * (STANDS_FRONT + TIERS * TIER_DEPTH + 1), 32, z), at(ctx, 0, 0, z + 120))
		end
	end
	backStands(ctx, seatColor)
	jumbotron(ctx, at(ctx, STANDS_FRONT + TIERS * TIER_DEPTH + 6, 50, 280))
end

return Themes
