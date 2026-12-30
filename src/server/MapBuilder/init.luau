--[[
	MapBuilder
	Builds every world's field out of simple parts when the server starts, straight from the Worlds config.
	That means: add a world / change zones in Worlds.luau and the map updates by itself.
	Later you can replace this with hand-built maps - just keep the same positions (plate at the world origin, field toward +Z).

	This file builds the gameplay parts (field, zones, markers, plates, walls). The look of each world comes from:
	  Themes.luau     - everything around the field, per Theme.Style (Backyard / Sandlot / Stadium)
	  Dispensers.luau - the ball machine design per Theme.Style
	  Props.luau      - reusable building blocks (trees, houses, fences, cars...)
]]

local Shared = game.ReplicatedStorage.Shared
local Worlds = require(Shared.Worlds)
local Pets = require(Shared.Pets)
local Format = require(Shared.Format)

local Props = require(script.Props)
local Dispensers = require(script.Dispensers)
local Themes = require(script.Themes)
local Toy = require(script.Toy)

local MapBuilder = {}

local function part(props): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

-- A part with big text on its front face (the face pointing toward the plate).
local function sign(parent: Instance, cframe: CFrame, size: Vector3, color: Color3, text: string, textColor: Color3?)
	local board = part({
		Name = "Sign",
		Size = size,
		CFrame = cframe,
		Color = color,
		Parent = parent,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 20
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = textColor or Color3.new(1, 1, 1)
	label.Text = text
	label.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Parent = label
	return board
end

local function rarityList(odds: { [string]: number }): string
	local list = Pets.GetOdds(odds, 1)
	local names = {}
	for _, entry in list do
		table.insert(names, entry.Rarity)
	end
	return table.concat(names, " / ")
end

-- Parts can be at most 2048 studs long, so long ground areas are split into pieces.
local MAX_PART_LENGTH = 2000

-- Flat ground from zStart to zEnd (Z, studs from the plate), top surface at Y = 0.
local function strip(
	parent: Instance,
	name: string,
	origin: Vector3,
	zStart: number,
	zEnd: number,
	width: number,
	props
)
	local z = zStart
	while z < zEnd - 0.01 do
		local zTo = math.min(z + MAX_PART_LENGTH, zEnd)
		local p = part({
			Name = name,
			Size = Vector3.new(width, 1, zTo - z),
			CFrame = CFrame.new(origin + Vector3.new(0, -0.5, (z + zTo) / 2)),
			Parent = parent,
		})
		for k, v in props do
			(p :: any)[k] = v
		end
		z = zTo
	end
end

-- "Nice" marker distances: 1, 1.5, 2, 3, 5, 7 x powers of 10 (50, 70, 100, 150, 200, 300, 500, ...).
-- On the compressed distance scale these end up roughly evenly spaced along the field.
local function markerDistances(maxFeet: number): { number }
	local list = {}
	local power = 10
	while power <= maxFeet do
		for _, m in { 1, 1.5, 2, 3, 5, 7 } do
			local d = m * power
			if d <= maxFeet then
				table.insert(list, d)
			end
		end
		power *= 10
	end
	return list
end

-- Home plate (pentagon, point toward the catcher at -Z), a dirt circle and chalk batter's box.
local function buildPlate(parent: Instance, contact: Vector3, batter: Vector3, world: Worlds.WorldDef)
	local style = world.Theme.Style
	local white = Color3.fromRGB(250, 250, 248)
	local groundY = Worlds.GetOrigin(world.Id).Y
	-- Dirt circle around the plate (a worn grass patch in the backyard)
	Props.disc(
		parent,
		Vector3.new(contact.X, groundY + 0.03, contact.Z - 1.5),
		if style == "Backyard" then 7 else 11,
		0.06,
		{
			Name = "PlateDirt",
			Material = Enum.Material.Ground,
			Color = if style == "Backyard" then Color3.fromRGB(120, 100, 70) else world.Theme.Dirt,
			CanCollide = false,
			CastShadow = false,
		}
	)
	-- Pentagon = a rectangle (pitcher side) + a diamond whose lower half makes the point
	part({
		Name = "Plate",
		Size = Vector3.new(2.6, 0.12, 1.3),
		CFrame = CFrame.new(contact.X, groundY + 0.06, contact.Z + 0.45),
		Color = white,
		Parent = parent,
	})
	part({
		Name = "PlatePoint",
		Size = Vector3.new(1.84, 0.11, 1.84),
		CFrame = CFrame.new(contact.X, groundY + 0.055, contact.Z - 0.2) * CFrame.Angles(0, math.rad(45), 0),
		Color = white,
		Parent = parent,
	})
	if style == "Backyard" then
		return
	end
	-- Batter's box: chalk rectangle around the batter's feet
	local cx, cz, w, d, t = batter.X + 0.3, batter.Z, 4.5, 7, 0.25
	for _, line in
		{
			{ cx, cz - d / 2, w, t },
			{ cx, cz + d / 2, w, t },
			{ cx - w / 2, cz, t, d },
			{ cx + w / 2, cz, t, d },
		}
	do
		part({
			Name = "BattersBox",
			Size = Vector3.new(line[3], 0.04, line[4]),
			CFrame = CFrame.new(line[1], groundY + 0.07, line[2]),
			Color = white,
			CanCollide = false,
			Parent = parent,
		})
	end
end

-- Sunny, hazy, slightly cinematic lighting (the same for every world).
local function setupLighting()
	local lighting = game:GetService("Lighting")
	lighting.ClockTime = 14.5
	lighting.GeographicLatitude = 35
	lighting.Brightness = 2.8
	lighting.OutdoorAmbient = Color3.fromRGB(135, 135, 140)
	lighting.EnvironmentDiffuseScale = 1
	lighting.EnvironmentSpecularScale = 1
	lighting.ShadowSoftness = 0.25
	local function ensure(className: string, props)
		local existing = lighting:FindFirstChildOfClass(className)
		local effect = existing or Instance.new(className)
		for k, v in props do
			(effect :: any)[k] = v
		end
		effect.Parent = lighting
	end
	ensure("Atmosphere", {
		Density = 0.27,
		Offset = 0.2,
		Color = Color3.fromRGB(200, 215, 230),
		Decay = Color3.fromRGB(110, 125, 150),
		Glare = 0.25,
		Haze = 1.4,
	})
	ensure("Sky", { SunAngularSize = 14, StarCount = 0 })
	ensure("BloomEffect", { Intensity = 0.35, Size = 24, Threshold = 1.6 })
	ensure("SunRaysEffect", { Intensity = 0.04, Spread = 0.8 })
	ensure("ColorCorrectionEffect", { Brightness = 0.02, Contrast = 0.06, Saturation = 0.12 })
	Toy.Lighting() -- the toy-world look: brighter, softer, pastel haze
end

local function buildWorld(root: Instance, world: Worlds.WorldDef)
	local model = Instance.new("Model")
	model.Name = world.Id .. "_" .. world.Name
	model.Parent = root

	local origin = Worlds.GetOrigin(world.Id)
	local width = Worlds.FieldWidth
	local wallZ = Worlds.GetWallZ(world)
	local mapLength = Worlds.GetMapLength(world)

	local style = world.Theme.Style
	local theme = if style then (Themes :: any)[style] else nil

	-- Batting area (dirt), plates for each lane, and a lobby behind it
	local battingArea = part({
		Name = "BattingArea",
		Size = Vector3.new(width, 1, 65), -- from Z = -45 to Z = 20, where zone 1 starts
		CFrame = CFrame.new(origin + Vector3.new(0, -0.5, -12.5)),
		Color = world.Theme.Dirt,
		Material = Enum.Material.Sand,
		Parent = model,
	})
	for lane = 1, Worlds.LaneCount do
		local batter = Worlds.GetBattingCFrame(world.Id, lane).Position
		local contact = batter + Worlds.ContactOffset
		-- Home plate under the spot where the ball is hit
		buildPlate(model, contact, batter, world)
		local mouth = contact + Worlds.PitchOffset
		if style ~= "Backyard" then
			-- a dirt patch under the machine, like a pitcher's mound
			Props.disc(model, Vector3.new(mouth.X, origin.Y + 0.03, mouth.Z + 1.3), 8, 0.06, {
				Name = "Mound",
				Material = Enum.Material.Ground,
				Color = world.Theme.Dirt,
				CanCollide = false,
				CastShadow = false,
			})
		end
		Dispensers.Build(model, style, mouth, contact, origin.Y, world.Theme.Accent or world.Theme.Wall)
	end
	if not theme then
		sign(
			model,
			CFrame.new(origin + Vector3.new(0, 14, -44)) * CFrame.Angles(0, math.rad(180), 0),
			Vector3.new(60, 12, 1),
			Color3.fromRGB(30, 30, 40),
			("World %d: %s"):format(world.Id, world.Name)
		)
	end

	-- Zones (a zone that covers more feet is longer on the map)
	for i, zone in world.Zones do
		local zStart = math.max(Worlds.FieldStart, Worlds.FeetToStuds(zone.Min))
		local zEnd = Worlds.FeetToStuds(Worlds.GetZoneMax(world, i))
		if zEnd > zStart then
			strip(model, "Zone" .. i, origin, zStart, zEnd, width, {
				Color = if i % 2 == 1 then world.Theme.Grass else world.Theme.Grass2,
				Material = Enum.Material.Grass,
			})
		end
		if i > 1 then
			part({
				Name = "ZoneLine" .. i,
				Size = Vector3.new(width, 0.12, 1.5),
				CFrame = CFrame.new(origin + Vector3.new(0, 0.06, zStart)),
				Color = Color3.fromRGB(255, 220, 60),
				Material = Enum.Material.Neon,
				Parent = model,
			})
		end
		-- Signs alternate sides so close zones don't hide each other
		local side = if i % 2 == 1 then -1 else 1
		local rarest = "Common"
		for rarity in zone.Odds do
			if Pets.RarityOrder[rarity] > Pets.RarityOrder[rarest] then
				rarest = rarity
			end
		end
		sign(
			model,
			CFrame.new(origin + Vector3.new(side * (width / 2 + 12), 10, zStart + 1)),
			Vector3.new(22, 20, 1),
			Pets.RarityColor[rarest]:Lerp(Color3.new(0, 0, 0), 0.15), -- the zone's rarest pet
			("ZONE %d\n%s+\n%s"):format(i, Format.Distance(zone.Min), rarityList(zone.Odds))
		)
	end

	-- Beyond the wall: keeps going as far as the longest possible hit in this world
	strip(model, "Beyond", origin, wallZ, mapLength, width, {
		Color = Color3.fromRGB(240, 205, 90),
		Material = Enum.Material.Grass,
	})

	-- Distance markers with the real feet, all the way to the end of the map
	local lastZ = -math.huge
	for _, markerDistance in markerDistances(Worlds.GetMaxDistance(world) * 2) do
		local z = Worlds.FeetToStuds(markerDistance)
		if z >= mapLength - 5 then
			break
		end
		-- Skip markers too close to the plate or to the previous marker
		if z > Worlds.FieldStart + 2 and z - lastZ >= 30 then
			lastZ = z
			part({
				Name = "Marker",
				Size = Vector3.new(width, 0.1, 0.6),
				CFrame = CFrame.new(origin + Vector3.new(0, 0.05, z)),
				Color = Color3.new(1, 1, 1),
				Transparency = 0.3,
				Parent = model,
			})
			sign(
				model,
				CFrame.new(origin + Vector3.new(width / 2 + 3, 3, z)),
				Vector3.new(10, 4, 0.5),
				Color3.fromRGB(255, 255, 255),
				Format.Distance(markerDistance),
				Color3.fromRGB(30, 30, 30)
			)
		end
	end

	-- Side fences (themes build their own) and the back fence at the very end of the map
	for _, side in if theme then {} else { -1, 1 } do
		local fenceStart = -45
		local z = fenceStart
		while z < mapLength do
			local zTo = math.min(z + MAX_PART_LENGTH, mapLength)
			part({
				Name = "Fence",
				Size = Vector3.new(1, 4, zTo - z),
				CFrame = CFrame.new(origin + Vector3.new(side * width / 2, 2, (z + zTo) / 2)),
				Color = world.Theme.Wall,
				Parent = model,
			})
			z = zTo
		end
	end
	local mapEnd = sign(
		model,
		CFrame.new(origin + Vector3.new(0, 5, mapLength)),
		Vector3.new(width, 10, 2),
		world.Theme.Wall,
		"END OF THE MAP"
	)

	-- The end wall (hit past it to unlock the next world)
	local nextWorld = Worlds.ById[world.Id + 1]
	local wallText = ("END OF %s: %s\n%s"):format(
		string.upper(world.Name),
		Format.Distance(world.EndDistance),
		if nextWorld then "Hit past it to unlock " .. nextWorld.Name .. "!" else "More worlds coming soon!"
	)
	local endWall = sign(
		model,
		CFrame.new(origin + Vector3.new(0, Worlds.WallHeight / 2, wallZ)),
		Vector3.new(width, Worlds.WallHeight, 3),
		world.Theme.Wall,
		wallText
	)

	-- Everything around the field: buildings, stands, trees, fences... (see Themes.luau)
	if theme then
		theme({
			model = model,
			origin = origin,
			half = width / 2,
			wallZ = wallZ,
			mapLength = mapLength,
			world = world,
			rng = Random.new(world.Id * 7919), -- same map every time
			battingArea = battingArea,
			endWall = endWall,
			mapEnd = mapEnd,
			sign = sign,
		})
	end

	-- The toy-set look: candy colours and smooth plastic everywhere, clouds and gumdrops around
	Toy.Apply(model)
	Toy.Decorate({
		model = model,
		origin = origin,
		half = width / 2,
		wallZ = wallZ,
		mapLength = mapLength,
		rng = Random.new(world.Id * 104729),
	})
end

-- Invisible walls around the play area (field + batting area): you can see the scenery but not
-- walk or climb into it, or off the edge of the map. They don't block the camera, rays or the ball.
local function buildBoundary(model: Model, world: Worlds.WorldDef)
	local origin = Worlds.GetOrigin(world.Id)
	local x0, x1, z0, z1 = Worlds.GetPlayArea(world)
	local h = Worlds.PlayAreaWallHeight
	local folder = Instance.new("Folder")
	folder.Name = "Boundary"
	folder.Parent = model
	local function wall(name: string, size: Vector3, center: Vector3)
		part({
			Name = name,
			Size = size,
			CFrame = CFrame.new(origin + center),
			Transparency = 1,
			CanCollide = true,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = folder,
		})
	end
	for _, x in { x0 - 0.5, x1 + 0.5 } do
		local z = z0 - 1
		while z < z1 + 1 do
			local zTo = math.min(z + MAX_PART_LENGTH, z1 + 1)
			wall("SideWall", Vector3.new(1, h, zTo - z), Vector3.new(x, h / 2, (z + zTo) / 2))
			z = zTo
		end
	end
	local width = x1 - x0 + 2
	wall("BackWall", Vector3.new(width, h, 1), Vector3.new((x0 + x1) / 2, h / 2, z0 - 0.5))
	wall("EndWall", Vector3.new(width, h, 1), Vector3.new((x0 + x1) / 2, h / 2, z1 + 0.5))
end

function MapBuilder.Build()
	local existing = workspace:FindFirstChild("Map")
	if existing then
		existing:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "Map"
	root.Parent = workspace

	for _, world in Worlds.List do
		buildWorld(root, world)
		buildBoundary(root:FindFirstChild(world.Id .. "_" .. world.Name) :: Model, world)
	end

	-- Remove the default baseplate/spawn if the place has them; we spawn players ourselves.
	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate then
		baseplate:Destroy()
	end

	local spawn = workspace:FindFirstChildOfClass("SpawnLocation") or Instance.new("SpawnLocation")
	spawn.Anchored = true
	spawn.Size = Vector3.new(10, 1, 10)
	spawn.CFrame = CFrame.new(Worlds.GetOrigin(1) + Vector3.new(0, 0.5, -30))
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Duration = 0
	spawn.Neutral = true
	spawn.Parent = workspace

	setupLighting()
end

return MapBuilder
