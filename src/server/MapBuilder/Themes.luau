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
local Ground = require(script.Parent.Ground)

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

local function at(ctx: Context, x: number, y: number, z: number): Vector3
	return ctx.origin + Vector3.new(x, y, z)
end

-- Frame standing at (x, z) facing `lookAt` (both relative to the origin).
local function facing(ctx: Context, x: number, z: number, lookX: number, lookZ: number): CFrame
	return CFrame.lookAt(at(ctx, x, 0, z), at(ctx, lookX, 0, lookZ))
end

----------------------------------------------------------------------
-- Shared pieces
----------------------------------------------------------------------

-- Ground around the field (both sides and behind the plate area): real terrain, top at y = 0.
-- (`color` is only used by the old part-based version; terrain colours are set in Ground.Setup.)
local function outerGround(ctx: Context, material: Enum.Material, _color: Color3?)
	local o = ctx.origin
	for _, side in { -1, 1 } do
		-- (+5 so neighbouring worlds' ground meets in the middle: worlds are 900 apart)
		local xNear, xFar = o.X + side * ctx.half, o.X + side * (ctx.half + OUTER_WIDTH + 5)
		Ground.Flat(math.min(xNear, xFar), math.max(xNear, xFar), o.Z - 220, o.Z + ctx.mapLength + 240, material)
	end
	Ground.Flat(o.X - ctx.half, o.X + ctx.half, o.Z - 220, o.Z - 45, material)
	-- and past the end of the map
	Ground.Flat(o.X - ctx.half, o.X + ctx.half, o.Z + ctx.mapLength, o.Z + ctx.mapLength + 240, material)
end

-- Rolling hills with forests on the horizon: both sides, behind the lobby and past the end of the map.
-- `keepOut(x, z)` (relative) can veto spots (e.g. a lake). Trees use `treeFn(base, scale)`.
local function horizon(
	ctx: Context,
	material: Enum.Material,
	treeFn: ((Vector3, number) -> ())?,
	keepOut: ((number, number) -> boolean)?
)
	local rng = ctx.rng
	local spots = {}
	for _, side in { -1, 1 } do
		for z = -200, ctx.mapLength + 200, 95 do
			table.insert(spots, { side * rng:NextNumber(ctx.half + 300, ctx.half + 360), z + rng:NextNumber(-30, 30) })
		end
	end
	for x = -ctx.half - 250, ctx.half + 250, 110 do
		table.insert(spots, { x + rng:NextNumber(-25, 25), -205 + rng:NextNumber(-15, 15) })
		table.insert(spots, { x + rng:NextNumber(-25, 25), ctx.mapLength + 200 + rng:NextNumber(-15, 15) })
	end
	for _, spot in spots do
		local x, z = spot[1], spot[2]
		if not (keepOut and keepOut(x, z)) then
			local radius = rng:NextNumber(70, 115)
			local height = rng:NextNumber(22, 50)
			local surface = Ground.Hill(at(ctx, x, 0, z), radius, height, material)
			if treeFn then
				for _ = 1, rng:NextInteger(4, 7) do
					local a = rng:NextNumber(0, math.pi * 2)
					local d = rng:NextNumber(0, radius * 0.65)
					local tx, tz = x + math.cos(a) * d, z + math.sin(a) * d
					treeFn(at(ctx, tx, surface(d) - 0.5, tz), rng:NextNumber(1.1, 1.6))
				end
			end
		end
	end
end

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

-- Natural but lively house colours (painted siding) and roofs
local HOUSE_COLORS = {
	rgb(128, 176, 224), -- sky blue
	rgb(246, 212, 116), -- butter yellow
	rgb(158, 198, 146), -- sage green
	rgb(226, 122, 98), -- coral red
	rgb(244, 242, 234), -- white
	rgb(108, 150, 190), -- denim blue
	rgb(236, 176, 110), -- apricot
}
local ROOF_COLORS = { rgb(62, 66, 76), rgb(96, 66, 50), rgb(136, 58, 48), rgb(52, 80, 108) }

-- Something in a neighbour's yard (between the fence and their house).
local function yardDetail(ctx: Context, side: number, z: number, i: number)
	local rng = ctx.rng
	local kind = (i + (if side == 1 then 1 else 0)) % 5
	local x = side * rng:NextNumber(100, 132)
	if kind == 0 then
		Props.trampoline(ctx.model, at(ctx, x, 0, z + rng:NextNumber(-14, 14)))
	elseif kind == 1 then
		Props.pool(ctx.model, facing(ctx, side * 118, z, 0, z) * CFrame.Angles(0, math.rad(90), 0), 28, 12)
	elseif kind == 2 then
		Props.picnicTable(ctx.model, facing(ctx, x, z + 10, 0, z + 10), rgb(150, 100, 60))
		Props.flowerBed(ctx.model, CFrame.new(at(ctx, side * 140, 0, z - 16)), 10, rng)
	elseif kind == 3 then
		Props.hedge(ctx.model, facing(ctx, side * 138, z, side * 200, z), 30)
		Props.flowerBed(ctx.model, CFrame.new(at(ctx, x, 0, z + 12)), 8, rng)
	else
		Props.picnicTable(ctx.model, facing(ctx, x, z - 8, 0, z - 8), rgb(200, 70, 55))
	end
end

-- A residential street behind a row of houses: asphalt, centre line, sidewalks, lamps, parked cars.
local function street(ctx: Context, side: number)
	local rng = ctx.rng
	local z0, z1 = -200, math.min(ctx.mapLength, 1000) + 100
	Props.strip(ctx.model, ctx.origin, side * 202, 0.05, z0, z1, 20, 0.1, {
		Name = "Street",
		Material = Enum.Material.Asphalt,
		Color = rgb(66, 66, 70),
	})
	for _, sx in { 189.5, 214.5 } do
		Props.strip(ctx.model, ctx.origin, side * sx, 0.2, z0, z1, 5, 0.4, {
			Name = "Sidewalk",
			Material = Enum.Material.Concrete,
			Color = rgb(205, 203, 196),
		})
	end
	for z = z0 + 6, z1 - 6, 24 do
		Props.part({
			Name = "LaneDash",
			Size = Vector3.new(0.5, 0.05, 10),
			CFrame = CFrame.new(at(ctx, side * 202, 0.12, z)),
			Color = rgb(250, 205, 50),
			Parent = ctx.model,
		})
	end
	local carColors =
		{ rgb(200, 40, 40), rgb(40, 90, 190), rgb(240, 240, 240), rgb(30, 30, 34), rgb(60, 150, 90), rgb(240, 170, 40) }
	for i, z in Props.steps(-150, z1 - 40, 80, 2000, 80) do
		Props.streetLight(ctx.model, at(ctx, side * 188, 0, z), at(ctx, side * 202, 0, z))
		if rng:NextNumber() < 0.45 then
			local lane = side * (if i % 2 == 0 then 196 else 208)
			Props.car(
				ctx.model,
				facing(ctx, lane, z + 30, lane, z + 40),
				carColors[rng:NextInteger(1, #carColors)],
				false
			)
		end
	end
end

function Themes.Backyard(ctx: Context)
	local rng = ctx.rng
	local half = ctx.half

	-- Lawn everywhere (also on the plate area), mowed in stripes; real grass terrain around it
	ctx.battingArea.Material = Enum.Material.Grass
	ctx.battingArea.Color = ctx.world.Theme.Grass2
	outerGround(ctx, Enum.Material.Grass)
	mowStripes(ctx, 10, -45, ctx.wallZ, 0.1)

	-- Family house behind the plate area, with a wooden deck and flower beds
	local houseCf = facing(ctx, 0, -74, 0, 0)
	Props.house(ctx.model, houseCf, 70, 28, rgb(244, 226, 168), rgb(62, 70, 86), rng, 2)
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

	-- Wooden privacy fences on both sides (10 studs: too tall to jump, so nobody leaves the yard),
	-- and fences from the house's corners to the side fences close the yard at the back
	for _, side in { -1, 1 } do
		Props.woodFence(ctx.model, ctx.origin, side * half, -90, ctx.mapLength, 10, rgb(170, 125, 85))
		Props.woodFenceX(ctx.model, ctx.origin, -59.5, side * 35, side * half, 10, rgb(170, 125, 85))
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
		-- neighbours' houses facing the field, each with something in its yard
		for i, z in Props.steps(-40, math.min(ctx.mapLength, 800), 95, 800, 95) do
			local x = side * 160
			Props.house(
				ctx.model,
				facing(ctx, x, z, 0, z),
				rng:NextNumber(28, 36),
				22,
				HOUSE_COLORS[(i + (if side == 1 then 2 else 0)) % #HOUSE_COLORS + 1],
				ROOF_COLORS[rng:NextInteger(1, #ROOF_COLORS)],
				rng,
				rng:NextInteger(1, 2)
			)
			yardDetail(ctx, side, z, i)
		end
		-- the street behind the houses, and a second row of houses across it
		street(ctx, side)
		for i, z in Props.steps(-40, math.min(ctx.mapLength, 900), 80, 900, 80) do
			Props.house(
				ctx.model,
				facing(ctx, side * 248, z + 20, side * 200, z + 20),
				rng:NextNumber(26, 34),
				20,
				HOUSE_COLORS[(i + 3) % #HOUSE_COLORS + 1],
				ROOF_COLORS[rng:NextInteger(1, #ROOF_COLORS)],
				rng,
				rng:NextInteger(1, 2),
				true -- far from the field: simpler build
			)
		end
	end

	-- Near the far end: a treehouse on the right, vegetable gardens on the left
	local treeBase = at(ctx, 118, 0, ctx.wallZ - 120)
	Props.tree(ctx.model, treeBase, 1.9, rng)
	Props.part({
		Name = "TreehouseFloor",
		Size = Vector3.new(14, 0.8, 14),
		CFrame = CFrame.new(treeBase + Vector3.new(0, 11, 0)),
		Material = Enum.Material.WoodPlanks,
		Color = rgb(160, 115, 75),
		Parent = ctx.model,
	})
	Props.house(
		ctx.model,
		CFrame.lookAt(treeBase + Vector3.new(0, 11.4, 0), treeBase + Vector3.new(-10, 11.4, 0)),
		10,
		9,
		rgb(200, 80, 60),
		rgb(70, 90, 60),
		rng,
		1,
		true
	)
	for _, dz in { -5, 5 } do -- ladder rails
		Props.post(
			ctx.model,
			treeBase + Vector3.new(-7.5, 0, dz * 0.3),
			11,
			0.3,
			{ Material = Enum.Material.Wood, Color = rgb(140, 100, 65) }
		)
	end
	for row = 0, 4 do
		local z = ctx.wallZ - 220 + row * 9
		Props.strip(ctx.model, ctx.origin, -118, 0.2, z - 2.5, z + 2.5, 34, 0.4, {
			Name = "GardenBed",
			Material = Enum.Material.Ground,
			Color = rgb(100, 70, 45),
		})
		for k = 0, 6 do
			Props.ball(ctx.model, at(ctx, -133 + k * 5, 1.2, z), 2.2, {
				Name = "Veggie",
				Material = Enum.Material.Grass,
				Color = if row % 2 == 0 then rgb(70, 150, 60) else rgb(110, 170, 50),
			})
		end
	end

	-- Green hills with woods all around, and a pond among them on the left
	Ground.Lake(at(ctx, -318, 0, 520), 70, 150, 6)
	horizon(ctx, Enum.Material.Grass, function(base, scale)
		Props.forestTree(ctx.model, base, scale, rng, true)
	end, function(x, z)
		return x < 0 and math.abs(z - 520) < 170
	end)
	for _ = 1, 10 do -- trees around the pond
		local a = rng:NextNumber(0, math.pi * 2)
		Props.forestTree(
			ctx.model,
			at(ctx, -318 + math.cos(a) * 52, 0, 520 + math.sin(a) * 95),
			rng:NextNumber(1, 1.3),
			rng
		)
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

	outerGround(ctx, Enum.Material.Ground)
	mowStripes(ctx, 15, 20, ctx.wallZ, 0.05)
	-- patches of grass and sand on the dirt around the lot
	for _ = 1, 26 do
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local x = ctx.origin.X + side * rng:NextNumber(half + 40, half + 300)
		local z = ctx.origin.Z + rng:NextNumber(-150, math.min(ctx.mapLength, 1200))
		local w, l = rng:NextNumber(20, 60), rng:NextNumber(20, 70)
		Ground.Flat(
			x - w / 2,
			x + w / 2,
			z - l / 2,
			z + l / 2,
			if rng:NextNumber() < 0.6 then Enum.Material.Grass else Enum.Material.Sand
		)
	end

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
		Props.chainLink(ctx.model, ctx.origin, side * half, -44, ctx.mapLength, 11) -- too tall to jump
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

	-- Shipping containers stacked past the parking lot, a school bus, a painted mural wall
	local containerColors =
		{ rgb(196, 62, 50), rgb(46, 104, 172), rgb(60, 142, 84), rgb(232, 132, 40), rgb(240, 196, 40) }
	for i = 0, 5 do
		local z = 70 + i * 24
		Props.container(ctx.model, facing(ctx, -150, z, -150, z + 100), containerColors[i % #containerColors + 1])
		if i % 2 == 0 then
			Props.container(
				ctx.model,
				facing(ctx, -150, z, -150, z + 100) * CFrame.new(0, 8.6, 0),
				containerColors[(i + 2) % #containerColors + 1]
			)
		end
		Props.container(
			ctx.model,
			facing(ctx, -162, z + 6, -162, z + 106),
			containerColors[(i + 3) % #containerColors + 1]
		)
	end
	Props.schoolBus(ctx.model, facing(ctx, -120, 62, -120, 162))
	-- (facing the field: the wall's local X already runs along the field)
	Props.muralWall(ctx.model, facing(ctx, 160, 170, 0, 170), 150, rng)

	-- Red-rock mesas and sandy hills on the horizon
	horizon(ctx, Enum.Material.Sandstone, nil, nil)
	for _, side in { -1, 1 } do
		for z = 80, math.min(ctx.mapLength, 2400), 260 do
			Ground.Mesa(
				at(ctx, side * rng:NextNumber(half + 320, half + 380), 0, z + rng:NextNumber(-40, 40)),
				rng:NextNumber(60, 110),
				rng:NextNumber(70, 130),
				rng:NextNumber(30, 65),
				if rng:NextNumber() < 0.7 then Enum.Material.Sandstone else Enum.Material.Rock
			)
		end
	end

	-- Down the long field: roadside billboards and bits of neighbourhood (shacks, old cars, tires)
	local billboards = {
		{ "FRESH LEMONADE 25c", rgb(250, 210, 60), rgb(200, 60, 40) },
		{ "JOE'S AUTO REPAIR", rgb(40, 110, 200), rgb(255, 255, 255) },
		{ "SUNNY DAY ICE CREAM", rgb(240, 120, 150), rgb(255, 255, 255) },
		{ "CORNER STORE - OPEN 24/7", rgb(50, 160, 90), rgb(255, 255, 255) },
		{ "LITTLE LEAGUE TRYOUTS SAT", rgb(250, 250, 245), rgb(200, 40, 40) },
	}
	for i, z in Props.steps(420, ctx.wallZ - 100, 380, 9999, 380) do
		local side = if i % 2 == 0 then -1 else 1
		local spec = billboards[i % #billboards + 1]
		local board = ctx.sign(
			ctx.model,
			facing(ctx, side * 170, z, 0, z) * CFrame.new(0, 26, 0),
			Vector3.new(48, 16, 1),
			spec[2],
			spec[1],
			spec[3]
		)
		board.Material = Enum.Material.SmoothPlastic
		for _, dx in { -16, 16 } do
			Props.post(ctx.model, (board.CFrame * CFrame.new(dx, -8, 1)).Position - Vector3.new(0, 18, 0), 18, 1, {
				Material = Enum.Material.Wood,
				Color = rgb(120, 90, 60),
			})
		end
	end
	local shackColors = { rgb(150, 80, 60), rgb(90, 120, 150), rgb(200, 170, 110), rgb(110, 140, 90) }
	for i, z in Props.steps(250, ctx.wallZ - 60, 230, 9999, 230) do
		local side = if i % 2 == 0 then 1 else -1
		local x = side * rng:NextNumber(100, 130)
		local kind = i % 3
		if kind == 0 then
			Props.house(
				ctx.model,
				facing(ctx, x, z, 0, z),
				12,
				10,
				shackColors[rng:NextInteger(1, #shackColors)],
				rgb(90, 85, 80),
				rng,
				1,
				true
			)
		elseif kind == 1 then
			Props.car(ctx.model, facing(ctx, x, z, x + 10, z + 30), rgb(150, 110, 80), true)
		else
			Props.tires(ctx.model, at(ctx, x, 0, z), rng:NextInteger(3, 5))
		end
	end

	-- Junk: tire piles and barrels along the fences, trees further out (some green, some dry)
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
					rng:NextNumber() < 0.4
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
	for i, z in Props.steps(-20, ctx.wallZ - 30, 40, 500, 150) do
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
	-- a soft glow around the lamp panel (the field itself is lit by the floodlights in Themes.Stadium)
	local glowHolder = Props.part({
		Name = "LampGlow",
		Size = Vector3.new(1, 1, 1),
		CFrame = frame * CFrame.new(0, 0, -3),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = ctx.model,
	})
	local glow = Instance.new("PointLight")
	glow.Range = 24
	glow.Brightness = 2
	glow.Color = rgb(255, 244, 220)
	glow.Shadows = false
	glow.Parent = glowHolder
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

-- Far down the stands individual fans would be thousands of parts: rows of short multicolour blocks
-- read as a packed crowd from the field.
local function crowdBlocks(ctx: Context, side: number, zStart: number, zEnd: number)
	local rng = ctx.rng
	for i = 0, 9 do
		local x = side * (STANDS_FRONT + i * TIER_DEPTH + 2.3)
		local y = (i + 1) * TIER_RISE
		local z = zStart
		while z < zEnd do
			-- further away the blocks get longer (same look from the field, far fewer parts)
			local len = rng:NextNumber(16, 28) * (if z > 1500 then 2.2 else 1)
			if rng:NextNumber() < 0.8 then
				Props.part({
					Name = "CrowdBlock",
					Size = Vector3.new(1.1, 2.2, len),
					CFrame = CFrame.new(at(ctx, x, y + 1.1, z + len / 2)),
					Color = SHIRTS[rng:NextInteger(1, #SHIRTS)],
					CastShadow = false,
					Parent = ctx.model,
				})
			end
			z += len + rng:NextNumber(0, 2)
		end
	end
end

-- A city behind the stadium: high-rises in varied colours on both sides and at the far end.
local function skyline(ctx: Context)
	local rng = ctx.rng
	local colors = {
		rgb(236, 232, 222),
		rgb(214, 170, 120),
		rgb(120, 150, 190),
		rgb(196, 96, 80),
		rgb(90, 170, 170),
		rgb(240, 210, 140),
	}
	local glasses = { rgb(90, 150, 200), rgb(70, 120, 160), rgb(110, 190, 210), rgb(60, 90, 120) }
	local function building(x: number, z: number)
		Props.tower(
			ctx.model,
			at(ctx, x, 0, z),
			rng:NextNumber(30, 55),
			rng:NextNumber(30, 55),
			rng:NextNumber(70, 230),
			colors[rng:NextInteger(1, #colors)],
			glasses[rng:NextInteger(1, #glasses)]
		)
	end
	for _, side in { -1, 1 } do
		for z = -150, math.min(ctx.mapLength, 2200), 95 do
			building(side * rng:NextNumber(ctx.half + 290, ctx.half + 350), z + rng:NextNumber(-15, 15))
		end
	end
	for x = -ctx.half - 200, ctx.half + 200, 90 do
		building(x + rng:NextNumber(-10, 10), ctx.mapLength + rng:NextNumber(140, 200))
		building(x + rng:NextNumber(-10, 10), -230 + rng:NextNumber(-20, 0))
	end
end

function Themes.Stadium(ctx: Context)
	local theme = ctx.world.Theme
	local seatColor = rgb(34, 96, 206) -- bright blue seats
	local rng = ctx.rng

	outerGround(ctx, Enum.Material.Asphalt) -- parking all around the stadium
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
		crowdBlocks(ctx, side, 160, math.min(ctx.wallZ, 3000))
		dugout(ctx, side, -36, -14)
		for _, z in Props.steps(0, math.min(ctx.wallZ, 1600), 320, 1600, 320) do
			lightTower(ctx, at(ctx, side * (STANDS_FRONT + TIERS * TIER_DEPTH + 1), 32, z), at(ctx, 0, 0, z + 120))
		end
	end
	backStands(ctx, seatColor)
	jumbotron(ctx, at(ctx, STANDS_FRONT + TIERS * TIER_DEPTH + 6, 50, 280))

	-- Barriers: safety netting on the padded walls in front of the side stands, a padded backstop wall
	-- with a tall net behind home plate, and padded walls closing the corners at the outfield wall.
	-- (Nets don't stop the camera: CanQuery off.)
	local net = {
		Name = "Netting",
		Material = Enum.Material.DiamondPlate,
		Color = rgb(40, 44, 52),
		Transparency = 0.7,
		CastShadow = false,
		CanQuery = false,
	}
	for _, side in { -1, 1 } do
		Props.strip(ctx.model, ctx.origin, side * (STANDS_FRONT - 0.5), 5 + 4, -49, ctx.wallZ, 0.2, 8, net)
		Props.rail(ctx.model, ctx.origin, side * (STANDS_FRONT - 0.5), 13, -49, ctx.wallZ, 0.25, {
			Material = Enum.Material.Metal,
			Color = rgb(60, 64, 72),
		})
		-- outfield corners: from the home-run wall to the stands
		Props.part({
			Name = "CornerWall",
			Size = Vector3.new(STANDS_FRONT - ctx.half, 12, 3),
			CFrame = CFrame.new(at(ctx, side * (ctx.half + STANDS_FRONT) / 2, 6, ctx.wallZ)),
			Material = Enum.Material.Fabric,
			Color = theme.Wall,
			Parent = ctx.model,
		})
	end
	for _, side in { -1, 1 } do
		-- the stands' padded front wall starts at z = -45: close the corner up to the backstop
		Props.part({
			Name = "CornerPad",
			Size = Vector3.new(1, 5, 4.6),
			CFrame = CFrame.new(at(ctx, side * (STANDS_FRONT - 0.5), 2.5, -47.3)),
			Material = Enum.Material.Fabric,
			Color = theme.Wall,
			Parent = ctx.model,
		})
	end
	Props.part({
		Name = "BackstopWall",
		Size = Vector3.new(STANDS_FRONT * 2, 5, 1),
		CFrame = CFrame.new(at(ctx, 0, 2.5, -49.5)),
		Material = Enum.Material.Fabric,
		Color = theme.Wall,
		Parent = ctx.model,
	})
	local backNet = table.clone(net)
	backNet.Size = Vector3.new(STANDS_FRONT * 2, 16, 0.2)
	backNet.CFrame = CFrame.new(at(ctx, 0, 5 + 8, -49.5))
	backNet.Parent = ctx.model
	Props.part(backNet)

	-- Floodlights: real lights (Future lighting) shining down on the plates and the near field from above
	-- both sides - visible in the Stadium's dusk look (client WorldLook). No shadows, to keep it fast.
	for _, side in { -1, 1 } do
		for _, z in { -30, 15, 60, 110, 160 } do
			local holder = Props.part({
				Name = "Floodlight",
				Size = Vector3.new(1, 1, 1),
				CFrame = CFrame.lookAt(at(ctx, side * (ctx.half - 5), 46, z), at(ctx, side * 10, 0, z + 10)),
				Transparency = 1,
				CanCollide = false,
				CanQuery = false,
				Parent = ctx.model,
			})
			local light = Instance.new("SpotLight")
			light.Face = Enum.NormalId.Front
			light.Angle = 90
			light.Range = 60
			light.Brightness = 2.2
			light.Color = rgb(255, 246, 228)
			light.Shadows = false
			light.Parent = holder
		end
	end

	-- Sponsor panels on the outfield wall
	local panelColors = { rgb(230, 50, 50), rgb(40, 110, 220), rgb(250, 200, 40), rgb(40, 170, 90), rgb(250, 250, 250) }
	for i = -2, 2 do
		local board = ctx.sign(
			ctx.model,
			CFrame.new(at(ctx, i * 28, 8, ctx.wallZ - 1.7)),
			Vector3.new(24, 7, 0.3),
			panelColors[(i + 2) % #panelColors + 1],
			SPONSORS[(i + 5) % #SPONSORS + 1],
			if i == 2 then rgb(200, 30, 40) else rgb(255, 255, 255)
		)
		board.Material = Enum.Material.SmoothPlastic
	end

	-- Flags along the top of both grandstands
	local back = STANDS_FRONT + TIERS * TIER_DEPTH
	local flagColors = { rgb(230, 50, 50), rgb(250, 200, 40), rgb(40, 120, 230), rgb(250, 250, 250), rgb(40, 170, 90) }
	for _, side in { -1, 1 } do
		for i, z in Props.steps(-30, math.min(ctx.wallZ, 1500), 45, 1500, 45) do
			Props.flag(ctx.model, at(ctx, side * (back + 1), 32, z), 9, flagColors[i % #flagColors + 1])
		end
	end

	-- Outside: parking with cars, grass strips with trees, then a colourful city skyline
	local carColors = {
		rgb(200, 40, 40),
		rgb(40, 90, 190),
		rgb(240, 240, 240),
		rgb(30, 30, 34),
		rgb(150, 150, 158),
		rgb(240, 170, 40),
	}
	for _, side in { -1, 1 } do
		for _, z in Props.steps(-20, 500, 16, 500, 16) do
			if rng:NextNumber() < 0.45 then
				local x = side * (back + rng:NextInteger(2, 5) * 14)
				Props.car(
					ctx.model,
					facing(ctx, x, z, x - side * 10, z),
					carColors[rng:NextInteger(1, #carColors)],
					false
				)
			end
		end
		Ground.Flat(
			ctx.origin.X + side * (back + 96) - 6,
			ctx.origin.X + side * (back + 96) + 6,
			ctx.origin.Z - 200,
			ctx.origin.Z + ctx.mapLength + 200,
			Enum.Material.Grass
		)
		for z = -180, ctx.mapLength + 150, 48 do
			Props.forestTree(
				ctx.model,
				at(ctx, side * (back + 96), 0, z + rng:NextNumber(-6, 6)),
				rng:NextNumber(0.9, 1.15),
				rng
			)
		end
	end
	skyline(ctx)
end

----------------------------------------------------------------------
-- Beach
----------------------------------------------------------------------

function Themes.Beach(ctx: Context)
	local rng = ctx.rng
	local half = ctx.half
	local theme = ctx.world.Theme
	local bamboo = rgb(196, 168, 104)

	-- Sand everywhere; the sea along the left side
	ctx.battingArea.Material = Enum.Material.Sand
	outerGround(ctx, Enum.Material.Sand)
	mowStripes(ctx, 15, 20, ctx.wallZ, 0.05)
	local o = ctx.origin
	local shore = -175 -- where the water starts (relative x)
	Ground.Sea(o.X - half - OUTER_WIDTH - 5, o.X + shore, o.Z - 220, o.Z + ctx.mapLength + 240, 10)

	-- Barriers: tall bamboo fences on both sides and behind the plates
	for _, side in { -1, 1 } do
		Props.woodFence(ctx.model, ctx.origin, side * half, -45.5, ctx.mapLength, 10, bamboo)
	end
	Props.woodFenceX(ctx.model, ctx.origin, -45.5, -half, half, 10, bamboo)
	for _, x in Props.steps(-half + 6, half - 6, 12, 999, 12) do
		Props.tikiTorch(ctx.model, at(ctx, x, 0, -43))
	end

	-- Boardwalk with beach shops behind the fence, and the world sign
	Props.strip(ctx.model, ctx.origin, 0, 0.3, -62, -48, (half + 60) * 2, 0.6, {
		Name = "Boardwalk",
		Material = Enum.Material.WoodPlanks,
		Color = rgb(170, 130, 90),
	})
	local shops = {
		{ "SURF SHOP", rgb(40, 150, 200) },
		{ "ICE CREAM", rgb(250, 150, 170) },
		{ "SHAVE ICE", rgb(120, 200, 120) },
		{ "TACOS", rgb(250, 190, 60) },
		{ "SUNSCREEN", rgb(240, 120, 60) },
	}
	for i, spec in shops do
		local x = -96 + (i - 1) * 48
		local shopCf = facing(ctx, x, -74, x, 0)
		Props.house(ctx.model, shopCf, 18, 14, spec[2], rgb(240, 240, 236), rng, 1, true)
		local board = ctx.sign(
			ctx.model,
			shopCf * CFrame.new(0, 11.5, -7.3) * CFrame.Angles(0, math.pi, 0),
			Vector3.new(14, 3, 0.4),
			rgb(250, 250, 248),
			spec[1],
			spec[2]
		)
		board.Material = Enum.Material.SmoothPlastic
	end
	worldSign(ctx, at(ctx, 0, 24, -88), Vector3.new(40, 7, 0.6), theme.Wall)

	-- The beach between the fences and the sea: palms, umbrellas, towels, lifeguard towers
	local umbrellaColors = {
		{ rgb(230, 60, 60), rgb(250, 250, 250) },
		{ rgb(40, 130, 220), rgb(250, 250, 250) },
		{ rgb(250, 190, 40), rgb(40, 160, 200) },
		{ rgb(60, 170, 90), rgb(250, 230, 120) },
	}
	local towels = { rgb(240, 80, 80), rgb(60, 150, 230), rgb(250, 200, 60), rgb(120, 200, 120), rgb(170, 110, 220) }
	for _, side in { -1, 1 } do
		local far = if side == -1 then -shore - 12 else half + 200
		for _, z in Props.steps(-30, math.min(ctx.mapLength, 2600), 34, 900, 140) do
			if rng:NextNumber() < 0.8 then
				local x = side * rng:NextNumber(half + 12, far)
				local colors = umbrellaColors[rng:NextInteger(1, #umbrellaColors)]
				Props.umbrella(
					ctx.model,
					at(ctx, x, 0, z + rng:NextNumber(-10, 10)),
					colors[1],
					colors[2],
					towels[rng:NextInteger(1, #towels)]
				)
			end
			if rng:NextNumber() < 0.7 then
				Props.palm(
					ctx.model,
					at(ctx, side * rng:NextNumber(half + 8, far), 0, z + rng:NextNumber(-14, 14)),
					rng:NextNumber(0.9, 1.25),
					rng,
					z > 500 -- simpler further out
				)
			end
		end
		for _, z in Props.steps(60, math.min(ctx.mapLength, 3000), 420, 9999, 420) do
			Props.lifeguardTower(ctx.model, facing(ctx, side * (half + 40), z, if side == -1 then shore else 0, z))
		end
	end
	Props.sandcastle(ctx.model, at(ctx, 110, 0, 40))
	Props.sandcastle(ctx.model, at(ctx, -120, 0, 210))
	for i = 0, 5 do -- surfboards stuck in the sand
		local p = at(ctx, 96 + i * 3.2, 3.5, -20)
		Props.part({
			Name = "Surfboard",
			Size = Vector3.new(1.8, 7, 0.35),
			CFrame = CFrame.new(p) * CFrame.Angles(0.08, 0, rng:NextNumber(-0.1, 0.1)),
			Color = umbrellaColors[i % #umbrellaColors + 1][1],
			Parent = ctx.model,
		})
	end

	-- A pier into the sea, and sailboats
	local pierZ = 180
	Props.strip(ctx.model, ctx.origin, shore - 60, 2.2, pierZ - 5, pierZ + 5, 130, 0.6, {
		Name = "Pier",
		Material = Enum.Material.WoodPlanks,
		Color = rgb(150, 115, 80),
	})
	for x = shore + 2, shore - 124, -12 do
		for _, dz in { -4.5, 4.5 } do
			Props.post(
				ctx.model,
				at(ctx, x, -8, pierZ + dz),
				10.5,
				0.9,
				{ Material = Enum.Material.Wood, Color = rgb(110, 85, 60) }
			)
		end
	end
	local sails = { rgb(250, 250, 250), rgb(230, 70, 60), rgb(250, 200, 50), rgb(60, 140, 220) }
	for i = 1, 7 do
		local x = rng:NextNumber(shore - 230, shore - 40)
		local z = rng:NextNumber(250, math.min(ctx.mapLength, 2600))
		Props.sailboat(ctx.model, facing(ctx, x, z, x + rng:NextNumber(-30, 30), z + 40), sails[i % #sails + 1])
	end

	-- Dunes with palms on the right-hand horizon (the sea is on the left)
	horizon(ctx, Enum.Material.Sand, function(base, scale)
		if rng:NextNumber() < 0.55 then
			Props.palm(ctx.model, base, scale * 0.9, rng, true) -- far away: simple palms
		end
	end, function(x, _z)
		return x < 0
	end)

	ctx.endWall.Material = Enum.Material.WoodPlanks
	ctx.mapEnd.Material = Enum.Material.WoodPlanks
end

return Themes
