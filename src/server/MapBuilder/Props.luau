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

local LEAF_COLORS = {
	Color3.fromRGB(58, 120, 48),
	Color3.fromRGB(70, 135, 55),
	Color3.fromRGB(50, 105, 45),
	Color3.fromRGB(85, 145, 60),
}

-- Leafy tree: trunk + a cluster of leaf balls. `dry` = autumn/dusty colors.
function Props.tree(parent: Instance, base: Vector3, scale: number, rng: Random, dry: boolean?)
	local model = Instance.new("Model")
	model.Name = "Tree"
	local height = rng:NextNumber(9, 13) * scale
	local trunkColor = Color3.fromRGB(95, 70, 50)
	Props.post(model, base, height, rng:NextNumber(1.1, 1.5) * scale, {
		Material = Enum.Material.Wood,
		Color = trunkColor,
	})
	-- a couple of branches
	for _ = 1, 2 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local from = base + Vector3.new(0, height * 0.6, 0)
		local to = from + Vector3.new(math.cos(angle) * 3, 3, math.sin(angle) * 3) * scale
		Props.cylinder(model, from, to, 0.6 * scale, { Material = Enum.Material.Wood, Color = trunkColor })
	end
	local top = base + Vector3.new(0, height, 0)
	for i = 1, 6 do
		local offset = if i == 1
			then Vector3.zero
			else Vector3.new(rng:NextNumber(-3.5, 3.5), rng:NextNumber(-2.5, 2), rng:NextNumber(-3.5, 3.5)) * scale
		local color = LEAF_COLORS[rng:NextInteger(1, #LEAF_COLORS)]
		if dry then
			color = color:Lerp(Color3.fromRGB(150, 140, 70), 0.45)
		end
		Props.ball(model, top + offset, rng:NextNumber(6, 9) * scale, {
			Material = Enum.Material.Grass,
			Color = color,
			CastShadow = true,
		})
	end
	model.Parent = parent
	return model
end

-- Tall narrow tree (poplar-like) for variety in rows.
function Props.poplar(parent: Instance, base: Vector3, scale: number, rng: Random)
	local model = Instance.new("Model")
	model.Name = "Poplar"
	local height = rng:NextNumber(14, 18) * scale
	Props.post(
		model,
		base,
		height * 0.4,
		1 * scale,
		{ Material = Enum.Material.Wood, Color = Color3.fromRGB(90, 70, 50) }
	)
	for i = 0, 3 do
		local d = (6 - i * 1.1) * scale
		Props.ball(model, base + Vector3.new(0, height * 0.4 + i * 2.6 * scale, 0), d, {
			Material = Enum.Material.Grass,
			Color = LEAF_COLORS[rng:NextInteger(1, #LEAF_COLORS)]:Lerp(Color3.fromRGB(40, 80, 40), 0.3),
		})
	end
	model.Parent = parent
	return model
end

function Props.bush(parent: Instance, base: Vector3, scale: number, rng: Random, color: Color3?)
	for _ = 1, 3 do
		local offset = Vector3.new(rng:NextNumber(-1.2, 1.2), 0, rng:NextNumber(-1.2, 1.2)) * scale
		local d = rng:NextNumber(2.2, 3.4) * scale
		Props.ball(parent, base + offset + Vector3.new(0, d * 0.3, 0), d, {
			Material = Enum.Material.Grass,
			Color = color or LEAF_COLORS[rng:NextInteger(1, #LEAF_COLORS)],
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
			Material = Enum.Material.RoofShingles,
			Color = color,
			Parent = parent,
		})
	end
end

-- Window on a wall: `cf` is on the wall surface, LookVector pointing out of the wall.
function Props.window(parent: Instance, cf: CFrame, w: number, h: number, frameColor: Color3?, simple: boolean?)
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
	if simple then
		return -- (far away: no cross bars)
	end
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
	stories: number?,
	simple: boolean? -- far away: plain windows, no shutters / porch (fewer parts)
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
					Props.window(model, wcf, 3, 3.4, nil, simple)
				end
			end
		end
	end
	-- white corner trim
	for _, cx in { -1, 1 } do
		for _, cz in { -1, 1 } do
			part({
				Name = "Trim",
				Size = Vector3.new(0.6, wallH, 0.6),
				CFrame = base * CFrame.new(cx * width / 2, wallH / 2, cz * depth / 2),
				Color = Color3.fromRGB(248, 248, 244),
				Parent = model,
			})
		end
	end
	-- shutters beside the front windows, in an accent colour that goes with the walls
	local h, sat, v = wallColor:ToHSV()
	local shutterColor =
		Color3.fromHSV((h + 0.5) % 1, math.clamp(sat + 0.35, 0.35, 0.75), math.clamp(v * 0.55, 0.25, 0.55))
	for floor = 1, if simple then 0 else floors do
		local y = (floor - 1) * 9 + 5
		local count = math.max(2, math.floor(width / 9))
		for i = 1, count do
			local x = -width / 2 + (i - 0.5) * width / count
			if not (floor == 1 and math.abs(x) < 3) then
				for _, sx in { -1, 1 } do
					part({
						Name = "Shutter",
						Size = Vector3.new(1.1, 3.6, 0.2),
						CFrame = base * CFrame.new(x + sx * 2.2, y, -depth / 2 - 0.15),
						Material = Enum.Material.WoodPlanks,
						Color = shutterColor,
						Parent = model,
					})
				end
			end
		end
	end
	-- little porch roof on two white columns over the front door
	if width >= 16 and not simple then
		part({
			Name = "PorchRoof",
			Size = Vector3.new(7, 0.5, 4),
			CFrame = base * CFrame.new(0, 7.6, -depth / 2 - 2),
			Material = Enum.Material.Slate,
			Color = roofColor,
			Parent = model,
		})
		for _, px in { -3, 3 } do
			Props.post(model, (base * CFrame.new(px, 0.5, -depth / 2 - 3.6)).Position, 7, 0.5, {
				Name = "Column",
				Color = Color3.fromRGB(248, 248, 244),
			})
		end
	end
	-- door + step
	part({
		Name = "Door",
		Size = Vector3.new(3.2, 6.5, 0.3),
		CFrame = base * CFrame.new(0, 3.25 + 0.4, -depth / 2 - 0.1),
		Material = Enum.Material.Wood,
		Color = shutterColor,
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
-- Wooden privacy fence along X at `z`, from xFrom to xTo (relative to origin).
function Props.woodFenceX(
	parent: Instance,
	origin: Vector3,
	z: number,
	xFrom: number,
	xTo: number,
	height: number,
	color: Color3
)
	local x0, x1 = math.min(xFrom, xTo), math.max(xFrom, xTo)
	part({
		Name = "Fence",
		Size = Vector3.new(x1 - x0, height, 0.5),
		CFrame = CFrame.new(origin + Vector3.new((x0 + x1) / 2, height / 2, z)),
		Material = Enum.Material.WoodPlanks,
		Color = color,
		Parent = parent,
	})
	part({
		Size = Vector3.new(x1 - x0, 0.3, 0.8),
		CFrame = CFrame.new(origin + Vector3.new((x0 + x1) / 2, height + 0.15, z)),
		Material = Enum.Material.Wood,
		Color = color:Lerp(Color3.new(0, 0, 0), 0.15),
		Parent = parent,
	})
	local x = x0
	while x <= x1 + 0.01 do
		part({
			Name = "FencePost",
			Size = Vector3.new(0.8, height + 0.6, 0.8),
			CFrame = CFrame.new(origin + Vector3.new(x, (height + 0.6) / 2, z)),
			Material = Enum.Material.Wood,
			Color = color:Lerp(Color3.new(0, 0, 0), 0.2),
			Parent = parent,
		})
		x += 8
	end
end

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

----------------------------------------------------------------------
-- Scenery for the realistic-but-colourful worlds
----------------------------------------------------------------------

local FOREST_GREENS = {
	Color3.fromRGB(62, 132, 48),
	Color3.fromRGB(78, 150, 56),
	Color3.fromRGB(52, 116, 52),
	Color3.fromRGB(96, 160, 62),
	Color3.fromRGB(70, 124, 44),
}

-- Cheap tree for forests on the hills (3 parts). `warm` mixes in some autumn colours.
function Props.forestTree(parent: Instance, base: Vector3, scale: number, rng: Random, warm: boolean?)
	local height = rng:NextNumber(7, 10) * scale
	Props.post(parent, base, height, 1.2 * scale, { Material = Enum.Material.Wood, Color = Color3.fromRGB(92, 68, 48) })
	local green = FOREST_GREENS[rng:NextInteger(1, #FOREST_GREENS)]
	if warm and rng:NextNumber() < 0.3 then
		green = green:Lerp(Color3.fromRGB(220, 140, 40), rng:NextNumber(0.4, 0.8))
	end
	local d = rng:NextNumber(9, 12) * scale
	Props.ball(parent, base + Vector3.new(0, height, 0), d, { Material = Enum.Material.Grass, Color = green })
	Props.ball(
		parent,
		base + Vector3.new(rng:NextNumber(-1.5, 1.5), height + d * 0.35, rng:NextNumber(-1.5, 1.5)),
		d * 0.72,
		{
			Material = Enum.Material.Grass,
			Color = green:Lerp(Color3.fromRGB(150, 200, 80), 0.18),
		}
	)
end

-- Round trampoline: blue padded rim, black mat, legs.
function Props.trampoline(parent: Instance, base: Vector3)
	Props.disc(parent, base + Vector3.new(0, 3, 0), 14, 0.6, { Name = "Pad", Color = Color3.fromRGB(40, 110, 210) })
	Props.disc(parent, base + Vector3.new(0, 3.05, 0), 11.5, 0.6, { Name = "Mat", Color = Color3.fromRGB(30, 30, 34) })
	for i = 0, 5 do
		local a = i * math.pi / 3
		Props.post(parent, base + Vector3.new(math.cos(a) * 6.3, 0, math.sin(a) * 6.3), 2.8, 0.35, {
			Material = Enum.Material.Metal,
			Color = Color3.fromRGB(170, 170, 176),
		})
	end
end

-- In-ground pool: concrete border and blue water, with a ladder.
function Props.pool(parent: Instance, cf: CFrame, width: number, length: number)
	part({
		Name = "PoolDeck",
		Size = Vector3.new(width + 4, 0.3, length + 4),
		CFrame = cf * CFrame.new(0, 0.15, 0),
		Material = Enum.Material.Concrete,
		Color = Color3.fromRGB(224, 220, 210),
		Parent = parent,
	})
	part({
		Name = "Water",
		Size = Vector3.new(width, 0.3, length),
		CFrame = cf * CFrame.new(0, 0.2, 0),
		Material = Enum.Material.Glass,
		Color = Color3.fromRGB(60, 180, 235),
		Transparency = 0.15,
		Reflectance = 0.2,
		Parent = parent,
	})
	for _, x in { -0.6, 0.6 } do
		Props.post(parent, (cf * CFrame.new(x, 0.3, -length / 2 + 0.3)).Position, 2.5, 0.15, {
			Material = Enum.Material.Metal,
			Color = Color3.fromRGB(220, 220, 225),
		})
	end
end

function Props.picnicTable(parent: Instance, cf: CFrame, color: Color3)
	local material = Enum.Material.WoodPlanks
	part({
		Name = "TableTop",
		Size = Vector3.new(6, 0.3, 2.6),
		CFrame = cf * CFrame.new(0, 2.6, 0),
		Material = material,
		Color = color,
		Parent = parent,
	})
	for _, z in { -2, 2 } do
		part({
			Name = "Bench",
			Size = Vector3.new(6, 0.25, 0.9),
			CFrame = cf * CFrame.new(0, 1.5, z),
			Material = material,
			Color = color,
			Parent = parent,
		})
	end
	for _, x in { -2.4, 2.4 } do
		part({
			Size = Vector3.new(0.3, 2.6, 4.6),
			CFrame = cf * CFrame.new(x, 1.3, 0),
			Material = material,
			Color = color:Lerp(Color3.new(0, 0, 0), 0.2),
			Parent = parent,
		})
	end
end

-- Trimmed hedge along X (local).
function Props.hedge(parent: Instance, cf: CFrame, length: number, height: number?)
	local h = height or 3.5
	part({
		Name = "Hedge",
		Size = Vector3.new(length, h, 2.6),
		CFrame = cf * CFrame.new(0, h / 2, 0),
		Material = Enum.Material.Grass,
		Color = Color3.fromRGB(58, 128, 50),
		Parent = parent,
	})
end

-- Street light: grey pole with an arm and a lamp.
function Props.streetLight(parent: Instance, base: Vector3, towards: Vector3)
	local metal = { Material = Enum.Material.Metal, Color = Color3.fromRGB(70, 74, 80) }
	Props.post(parent, base, 14, 0.5, metal)
	local dir = Vector3.new(towards.X - base.X, 0, towards.Z - base.Z).Unit
	local armEnd = base + Vector3.new(0, 14, 0) + dir * 4
	Props.cylinder(parent, base + Vector3.new(0, 13.8, 0), armEnd, 0.3, metal)
	part({
		Name = "Lamp",
		Size = Vector3.new(1.8, 0.5, 1),
		CFrame = CFrame.lookAt(armEnd - Vector3.new(0, 0.3, 0), armEnd - Vector3.new(0, 0.3, 0) + dir),
		Material = Enum.Material.Neon,
		Color = Color3.fromRGB(255, 240, 200),
		Parent = parent,
	})
end

-- Shipping container (20 studs long).
function Props.container(parent: Instance, cf: CFrame, color: Color3)
	part({
		Name = "Container",
		Size = Vector3.new(8, 8.5, 20),
		CFrame = cf * CFrame.new(0, 4.25, 0),
		Material = Enum.Material.Metal,
		Color = color,
		Parent = parent,
	})
	-- door end: darker frame and two locking bars
	part({
		Size = Vector3.new(8.1, 8.6, 0.3),
		CFrame = cf * CFrame.new(0, 4.25, -10),
		Material = Enum.Material.Metal,
		Color = color:Lerp(Color3.new(0, 0, 0), 0.25),
		Parent = parent,
	})
	for _, x in { -1.5, 1.5 } do
		part({
			Size = Vector3.new(0.2, 8, 0.2),
			CFrame = cf * CFrame.new(x, 4.25, -10.2),
			Material = Enum.Material.Metal,
			Color = Color3.fromRGB(200, 200, 200),
			Parent = parent,
		})
	end
end

-- Yellow school bus, parked.
function Props.schoolBus(parent: Instance, cf: CFrame)
	local yellow = Color3.fromRGB(250, 190, 30)
	part({
		Name = "Bus",
		Size = Vector3.new(8, 7, 30),
		CFrame = cf * CFrame.new(0, 5, 0),
		Material = Enum.Material.Metal,
		Color = yellow,
		Parent = parent,
	})
	part({
		Size = Vector3.new(8, 4.5, 5),
		CFrame = cf * CFrame.new(0, 3.7, -17),
		Material = Enum.Material.Metal,
		Color = yellow,
		Parent = parent,
	})
	part({
		Size = Vector3.new(8.05, 0.5, 30),
		CFrame = cf * CFrame.new(0, 3.4, 0),
		Color = Color3.fromRGB(30, 30, 30),
		Parent = parent,
	})
	for _, x in { -4.02, 4.02 } do
		part({
			Name = "BusWindows",
			Size = Vector3.new(0.1, 2.2, 24),
			CFrame = cf * CFrame.new(x, 6.6, 1),
			Material = Enum.Material.Glass,
			Color = Color3.fromRGB(120, 150, 170),
			Reflectance = 0.2,
			Parent = parent,
		})
	end
	for _, z in { -14, 10 } do
		for _, x in { -3.6, 3.6 } do
			Props.cylinder(
				parent,
				(cf * CFrame.new(x - 0.4, 1.5, z)).Position,
				(cf * CFrame.new(x + 0.4, 1.5, z)).Position,
				3,
				{
					Color = Color3.fromRGB(25, 25, 25),
				}
			)
		end
	end
end

-- A long painted wall with a colourful mural of big shapes (local X = along the wall).
function Props.muralWall(parent: Instance, cf: CFrame, length: number, rng: Random)
	local h = 10
	part({
		Name = "MuralWall",
		Size = Vector3.new(length, h, 1),
		CFrame = cf * CFrame.new(0, h / 2, 0),
		Material = Enum.Material.Concrete,
		Color = Color3.fromRGB(235, 232, 224),
		Parent = parent,
	})
	local paints = {
		Color3.fromRGB(230, 70, 60),
		Color3.fromRGB(250, 180, 40),
		Color3.fromRGB(60, 170, 90),
		Color3.fromRGB(50, 130, 220),
		Color3.fromRGB(140, 80, 200),
		Color3.fromRGB(40, 190, 190),
	}
	local x = -length / 2 + 4
	while x < length / 2 - 4 do
		local w = rng:NextNumber(5, 12)
		local color = paints[rng:NextInteger(1, #paints)]
		if rng:NextNumber() < 0.5 then
			-- a painted circle: a very short cylinder lying flat on the wall's face
			local y = rng:NextNumber(3.5, 6.5)
			Props.cylinder(
				parent,
				(cf * CFrame.new(x, y, -0.5)).Position,
				(cf * CFrame.new(x, y, -0.62)).Position,
				math.min(w, 7),
				{ Name = "Paint", Color = color, CastShadow = false }
			)
		else
			part({
				Name = "Paint",
				Size = Vector3.new(w, rng:NextNumber(2, 7), 0.1),
				CFrame = cf
					* CFrame.new(x, rng:NextNumber(2.5, 6), -0.55)
					* CFrame.Angles(0, 0, rng:NextNumber(-0.3, 0.3)),
				Color = color,
				CastShadow = false,
				Parent = parent,
			})
		end
		x += w * 0.8 + rng:NextNumber(1, 3)
	end
end

-- A city high-rise: a tall block with window bands and a roof cap.
function Props.tower(parent: Instance, base: Vector3, w: number, d: number, h: number, color: Color3, glass: Color3)
	part({
		Name = "Tower",
		Size = Vector3.new(w, h, d),
		CFrame = CFrame.new(base + Vector3.new(0, h / 2, 0)),
		Material = Enum.Material.Concrete,
		Color = color,
		Parent = parent,
	})
	-- window bands (at most 8, spread over the height, to keep the part count down)
	local floors = math.floor(h / 9)
	local every = math.max(1, math.ceil(floors / 8))
	for i = 1, floors, every do
		part({
			Name = "WindowBand",
			Size = Vector3.new(w + 0.2, 3.2 * math.min(every, 2), d + 0.2),
			CFrame = CFrame.new(base + Vector3.new(0, i * 9 - 3.5, 0)),
			Material = Enum.Material.Glass,
			Color = glass,
			Reflectance = 0.3,
			Parent = parent,
		})
	end
	part({
		Name = "RoofCap",
		Size = Vector3.new(w * 0.6, 4, d * 0.6),
		CFrame = CFrame.new(base + Vector3.new(0, h + 2, 0)),
		Material = Enum.Material.Metal,
		Color = color:Lerp(Color3.new(0, 0, 0), 0.25),
		Parent = parent,
	})
end

-- Flag on a pole (local -Z = the way the flag flies).
function Props.flag(parent: Instance, base: Vector3, height: number, color: Color3)
	Props.post(parent, base, height, 0.35, { Material = Enum.Material.Metal, Color = Color3.fromRGB(220, 220, 225) })
	part({
		Name = "Flag",
		Size = Vector3.new(0.15, 3.2, 5),
		CFrame = CFrame.new(base + Vector3.new(0, height - 1.8, 2.6)),
		Material = Enum.Material.Fabric,
		Color = color,
		CastShadow = false,
		Parent = parent,
	})
end

----------------------------------------------------------------------
-- Beach
----------------------------------------------------------------------

-- Palm tree: a gently curved trunk (segments), a crown of drooping fronds, coconuts.
-- `simple` (far away / horizon): 2 trunk segments, 5 single fronds, no coconuts (7 parts instead of ~23).
function Props.palm(parent: Instance, base: Vector3, scale: number, rng: Random, simple: boolean?)
	local model = Instance.new("Model")
	model.Name = "Palm"
	local lean = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1))
	lean = if lean.Magnitude > 0.01 then lean.Unit else Vector3.new(1, 0, 0)
	local height = rng:NextNumber(16, 22) * scale
	local segments = if simple then 2 else 6
	local last = base
	for i = 1, segments do
		local t = i / segments
		local p = base + Vector3.new(0, height * t, 0) + lean * (t * t * 4 * scale)
		Props.cylinder(model, last, p, (1.3 - t * 0.4) * scale, {
			Name = "Trunk",
			Material = Enum.Material.Wood,
			Color = Color3.fromRGB(150, 115, 75):Lerp(Color3.fromRGB(120, 90, 60), t),
		})
		last = p
	end
	local top = last
	local leaf = Color3.fromRGB(56, 150, 60):Lerp(Color3.fromRGB(100, 175, 60), rng:NextNumber())
	local fronds = if simple then 5 else 7
	for k = 0, fronds - 1 do
		local a = k * math.pi * 2 / fronds + rng:NextNumber(-0.15, 0.15)
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local mid = top + dir * 4.5 * scale + Vector3.new(0, 0.6 * scale, 0)
		local tip = top + dir * 9 * scale - Vector3.new(0, 2.6 * scale, 0)
		for _, seg in if simple then { { top, tip } } else { { top, mid }, { mid, tip } } do
			local from, to = seg[1], seg[2]
			local len = (to - from).Magnitude
			Props.part({
				Name = "Frond",
				Size = Vector3.new(2.6 * scale, 0.25, len),
				CFrame = CFrame.lookAt((from + to) / 2, to),
				Material = Enum.Material.Grass,
				Color = leaf,
				Parent = model,
			})
		end
	end
	for k = 0, if simple then -1 else 2 do
		local a = k * 2.1
		Props.ball(model, top + Vector3.new(math.cos(a) * 0.9, -0.9, math.sin(a) * 0.9) * scale, 1.1 * scale, {
			Name = "Coconut",
			Material = Enum.Material.Wood,
			Color = Color3.fromRGB(100, 70, 40),
		})
	end
	model.Parent = parent
	return model
end

-- Beach umbrella (two-colour striped canopy) with a towel under it.
function Props.umbrella(parent: Instance, base: Vector3, colorA: Color3, colorB: Color3, towel: Color3)
	Props.post(parent, base, 8, 0.3, { Material = Enum.Material.Metal, Color = Color3.fromRGB(230, 230, 230) })
	for i = 0, 3 do -- a low cone out of stacked discs, alternating colours
		Props.disc(parent, base + Vector3.new(0, 8 - i * 0.35, 0), 9 - i * 1.9, 0.35, {
			Name = "Canopy",
			Material = Enum.Material.Fabric,
			Color = if i % 2 == 0 then colorA else colorB,
		})
	end
	Props.part({
		Name = "Towel",
		Size = Vector3.new(3.2, 0.1, 6),
		CFrame = CFrame.new(base + Vector3.new(2.2, 0.05, 0.5)) * CFrame.Angles(0, 0.3, 0),
		Material = Enum.Material.Fabric,
		Color = towel,
		Parent = parent,
	})
end

-- Lifeguard tower: stilts, a white cabin with a sloped roof, a red-cross flag.
function Props.lifeguardTower(parent: Instance, cf: CFrame)
	local wood = { Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(240, 240, 236) }
	for _, x in { -3, 3 } do
		for _, z in { -3, 3 } do
			Props.post(parent, (cf * CFrame.new(x, 0, z)).Position, 8, 0.6, wood)
		end
	end
	Props.part({
		Name = "Cabin",
		Size = Vector3.new(8, 5, 8),
		CFrame = cf * CFrame.new(0, 10.5, 0),
		Material = Enum.Material.WoodPlanks,
		Color = Color3.fromRGB(250, 250, 246),
		Parent = parent,
	})
	Props.part({
		Size = Vector3.new(9, 0.6, 9),
		CFrame = cf * CFrame.new(0, 13.3, 0) * CFrame.Angles(math.rad(8), 0, 0),
		Material = Enum.Material.WoodPlanks,
		Color = Color3.fromRGB(220, 60, 50),
		Parent = parent,
	})
	Props.part({
		Name = "Window",
		Size = Vector3.new(6, 2, 0.2),
		CFrame = cf * CFrame.new(0, 11, -4.05),
		Material = Enum.Material.Glass,
		Color = Color3.fromRGB(120, 170, 200),
		Parent = parent,
	})
	local pole = (cf * CFrame.new(3.6, 13.5, 3.6)).Position
	Props.post(parent, pole, 6, 0.2, { Material = Enum.Material.Metal, Color = Color3.fromRGB(200, 200, 205) })
	Props.part({
		Name = "Flag",
		Size = Vector3.new(0.1, 2, 3),
		CFrame = CFrame.new(pole + Vector3.new(0, 5, 1.6)),
		Material = Enum.Material.Fabric,
		Color = Color3.fromRGB(220, 40, 40),
		Parent = parent,
	})
end

-- Sailboat on the water (cf: the hull's middle at the water line, -Z = bow).
function Props.sailboat(parent: Instance, cf: CFrame, sail: Color3)
	Props.part({
		Name = "Hull",
		Size = Vector3.new(5, 2.2, 14),
		CFrame = cf * CFrame.new(0, 0.6, 0),
		Material = Enum.Material.SmoothPlastic,
		Color = Color3.fromRGB(250, 250, 248),
		Parent = parent,
	})
	Props.wedge({
		Size = Vector3.new(5, 2.2, 4),
		CFrame = cf * CFrame.new(0, 0.6, -9) * CFrame.Angles(0, math.pi, 0),
		Material = Enum.Material.SmoothPlastic,
		Color = Color3.fromRGB(250, 250, 248),
		Parent = parent,
	})
	Props.post(parent, (cf * CFrame.new(0, 1.7, -1)).Position, 16, 0.35, {
		Material = Enum.Material.Wood,
		Color = Color3.fromRGB(140, 100, 60),
	})
	Props.wedge({
		Name = "Sail",
		Size = Vector3.new(0.15, 13, 8),
		CFrame = cf * CFrame.new(0, 9.5, 3),
		Material = Enum.Material.Fabric,
		Color = sail,
		Parent = parent,
	})
end

-- Sandcastle: a square of walls with four towers and a flag.
function Props.sandcastle(parent: Instance, base: Vector3)
	local sand = { Material = Enum.Material.Sand, Color = Color3.fromRGB(226, 196, 140) }
	for _, x in { -3, 3 } do
		for _, z in { -3, 3 } do
			Props.post(parent, base + Vector3.new(x, 0, z), 4, 2, sand)
		end
	end
	for _, spec in { { 0, -3, 6, 1 }, { 0, 3, 6, 1 }, { -3, 0, 1, 6 }, { 3, 0, 1, 6 } } do
		Props.part({
			Size = Vector3.new(spec[3], 2.5, spec[4]),
			CFrame = CFrame.new(base + Vector3.new(spec[1], 1.25, spec[2])),
			Material = sand.Material,
			Color = sand.Color,
			Parent = parent,
		})
	end
	Props.post(parent, base + Vector3.new(0, 0, 0), 6, 0.15, { Color = Color3.fromRGB(240, 240, 240) })
	Props.part({
		Size = Vector3.new(0.1, 1, 1.5),
		CFrame = CFrame.new(base + Vector3.new(0, 5.5, 0.8)),
		Color = Color3.fromRGB(230, 60, 50),
		Parent = parent,
	})
end

-- Tiki torch with a real flame light.
function Props.tikiTorch(parent: Instance, base: Vector3)
	Props.post(parent, base, 6, 0.5, { Material = Enum.Material.Wood, Color = Color3.fromRGB(110, 80, 50) })
	local flame = Props.part({
		Name = "Flame",
		Size = Vector3.new(0.8, 1.2, 0.8),
		CFrame = CFrame.new(base + Vector3.new(0, 6.6, 0)),
		Material = Enum.Material.Neon,
		Color = Color3.fromRGB(255, 150, 40),
		CanCollide = false,
		Parent = parent,
	})
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 170, 80)
	light.Range = 14
	light.Brightness = 1.5
	light.Shadows = false
	light.Parent = flame
end

return Props
