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

local function buildWorld(root: Instance, world: Worlds.WorldDef)
	local model = Instance.new("Model")
	model.Name = world.Id .. "_" .. world.Name
	model.Parent = root

	local origin = Worlds.GetOrigin(world.Id)
	local width = Worlds.FieldWidth
	local zoneCount = #world.Zones
	local endZ = Worlds.FieldStart + zoneCount * Worlds.ZoneLength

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
		local cf = Worlds.GetBattingCFrame(world.Id, lane)
		part({
			Name = "Plate" .. lane,
			Size = Vector3.new(3, 0.2, 3),
			CFrame = CFrame.new(cf.Position.X, 0.1, cf.Position.Z + 2),
			Color = Color3.new(1, 1, 1),
			Parent = model,
		})
	end
	sign(
		model,
		CFrame.new(origin + Vector3.new(0, 14, -44)) * CFrame.Angles(0, math.rad(180), 0),
		Vector3.new(60, 12, 1),
		Color3.fromRGB(30, 30, 40),
		("World %d: %s"):format(world.Id, world.Name)
	)

	-- Zones
	for i, zone in world.Zones do
		local zStart = if i == 1 then 20 else Worlds.FieldStart + (i - 1) * Worlds.ZoneLength
		local zEnd = Worlds.FieldStart + i * Worlds.ZoneLength
		local length = zEnd - zStart
		part({
			Name = "Zone" .. i,
			Size = Vector3.new(width, 1, length),
			CFrame = CFrame.new(origin + Vector3.new(0, -0.5, zStart + length / 2)),
			Color = if i % 2 == 1 then world.Theme.Grass else world.Theme.Grass2,
			Material = Enum.Material.Grass,
			Parent = model,
		})
		if i > 1 then
			part({
				Name = "ZoneLine" .. i,
				Size = Vector3.new(width, 0.1, 1),
				CFrame = CFrame.new(origin + Vector3.new(0, 0.05, zStart)),
				Color = Color3.new(1, 1, 1),
				Parent = model,
			})
		end
		local text = ("ZONE %d\n%s+\n%s"):format(i, Format.Distance(zone.Min), rarityList(zone.Odds))
		for _, side in { -1, 1 } do
			sign(
				model,
				CFrame.new(origin + Vector3.new(side * (width / 2 + 12), 10, zStart + 2)),
				Vector3.new(22, 20, 1),
				Color3.fromRGB(25, 25, 35),
				text
			)
		end
	end

	-- Side fences
	for _, side in { -1, 1 } do
		part({
			Name = "Fence",
			Size = Vector3.new(1, 4, endZ + 60),
			CFrame = CFrame.new(origin + Vector3.new(side * width / 2, 2, (endZ - 60) / 2)),
			Color = world.Theme.Wall,
			Parent = model,
		})
	end

	-- End wall
	local nextWorld = Worlds.ById[world.Id + 1]
	local wallText = ("END OF %s: %s\n%s"):format(
		string.upper(world.Name),
		Format.Distance(world.EndDistance),
		if nextWorld then "Hit past it to unlock " .. nextWorld.Name .. "!" else "More worlds coming soon!"
	)
	sign(model, CFrame.new(origin + Vector3.new(0, 12, endZ)), Vector3.new(width, 24, 3), world.Theme.Wall, wallText)

	-- Beyond the wall
	part({
		Name = "Beyond",
		Size = Vector3.new(width, 1, Worlds.BeyondLength),
		CFrame = CFrame.new(origin + Vector3.new(0, -0.5, endZ + Worlds.BeyondLength / 2)),
		Color = Color3.fromRGB(255, 220, 90),
		Material = Enum.Material.Grass,
		Parent = model,
	})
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
