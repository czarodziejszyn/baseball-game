--[[
	Worlds
	Every world: its distance zones (and the pet odds in each), its bats, its balls, and how to unlock it.

	Progression rule: you never lose anything. Items from an older world still work,
	but the numbers of the next world are much bigger, so they get outclassed naturally.
]]

local Config = require(script.Parent.Config)

local Worlds = {}

--[[
	Map layout (studs)
	Distance scale: realistic near the plate, gradually compressed far away (logarithmic).
	A character is ~5 studs tall (~5.5 ft), so close up 1 ft ~ 0.9 studs: 100 ft really looks like 100 ft.
	Far away the scale compresses, so even 800,000 ft fits on a map (distance markers show the real feet).
	Same formula in every world; later worlds have bigger numbers, so their fields are naturally longer.
	Past the end wall the field keeps going, long enough for the longest possible hit in that world.
]]
Worlds.StudsPerFootNear = 0.9 -- scale right next to the plate
Worlds.CompressionDistance = 1200 -- (ft) roughly where the scale starts to compress noticeably
Worlds.WorldSpacing = 900 -- worlds are built side by side along the X axis
Worlds.FieldStart = 20 -- Z where the grass begins (plate is at Z = 0)
Worlds.FieldWidth = 150
Worlds.MinLandZ = 4 -- even the weakest hit lands at least this far in front of the plate
Worlds.WallHeight = 24
Worlds.LaneCount = 8
Worlds.LaneSpacing = 12

export type Zone = { Min: number, Odds: { [string]: number } }
export type BatDef = { Id: string, Name: string, Power: number, Price: number, Color: Color3, World: number }
export type BallDef = { Id: string, Name: string, Luck: number, Price: number, Color: Color3, World: number }
export type WorldDef = {
	Id: number,
	Name: string,
	BarSpeed: number,
	EndDistance: number,
	UnlockCash: number,
	-- Style picks the look of the map and the ball machine (server/MapBuilder/Themes.luau and Dispensers.luau)
	Theme: { Style: string?, Icon: string?, Grass: Color3, Grass2: Color3, Dirt: Color3, Wall: Color3, Accent: Color3? },
	Zones: { Zone },
	Bats: { BatDef },
	Balls: { BallDef },
}

Worlds.List = {
	{
		Id = 1,
		Name = "Backyard",
		BarSpeed = 1.0,
		EndDistance = 2000,
		UnlockCash = 0,
		Theme = {
			Style = "Backyard",
			Icon = "🏡", -- on its row in the Worlds panel
			Grass = Color3.fromRGB(96, 170, 72),
			Grass2 = Color3.fromRGB(84, 155, 62),
			Dirt = Color3.fromRGB(170, 120, 75),
			Wall = Color3.fromRGB(150, 105, 65),
		},
		Zones = {
			{ Min = 0, Odds = { Common = 85, Uncommon = 15 } },
			{ Min = 100, Odds = { Common = 55, Uncommon = 35, Rare = 10 } },
			{ Min = 300, Odds = { Uncommon = 50, Rare = 35, Epic = 15 } },
			{ Min = 700, Odds = { Rare = 50, Epic = 35, Legendary = 14, Mythical = 1 } },
			{ Min = 1200, Odds = { Epic = 50, Legendary = 40, Mythical = 9.5, Secret = 0.5 } },
		},
		Bats = {
			{ Id = "w1_twig", Name = "Twig", Power = 60, Price = 0, Color = Color3.fromRGB(120, 85, 50) },
			{ Id = "w1_wooden", Name = "Wooden Bat", Power = 150, Price = 150, Color = Color3.fromRGB(200, 150, 90) },
			{
				Id = "w1_aluminum",
				Name = "Aluminum Bat",
				Power = 350,
				Price = 2500,
				Color = Color3.fromRGB(190, 195, 205),
			},
			{ Id = "w1_spiked", Name = "Spiked Bat", Power = 750, Price = 15000, Color = Color3.fromRGB(90, 90, 100) },
			{
				Id = "w1_golden",
				Name = "Golden Bat",
				Power = 1400,
				Price = 75000,
				Color = Color3.fromRGB(255, 200, 40),
			},
		},
		Balls = {
			{ Id = "w1_baseball", Name = "Baseball", Luck = 1.0, Price = 0, Color = Color3.fromRGB(245, 245, 240) },
			{ Id = "w1_tennis", Name = "Tennis Ball", Luck = 1.25, Price = 800, Color = Color3.fromRGB(210, 240, 60) },
			{ Id = "w1_glow", Name = "Glow Ball", Luck = 1.6, Price = 8000, Color = Color3.fromRGB(120, 255, 200) },
			{ Id = "w1_comet", Name = "Comet Ball", Luck = 2.0, Price = 40000, Color = Color3.fromRGB(255, 120, 40) },
		},
	},
	{
		Id = 2,
		Name = "Sandlot",
		BarSpeed = 1.15,
		EndDistance = 25000,
		UnlockCash = 100000,
		Theme = {
			Style = "Sandlot",
			Icon = "🧢", -- on its row in the Worlds panel
			Accent = Color3.fromRGB(245, 185, 30), -- yellow pitching machine
			Grass = Color3.fromRGB(214, 190, 130),
			Grass2 = Color3.fromRGB(200, 175, 115),
			Dirt = Color3.fromRGB(180, 130, 80),
			Wall = Color3.fromRGB(120, 90, 60),
		},
		Zones = {
			{ Min = 0, Odds = { Common = 85, Uncommon = 15 } },
			{ Min = 2500, Odds = { Common = 55, Uncommon = 35, Rare = 10 } },
			{ Min = 6000, Odds = { Uncommon = 50, Rare = 35, Epic = 15 } },
			{ Min = 11000, Odds = { Rare = 50, Epic = 35, Legendary = 14, Mythical = 1 } },
			{ Min = 17000, Odds = { Epic = 50, Legendary = 40, Mythical = 9.5, Secret = 0.5 } },
		},
		Bats = {
			{ Id = "w2_slugger", Name = "Slugger", Power = 3000, Price = 150000, Color = Color3.fromRGB(160, 60, 40) },
			{
				Id = "w2_titanium",
				Name = "Titanium Bat",
				Power = 6500,
				Price = 900000,
				Color = Color3.fromRGB(150, 160, 175),
			},
			{
				Id = "w2_thunder",
				Name = "Thunder Bat",
				Power = 13000,
				Price = 5000000,
				Color = Color3.fromRGB(90, 170, 255),
			},
			{
				Id = "w2_diamond",
				Name = "Diamond Bat",
				Power = 18000,
				Price = 25000000,
				Color = Color3.fromRGB(170, 240, 255),
			},
		},
		Balls = {
			{
				Id = "w2_leather",
				Name = "Leather Ball",
				Luck = 2.3,
				Price = 300000,
				Color = Color3.fromRGB(150, 90, 50),
			},
			{ Id = "w2_neon", Name = "Neon Ball", Luck = 2.7, Price = 3000000, Color = Color3.fromRGB(255, 50, 200) },
			{
				Id = "w2_meteor",
				Name = "Meteor Ball",
				Luck = 3.2,
				Price = 20000000,
				Color = Color3.fromRGB(255, 80, 0),
			},
		},
	},
	{
		Id = 3,
		Name = "Stadium",
		BarSpeed = 1.3,
		EndDistance = 300000,
		UnlockCash = 50000000,
		Theme = {
			Style = "Stadium",
			Icon = "🏟️", -- on its row in the Worlds panel
			Accent = Color3.fromRGB(60, 150, 255), -- LED ring on the pro machine
			Grass = Color3.fromRGB(40, 150, 60),
			Grass2 = Color3.fromRGB(30, 135, 50),
			Dirt = Color3.fromRGB(160, 100, 60),
			Wall = Color3.fromRGB(30, 60, 120),
		},
		Zones = {
			{ Min = 0, Odds = { Common = 85, Uncommon = 15 } },
			{ Min = 30000, Odds = { Common = 55, Uncommon = 35, Rare = 10 } },
			{ Min = 70000, Odds = { Uncommon = 50, Rare = 35, Epic = 15 } },
			{ Min = 130000, Odds = { Rare = 50, Epic = 35, Legendary = 14, Mythical = 1 } },
			{ Min = 200000, Odds = { Epic = 50, Legendary = 40, Mythical = 9.5, Secret = 0.5 } },
		},
		Bats = {
			{ Id = "w3_pro", Name = "Pro Bat", Power = 60000, Price = 60000000, Color = Color3.fromRGB(20, 20, 30) },
			{
				Id = "w3_plasma",
				Name = "Plasma Bat",
				Power = 130000,
				Price = 250000000,
				Color = Color3.fromRGB(200, 80, 255),
			},
			{
				Id = "w3_cosmic",
				Name = "Cosmic Bat",
				Power = 220000,
				Price = 1200000000,
				Color = Color3.fromRGB(60, 20, 120),
			},
		},
		Balls = {
			{
				Id = "w3_plasmaball",
				Name = "Plasma Ball",
				Luck = 3.8,
				Price = 120000000,
				Color = Color3.fromRGB(180, 100, 255),
			},
			{
				Id = "w3_galaxy",
				Name = "Galaxy Ball",
				Luck = 4.5,
				Price = 800000000,
				Color = Color3.fromRGB(40, 20, 90),
			},
		},
	},
	{
		Id = 4,
		Name = "Beach",
		BarSpeed = 1.4,
		EndDistance = 3000000,
		UnlockCash = 5000000000,
		Theme = {
			Style = "Beach",
			Icon = "🏖️", -- on its row in the Worlds panel
			Accent = Color3.fromRGB(40, 200, 220), -- turquoise machine
			Grass = Color3.fromRGB(230, 202, 146), -- the field is sand
			Grass2 = Color3.fromRGB(220, 192, 136),
			Dirt = Color3.fromRGB(214, 182, 124),
			Wall = Color3.fromRGB(40, 150, 190),
		},
		Zones = {
			{ Min = 0, Odds = { Common = 85, Uncommon = 15 } },
			{ Min = 300000, Odds = { Common = 55, Uncommon = 35, Rare = 10 } },
			{ Min = 700000, Odds = { Uncommon = 50, Rare = 35, Epic = 15 } },
			{ Min = 1300000, Odds = { Rare = 50, Epic = 35, Legendary = 14, Mythical = 1 } },
			{ Min = 2000000, Odds = { Epic = 50, Legendary = 40, Mythical = 9.5, Secret = 0.5 } },
		},
		Bats = {
			{
				Id = "w4_driftwood",
				Name = "Driftwood Bat",
				Power = 400000,
				Price = 4000000000,
				Color = Color3.fromRGB(190, 170, 140),
			},
			{
				Id = "w4_coral",
				Name = "Coral Bat",
				Power = 900000,
				Price = 20000000000,
				Color = Color3.fromRGB(255, 120, 100),
			},
			{
				Id = "w4_tsunami",
				Name = "Tsunami Bat",
				Power = 1600000,
				Price = 120000000000,
				Color = Color3.fromRGB(30, 140, 220),
			},
		},
		Balls = {
			{
				Id = "w4_beachball",
				Name = "Beach Ball",
				Luck = 5.2,
				Price = 2000000000,
				Color = Color3.fromRGB(250, 80, 70),
			},
			{
				Id = "w4_pearl",
				Name = "Pearl Ball",
				Luck = 6.5,
				Price = 15000000000,
				Color = Color3.fromRGB(245, 240, 235),
			},
			{
				Id = "w4_sunstone",
				Name = "Sunstone Ball",
				Luck = 8,
				Price = 80000000000,
				Color = Color3.fromRGB(255, 180, 40),
			},
		},
	},
} :: { WorldDef }

Worlds.ById = {} :: { [number]: WorldDef }
Worlds.Bats = {} :: { [string]: BatDef }
Worlds.Balls = {} :: { [string]: BallDef }

for _, world in Worlds.List do
	Worlds.ById[world.Id] = world
	for _, bat in world.Bats do
		bat.World = world.Id
		Worlds.Bats[bat.Id] = bat
	end
	for _, ball in world.Balls do
		ball.World = world.Id
		Worlds.Balls[ball.Id] = ball
	end
end

-- Test mode: everything costs $0 (see Config.TestMode).
if Config.TestMode then
	for _, world in Worlds.List do
		world.UnlockCash = 0
		for _, item in world.Bats do
			item.Price = 0
		end
		for _, item in world.Balls do
			item.Price = 0
		end
	end
end

Worlds.StartingBat = "w1_twig"
Worlds.StartingBall = "w1_baseball"

-- Index of the zone a distance falls into (1..#Zones). Distances past the end wall count as the last zone.
function Worlds.GetZoneIndex(world: WorldDef, distance: number): number
	local index = 1
	for i, zone in world.Zones do
		if distance >= zone.Min then
			index = i
		end
	end
	return index
end

function Worlds.GetZoneMax(world: WorldDef, index: number): number
	local nextZone = world.Zones[index + 1]
	return if nextZone then nextZone.Min else world.EndDistance
end

-- Feet -> studs from the plate (no clamping).
function Worlds.FeetToStuds(distance: number): number
	local a = Worlds.CompressionDistance
	return Worlds.StudsPerFootNear * a * math.log(1 + math.max(distance, 0) / a)
end

-- Z of the end wall (studs from the plate).
function Worlds.GetWallZ(world: WorldDef): number
	return Worlds.FeetToStuds(world.EndDistance)
end

-- The longest hit possible with this world's best bat: dead-center perfect with a maxed streak.
function Worlds.GetMaxDistance(world: WorldDef): number
	local best = 0
	for _, bat in world.Bats do
		best = math.max(best, bat.Power)
	end
	local s = Config.Swing
	return best * s.PerfectPowerMax * s.PerfectContactMax * (1 + s.StreakBonusMax)
end

-- Total length of the map (studs from the plate to the very end, past the wall).
function Worlds.GetMapLength(world: WorldDef): number
	local maxZ = Worlds.FeetToStuds(Worlds.GetMaxDistance(world))
	return math.max(Worlds.GetWallZ(world) + 150, math.ceil(maxZ * 1.05 + 60))
end

-- Z position (studs from the plate) where a ball that flew `distance` feet lands.
-- Only hits beyond the end of the map (e.g. a later world's bat in an early world) get clamped.
function Worlds.DistanceToStuds(world: WorldDef, distance: number): number
	return math.clamp(Worlds.FeetToStuds(distance), Worlds.MinLandZ, Worlds.GetMapLength(world) - 15)
end

-- Inverse of FeetToStuds (used for the live distance counter while the ball flies).
function Worlds.StudsToFeet(studs: number): number
	local a = Worlds.CompressionDistance
	return a * (math.exp(math.max(studs, 0) / (Worlds.StudsPerFootNear * a)) - 1)
end

--[[
	Batting layout (world space, relative to the batting position = where the batter's root part stands).
	The batter stands side-on like a real hitter: facing -X, left shoulder toward the pitching machine (+Z),
	and hits the ball out toward the field (+Z).
]]
-- Where the bat's sweet spot is in the Contact pose (computed from the R15 rig; see BatterAnimator).
Worlds.ContactOffset = Vector3.new(-5.24, -1.49, 3.53)
Worlds.PitchOffset = Vector3.new(0, 0.4, 20) -- pitching machine mouth, relative to the contact point

-- Seconds the ball is in the air (at full speed) for a landing at Z = landZ (studs from the plate).
function Worlds.GetFlightDuration(landZ: number): number
	local distanceStuds = landZ - Worlds.ContactOffset.Z
	return math.clamp(0.8 + distanceStuds / 550, 0.8, 4.5)
end

-- Timeline of one hit, shared by server (blocks the next swing) and client (animations, reveals).
-- Returns: seconds until the ball leaves the bat, until it lands, and until the next swing is allowed.
function Worlds.GetHitTimeline(landZ: number, perfect: boolean): (number, number, number)
	local s = Config.Swing
	local launch = s.ContactDelay + (if perfect then s.PerfectHitStop else 0)
	-- The first LaunchSlowMo seconds only cover SlowMoFactor of that time's worth of flight.
	local landing = launch + Worlds.GetFlightDuration(landZ) + s.LaunchSlowMo * (1 - s.SlowMoFactor)
	return launch, landing, landing + s.AfterLandingPause
end

-- How far along the pitch (0..1) the ball is `t` seconds after it was thrown (normal speed, then slow motion).
function Worlds.PitchProgress(t: number): number
	local s = Config.Swing
	local total, slowStart, f = s.ContactDelay, s.SlowMoStart, s.SlowMoFactor
	local speed = 1 / (slowStart + f * (total - slowStart))
	if t < slowStart then
		return math.max(t, 0) * speed
	end
	return math.min(slowStart * speed + (t - slowStart) * speed * f, 1)
end

-- Flight time (at full speed) covered `t` real seconds after launch (slow motion at first).
function Worlds.FlightTime(t: number): number
	local s = Config.Swing
	if t < s.LaunchSlowMo then
		return t * s.SlowMoFactor
	end
	return s.LaunchSlowMo * s.SlowMoFactor + (t - s.LaunchSlowMo)
end

function Worlds.GetOrigin(worldId: number): Vector3
	return Vector3.new((worldId - 1) * Worlds.WorldSpacing, 0, 0)
end

--[[
	Play area: where players can walk - the field and the space around the plates, up to the real
	barriers each world builds (fences, the house, the backstop, the padded walls and nets in front of
	the stands; the outfield wall at the front). The server puts anyone who still ends up outside it
	(or falls) back on their plate (BoundaryService). Relative to the world's origin.
]]
local PLAY_AREAS = {
	Backyard = { Half = 75, Back = -60 }, -- side fences; the family house (and fences beside it) behind
	Sandlot = { Half = 75, Back = -44 }, -- chain-link side fences; the backstop behind the plates
	Stadium = { Half = 99, Back = -49 }, -- walls + netting in front of the side stands and behind home
	Beach = { Half = 75, Back = -45 }, -- bamboo fences on the sides and behind the plates
}

function Worlds.GetPlayArea(world: WorldDef): (number, number, number, number)
	local area = PLAY_AREAS[world.Theme.Style or ""] or { Half = Worlds.FieldWidth / 2, Back = -45 }
	return -area.Half, area.Half, area.Back, Worlds.GetWallZ(world)
end

-- True if `position` is inside the world's play area (with some leeway), and not below the ground.
function Worlds.IsInPlayArea(world: WorldDef, position: Vector3, leeway: number?): boolean
	local m = leeway or 0
	local rel = position - Worlds.GetOrigin(world.Id)
	local x0, x1, z0, z1 = Worlds.GetPlayArea(world)
	return rel.Y > -12 and rel.X >= x0 - m and rel.X <= x1 + m and rel.Z >= z0 - m and rel.Z <= z1 + m
end

-- Where a player in `lane` stands to bat: side-on, facing -X (left shoulder toward the pitch).
function Worlds.GetBattingCFrame(worldId: number, lane: number): CFrame
	local x = (lane - (Worlds.LaneCount + 1) / 2) * Worlds.LaneSpacing + 2
	local pos = Worlds.GetOrigin(worldId) + Vector3.new(x, 3, -2)
	return CFrame.lookAt(pos, pos + Vector3.new(-1, 0, 0))
end

return Worlds
