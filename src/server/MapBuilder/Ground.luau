--[[
	Ground: real Roblox terrain around the fields (the fields themselves stay parts, so their zone
	colours and stripes work). Terrain gives grass with swaying blades, proper dirt / sand / rock, water,
	and hills, so the worlds don't end at the edge of a flat plate.

	Ground.Setup()                terrain colours, grass blades, drifting clouds (once)
	Ground.Flat(...)              flat ground with its top at the world's ground level
	Ground.Hill(...)              a rounded hill (a ball of terrain mostly below the ground)
	Ground.Mesa(...)              a flat-topped rock formation (Sandlot)
	Ground.Lake(...)              water sunk into the ground
	Terrain works in 4-stud voxels; the fills here keep the ground's top exactly at y = 0.
]]

local Ground = {}

local function terrain()
	return workspace.Terrain
end

local CHUNK = 512 -- fill big areas in pieces

function Ground.Setup()
	local t = terrain()
	local colors = {
		[Enum.Material.Grass] = Color3.fromRGB(86, 162, 58),
		[Enum.Material.LeafyGrass] = Color3.fromRGB(74, 142, 50),
		[Enum.Material.Ground] = Color3.fromRGB(150, 118, 80),
		[Enum.Material.Sand] = Color3.fromRGB(222, 196, 146),
		[Enum.Material.Sandstone] = Color3.fromRGB(206, 132, 88),
		[Enum.Material.Rock] = Color3.fromRGB(128, 124, 118),
		[Enum.Material.Asphalt] = Color3.fromRGB(72, 72, 76),
		[Enum.Material.Mud] = Color3.fromRGB(110, 85, 60),
	}
	for material, color in colors do
		pcall(function()
			t:SetMaterialColor(material, color)
		end)
	end
	pcall(function()
		t.Decoration = true -- swaying grass blades on Grass terrain
	end)
	t.WaterColor = Color3.fromRGB(40, 130, 190)
	t.WaterTransparency = 0.35
	t.WaterWaveSize = 0.12
	t.WaterReflectance = 0.6
	if not t:FindFirstChildOfClass("Clouds") then
		local clouds = Instance.new("Clouds")
		clouds.Cover = 0.55
		clouds.Density = 0.65
		clouds.Color = Color3.fromRGB(255, 255, 255)
		clouds.Parent = t
	end
end

-- Flat ground (top at y = 0) over the rectangle x0..x1, z0..z1 (world coordinates).
function Ground.Flat(x0: number, x1: number, z0: number, z1: number, material: Enum.Material)
	local t = terrain()
	local x = x0
	while x < x1 do
		local xTo = math.min(x + CHUNK, x1)
		local z = z0
		while z < z1 do
			local zTo = math.min(z + CHUNK, z1)
			t:FillBlock(CFrame.new((x + xTo) / 2, -4, (z + zTo) / 2), Vector3.new(xTo - x, 8, zTo - z), material)
			z = zTo
		end
		x = xTo
	end
end

-- A rounded hill of `height` studs (a big ball of terrain, mostly underground).
-- Returns the height of the hill's surface at a horizontal distance `d` from its centre (for trees).
function Ground.Hill(center: Vector3, radius: number, height: number, material: Enum.Material): (number) -> number
	local sink = radius - height -- centre this far below the ground
	terrain():FillBall(Vector3.new(center.X, -sink, center.Z), radius, material)
	return function(d: number): number
		if d >= radius then
			return 0
		end
		return math.max(0, math.sqrt(radius * radius - d * d) - sink)
	end
end

-- A flat-topped rock formation (mesa): stacked blocks of rock, narrower towards the top.
function Ground.Mesa(center: Vector3, width: number, depth: number, height: number, material: Enum.Material)
	local t = terrain()
	local layers = 3
	for i = 0, layers - 1 do
		local shrink = 1 - i * 0.16
		local h = height / layers
		t:FillBlock(
			CFrame.new(center.X, h * i + h / 2, center.Z) * CFrame.Angles(0, i * 0.15, 0),
			Vector3.new(width * shrink, h + 2, depth * shrink),
			material
		)
	end
end

-- Open water (sea) over the rectangle x0..x1, z0..z1: replaces the ground down to `depth` studs.
function Ground.Sea(x0: number, x1: number, z0: number, z1: number, depth: number)
	local t = terrain()
	local x = x0
	while x < x1 do
		local xTo = math.min(x + CHUNK, x1)
		local z = z0
		while z < z1 do
			local zTo = math.min(z + CHUNK, z1)
			t:FillBlock(
				CFrame.new((x + xTo) / 2, -depth / 2, (z + zTo) / 2), -- water replaces the sand up to ground level
				Vector3.new(xTo - x, depth, zTo - z),
				Enum.Material.Water
			)
			z = zTo
		end
		x = xTo
	end
end

-- Water sunk into the ground: a basin of `depth` studs over the rectangle.
function Ground.Lake(center: Vector3, width: number, length: number, depth: number)
	local t = terrain()
	-- a muddy rim first (slightly bigger), then the water inside it
	t:FillBlock(
		CFrame.new(center.X, -depth / 2, center.Z),
		Vector3.new(width + 8, depth, length + 8),
		Enum.Material.Mud
	)
	t:FillBlock(CFrame.new(center.X, -depth / 2, center.Z), Vector3.new(width, depth, length), Enum.Material.Water)
end

return Ground
