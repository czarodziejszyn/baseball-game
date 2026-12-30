--[[
	Stats
	Derived numbers (income, luck, slots...) and syncing the player's state to their client.
]]

local RunService = game:GetService("RunService")

local Shared = game.ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Pets = require(Shared.Pets)
local Worlds = require(Shared.Worlds)
local Remotes = require(Shared.Remotes)
local Retention = require(Shared.Retention)

local DataService = require(script.Parent.DataService)
local GamepassService = require(script.Parent.GamepassService)

local Stats = {}

function Stats.GetEquipSlots(player: Player): number
	local slots = Config.Economy.BaseEquipSlots
	if GamepassService.Owns(player, "ExtraSlots") then
		slots += Config.Economy.ExtraSlotsAmount
	end
	return slots
end

function Stats.GetInventoryCap(_player: Player): number
	return Config.Economy.InventoryCap
end

-- Gamepass x rebirths x completed pet-index worlds.
function Stats.GetCashMultiplier(player: Player): number
	local pass = if GamepassService.Owns(player, "DoubleCash") then 2 else 1
	local data = DataService.Get(player)
	if not data then
		return pass
	end
	return pass * Retention.CashMultiplier(data.Rebirths or 0, data.PetIndex or {})
end

function Stats.GetLuck(player: Player, data): number
	local ball = Worlds.Balls[data.EquippedBall]
	local luck = if ball then ball.Luck else 1
	if GamepassService.Owns(player, "Lucky") then
		luck *= Config.Luck.Lucky
	end
	if GamepassService.Owns(player, "SuperLucky") then
		luck *= Config.Luck.SuperLucky
	end
	if data.Boosts and os.time() < data.Boosts.LuckUntil then
		luck *= Retention.LuckBoost -- daily reward / luck potion
	end
	return luck
end

function Stats.GetBarSpeedMultiplier(player: Player): number
	if GamepassService.Owns(player, "GlovesII") then
		return Config.Swing.GlovesIISpeed
	elseif GamepassService.Owns(player, "GlovesI") then
		return Config.Swing.GlovesISpeed
	end
	return 1
end

function Stats.GetIncome(player: Player, data): number
	local byUid = {}
	for _, pet in data.Pets do
		byUid[pet.Uid] = pet
	end
	local total = 0
	local slots = Stats.GetEquipSlots(player)
	for i, uid in data.Equipped do
		if i > slots then
			break
		end
		local pet = byUid[uid]
		local def = pet and Pets.ById[pet.Id]
		if def then
			total += def.Income
		end
	end
	return total * Stats.GetCashMultiplier(player)
end

function Stats.GetSellValue(player: Player, petId: string): number
	local def = Pets.ById[petId]
	if not def then
		return 0
	end
	return math.floor(def.Income * Config.Economy.SellSeconds * Stats.GetCashMultiplier(player))
end

-- Daily reward state for the UI: next streak day, whether it can be claimed, and the 7 rewards.
local function dailyInfo(player: Player, data)
	local today = Retention.Today()
	local day, canClaim = Retention.NextDaily(data.Daily, today)
	local income = Stats.GetIncome(player, data)
	local rewards = {}
	for d = 1, 7 do
		rewards[d] = Retention.DailyCash(d, income)
	end
	return { Day = day, CanClaim = canClaim, Rewards = rewards, SecondsToReset = (today + 1) * 86400 - os.time() }
end

function Stats.BuildSnapshot(player: Player)
	local data = DataService.Get(player)
	if not data then
		return nil
	end
	return {
		Cash = data.Cash,
		CurrentWorld = data.CurrentWorld,
		UnlockedWorlds = data.UnlockedWorlds,
		OwnedBats = data.OwnedBats,
		EquippedBat = data.EquippedBat,
		OwnedBalls = data.OwnedBalls,
		EquippedBall = data.EquippedBall,
		Pets = data.Pets,
		Equipped = data.Equipped,
		AutoSell = data.AutoSell,
		AutoSwing = data.AutoSwing,
		BestDistance = data.BestDistance,
		PetIndex = data.PetIndex,
		Stats = data.Stats,
		Passes = GamepassService.GetOwned(player),
		Slots = Stats.GetEquipSlots(player),
		InventoryCap = Stats.GetInventoryCap(player),
		Luck = Stats.GetLuck(player, data),
		Income = Stats.GetIncome(player, data),
		CashMultiplier = Stats.GetCashMultiplier(player),
		BarSpeed = Stats.GetBarSpeedMultiplier(player),
		IsStudio = RunService:IsStudio(),
		TestMode = Config.TestMode,
		TestTools = Config.TestToolsEnabled(),
		-- retention
		Daily = dailyInfo(player, data),
		Quests = data.Quests.List,
		Rebirths = data.Rebirths,
		RebirthCost = Retention.RebirthCost(data.Rebirths),
		IndexComplete = Retention.CompletedIndexWorlds(data.PetIndex),
		LuckBoostLeft = math.max(0, data.Boosts.LuckUntil - os.time()),
		TutorialDone = data.TutorialDone == true,
	}
end

-- Cheap update for the cash counter (called every second by the income loop).
function Stats.UpdateCash(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	player:SetAttribute("Cash", data.Cash)
	local leaderstats = player:FindFirstChild("leaderstats")
	local cash = leaderstats and leaderstats:FindFirstChild("Cash")
	if cash then
		cash.Value = data.Cash
	end
end

-- Full sync: call after anything other than cash changes.
function Stats.Sync(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	Stats.UpdateCash(player)
	player:SetAttribute("Income", Stats.GetIncome(player, data))

	-- Equipped pet ids (comma separated) so every client can draw everyone's pets.
	local byUid = {}
	for _, pet in data.Pets do
		byUid[pet.Uid] = pet.Id
	end
	local ids = {}
	local slots = Stats.GetEquipSlots(player)
	for i, uid in data.Equipped do
		if i > slots then
			break
		end
		if byUid[uid] then
			table.insert(ids, byUid[uid])
		end
	end
	player:SetAttribute("EquippedPets", table.concat(ids, ","))
	player:SetAttribute("EquippedBat", data.EquippedBat)

	local leaderstats = player:FindFirstChild("leaderstats")
	local best = leaderstats and leaderstats:FindFirstChild("Best")
	if best then
		best.Value = math.floor(data.BestDistance[tostring(data.CurrentWorld)] or 0)
	end

	Remotes.State:FireClient(player, Stats.BuildSnapshot(player))
end

function Stats.CreateLeaderstats(player: Player)
	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"
	local cash = Instance.new("NumberValue")
	cash.Name = "Cash"
	cash.Parent = folder
	local best = Instance.new("IntValue")
	best.Name = "Best"
	best.Parent = folder
	folder.Parent = player
end

return Stats
