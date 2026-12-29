--[[
	MapBuilder
	Builds every world's field out of simple parts when the server starts, straight from the Worlds config.
	That means: add a world / change zones in Worlds.luau and the map updates by itself.
	Later you can replace this with hand-built maps - just keep the same positions (plate at the world origin, field toward +Z).
]]

local Shared = game.ReplicatedStorage.Shared
local Worlds = require(Shared.Worlds)
local Pets = require(Shared.Pets)
local Format = require(Shared.Format)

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

-- A pitching machine whose barrel mouth is at `mouth`, aimed at `target`.
local function buildPitchingMachine(parent: Instance, mouth: Vector3, target: Vector3, accent: Color3)
	local machine = Instance.new("Model")
	machine.Name = "PitchingMachine"
	machine.Parent = parent
	local flat = Vector3.new(target.X, mouth.Y, target.Z)
	local facing = CFrame.lookAt(mouth, flat) -- -Z of this frame points at the plate
	local dark = Color3.fromRGB(45, 48, 58)

	-- Legs / stand down to the ground
	local standHeight = mouth.Y - 0.6
	part({
		Name = "Stand",
		Size = Vector3.new(0.5, standHeight, 0.5),
		CFrame = CFrame.new(mouth.X, standHeight / 2, mouth.Z + 1.2),
		Color = dark,
		Material = Enum.Material.Metal,
		Parent = machine,
	})
	part({
		Name = "Base",
		Size = Vector3.new(2.4, 0.4, 2.4),
		CFrame = CFrame.new(mouth.X, 0.2, mouth.Z + 1.2),
		Color = dark,
		Material = Enum.Material.Metal,
		Parent = machine,
	})
	-- Body with the two throwing wheels
	part({
		Name = "Body",
		Size = Vector3.new(1.8, 1.4, 1.6),
		CFrame = facing * CFrame.new(0, 0, 1.6),
		Color = accent,
		Parent = machine,
	})
	for _, side in { -1, 1 } do
		local wheel = part({
			Name = "Wheel",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.35, 1.5, 1.5),
			CFrame = facing * CFrame.new(side * 1.05, 0, 1.4),
			Color = Color3.fromRGB(25, 25, 25),
			Parent = machine,
		})
		wheel.Material = Enum.Material.Rubber
	end
	-- Barrel (cylinders are along X, so turn it to point along the throw direction)
	part({
		Name = "Barrel",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.4, 0.6, 0.6),
		CFrame = facing * CFrame.new(0, 0, 0.6) * CFrame.Angles(0, math.rad(90), 0),
		Color = Color3.fromRGB(200, 200, 210),
		Material = Enum.Material.Metal,
		Parent = machine,
	})
end

local function buildWorld(root: Instance, world: Worlds.WorldDef)
	local model = Instance.new("Model")
	model.Name = world.Id .. "_" .. world.Name
	model.Parent = root

	local origin = Worlds.GetOrigin(world.Id)
	local width = Worlds.FieldWidth
	local wallZ = Worlds.GetWallZ(world)
	local mapLength = Worlds.GetMapLength(world)

	-- Batting area (dirt), plates for each lane, and a lobby behind it
	part({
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
		part({
			Name = "Plate" .. lane,
			Size = Vector3.new(2.6, 0.2, 2.6),
			CFrame = CFrame.new(contact.X, 0.1, contact.Z),
			Color = Color3.new(1, 1, 1),
			Parent = model,
		})
		buildPitchingMachine(model, contact + Worlds.PitchOffset, contact, world.Theme.Wall)
	end
	sign(
		model,
		CFrame.new(origin + Vector3.new(0, 14, -44)) * CFrame.Angles(0, math.rad(180), 0),
		Vector3.new(60, 12, 1),
		Color3.fromRGB(30, 30, 40),
		("World %d: %s"):format(world.Id, world.Name)
	)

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
		sign(
			model,
			CFrame.new(origin + Vector3.new(side * (width / 2 + 12), 10, zStart + 1)),
			Vector3.new(22, 20, 1),
			Color3.fromRGB(25, 25, 35),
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

	-- Side fences and the back fence at the very end of the map
	for _, side in { -1, 1 } do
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
	sign(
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
	sign(
		model,
		CFrame.new(origin + Vector3.new(0, Worlds.WallHeight / 2, wallZ)),
		Vector3.new(width, Worlds.WallHeight, 3),
		world.Theme.Wall,
		wallText
	)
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

	local lighting = game:GetService("Lighting")
	lighting.ClockTime = 14
	lighting.Brightness = 2.5
end

return MapBuilder
