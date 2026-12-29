--[[
	Config
	All the tuning numbers for the game live here so you can balance without touching logic.
]]

local Config = {}

-- Name of the DataStore. Change the version suffix to wipe everyone's data during testing.
Config.DataStoreName = "BaseballSim_PlayerData_v1"

-- In Roblox Studio: pretend the player owns every gamepass (so you can test them before creating real ones).
-- You can also toggle passes one by one from the Store panel while in Studio.
Config.StudioGiveAllPasses = false

--[[
	Gamepasses.
	1. Create each gamepass on the Roblox Creator Dashboard.
	2. Paste its ID into `Id` below. An ID of 0 means "not created yet" (nobody owns it, purchase button is disabled).
	`PriceHint` is only displayed in the UI; the real price is set on the Roblox website.
]]
Config.GamePasses = {
	DoubleCash = {
		Id = 0,
		Name = "2x Cash",
		Description = "Your pets earn double cash. Forever.",
		PriceHint = 299,
		Order = 1,
	},
	AutoSwing = {
		Id = 0,
		Name = "Auto Swing",
		Description = "Swings for you, even while AFK. Always gets 'Good' contact, so skilled swings still hit farther.",
		PriceHint = 199,
		Order = 2,
	},
	Lucky = {
		Id = 0,
		Name = "Lucky",
		Description = "x1.5 luck: better chance of rare pets on every hit.",
		PriceHint = 249,
		Order = 3,
	},
	SuperLucky = {
		Id = 0,
		Name = "Super Lucky",
		Description = "x2 luck (stacks with Lucky for x3).",
		PriceHint = 599,
		Order = 4,
	},
	ExtraSlots = {
		Id = 0,
		Name = "+3 Pet Slots",
		Description = "Equip 3 more pets at once.",
		PriceHint = 249,
		Order = 5,
	},
	GlovesI = {
		Id = 0,
		Name = "Batting Gloves",
		Description = "Swing bars move 15% slower.",
		PriceHint = 149,
		Order = 6,
	},
	GlovesII = {
		Id = 0,
		Name = "Pro Batting Gloves",
		Description = "Swing bars move 30% slower.",
		PriceHint = 399,
		Order = 7,
	},
}

Config.Swing = {
	-- Power bar: goes up 0 -> 1 and back down 1 -> 0 (ping-pong). Full up-and-down trips per second.
	-- (It used to snap from full straight to 0, so a click a few milliseconds late at the top gave ~0 power.)
	PowerCyclesPerSecond = 0.42,
	-- Aim lines: sweep from one edge of the ball to the other and back. Full round trips per second.
	AimCyclesPerSecond = 0.5,

	-- Power: clicking at >= this fill counts as PERFECT power.
	PerfectPowerThreshold = 0.94,
	PerfectPowerMultiplier = 1.1,
	MinPowerMultiplier = 0.15, -- the worst power click still gives this much

	-- Contact: distance of the crosshair from the ball center (0 = center, 1 = edge).
	PerfectContactRadius = 0.15,
	PerfectContactMultiplier = 1.5,
	GreatContactRadius = 0.35,
	GoodContactRadius = 0.65,
	ContactFloor = 0.2, -- the worst contact still gives this much (never a foul!)

	-- Combo: consecutive PERFECT contacts add +10% distance each, up to +100%.
	StreakBonusPerHit = 0.1,
	StreakBonusMax = 1.0,

	-- Gloves slow the bars down (multiplier on speed).
	GlovesISpeed = 0.85,
	GlovesIISpeed = 0.7,

	-- Anti-exploit / flow
	MinClickGap = 0.08, -- seconds between clicks the server accepts
	MaxSwingDuration = 20, -- a swing that isn't finished in this many seconds is cancelled
	Cooldown = 0.35, -- seconds between swings

	-- Auto Swing gamepass
	AutoSwingInterval = 2.5,
	AutoPowerMultiplier = 0.85,
	AutoContactMultiplier = 0.55, -- "Good" contact
}

Config.Economy = {
	BaseEquipSlots = 3,
	ExtraSlotsAmount = 3,
	InventoryCap = 100,
	-- A sold pet gives this many seconds of its own income.
	SellSeconds = 45,
	-- Offline earnings
	OfflineCapSeconds = 2 * 60 * 60,
	OfflineRate = 1.0, -- 1.0 = pets earn the full amount while offline
	OfflineMinSeconds = 60, -- don't bother reporting tiny offline gains
}

Config.Luck = {
	Lucky = 1.5,
	SuperLucky = 2,
}

return Config
