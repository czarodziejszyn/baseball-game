--[[
	Dispensers
	The ball machine in front of every plate, one design per world style:
	  Backyard - DIY tennis-ball launcher sitting on a wooden crate, with a bucket of balls
	  Sandlot  - classic two-wheel pitching machine on a tripod, with a wire ball hopper and feed chute
	  Stadium  - modern pro machine: pedestal, three wheel pods, LED ring, glass ball tube, speed display
	  Beach    - surf-shack cannon: bamboo stand, painted air cannon with a woven ball basket, a little
	             sun parasol and a cooler

	The ball leaves from `mouth` (Worlds.PitchOffset from the contact point), so every design ends its barrel there.
	Local frame used below: -Z = toward the plate, +Z = behind the machine, X = sideways, heights from the ground.
]]

local Props = require(script.Parent.Props)

local Dispensers = {}

type Frame = {
	at: (x: number, h: number, z: number) -> Vector3, -- world point
	cf: (x: number, h: number, z: number) -> CFrame, -- world frame, facing the plate
	mouthH: number, -- height of the mouth above the ground
}

local function makeFrame(mouth: Vector3, target: Vector3, groundY: number): Frame
	local facing = CFrame.lookAt(mouth, Vector3.new(target.X, mouth.Y, target.Z))
	local function cf(x: number, h: number, z: number): CFrame
		return facing * CFrame.new(x, groundY + h - mouth.Y, z)
	end
	return {
		cf = cf,
		at = function(x, h, z)
			return cf(x, h, z).Position
		end,
		mouthH = mouth.Y - groundY,
	}
end

local function balls(parent: Instance, points: { Vector3 }, color: Color3)
	for _, p in points do
		Props.ball(parent, p, 0.55, { Color = color, CastShadow = false })
	end
end

----------------------------------------------------------------------
-- Backyard: DIY launcher on a crate
----------------------------------------------------------------------

local function backyard(model: Model, f: Frame, _accent: Color3)
	local h = f.mouthH
	local crateH = h - 0.6
	local wood = Color3.fromRGB(180, 135, 85)
	Props.part({
		Name = "Crate",
		Size = Vector3.new(1.9, crateH, 1.9),
		CFrame = f.cf(0, crateH / 2, 1.1),
		Material = Enum.Material.WoodPlanks,
		Color = wood,
		Parent = model,
	})
	for _, x in { -0.85, 0.85 } do
		for _, z in { 0.25, 1.95 } do
			Props.part({
				Size = Vector3.new(0.3, crateH + 0.05, 0.3),
				CFrame = f.cf(x, crateH / 2, z),
				Material = Enum.Material.Wood,
				Color = wood:Lerp(Color3.new(0, 0, 0), 0.25),
				Parent = model,
			})
		end
	end
	-- Plastic launcher body (green) with an orange hopper on top
	local green = Color3.fromRGB(70, 185, 75)
	local orange = Color3.fromRGB(255, 130, 30)
	Props.part({
		Name = "Launcher",
		Size = Vector3.new(1.3, 1, 1.7),
		CFrame = f.cf(0, crateH + 0.5, 1.1),
		Color = green,
		Parent = model,
	})
	Props.part({
		Size = Vector3.new(1.4, 0.15, 1.8),
		CFrame = f.cf(0, crateH + 0.08, 1.1),
		Color = Color3.fromRGB(40, 40, 45),
		Parent = model,
	})
	Props.cylinder(model, f.at(0, crateH + 1, 1.3), f.at(0, crateH + 1.45, 1.3), 1.2, { Color = orange })
	balls(model, { f.at(-0.2, crateH + 1.6, 1.2), f.at(0.25, crateH + 1.62, 1.4) }, Color3.fromRGB(215, 240, 70))
	-- Barrel out to the mouth, with a dark rim
	Props.cylinder(model, f.at(0, h, 0.3), f.at(0, h, 0), 0.62, { Color = orange })
	Props.cylinder(model, f.at(0, h, 0.05), f.at(0, h, -0.05), 0.74, { Color = Color3.fromRGB(40, 40, 45) })
	-- Power switch light and the extension cord trailing away
	Props.ball(
		model,
		f.at(0.66, crateH + 0.7, 0.8),
		0.18,
		{ Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 60, 40) }
	)
	local cord = { Color = Color3.fromRGB(30, 30, 30), CastShadow = false }
	Props.cylinder(model, f.at(0, crateH + 0.3, 1.95), f.at(0.2, 0.08, 2.6), 0.1, cord)
	Props.cylinder(model, f.at(0.2, 0.08, 2.6), f.at(2.5, 0.08, 6), 0.1, cord)
	Props.cylinder(model, f.at(2.5, 0.08, 6), f.at(3, 0.08, 11), 0.1, cord)
	-- Bucket of balls next to the crate
	local bucketColor = Color3.fromRGB(235, 235, 240)
	Props.post(model, f.at(1.9, 0, 1.1), 1.1, 1.2, { Color = bucketColor })
	Props.disc(model, f.at(1.9, 1.15, 1.1), 1.3, 0.1, { Color = Color3.fromRGB(60, 120, 220) })
	balls(model, {
		f.at(1.75, 1.2, 0.95),
		f.at(2.1, 1.2, 1.25),
		f.at(1.8, 1.25, 1.35),
		f.at(2.05, 1.25, 0.85),
		f.at(1.92, 1.5, 1.1),
	}, Color3.fromRGB(248, 246, 238))
end

----------------------------------------------------------------------
-- Sandlot: classic two-wheel machine on a tripod
----------------------------------------------------------------------

local function sandlot(model: Model, f: Frame, accent: Color3)
	local h = f.mouthH
	local hubH = h - 1
	local dark = { Material = Enum.Material.Metal, Color = Color3.fromRGB(55, 58, 65) }
	local paint = { Material = Enum.Material.SmoothPlastic, Color = accent }
	local z0 = 1.3 -- where the wheels are
	-- Tripod legs with feet
	for _, deg in { 90, 210, 330 } do
		local a = math.rad(deg)
		local foot = f.at(math.cos(a) * 1.8, 0, z0 + math.sin(a) * 1.8)
		Props.cylinder(model, f.at(0, hubH, z0), foot, 0.22, dark)
		Props.disc(model, foot + Vector3.new(0, 0.1, 0), 0.5, 0.1, dark)
	end
	Props.cylinder(model, f.at(0, hubH, z0), f.at(0, h - 0.65, z0), 0.35, dark)
	-- U-shaped yoke holding the wheels
	Props.cylinder(model, f.at(-1.15, h - 0.65, z0), f.at(1.15, h - 0.65, z0), 0.25, paint)
	for _, x in { -1.15, 1.15 } do
		Props.cylinder(model, f.at(x, h - 0.65, z0), f.at(x, h + 0.35, z0), 0.25, paint)
	end
	-- Two throwing wheels (the ball squeezes between them) and their motors
	for _, side in { -1, 1 } do
		Props.cylinder(model, f.at(side * 0.47, h, z0), f.at(side * 0.8, h, z0), 1.5, {
			Material = Enum.Material.Rubber,
			Color = Color3.fromRGB(25, 25, 25),
		})
		Props.cylinder(model, f.at(side * 0.45, h, z0), f.at(side * 0.82, h, z0), 0.5, {
			Material = Enum.Material.Metal,
			Color = Color3.fromRGB(190, 190, 195),
		})
		Props.cylinder(model, f.at(side * 0.85, h, z0), f.at(side * 1.45, h, z0), 0.75, paint)
		Props.cylinder(model, f.at(side * 1.45, h, z0), f.at(side * 1.6, h, z0), 0.6, dark)
	end
	-- Exit guide to the mouth
	Props.cylinder(model, f.at(0, h, 0.8), f.at(0, h, 0), 0.5, {
		Material = Enum.Material.Metal,
		Color = Color3.fromRGB(200, 200, 205),
	})
	-- Feed chute from a wire basket hopper on its own pole
	local chute = { Material = Enum.Material.Metal, Color = Color3.fromRGB(185, 185, 190) }
	Props.cylinder(model, f.at(0, h + 0.15, 1.85), f.at(0, h + 1.45, 3.1), 0.45, chute)
	Props.post(model, f.at(0, 0, 3.4), h + 1.4, 0.25, dark)
	Props.part({
		Name = "Hopper",
		Size = Vector3.new(1.9, 1.2, 1.9),
		CFrame = f.cf(0, h + 2, 3.4),
		Material = Enum.Material.DiamondPlate,
		Color = Color3.fromRGB(120, 125, 130),
		Transparency = 0.55,
		Parent = model,
	})
	balls(model, {
		f.at(-0.45, h + 1.75, 3.0),
		f.at(0.4, h + 1.75, 3.2),
		f.at(0, h + 1.75, 3.7),
		f.at(-0.4, h + 1.75, 3.8),
		f.at(0.45, h + 1.75, 3.75),
		f.at(0.05, h + 2.2, 3.35),
	}, Color3.fromRGB(248, 246, 238))
	-- Control box with a green "on" light
	Props.part({
		Size = Vector3.new(0.7, 0.8, 0.45),
		CFrame = f.cf(0.55, hubH + 0.35, z0 + 0.35),
		Color = accent:Lerp(Color3.new(0, 0, 0), 0.3),
		Parent = model,
	})
	Props.ball(
		model,
		f.at(0.55, hubH + 0.55, z0 + 0.1),
		0.16,
		{ Material = Enum.Material.Neon, Color = Color3.fromRGB(60, 255, 90) }
	)
end

----------------------------------------------------------------------
-- Stadium: modern pro machine
----------------------------------------------------------------------

local function stadium(model: Model, f: Frame, accent: Color3)
	local h = f.mouthH
	local graphite = { Material = Enum.Material.Metal, Color = Color3.fromRGB(45, 48, 55) }
	local shell = { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(235, 238, 242), Reflectance = 0.1 }
	local glow = { Material = Enum.Material.Neon, Color = accent:Lerp(Color3.new(1, 1, 1), 0.25) }
	-- Base plate and pedestal
	Props.disc(model, f.at(0, 0.3, 1.3), 3, 0.3, graphite)
	Props.post(model, f.at(0, 0.3, 1.3), h - 1.3, 1.1, graphite)
	-- Round head along the throw direction
	Props.cylinder(model, f.at(0, h, 2.3), f.at(0, h, 0.55), 2.2, shell)
	Props.cylinder(model, f.at(0, h, 2.45), f.at(0, h, 2.3), 1.9, graphite)
	-- Front: LED ring, black face, silver mouth tube
	Props.cylinder(model, f.at(0, h, 0.6), f.at(0, h, 0.45), 2.35, glow)
	Props.cylinder(model, f.at(0, h, 0.5), f.at(0, h, 0.38), 2, { Color = Color3.fromRGB(20, 20, 24) })
	Props.cylinder(model, f.at(0, h, 0.45), f.at(0, h, 0), 0.62, {
		Material = Enum.Material.Metal,
		Color = Color3.fromRGB(200, 205, 210),
		Reflectance = 0.2,
	})
	-- Three wheel motor pods around the head (120 degrees apart)
	for _, deg in { 90, 210, 330 } do
		local a = math.rad(deg)
		local x, y = math.cos(a) * 1.1, math.sin(a) * 1.1
		Props.cylinder(model, f.at(x, h + y, 2.1), f.at(x, h + y, 0.8), 0.6, graphite)
		Props.cylinder(model, f.at(x, h + y, 1.0), f.at(x, h + y, 0.85), 0.66, glow)
	end
	-- Glass ball tube feeding from above, with balls inside
	local tubeBase = f.at(0, h + 1.05, 1.9)
	Props.post(model, tubeBase, 2.6, 0.8, {
		Material = Enum.Material.Glass,
		Color = Color3.fromRGB(200, 225, 240),
		Transparency = 0.6,
	})
	Props.disc(model, tubeBase + Vector3.new(0, 2.7, 0), 0.95, 0.15, graphite)
	balls(model, {
		tubeBase + Vector3.new(0, 0.35, 0),
		tubeBase + Vector3.new(0, 0.9, 0),
		tubeBase + Vector3.new(0, 1.45, 0),
		tubeBase + Vector3.new(0, 2.0, 0),
	}, Color3.fromRGB(248, 246, 238))
	-- Speed display facing the batter
	Props.cylinder(model, f.at(0, h + 1.05, 1.2), f.at(0, h + 1.3, 1.0), 0.2, graphite)
	local screen = Props.part({
		Name = "SpeedDisplay",
		Size = Vector3.new(1.6, 0.6, 0.12),
		CFrame = f.cf(0, h + 1.45, 0.95),
		Color = Color3.fromRGB(15, 15, 20),
		Parent = model,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front -- toward the plate
	gui.LightInfluence = 0
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.Parent = screen
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Code
	label.TextScaled = true
	label.TextColor3 = glow.Color
	label.Text = "98 MPH"
	label.Parent = gui
	-- Power cable
	local cable = { Color = Color3.fromRGB(25, 25, 28), CastShadow = false }
	Props.cylinder(model, f.at(0, 0.5, 1.9), f.at(0.6, 0.08, 3), 0.14, cable)
	Props.cylinder(model, f.at(0.6, 0.08, 3), f.at(1.5, 0.08, 10), 0.14, cable)
end

----------------------------------------------------------------------
-- Beach: surf-shack air cannon on a bamboo stand
----------------------------------------------------------------------

local function beach(model: Model, f: Frame, accent: Color3)
	local h = f.mouthH
	local bamboo = { Material = Enum.Material.Wood, Color = Color3.fromRGB(200, 172, 100) }
	local knot = { Material = Enum.Material.Wood, Color = Color3.fromRGB(150, 120, 62) }
	local paint = { Material = Enum.Material.SmoothPlastic, Color = accent }
	local white = { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(250, 250, 245) }
	local deck = h - 0.75 -- top of the stand
	-- Four bamboo legs with knots, lashed together by cross poles
	for _, x in { -0.9, 0.9 } do
		for _, z in { 0.6, 2.4 } do
			Props.post(model, f.at(x, 0, z), deck, 0.32, bamboo)
			for k = 1, 2 do
				Props.disc(model, f.at(x, deck * k / 3 + 0.06, z), 0.4, 0.12, knot)
			end
		end
		Props.cylinder(model, f.at(x, deck * 0.45, 0.6), f.at(x, deck * 0.45, 2.4), 0.22, bamboo)
	end
	for _, z in { 0.6, 2.4 } do
		Props.cylinder(model, f.at(-0.9, deck * 0.45, z), f.at(0.9, deck * 0.45, z), 0.22, bamboo)
	end
	Props.part({
		Name = "Deck",
		Size = Vector3.new(2.2, 0.2, 2.3),
		CFrame = f.cf(0, deck - 0.1, 1.5),
		Material = Enum.Material.WoodPlanks,
		Color = Color3.fromRGB(186, 150, 96),
		Parent = model,
	})
	-- The cannon: a painted tank with white surf stripes, a barrel to the mouth
	Props.cylinder(model, f.at(0, h, 2.6), f.at(0, h, 0.9), 1.3, paint)
	for _, z in { 1.3, 2.2 } do
		Props.cylinder(model, f.at(0, h, z + 0.12), f.at(0, h, z - 0.12), 1.36, white)
	end
	Props.ball(model, f.at(0, h, 2.6), 1.3, paint)
	Props.cylinder(model, f.at(0, h, 0.95), f.at(0, h, 0), 0.7, paint)
	Props.cylinder(model, f.at(0, h, 0.08), f.at(0, h, -0.05), 0.86, white)
	Props.part({ -- saddle that holds the tank on the deck
		Size = Vector3.new(0.9, 0.55, 1.2),
		CFrame = f.cf(0, deck + 0.27, 1.75),
		Color = Color3.fromRGB(60, 62, 68),
		Material = Enum.Material.Metal,
		Parent = model,
	})
	-- Woven basket of balls feeding the tank
	Props.cylinder(model, f.at(0, h + 0.6, 2.1), f.at(0, h + 1.1, 2.1), 0.4, knot)
	Props.post(
		model,
		f.at(0, h + 1.05, 2.1),
		0.8,
		1.6,
		{ Material = Enum.Material.Fabric, Color = Color3.fromRGB(214, 180, 112) }
	)
	Props.disc(model, f.at(0, h + 1.9, 2.1), 1.75, 0.12, knot)
	balls(model, {
		f.at(-0.3, h + 1.95, 1.95),
		f.at(0.3, h + 1.95, 2.25),
		f.at(0.05, h + 2.0, 1.75),
		f.at(-0.15, h + 2.25, 2.2),
	}, Color3.fromRGB(248, 246, 238))
	-- A small sun parasol off to the side (clear of the ball's path)
	local pole = f.at(1.9, 0, 2.6)
	Props.post(model, pole, h + 2.6, 0.16, white)
	for i = 0, 2 do
		Props.disc(model, pole + Vector3.new(0, h + 2.6 - i * 0.22, 0), 3.6 - i * 1.1, 0.22, {
			Material = Enum.Material.Fabric,
			Color = if i % 2 == 0 then accent else Color3.fromRGB(250, 250, 245),
			CastShadow = false,
		})
	end
	-- Cooler on the sand with a white lid
	Props.part({
		Size = Vector3.new(1.1, 0.75, 0.8),
		CFrame = f.cf(-1.9, 0.375, 1.8),
		Color = Color3.fromRGB(230, 70, 60),
		Parent = model,
	})
	Props.part({
		Size = Vector3.new(1.16, 0.16, 0.86),
		CFrame = f.cf(-1.9, 0.83, 1.8),
		Color = Color3.fromRGB(250, 250, 245),
		Parent = model,
	})
end

local BUILDERS: { [string]: (Model, Frame, Color3) -> () } = {
	Backyard = backyard,
	Sandlot = sandlot,
	Stadium = stadium,
	Beach = beach,
}

-- Builds the dispenser for a world style. The ball comes out of `mouth`, aimed at `target`.
function Dispensers.Build(
	parent: Instance,
	style: string?,
	mouth: Vector3,
	target: Vector3,
	groundY: number,
	accent: Color3
)
	local model = Instance.new("Model")
	model.Name = "PitchingMachine"
	local builder = BUILDERS[style or ""] or sandlot
	builder(model, makeFrame(mouth, target, groundY), accent)
	model.Parent = parent
	return model
end

return Dispensers
