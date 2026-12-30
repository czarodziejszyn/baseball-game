--[[
	Props
	Building blocks for the maps, made from plain parts (no uploaded meshes/textures needed):
	basic shapes, long strips, trees, bushes, houses, cars, fences, bleachers, poles...

	Conventions:
	  - Ground top is at Y = 0 (world origins are at Y = 0).
	  - `cf` arguments are "standing on the ground" frames: position on the ground, LookVector = the front.
	  - Everything is anchored and has no shadows on tiny details (cheaper).
]]

local Props = {}

-- Parts can be at most 2048 studs long, so long things are split into pieces.
Props.MAX_PART_LENGTH = 2000

function Props.part(props): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	local parent = props.Parent
	for k, v in props do
		if k ~= "Parent" then
			(p :: any)[k] = v
		end
	end
	p.Parent = parent -- last, after the size/position are set
	return p
end
local part = Props.part

function Props.wedge(props): WedgePart
	local p = Instance.new("WedgePart")
	p.Anchored = true
	p.Material = Enum.Material.SmoothPlastic
	local parent = props.Parent
	for k, v in props do
		if k ~= "Parent" then
			(p :: any)[k] = v
		end
	end
	p.Parent = parent
	return p
end

-- Cylinder from point a to point b.
function Props.cylinder(parent: Instance, a: Vector3, b: Vector3, diameter: number, props): Part
	local length = (b - a).Magnitude
	local p = part(props)
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(length, diameter, diameter)
	-- cylinders run along X: point X from a to b
	local dir = (b - a).Unit
	if math.abs(dir.Y) > 0.999 then
		p.CFrame = CFrame.new((a + b) / 2) * CFrame.Angles(0, 0, math.rad(90)) -- straight up/down
	else
		p.CFrame = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0)
	end
	p.Parent = parent
	return p
end

-- Upright cylinder standing on `base` (a point), `height` tall.
function Props.post(parent: Instance, base: Vector3, height: number, diameter: number, props): Part
	return Props.cylinder(parent, base, base + Vector3.new(0, height, 0), diameter, props)
end

function Props.ball(parent: Instance, position: Vector3, diameter: number, props): Part
	local p = part(props)
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.one * diameter
	p.CFrame = CFrame.new(position)
	p.Parent = parent
	return p
end

-- Flat disc lying on the ground (top at `y`), e.g. dirt circles.
function Props.disc(parent: Instance, center: Vector3, diameter: number, thickness: number, props): Part
	local p = part(props)
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(thickness, diameter, diameter)
	p.CFrame = CFrame.new(center - Vector3.new(0, thickness / 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
	p.Parent = parent
	return p
end

--[[
	A box that runs along Z from zStart to zEnd (split into pieces if it's very long).
	x / y = center of the cross-section, sizeX / sizeY = its size. Coordinates relative to `origin`.
]]
function Props.strip(
	parent: Instance,
	origin: Vector3,
	x: number,
	y: number,
	zStart: number,
	zEnd: number,
	sizeX: number,
	sizeY: number,
	props
)
	local z = zStart
	while z < zEnd - 0.01 do
		local zTo = math.min(z + Props.MAX_PART_LENGTH, zEnd)
		local p = part(props)
		p.Size = Vector3.new(sizeX, sizeY, zTo - z)
		p.CFrame = CFrame.new(origin + Vector3.new(x, y, (z + zTo) / 2))
		p.Parent = parent
		z = zTo
	end
end

-- Same as strip but a cylinder lying along Z (rails, wires).
function Props.rail(
	parent: Instance,
	origin: Vector3,
	x: number,
	y: number,
	zStart: number,
	zEnd: number,
	diameter: number,
	props
)
	local z = zStart
	while z < zEnd - 0.01 do
		local zTo = math.min(z + Props.MAX_PART_LENGTH, zEnd)
		Props.cylinder(parent, origin + Vector3.new(x, y, z), origin + Vector3.new(x, y, zTo), diameter, props)
		z = zTo
	end
end

-- Positions along Z from zStart to zEnd: every `nearStep` studs up to `nearEnd`, then every `farStep`.
-- Keeps details dense where players look (near the plate) and cheap far away.
function Props.steps(zStart: number, zEnd: number, nearStep: number, nearEnd: number, farStep: number): { number }
	local list = {}
	local z = zStart
	while z <= zEnd do
		table.insert(list, z)
		z += if z < nearEnd then nearStep else farStep
	end
	return list
end

----------------------------------------------------------------------
-- Nature
----------------------------------------------------------------------

-- Leafy tree: trunk + a cluster of leaf balls. `dry` = autumn/dusty colors.
-- Toy-world trees: a straight trunk with candy stripes and one big glossy ball of a crown
-- ("lollipop" trees). `dry` (Sandlot) gives warmer orange / yellow crowns.
local LOLLIPOP = {
	Color3.fromRGB(120, 226, 120), -- apple green
	Color3.fromRGB(255, 140, 196), -- bubblegum
	Color3.fromRGB(124, 230, 190), -- mint
	Color3.fromRGB(190, 150, 255), -- lilac
	Color3.fromRGB(255, 200, 90), -- lemon
}
local LOLLIPOP_DRY = {
	Color3.fromRGB(255, 176, 80),
	Color3.fromRGB(255, 214, 90),
	Color3.fromRGB(255, 140, 110),
}

function Props.tree(parent: Instance, base: Vector3, scale: number, rng: Random, dry: boolean?)
	local model = Instance.new("Model")
	model.Name = "Tree"
	local height = rng:NextNumber(9, 12) * scale
	local trunk = rng:NextNumber(1.1, 1.4) * scale
	Props.post(model, base, height, trunk, { Color = Color3.fromRGB(255, 246, 232) })
	-- candy stripes on the trunk
	local palette = if dry then LOLLIPOP_DRY else LOLLIPOP
	local crownColor = palette[rng:NextInteger(1, #palette)]
	for i = 1, 3 do
		local y = height * (0.18 + i * 0.17)
		Props.cylinder(
			model,
			base + Vector3.new(0, y, 0),
			base + Vector3.new(0, y + 0.55 * scale, 0),
			trunk + 0.08,
			{ Color = crownColor }
		)
	end
	local crown = rng:NextNumber(9, 12) * scale
	Props.ball(model, base + Vector3.new(0, height + crown * 0.32, 0), crown, {
		Name = "Crown",
		Color = crownColor,
		CastShadow = true,
	})
	-- shiny spot on the crown
	Props.ball(model, base + Vector3.new(-crown * 0.22, height + crown * 0.6, -crown * 0.22), crown * 0.22, {
		Name = "Shine",
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 0.35,
		CastShadow = false,
	})
	model.Parent = parent
	return model
end

-- Tall tree for variety in rows: a stack of candy balls getting smaller towards the top.
function Props.poplar(parent: Instance, base: Vector3, scale: number, rng: Random)
	local model = Instance.new("Model")
	model.Name = "Poplar"
	local height = rng:NextNumber(14, 18) * scale
	Props.post(model, base, height * 0.4, 1 * scale, { Color = Color3.fromRGB(255, 246, 232) })
	local color = LOLLIPOP[rng:NextInteger(1, #LOLLIPOP)]
	for i = 0, 3 do
		local d = (6.5 - i * 1.2) * scale
		Props.ball(model, base + Vector3.new(0, height * 0.4 + i * 2.7 * scale, 0), d, {
			Color = if i % 2 == 0 then color else color:Lerp(Color3.new(1, 1, 1), 0.35),
		})
	end
	model.Parent = parent
	return model
end

-- Gumdrop bush: a few round candy-coloured drops.
function Props.bush(parent: Instance, base: Vector3, scale: number, rng: Random, color: Color3?)
	for _ = 1, 3 do
		local offset = Vector3.new(rng:NextNumber(-1.2, 1.2), 0, rng:NextNumber(-1.2, 1.2)) * scale
		local d = rng:NextNumber(2.2, 3.4) * scale
		Props.ball(parent, base + offset + Vector3.new(0, d * 0.3, 0), d, {
			Color = color or LOLLIPOP[rng:NextInteger(1, #LOLLIPOP)],
		})
	end
end

-- Flower bed: a soil strip with colorful little flowers.
function Props.flowerBed(parent: Instance, cf: CFrame, length: number, rng: Random)
	part({
		Name = "FlowerBed",
		Size = Vector3.new(length, 0.3, 2),
		CFrame = cf * CFrame.new(0, 0.15, 0),
		Material = Enum.Material.Ground,
		Color = Color3.fromRGB(80, 55, 40),
		Parent = parent,
	})
	local colors = {
		Color3.fromRGB(230, 60, 80),
		Color3.fromRGB(250, 200, 50),
		Color3.fromRGB(240, 240, 250),
		Color3.fromRGB(170, 90, 220),
	}
	for i = 1, math.floor(length / 1.2) do
		local x = -length / 2 + (i - 0.5) * 1.2
		local p = cf * CFrame.new(x, 0, rng:NextNumber(-0.5, 0.5))
		Props.cylinder(parent, p.Position, p.Position + Vector3.new(0, 0.7, 0), 0.1, {
			Color = Color3.fromRGB(60, 130, 50),
			CastShadow = false,
		})
		Props.ball(parent, p.Position + Vector3.new(0, 0.8, 0), 0.45, {
			Color = colors[rng:NextInteger(1, #colors)],
			CastShadow = false,
		})
	end
end

----------------------------------------------------------------------
-- Buildings
----------------------------------------------------------------------

-- Gable roof on top of a box: ridge runs along the cf's X axis.
function Props.gableRoof(parent: Instance, cf: CFrame, width: number, depth: number, height: number, color: Color3)
	for _, side in { -1, 1 } do
		-- WedgePart: tall at local +Z, thin at -Z. Front half faces -Z; the back half is turned around.
		local wcf = cf * CFrame.new(0, height / 2, side * (depth / 4))
		if side == 1 then
			wcf *= CFrame.Angles(0, math.pi, 0)
		end
		Props.wedge({
			Name = "Roof",
			Size = Vector3.new(width, height, depth / 2),
			CFrame = wcf,
			Material = Enum.Material.Slate,
			Color = color,
			Parent = parent,
		})
	end
end

-- Window on a wall: `cf` is on the wall surface, LookVector pointing out of the wall.
function Props.window(parent: Instance, cf: CFrame, w: number, h: number, frameColor: Color3?)
	part({
		Name = "WindowFrame",
		Size = Vector3.new(w + 0.5, h + 0.5, 0.2),
		CFrame = cf * CFrame.new(0, 0, -0.1),
		Color = frameColor or Color3.fromRGB(245, 245, 245),
		Parent = parent,
	})
	part({
		Name = "Glass",
		Size = Vector3.new(w, h, 0.2),
		CFrame = cf * CFrame.new(0, 0, -0.15),
		Material = Enum.Material.Glass,
		Color = Color3.fromRGB(150, 190, 215),
		Reflectance = 0.25,
		Transparency = 0.15,
		Parent = parent,
	})
	-- cross bars
	part({
		Size = Vector3.new(w, 0.15, 0.1),
		CFrame = cf * CFrame.new(0, 0, -0.25),
		Color = frameColor or Color3.fromRGB(245, 245, 245),
		Parent = parent,
	})
	part({
		Size = Vector3.new(0.15, h, 0.1),
		CFrame = cf * CFrame.new(0, 0, -0.25),
		Color = frameColor or Color3.fromRGB(245, 245, 245),
		Parent = parent,
	})
end

--[[
	A simple house: walls, gable roof, windows, a door, a chimney.
	`cf` = ground center, LookVector = the front of the house (where the door is).
]]
function Props.house(
	parent: Instance,
	cf: CFrame,
	width: number,
	depth: number,
	wallColor: Color3,
	roofColor: Color3,
	rng: Random,
	stories: number?
)
	local model = Instance.new("Model")
	model.Name = "House"
	local floors = stories or 1
	local wallH = 9 * floors
	local base = cf -- local -Z (the LookVector) is the front
	part({
		Name = "Walls",
		Size = Vector3.new(width, wallH, depth),
		CFrame = base * CFrame.new(0, wallH / 2, 0),
		Material = Enum.Material.WoodPlanks,
		Color = wallColor,
		Parent = model,
	})
	-- foundation
	part({
		Size = Vector3.new(width + 0.4, 0.8, depth + 0.4),
		CFrame = base * CFrame.new(0, 0.4, 0),
		Material = Enum.Material.Concrete,
		Color = Color3.fromRGB(150, 150, 145),
		Parent = model,
	})
	local roofH = math.min(depth * 0.35, 9)
	Props.gableRoof(model, base * CFrame.new(0, wallH, 0), width + 1.5, depth + 1.5, roofH, roofColor)
	-- chimney
	part({
		Name = "Chimney",
		Size = Vector3.new(2, roofH + 3, 2),
		CFrame = base * CFrame.new(width * 0.3, wallH + (roofH + 3) / 2, depth * 0.15),
		Material = Enum.Material.Brick,
		Color = Color3.fromRGB(150, 75, 60),
		Parent = model,
	})
	-- windows on the front and back, per floor
	for floor = 1, floors do
		local y = (floor - 1) * 9 + 5
		for _, faceSign in { -1, 1 } do
			local count = math.max(2, math.floor(width / 9))
			for i = 1, count do
				local x = -width / 2 + (i - 0.5) * width / count
				if not (floor == 1 and faceSign == -1 and math.abs(x) < 3) then -- leave room for the door
					-- window frames look out of the wall: front = the house's look direction, back = turned around
					local wcf = base * CFrame.new(x, y, faceSign * depth / 2)
					if faceSign == 1 then
						wcf *= CFrame.Angles(0, math.pi, 0)
					end
					Props.window(model, wcf, 3, 3.4)
				end
			end
		end
	end
	-- door + step
	part({
		Name = "Door",
		Size = Vector3.new(3.2, 6.5, 0.3),
		CFrame = base * CFrame.new(0, 3.25 + 0.4, -depth / 2 - 0.1),
		Material = Enum.Material.Wood,
		Color = Color3.fromRGB(120, 60, 45),
		Parent = model,
	})
	Props.ball(model, (base * CFrame.new(1.1, 3.6, -depth / 2 - 0.3)).Position, 0.3, {
		Color = Color3.fromRGB(220, 190, 90),
		Material = Enum.Material.Metal,
	})
	part({
		Size = Vector3.new(5, 0.5, 2),
		CFrame = base * CFrame.new(0, 0.25, -depth / 2 - 1),
		Material = Enum.Material.Concrete,
		Color = Color3.fromRGB(170, 170, 165),
		Parent = model,
	})
	-- a bush or two by the front wall
	Props.bush(model, (base * CFrame.new(-width * 0.3, 0, -depth / 2 - 1.5)).Position, 0.8, rng)
	Props.bush(model, (base * CFrame.new(width * 0.3, 0, -depth / 2 - 1.5)).Position, 0.8, rng)
	model.Parent = parent
	return model
end

----------------------------------------------------------------------
-- Vehicles and street things
----------------------------------------------------------------------

-- A car. `cf` = ground center, LookVector = front of the car.
function Props.car(parent: Instance, cf: CFrame, color: Color3, rusty: boolean?)
	local model = Instance.new("Model")
	model.Name = "Car"
	local paint = {
		Material = if rusty then Enum.Material.CorrodedMetal else Enum.Material.SmoothPlastic,
		Color = color,
		Reflectance = if rusty then 0 else 0.1,
	}
	local body = part(paint)
	body.Size = Vector3.new(5.2, 1.6, 11)
	body.CFrame = cf * CFrame.new(0, 1.6, 0)
	body.Parent = model
	local cabin = part(paint)
	cabin.Size = Vector3.new(4.6, 1.5, 5.5)
	cabin.CFrame = cf * CFrame.new(0, 3.1, 0.6)
	cabin.Parent = model
	-- windows: glass bands around the cabin
	part({
		Size = Vector3.new(4.7, 1, 5.2),
		CFrame = cf * CFrame.new(0, 3.2, 0.6),
		Material = Enum.Material.Glass,
		Color = Color3.fromRGB(40, 50, 60),
		Transparency = 0.2,
		Reflectance = 0.3,
		Parent = model,
	})
	for _, x in { -2.1, 2.1 } do
		for _, z in { -3.6, 3.6 } do
			local c = cf * CFrame.new(x, 0.85, z)
			local wheel = Props.cylinder(
				model,
				(c * CFrame.new(-0.35, 0, 0)).Position,
				(c * CFrame.new(0.35, 0, 0)).Position,
				1.7,
				{ Material = Enum.Material.Rubber, Color = Color3.fromRGB(25, 25, 25) }
			)
			wheel.Name = "Wheel"
			Props.cylinder(
				model,
				(c * CFrame.new(-0.4, 0, 0)).Position,
				(c * CFrame.new(0.4, 0, 0)).Position,
				0.8,
				{ Material = Enum.Material.Metal, Color = Color3.fromRGB(180, 180, 185) }
			)
		end
	end
	for _, x in { -1.8, 1.8 } do
		part({
			Size = Vector3.new(0.9, 0.4, 0.1),
			CFrame = cf * CFrame.new(x, 1.8, -5.5),
			Material = Enum.Material.Neon,
			Color = Color3.fromRGB(255, 250, 220),
			Parent = model,
		})
		part({
			Size = Vector3.new(0.9, 0.4, 0.1),
			CFrame = cf * CFrame.new(x, 1.8, 5.5),
			Material = Enum.Material.Neon,
			Color = Color3.fromRGB(200, 30, 30),
			Parent = model,
		})
	end
	model.Parent = parent
	return model
end

-- Wooden telephone pole with a cross arm. Returns the two wire points at the top.
function Props.telephonePole(parent: Instance, base: Vector3): (Vector3, Vector3)
	local h = 22
	Props.post(parent, base, h, 0.9, { Material = Enum.Material.Wood, Color = Color3.fromRGB(90, 70, 55) })
	local arm = base + Vector3.new(0, h - 1.5, 0)
	part({
		Size = Vector3.new(6, 0.5, 0.5),
		CFrame = CFrame.new(arm),
		Material = Enum.Material.Wood,
		Color = Color3.fromRGB(90, 70, 55),
		Parent = parent,
	})
	for _, x in { -2.5, 2.5 } do
		Props.post(parent, arm + Vector3.new(x, 0.25, 0), 0.5, 0.3, {
			Material = Enum.Material.Glass,
			Color = Color3.fromRGB(120, 200, 160),
		})
	end
	return arm + Vector3.new(-2.5, 0.6, 0), arm + Vector3.new(2.5, 0.6, 0)
end

-- Stack of old tires.
function Props.tires(parent: Instance, base: Vector3, count: number)
	for i = 1, count do
		Props.disc(parent, base + Vector3.new(0, i * 0.8, 0), 2.6, 0.8, {
			Material = Enum.Material.Rubber,
			Color = Color3.fromRGB(30, 30, 30),
		})
	end
end

-- Metal trash barrel.
function Props.barrel(parent: Instance, base: Vector3, color: Color3)
	Props.post(parent, base, 3.2, 2.2, { Material = Enum.Material.CorrodedMetal, Color = color })
	Props.disc(parent, base + Vector3.new(0, 3.3, 0), 2.3, 0.15, {
		Material = Enum.Material.Metal,
		Color = Color3.fromRGB(60, 60, 60),
	})
end

----------------------------------------------------------------------
-- Fences
----------------------------------------------------------------------

-- Wooden privacy fence along Z at x (relative to origin), with posts near the plate.
function Props.woodFence(
	parent: Instance,
	origin: Vector3,
	x: number,
	zStart: number,
	zEnd: number,
	height: number,
	color: Color3
)
	Props.strip(parent, origin, x, height / 2, zStart, zEnd, 0.5, height, {
		Name = "Fence",
		Material = Enum.Material.WoodPlanks,
		Color = color,
	})
	-- top cap and a middle rail on the inside
	Props.strip(parent, origin, x, height + 0.15, zStart, zEnd, 0.8, 0.3, {
		Material = Enum.Material.Wood,
		Color = color:Lerp(Color3.new(0, 0, 0), 0.15),
	})
	for _, z in Props.steps(zStart, zEnd, 8, 400, 80) do
		part({
			Name = "FencePost",
			Size = Vector3.new(0.8, height + 0.6, 0.8),
			CFrame = CFrame.new(origin + Vector3.new(x, (height + 0.6) / 2, z)),
			Material = Enum.Material.Wood,
			Color = color:Lerp(Color3.new(0, 0, 0), 0.2),
			Parent = parent,
		})
	end
end

-- Chain-link fence along Z at x: see-through mesh panel, posts and a top rail.
function Props.chainLink(
	parent: Instance,
	origin: Vector3,
	x: number,
	zStart: number,
	zEnd: number,
	height: number,
	postStep: number?
)
	local metal = { Material = Enum.Material.Metal, Color = Color3.fromRGB(165, 170, 175) }
	Props.strip(parent, origin, x, height / 2, zStart, zEnd, 0.1, height, {
		Name = "ChainLink",
		Material = Enum.Material.DiamondPlate,
		Color = Color3.fromRGB(150, 155, 160),
		Transparency = 0.72,
		CastShadow = false,
	})
	Props.rail(parent, origin, x, height, zStart, zEnd, 0.3, metal)
	Props.rail(parent, origin, x, 0.3, zStart, zEnd, 0.2, metal)
	for _, z in Props.steps(zStart, zEnd, postStep or 10, 400, 100) do
		Props.post(parent, origin + Vector3.new(x, 0, z), height + 0.3, 0.4, metal)
	end
end

-- Same as chainLink but running along X (for backstops), at z.
function Props.chainLinkX(parent: Instance, origin: Vector3, z: number, xStart: number, xEnd: number, height: number)
	local metal = { Material = Enum.Material.Metal, Color = Color3.fromRGB(165, 170, 175) }
	part({
		Name = "ChainLink",
		Size = Vector3.new(xEnd - xStart, height, 0.1),
		CFrame = CFrame.new(origin + Vector3.new((xStart + xEnd) / 2, height / 2, z)),
		Material = Enum.Material.DiamondPlate,
		Color = Color3.fromRGB(150, 155, 160),
		Transparency = 0.72,
		CastShadow = false,
		Parent = parent,
	})
	Props.cylinder(parent, origin + Vector3.new(xStart, height, z), origin + Vector3.new(xEnd, height, z), 0.3, metal)
	local x = xStart
	while x <= xEnd + 0.01 do
		Props.post(parent, origin + Vector3.new(x, 0, z), height + 0.3, 0.45, metal)
		x += 10
	end
end

----------------------------------------------------------------------
-- Seating
----------------------------------------------------------------------

--[[
	Bleachers running along Z, rising away from the field.
	xFront = x of the front row (relative to origin), side = -1 (left) / 1 (right).
]]
function Props.bleachers(
	parent: Instance,
	origin: Vector3,
	xFront: number,
	side: number,
	zStart: number,
	zEnd: number,
	rows: number,
	seat: { Material: Enum.Material, Color: Color3 },
	frameColor: Color3
)
	local length = zEnd - zStart
	for r = 0, rows - 1 do
		local x = xFront + side * r * 2
		local y = 1 + r * 1.2
		-- seat plank and the foot board in front of it
		part({
			Name = "Seat",
			Size = Vector3.new(1.2, 0.3, length),
			CFrame = CFrame.new(origin + Vector3.new(x + side * 0.4, y, (zStart + zEnd) / 2)),
			Material = seat.Material,
			Color = seat.Color,
			Parent = parent,
		})
		part({
			Name = "FootBoard",
			Size = Vector3.new(0.9, 0.2, length),
			CFrame = CFrame.new(origin + Vector3.new(x - side * 0.6, y - 0.7, (zStart + zEnd) / 2)),
			Material = seat.Material,
			Color = seat.Color:Lerp(Color3.new(0, 0, 0), 0.15),
			Parent = parent,
		})
	end
	-- frame: slanted beams every 6 studs
	local z = zStart + 0.5
	while z <= zEnd do
		local a = origin + Vector3.new(xFront - side * 1, 0, z)
		local b = origin + Vector3.new(xFront + side * (rows * 2), 1 + rows * 1.2, z)
		Props.cylinder(parent, a, b, 0.35, { Material = Enum.Material.Metal, Color = frameColor })
		Props.post(parent, origin + Vector3.new(xFront + side * (rows * 2), 0, z), 1 + rows * 1.2, 0.35, {
			Material = Enum.Material.Metal,
			Color = frameColor,
		})
		z += 6
	end
end

return Props
