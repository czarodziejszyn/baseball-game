-- Builds every pet with the real PetModels code and prints its parts as JSON lines.
local serde = require("@lune/serde")
local Pets = require("./Pets")
local PetModels = require("./PetModels")

local ids = {}
for id in Pets.ById do
	table.insert(ids, id)
end
-- `lune run dump.luau noeffects`: the bare pets, without rarity rings / orbs (for promo art)
local NO_EFFECTS = (require("@lune/process").args[1] == "noeffects")
table.sort(ids)
for _, id in ids do
	local def = Pets.ById[id]
	local model = PetModels.Build(def, { effects = not NO_EFFECTS })
	local parts = {}
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p.Transparency < 1 then
			local mesh = p:FindFirstChildOfClass("SpecialMesh")
			local cf = p.CFrame
			local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
			table.insert(parts, {
				class = p.ClassName,
				shape = if p:IsA("Part") then p.Shape.Name else "Wedge",
				sphereMesh = mesh ~= nil,
				size = { p.Size.X, p.Size.Y, p.Size.Z },
				cf = { x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 },
				color = { p.Color.R, p.Color.G, p.Color.B },
				t = p.Transparency,
			})
		end
	end
	print(serde.encode("json", { id = id, name = def.Name, rarity = def.Rarity, parts = parts }))
end
