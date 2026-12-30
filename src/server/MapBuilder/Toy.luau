--[[
	Toy: turns a built world into a bright "toy set" (user-chosen style: same places, but like a
	cartoon play-set - saturated candy colours, smooth plastic, rounded shapes, pastel sky).

	Toy.Apply(model)     every part -> smooth plastic, colours pushed to candy colours:
	                       greys / beiges / browns -> pastel candy colours (the same original colour
	                       always gets the same candy colour, so a house stays one colour)
	                       strong colours -> brighter and richer; whites stay white
	                     The field itself (zones, batting area, markers) already uses the candy
	                     colours from Worlds.Theme and is left alone.
	Toy.Decorate(ctx)    puffy clouds, gumdrop bushes, balloon bunches behind the batting area and a
	                     big rainbow arch behind the end wall
	Toy.Lighting()       bright, soft lighting with a pastel haze
]]

local Props = require(script.Parent.Props)

local Toy = {}

local rgb = Color3.fromRGB

Toy.Candy = {
	rgb(255, 138, 196), -- bubblegum
	rgb(255, 172, 120), -- peach
	rgb(255, 224, 102), -- lemon
	rgb(124, 230, 170), -- mint
	rgb(122, 200, 255), -- sky
	rgb(190, 150, 255), -- lilac
	rgb(255, 112, 120), -- cherry
	rgb(70, 212, 205), -- teal
}
local CANDY = Toy.Candy
local INK = rgb(70, 56, 104)

-- Parts on the field keep the colours they were built with (already candy, from Worlds.Theme).
local KEEP_PREFIXES = { "Zone", "Beyond", "BattingArea", "Marker", "Mound", "Boundary" }

local KEEP_MATERIALS = {
	[Enum.Material.Neon] = true,
	[Enum.Material.Glass] = true,
	[Enum.Material.ForceField] = true,
}

local cache: { [number]: Color3 } = {}

-- The toy version of a colour.
function Toy.Color(c: Color3): Color3
	local key = math.floor(c.R * 255 + 0.5) * 65536 + math.floor(c.G * 255 + 0.5) * 256 + math.floor(c.B * 255 + 0.5)
	local cached = cache[key]
	if cached then
		return cached
	end
	local h, s, v = c:ToHSV()
	local out
	if s < 0.1 and v > 0.88 then
		out = c:Lerp(rgb(255, 252, 246), 0.5) -- whites stay (warm) white
	elseif v < 0.16 then
		out = INK -- near-black -> soft ink
	elseif s < 0.2 then
		-- greys, beiges, dull browns -> a candy colour, lighter if the original was light
		local candy = CANDY[(key * 7919) % #CANDY + 1]
		local ch, cs = candy:ToHSV()
		out = Color3.fromHSV(ch, math.clamp(cs * (0.55 + (1 - v) * 0.5), 0.25, 0.85), math.clamp(0.78 + v * 0.2, 0, 1))
	else
		out = Color3.fromHSV(h, math.min(0.92, s + (1 - s) * 0.25), math.min(1, v + (1 - v) * 0.45 + 0.05))
	end
	cache[key] = out
	return out
end

local function kept(part: BasePart): boolean
	for _, prefix in KEEP_PREFIXES do
		if string.sub(part.Name, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

function Toy.Apply(model: Instance)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 and not kept(d) then
			if not KEEP_MATERIALS[d.Material] then
				d.Material = Enum.Material.SmoothPlastic
				d.Color = Toy.Color(d.Color)
			end
		end
	end
end

-- A puffy cloud: a few white balls.
local function cloud(parent: Instance, center: Vector3, size: number, rng: Random)
	local model = Instance.new("Model")
	model.Name = "Cloud"
	for i = 1, rng:NextInteger(4, 6) do
		local offset = if i == 1
			then Vector3.zero
			else Vector3.new(
				rng:NextNumber(-1, 1) * size * 0.9,
				rng:NextNumber(-0.2, 0.35) * size,
				rng:NextNumber(-0.5, 0.5) * size
			)
		Props.ball(model, center + offset, size * rng:NextNumber(0.7, 1.15), {
			Name = "Puff",
			Color = rgb(255, 255, 255),
			Material = Enum.Material.SmoothPlastic,
			CastShadow = false,
			CanCollide = false,
			CanQuery = false,
		})
	end
	model.Parent = parent
end

-- A bunch of balloons on strings, tied to the ground at `base`.
local function balloons(parent: Instance, base: Vector3, rng: Random)
	local model = Instance.new("Model")
	model.Name = "Balloons"
	for i = 1, 5 do
		local top = base
			+ Vector3.new(
				rng:NextNumber(-3, 3),
				13 + rng:NextNumber(-1.5, 2.5) + (if i == 1 then 2 else 0),
				rng:NextNumber(-3, 3)
			)
		Props.cylinder(model, base, top, 0.12, { Name = "String", Color = rgb(255, 255, 255), CastShadow = false })
		local d = rng:NextNumber(3.2, 4)
		local color = CANDY[rng:NextInteger(1, #CANDY)]
		Props.ball(model, top + Vector3.new(0, d * 0.55, 0), d, { Name = "Balloon", Color = color })
		Props.ball(model, top + Vector3.new(0, 0.05, 0), 0.5, { Name = "Knot", Color = color })
	end
	model.Parent = parent
end

-- A big rainbow arch standing across the end of the world (a backdrop seen down the field).
local RAINBOW = {
	rgb(255, 106, 120),
	rgb(255, 160, 90),
	rgb(255, 222, 96),
	rgb(120, 222, 120),
	rgb(100, 190, 255),
	rgb(170, 130, 255),
}
local function rainbow(parent: Instance, center: Vector3, radius: number)
	local model = Instance.new("Model")
	model.Name = "Rainbow"
	local band = 7
	local steps = 22
	for b, color in RAINBOW do
		local r = radius - (b - 1) * band
		local last
		for i = 0, steps do
			local a = math.pi * i / steps
			local p = center + Vector3.new(math.cos(a) * r, math.sin(a) * r, 0)
			if last then
				Props.cylinder(model, last, p, band + 0.4, {
					Name = "Band",
					Color = color,
					CastShadow = false,
					CanCollide = false,
				})
			end
			last = p
		end
	end
	-- puffy clouds at its feet
	for _, side in { -1, 1 } do
		for k = 0, 2 do
			Props.ball(
				model,
				center + Vector3.new(side * (radius - band * 2.5) + k * 9 * side, 4 + k * 2, 0),
				22 - k * 4,
				{
					Name = "Puff",
					Color = rgb(255, 255, 255),
					CastShadow = false,
					CanCollide = false,
				}
			)
		end
	end
	model.Parent = parent
end

export type DecorateContext = {
	model: Model,
	origin: Vector3,
	half: number, -- half the field width
	wallZ: number,
	mapLength: number,
	rng: Random,
}

function Toy.Decorate(ctx: DecorateContext)
	local folder = Instance.new("Folder")
	folder.Name = "ToyDecor"
	folder.Parent = ctx.model
	local rng = ctx.rng
	-- clouds: high on both sides and ahead, away from the ball's flight over the field
	for _ = 1, 14 do
		local side = if rng:NextNumber(0, 1) < 0.5 then -1 else 1
		local x = side * rng:NextNumber(ctx.half + 60, ctx.half + 330)
		local z = rng:NextNumber(40, math.min(ctx.mapLength, 1400))
		cloud(folder, ctx.origin + Vector3.new(x, rng:NextNumber(90, 160), z), rng:NextNumber(14, 24), rng)
	end
	-- gumdrop bushes just outside the field on both sides
	for _ = 1, 36 do
		local side = if rng:NextNumber(0, 1) < 0.5 then -1 else 1
		local x = side * rng:NextNumber(ctx.half + 5, ctx.half + 26)
		local z = rng:NextNumber(-30, math.min(ctx.mapLength, 900))
		local d = rng:NextNumber(3, 6)
		Props.ball(folder, ctx.origin + Vector3.new(x, d * 0.18, z), d, {
			Name = "Gumdrop",
			Color = CANDY[rng:NextInteger(1, #CANDY)],
			Material = Enum.Material.SmoothPlastic,
			CastShadow = true,
		})
	end
	-- balloon bunches at the back corners of the batting area (outside the play area)
	for _, side in { -1, 1 } do
		balloons(folder, ctx.origin + Vector3.new(side * (ctx.half + 5), 0, -38), rng)
	end
	-- the rainbow: behind the end wall, wider than the field
	rainbow(folder, ctx.origin + Vector3.new(0, 0, ctx.wallZ + 90), ctx.half + 60)
end

function Toy.Lighting()
	local lighting = game:GetService("Lighting")
	lighting.ClockTime = 13.5
	lighting.Brightness = 3
	lighting.OutdoorAmbient = rgb(168, 160, 182)
	lighting.ShadowSoftness = 0.45
	local function ensure(className: string, props)
		local existing = lighting:FindFirstChildOfClass(className)
		local effect = existing or Instance.new(className)
		for k, v in props do
			(effect :: any)[k] = v
		end
		effect.Parent = lighting
	end
	ensure("Atmosphere", {
		Density = 0.2,
		Offset = 0.15,
		Color = rgb(255, 214, 232), -- pastel pink horizon
		Decay = rgb(150, 178, 235),
		Glare = 0.2,
		Haze = 0.9,
	})
	ensure("BloomEffect", { Intensity = 0.3, Size = 24, Threshold = 1.5 })
	ensure("ColorCorrectionEffect", { Brightness = 0.03, Contrast = 0.04, Saturation = 0.22 })
end

return Toy
