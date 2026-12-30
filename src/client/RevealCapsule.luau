--[[
	RevealCapsule: the 3D capsule the pet comes out of (shown in a ViewportFrame by PetReveal).

	Shape: a pill standing upright, 2 studs wide and 3 tall, split at the middle into two halves that can
	come apart. Each half is a cylinder segment plus a sphere cap; the cap's inner half hides inside
	the cylinder, so the outside is a clean pill.
	  Top    - glossy shell in the rarity colour, with two highlights
	  Bottom - white shell, a gold ridge at the seam, and a thin ring that glows in the rarity colour
	           (starts invisible; PetReveal makes it brighter with every shake, like light leaking out)
]]

local RevealCapsule = {}

local R = 1 -- radius
local SEG = 0.5 -- cylinder height of each half
RevealCapsule.Height = 2 * R + 2 * SEG

local function part(props): BasePart
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

-- Cylinders are along X in Roblox; this stands them up.
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))

export type Capsule = {
	Model: Model,
	Top: Model,
	Bottom: Model,
	Shell: { BasePart }, -- the coloured parts of the top (for tinting)
	Glow: BasePart, -- the seam ring
}

function RevealCapsule.Build(color: Color3): Capsule
	local model = Instance.new("Model")
	model.Name = "Capsule"
	local top = Instance.new("Model")
	top.Name = "Top"
	top.Parent = model
	local bottom = Instance.new("Model")
	bottom.Name = "Bottom"
	bottom.Parent = model

	local shell = {}
	local topCyl = part({
		Name = "TopShell",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(SEG, 2 * R, 2 * R),
		CFrame = CFrame.new(0, SEG / 2, 0) * UPRIGHT,
		Color = color,
		Reflectance = 0.08,
		Parent = top,
	})
	local topCap = part({
		Name = "TopCap",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 2 * R,
		CFrame = CFrame.new(0, SEG, 0),
		Color = color,
		Reflectance = 0.08,
		Parent = top,
	})
	table.insert(shell, topCyl)
	table.insert(shell, topCap)
	-- highlights on the dome (towards the camera, upper left): a long one and a dot
	local function highlight(name: string, size: Vector3, at: Vector3, transparency: number)
		local h = part({
			Name = name,
			Size = size,
			CFrame = CFrame.lookAt(at, at * 2), -- facing outwards
			Color = Color3.new(1, 1, 1),
			Material = Enum.Material.Neon,
			Transparency = transparency,
			Parent = top,
		})
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = h
	end
	local dir = Vector3.new(-0.45, 0.62, -0.64).Unit -- on the cap surface, up-left, facing the camera
	highlight("Gloss", Vector3.new(0.34, 0.62, 0.08), Vector3.new(0, SEG, 0) + dir * (R * 0.985), 0.15)
	local dir2 = Vector3.new(-0.1, 0.86, -0.5).Unit
	highlight("Gloss2", Vector3.new(0.16, 0.16, 0.06), Vector3.new(0, SEG, 0) + dir2 * (R * 0.985), 0.2)

	part({
		Name = "BottomShell",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(SEG, 2 * R, 2 * R),
		CFrame = CFrame.new(0, -SEG / 2, 0) * UPRIGHT,
		Color = Color3.fromRGB(246, 244, 238),
		Reflectance = 0.05,
		Parent = bottom,
	})
	part({
		Name = "BottomCap",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 2 * R,
		CFrame = CFrame.new(0, -SEG, 0),
		Color = Color3.fromRGB(246, 244, 238),
		Reflectance = 0.05,
		Parent = bottom,
	})
	part({
		Name = "Ridge",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.16, 2 * R + 0.1, 2 * R + 0.1),
		CFrame = CFrame.new(0, -0.04, 0) * UPRIGHT,
		Color = Color3.fromRGB(255, 196, 50),
		Material = Enum.Material.SmoothPlastic,
		Reflectance = 0.15,
		Parent = bottom,
	})
	local glow = part({
		Name = "SeamGlow",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.07, 2 * R + 0.16, 2 * R + 0.16),
		CFrame = CFrame.new(0, 0.075, 0) * UPRIGHT,
		Color = color,
		Material = Enum.Material.Neon,
		Transparency = 1,
		Parent = bottom,
	})

	-- pivots at the centre of the capsule, so PetReveal can move / tilt the halves from there
	model.WorldPivot = CFrame.new()
	top.WorldPivot = CFrame.new()
	bottom.WorldPivot = CFrame.new()
	return { Model = model, Top = top, Bottom = bottom, Shell = shell, Glow = glow }
end

-- Recolours the top shell (used for the rainbow Secret capsule).
function RevealCapsule.Tint(capsule: Capsule, color: Color3)
	for _, p in capsule.Shell do
		p.Color = color
	end
	capsule.Glow.Color = color
end

return RevealCapsule
