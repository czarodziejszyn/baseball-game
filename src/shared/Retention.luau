--[[
	Retention: the rules for daily rewards, quests, rebirths and the pet index, shared by the server
	(which decides) and the client (which shows them). Tuning numbers are at the top.
]]

local Worlds = require(script.Parent.Worlds)
local Pets = require(script.Parent.Pets)

local Retention = {}

----------------------------------------------------------------------
-- Tuning
----------------------------------------------------------------------

-- Daily reward for day 1..7 of a streak: the bigger of MinCash and Minutes of the player's income.
-- Day 7 also gives a luck boost. Missing a day starts the streak over.
Retention.Daily = {
	Minutes = { 2, 4, 6, 8, 12, 16, 25 },
	MinCash = { 200, 400, 800, 1500, 3000, 6000, 12000 },
	LuckBoostDay = 7,
	LuckBoostMinutes = 15,
}

Retention.LuckBoost = 2 -- luck multiplier while a boost is active

-- Rebirth: needs World `RequiredWorld` unlocked and `Cost` cash. Resets cash, bats, balls, worlds and
-- best distances; keeps pets, the index, gamepasses. Every rebirth: +CashBonus income forever.
Retention.Rebirth = {
	RequiredWorld = 3,
	BaseCost = 2e9,
	CostGrowth = 2.5,
	CashBonus = 0.5,
}

-- Finding every pet of a world gives a permanent cash bonus.
Retention.IndexBonusPerWorld = 0.1

-- Quests: three a day, picked from these kinds. Targets can depend on the player's world.
-- Reward = the bigger of MinCash and Minutes of the player's income when the quests were made.
export type QuestKind = {
	Id: string,
	Text: string, -- %s = target (formatted by the client)
	Icon: string, -- shown on the quest's row
	Targets: { number }?, -- fixed targets (easy, hard)
	WorldShare: { number }?, -- target = this share of the world's end-wall distance (feet)
	Rarity: string?,
	Minutes: number,
	MinCash: number,
}
Retention.QuestKinds = {
	{ Id = "Swings", Icon = "⚾", Text = "Swing %s times", Targets = { 15, 30 }, Minutes = 5, MinCash = 300 },
	{ Id = "Perfects", Icon = "⭐", Text = "Get %s PERFECT hits", Targets = { 3, 6 }, Minutes = 8, MinCash = 500 },
	{
		Id = "Distance",
		Icon = "📏",
		Text = "Hit a ball %s",
		WorldShare = { 0.25, 0.45 },
		Minutes = 8,
		MinCash = 500,
	},
	{ Id = "Pets", Icon = "🐾", Text = "Find %s pets", Targets = { 10, 20 }, Minutes = 6, MinCash = 400 },
	{
		Id = "RarePet",
		Icon = "💎",
		Text = "Find a Rare (or better) pet",
		Targets = { 1 },
		Rarity = "Rare",
		Minutes = 8,
		MinCash = 600,
	},
	{
		Id = "EpicPet",
		Icon = "🔮",
		Text = "Find an Epic (or better) pet",
		Targets = { 1 },
		Rarity = "Epic",
		Minutes = 14,
		MinCash = 1500,
	},
	{ Id = "Sell", Icon = "💰", Text = "Sell %s pets", Targets = { 5, 12 }, Minutes = 4, MinCash = 300 },
} :: { QuestKind }

Retention.QuestKindById = {} :: { [string]: QuestKind }
for _, kind in Retention.QuestKinds do
	Retention.QuestKindById[kind.Id] = kind
end

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------

-- The UTC day number (days since 1970): daily things reset when it changes.
function Retention.Today(now: number?): number
	return math.floor((now or os.time()) / 86400)
end

function Retention.DailyCash(day: number, income: number): number
	local i = math.clamp(day, 1, 7)
	return math.max(Retention.Daily.MinCash[i], math.floor(income * 60 * Retention.Daily.Minutes[i]))
end

-- Which streak day the next claim would be (1..7), and whether it can be claimed now.
function Retention.NextDaily(daily: { LastDay: number, Streak: number }, today: number): (number, boolean)
	if daily.LastDay == today then
		return math.clamp(daily.Streak, 1, 7), false -- already claimed today (shows today's day)
	end
	local continues = daily.LastDay == today - 1
	local nextDay = if continues then (daily.Streak % 7) + 1 else 1
	return nextDay, true
end

function Retention.RebirthCost(rebirths: number): number
	return Retention.Rebirth.BaseCost * Retention.Rebirth.CostGrowth ^ rebirths
end

-- Worlds whose pets are all found.
function Retention.CompletedIndexWorlds(petIndex: { [string]: boolean }): { number }
	local done = {}
	for _, world in Worlds.List do
		local all, found = 0, 0
		for id, def in Pets.ById do
			if def.World == world.Id then
				all += 1
				if petIndex[id] then
					found += 1
				end
			end
		end
		if all > 0 and found == all then
			table.insert(done, world.Id)
		end
	end
	return done
end

-- Permanent cash multiplier from rebirths and completed index worlds (gamepasses not included).
function Retention.CashMultiplier(rebirths: number, petIndex: { [string]: boolean }): number
	return (1 + rebirths * Retention.Rebirth.CashBonus)
		* (1 + #Retention.CompletedIndexWorlds(petIndex) * Retention.IndexBonusPerWorld)
end

return Retention
