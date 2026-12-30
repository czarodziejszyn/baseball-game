-- Builds the real map and prints one JSON line per world: every visible part.
local serde = require("@lune/serde")
local RT = require("./rt")
local MapBuilder = require("./MapBuilder")
MapBuilder.Build()

local function meshOf(p)
	local m = p:FindFirstChildOfClass("SpecialMesh")
	if not m then
		return nil
	end
	return { type = m.MeshType.Name, scale = { m.Scale.X, m.Scale.Y, m.Scale.Z }, offset = { m.Offset.X, m.Offset.Y, m.Offset.Z } }
end

local lighting = RT.game:GetService("Lighting")
local atmo = lighting:FindFirstChildOfClass("Atmosphere")
local env = {
	clock = lighting.ClockTime,
	ambient = { lighting.OutdoorAmbient.R, lighting.OutdoorAmbient.G, lighting.OutdoorAmbient.B },
	atmosphere = atmo and {
		density = atmo.Density,
		color = { atmo.Color.R, atmo.Color.G, atmo.Color.B },
		decay = { atmo.Decay.R, atmo.Decay.G, atmo.Decay.B },
		haze = atmo.Haze,
	} or nil,
}

local Worlds = require("./Worlds")
for _, world in RT.workspace.Map:GetChildren() do
	local parts = {}
	local def = Worlds.ById[tonumber(string.match(world.Name, "^(%d+)"))]
	local originX = Worlds.GetOrigin(def.Id).X
	local sources = world:GetDescendants()
	-- terrain fills that belong to this world (within 450 studs of its middle)
	for _, p in RT.workspace.TerrainPreview:GetChildren() do
		if math.abs(p.CFrame.Position.X - originX) < 450 then
			table.insert(sources, p)
		end
	end
	for _, p in sources do
		if p:IsA("BasePart") and p.Transparency < 0.98 then
			local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = p.CFrame:GetComponents()
			local shape = "Block"
			if p.ClassName == "Part" then
				shape = p.Shape.Name
			elseif p.ClassName == "WedgePart" then
				shape = "Wedge"
			elseif p.ClassName == "CornerWedgePart" then
				shape = "CornerWedge"
			end
			table.insert(parts, {
				shape = shape,
				size = { p.Size.X, p.Size.Y, p.Size.Z },
				cf = { x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 },
				color = { p.Color.R, p.Color.G, p.Color.B },
				t = p.Transparency,
				mat = p.Material.Name,
				mesh = meshOf(p),
			})
		end
	end
	print(serde.encode("json", { world = world.Name, env = env, wallZ = Worlds.GetWallZ(def), parts = parts }))
end
