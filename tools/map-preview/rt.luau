-- Shared fake globals for the map builder copies: one DataModel, and a seeded Random.
-- (Lune has no Random. This one is deterministic, but not Roblox's sequence: randomly scattered
-- props end up in other spots than in the game. Shapes, colours and layout are the real thing.)
local roblox = require("@lune/roblox")

local RT = {}
RT.game = roblox.Instance.new("DataModel")
RT.workspace = RT.game:GetService("Workspace")

local Random = {}
Random.__index = Random
function Random.new(seed)
	return setmetatable({ s = (math.floor(seed or 1) % 2147483646) + 1 }, Random)
end
function Random:_next()
	self.s = (self.s * 48271) % 2147483647
	return self.s / 2147483647
end
function Random:NextNumber(a, b)
	a, b = a or 0, b or 1
	return a + (b - a) * self:_next()
end
function Random:NextInteger(a, b)
	return math.floor(a + (b - a + 1) * self:_next())
end
RT.Random = Random

-- Terrain stand-in: every fill becomes a part in the material's colour (in workspace.TerrainPreview),
-- so the renderer can draw hills, lakes and ground. Roblox's real terrain looks much richer.
local TERRAIN_COLORS = {
	Grass = { 86, 162, 58 },
	LeafyGrass = { 74, 142, 50 },
	Ground = { 150, 118, 80 },
	Sand = { 222, 196, 146 },
	Sandstone = { 206, 132, 88 },
	Rock = { 128, 124, 118 },
	Asphalt = { 72, 72, 76 },
	Mud = { 110, 85, 60 },
	Water = { 40, 130, 190 },
	Concrete = { 170, 170, 170 },
}
local terrainFolder = roblox.Instance.new("Folder")
terrainFolder.Name = "TerrainPreview"
terrainFolder.Parent = RT.workspace
local function fill(shape, cf, size, material)
	local p = roblox.Instance.new("Part")
	p.Shape = shape
	p.Size = size
	-- water replaces the ground it overlaps in Roblox; here it's a part, so lift it a hair above
	-- coplanar ground to be visible
	p.CFrame = if material.Name == "Water" then cf + roblox.Vector3.new(0, 0.05, 0) else cf
	local c = TERRAIN_COLORS[material.Name] or { 255, 0, 255 }
	p.Color = roblox.Color3.fromRGB(c[1], c[2], c[3])
	p.Material = material
	p.Transparency = if material.Name == "Water" then 0.25 else 0
	p.Parent = terrainFolder
end
RT.terrain = {
	FillBlock = function(_, cf, size, material)
		fill(roblox.Enum.PartType.Block, cf, size, material)
	end,
	FillBall = function(_, center, radius, material)
		fill(roblox.Enum.PartType.Ball, roblox.CFrame.new(center), roblox.Vector3.new(2, 2, 2) * radius, material)
	end,
	SetMaterialColor = function() end,
	FindFirstChildOfClass = function()
		return true -- (pretend the clouds already exist)
	end,
}

return RT
