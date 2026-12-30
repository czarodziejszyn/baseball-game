--[[
	Config
	All the tuning numbers for the game live here so you can balance without touching logic.
]]

local RunService = game:GetService("RunService")

local Config = {}

--[[
	TEST MODE - for testing only. !!! Set to false before releasing the game !!!
	When true:
	  - every bat, ball and world unlock costs $0 (you still have to hit past the wall to unlock a world)
	  - gamepasses in the Store can be switched on/off for free
	  - the Store has "+$1M / +$1B" cash buttons
	This also works in a published game (so friends can test with you), unlike the Studio-only tools.
]]
Config.TestMode = false -- off for the release build (Studio keeps its test tools; flip to true for free test servers)

-- Test tools (free gamepass toggles, cash buttons) are available in test mode and always in Studio.
function Config.TestToolsEnabled(): boolean
	return Config.TestMode or RunService:IsStudio()
end

-- Name of the DataStore. Change the version suffix to wipe everyone's data during testing.
-- Test mode and Studio automatically use their own stores ("..._TestMode", "..._Studio"), see DataService.
Config.DataStoreName = "BaseballSim_PlayerData_v2" -- v1 got test-mode cash mixed in; v2 = clean real saves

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
		Id = 2135036144,
		Icon = "💵", -- until Roblox sends the real picture
		Name = "2x Cash",
		Description = "Your pets earn double cash. Forever.",
		PriceHint = 299,
		Order = 1,
	},
	AutoSwing = {
		Id = 2135120078,
		Icon = "🔁", -- until Roblox sends the real picture
		Name = "Auto Swing",
		Description = "Swings for you, even while AFK. Always gets 'Good' contact, so skilled swings still hit farther.",
		PriceHint = 199,
		Order = 2,
	},
	Lucky = {
		Id = 2135722506,
		Icon = "🍀", -- until Roblox sends the real picture
		Name = "Lucky",
		Description = "x1.5 luck: better chance of rare pets on every hit.",
		PriceHint = 249,
		Order = 3,
	},
	SuperLucky = {
		Id = 2135199547,
		Icon = "🌟", -- until Roblox sends the real picture
		Name = "Super Lucky",
		Description = "x2 luck (stacks with Lucky for x3).",
		PriceHint = 599,
		Order = 4,
	},
	ExtraSlots = {
		Id = 2135273414,
		Icon = "🐾", -- until Roblox sends the real picture
		Name = "+3 Pet Slots",
		Description = "Equip 3 more pets at once.",
		PriceHint = 249,
		Order = 5,
	},
	GlovesI = {
		Id = 2135277506,
		Icon = "🧤", -- until Roblox sends the real picture
		Name = "Batting Gloves",
		Description = "Swing bars move 15% slower.",
		PriceHint = 149,
		Order = 6,
	},
	GlovesII = {
		Id = 2135243641,
		Icon = "🥊", -- until Roblox sends the real picture
		Name = "Pro Batting Gloves",
		Description = "Swing bars move 30% slower.",
		PriceHint = 399,
		Order = 7,
	},
}

--[[
	Developer products (Robux, can be bought again and again).
	1. Creator Dashboard -> your experience -> Monetization -> Developer Products -> create each one.
	2. Paste its ID into `Id` below (0 = not created yet: the Store says so instead of prompting).
	Cash packs give `Minutes` of the player's current pet income (at least `MinCash`).
]]
Config.DevProducts = {
	CashSmall = {
		Id = 3756269334,
		Icon = "💰", -- until Roblox sends the real picture
		Name = "Pile of Cash",
		Description = "30 minutes of your pets' earnings, right now (at least $5K).",
		Minutes = 30,
		MinCash = 5000,
		PriceHint = 49,
		Order = 1,
	},
	CashBig = {
		Id = 3756268860,
		Icon = "🏦", -- until Roblox sends the real picture
		Name = "Vault of Cash",
		Description = "3 hours of your pets' earnings, right now (at least $50K).",
		Minutes = 180,
		MinCash = 50000,
		PriceHint = 199,
		Order = 2,
	},
	LuckPotion = {
		Id = 3756269650,
		Icon = "🧪", -- until Roblox sends the real picture
		Name = "Luck Potion",
		Description = "x2 luck for 30 minutes (more potions = more time).",
		LuckMinutes = 30,
		PriceHint = 99,
		Order = 3,
	},
}

Config.Swing = {
	-- Power bar: goes up 0 -> 1 and back down 1 -> 0 (ping-pong). Full up-and-down trips per second.
	-- (It used to snap from full straight to 0, so a click a few milliseconds late at the top gave ~0 power.)
	PowerCyclesPerSecond = 0.45,
	-- Aim lines: sweep from one edge of the ball to the other and back. Full round trips per second.
	AimCyclesPerSecond = 0.55,

	-- Power: clicking at >= this fill counts as PERFECT power.
	-- Inside the perfect zone, closer to the very top = more (PerfectPowerMin at the edge, PerfectPowerMax at the top).
	PerfectPowerThreshold = 0.96,
	PerfectPowerMin = 1.05,
	PerfectPowerMax = 1.15,
	MinPowerMultiplier = 0.15, -- the worst power click still gives this much

	-- Contact: distance of the crosshair from the ball center (0 = center, 1 = edge).
	-- Inside the perfect ring, closer to the exact center = more (PerfectContactMin at the ring, Max dead center).
	PerfectContactRadius = 0.12,
	PerfectContactMin = 1.4,
	PerfectContactMax = 1.6,
	GreatContactRadius = 0.35,
	GoodContactRadius = 0.65,
	ContactFloor = 0.2, -- the worst contact still gives this much (never a foul!)

	-- Combo streak: only a full PERFECT (perfect power AND perfect contact) continues it.
	-- Each streak hit adds +10% distance (up to +100%)...
	StreakBonusPerHit = 0.1,
	StreakBonusMax = 1.0,
	-- ...but also makes the bars faster for the next swing (+7% per hit, up to +70%).
	StreakSpeedUpPerHit = 0.07,
	StreakSpeedUpMax = 0.7,

	-- Gloves slow the bars down (multiplier on speed).
	GlovesISpeed = 0.85,
	GlovesIISpeed = 0.7,

	-- Hit sequence timing (seconds). The next swing is only possible after the ball has landed.
	-- The pitching machine throws the ball; it flies at normal speed, then goes into slow motion
	-- near the bat (SlowMoStart seconds into the pitch), gets hit, and leaves the bat in slow motion.
	ContactDelay = 1.2, -- from the 3rd click until the bat meets the ball (= length of the pitch)
	SlowMoStart = 0.6, -- seconds into the pitch when slow motion starts
	SlowMoFactor = 0.25, -- slow motion speed (0.25 = 4x slower)
	LaunchSlowMo = 0.4, -- real seconds the ball leaves the bat in slow motion before full speed
	PerfectHitStop = 0.15, -- extra freeze at contact on a PERFECT hit
	AfterLandingPause = 0.25,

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
