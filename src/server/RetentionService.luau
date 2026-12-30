--[[
	RetentionService: daily rewards, daily quests, rebirths (rules in Shared/Retention.luau).

	Data (DataService): Daily = { LastDay, Streak }, Quests = { Day, List = { { Kind, Target, Reward,
	Progress, Claimed } } }, Rebirths, Boosts = { LuckUntil }.
	Quest progress comes from the game: RetentionService.Progress(player, data, kind, amount) is called
	by SwingService (Swings, Perfects, Distance), PetService (Pets, RarePet, EpicPet, Sell).
]]

local Shared = game.ReplicatedStorage.Shared
local Worlds = require(Shared.Worlds)
local Pets = require(Shared.Pets)
local Format = require(Shared.Format)
local Retention = require(Shared.Retention)
local Remotes = require(Shared.Remotes)

local Stats = require(script.Parent.Stats)

local RetentionService = {}

local function give(data, cash: number)
	data.Cash += cash
	data.TotalEarned += cash
end

----------------------------------------------------------------------
-- Quests
----------------------------------------------------------------------

-- Makes today's three quests if the day changed. Same player + same day = same quests.
function RetentionService.EnsureQuests(player: Player, data)
	local today = Retention.Today()
	if data.Quests.Day == today and #data.Quests.List > 0 then
		return
	end
	local rng = Random.new(player.UserId * 31 + today)
	local kinds = table.clone(Retention.QuestKinds)
	local world = Worlds.ById[data.CurrentWorld] or Worlds.ById[1]
	local income = Stats.GetIncome(player, data)
	local list = {}
	for slot = 1, 3 do
		local kind = table.remove(kinds, rng:NextInteger(1, #kinds))
		local hard = slot == 3 -- the third quest is the harder version
		local target
		if kind.WorldShare then
			local share = kind.WorldShare[if hard then 2 else 1]
			target = math.max(10, math.floor(world.EndDistance * share / 10) * 10)
		else
			local targets = kind.Targets :: { number }
			target = targets[math.min(if hard then 2 else 1, #targets)]
		end
		local minutes = kind.Minutes * (if hard then 1.5 else 1)
		table.insert(list, {
			Kind = kind.Id,
			Target = target,
			Reward = math.max(kind.MinCash, math.floor(income * 60 * minutes)),
			Progress = 0,
			Claimed = false,
		})
	end
	data.Quests = { Day = today, List = list }
end

-- Adds progress to every unclaimed quest of `kindId`. For "Distance" the amount is the hit's
-- distance (progress = best so far); for the others it's a count.
function RetentionService.Progress(player: Player, data, kindId: string, amount: number)
	RetentionService.EnsureQuests(player, data)
	for _, quest in data.Quests.List do
		if quest.Kind == kindId and not quest.Claimed and quest.Progress < quest.Target then
			if kindId == "Distance" then
				quest.Progress = math.max(quest.Progress, amount)
			else
				quest.Progress += amount
			end
			if quest.Progress >= quest.Target then
				quest.Progress = quest.Target
				Remotes.Notify:FireClient(player, "📜 Quest complete! Claim your reward in Quests.", "Success")
			end
		end
	end
end

-- A pet was found: counts for "Pets" and the rarity quests.
function RetentionService.PetFound(player: Player, data, def: Pets.PetDef)
	RetentionService.Progress(player, data, "Pets", 1)
	local order = Pets.RarityOrder[def.Rarity]
	if order >= Pets.RarityOrder.Rare then
		RetentionService.Progress(player, data, "RarePet", 1)
	end
	if order >= Pets.RarityOrder.Epic then
		RetentionService.Progress(player, data, "EpicPet", 1)
	end
end

function RetentionService.ClaimQuest(player: Player, data, index: number): (boolean, string?)
	RetentionService.EnsureQuests(player, data)
	local quest = data.Quests.List[index]
	if not quest then
		return false, "No such quest"
	end
	if quest.Claimed then
		return false, "Already claimed"
	end
	if quest.Progress < quest.Target then
		return false, "Not finished yet"
	end
	quest.Claimed = true
	give(data, quest.Reward)
	return true, "Quest reward: +" .. Format.Cash(quest.Reward)
end

----------------------------------------------------------------------
-- Daily rewards
----------------------------------------------------------------------

function RetentionService.ClaimDaily(player: Player, data): (boolean, string?)
	local today = Retention.Today()
	local day, canClaim = Retention.NextDaily(data.Daily, today)
	if not canClaim then
		return false, "Come back tomorrow for your next reward!"
	end
	local cash = Retention.DailyCash(day, Stats.GetIncome(player, data))
	give(data, cash)
	data.Daily = { LastDay = today, Streak = day }
	local message = ("Day %d reward: +%s"):format(day, Format.Cash(cash))
	if day == Retention.Daily.LuckBoostDay then
		local now = os.time()
		data.Boosts.LuckUntil = math.max(data.Boosts.LuckUntil, now) + Retention.Daily.LuckBoostMinutes * 60
		message ..= (" and x%d luck for %d minutes!"):format(Retention.LuckBoost, Retention.Daily.LuckBoostMinutes)
	end
	return true, message
end

----------------------------------------------------------------------
-- Rebirth
----------------------------------------------------------------------

function RetentionService.Rebirth(_player: Player, data): (boolean, string?)
	local rules = Retention.Rebirth
	if not table.find(data.UnlockedWorlds, rules.RequiredWorld) then
		return false, ("Unlock World %d first!"):format(rules.RequiredWorld)
	end
	local cost = Retention.RebirthCost(data.Rebirths)
	if data.Cash < cost then
		return false, ("You need %s to rebirth."):format(Format.Cash(cost))
	end
	data.Rebirths += 1
	data.Cash = 0
	data.CurrentWorld = 1
	data.UnlockedWorlds = { 1 }
	data.OwnedBats = { [Worlds.StartingBat] = true }
	data.EquippedBat = Worlds.StartingBat
	data.OwnedBalls = { [Worlds.StartingBall] = true }
	data.EquippedBall = Worlds.StartingBall
	data.BestDistance = {}
	return true,
		("REBIRTH %d! Your pets now earn x%.1f forever."):format(data.Rebirths, 1 + data.Rebirths * rules.CashBonus)
end

return RetentionService
