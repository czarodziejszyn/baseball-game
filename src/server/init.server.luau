--[[
	Server entry point.
	Starts every service, handles players joining/leaving, and routes UI actions from the client.
]]

local Players = game:GetService("Players")

local Shared = game.ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local Remotes = require(Shared.Remotes)

local DataService = require(script.DataService)
local GamepassService = require(script.GamepassService)
local Stats = require(script.Stats)
local PetService = require(script.PetService)
local ShopService = require(script.ShopService)
local WorldService = require(script.WorldService)
local SwingService = require(script.SwingService)
local IncomeService = require(script.IncomeService)
local MapBuilder = require(script.MapBuilder)
local BoundaryService = require(script.BoundaryService)
local RetentionService = require(script.RetentionService)
local LeaderboardService = require(script.LeaderboardService)
local ProductService = require(script.ProductService)

if Config.TestMode then
	warn("[BaseballSim] TEST MODE is ON: everything is free. Set Config.TestMode = false before releasing!")
end

MapBuilder.Build()
DataService.Start()
GamepassService.Start()
SwingService.Start()
IncomeService.Start()
BoundaryService.Start()
LeaderboardService.Start()
ProductService.Start()

GamepassService.OnChanged(function(player)
	if DataService.Get(player) then
		Stats.Sync(player)
		WorldService.UpdateGloves(player)
	end
end)

----------------------------------------------------------------------
-- Players
----------------------------------------------------------------------

local function onCharacterAdded(player: Player, character: Model)
	if not DataService.Get(player) then
		return -- will be placed once data loads
	end
	character:WaitForChild("HumanoidRootPart", 10)
	task.wait() -- let the default spawn finish first
	WorldService.TeleportToPlate(player)
	WorldService.UpdateBat(player)
	WorldService.UpdateGloves(player)
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)

	local data = DataService.Load(player)
	if not player.Parent then
		DataService.Release(player) -- left while loading (CanSave is only true if loading succeeded)
		return
	end

	GamepassService.Load(player) -- can take a few seconds once real gamepass IDs are set
	if not player.Parent then
		-- Left while we were checking gamepasses: PlayerRemoving already cleaned up, so don't
		-- hand out a lane (it would stay taken until the server restarts).
		GamepassService.Release(player)
		return
	end
	PetService.Sanitize(player, data)
	RetentionService.EnsureQuests(player, data)
	Stats.CreateLeaderstats(player)
	WorldService.AssignLane(player)
	IncomeService.GiveOfflineEarnings(player, data)
	Stats.Sync(player)

	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

Players.PlayerRemoving:Connect(function(player)
	SwingService.Release(player)
	WorldService.ReleaseLane(player)
	DataService.Release(player)
	GamepassService.Release(player)
end)

Remotes.GetState.OnServerInvoke = function(player)
	return Stats.BuildSnapshot(player)
end

----------------------------------------------------------------------
-- UI actions (client -> server). Every argument is validated here.
----------------------------------------------------------------------

local function str(x): string?
	return if type(x) == "string" and #x < 64 then x else nil
end
local function num(x): number?
	return if type(x) == "number" and x == x then x else nil
end

local Actions = {}

function Actions.BuyBat(player, data, id)
	return ShopService.BuyBat(player, data, str(id) or "")
end
function Actions.EquipBat(player, data, id)
	return ShopService.EquipBat(player, data, str(id) or "")
end
function Actions.BuyBall(player, data, id)
	return ShopService.BuyBall(player, data, str(id) or "")
end
function Actions.EquipBall(player, data, id)
	return ShopService.EquipBall(player, data, str(id) or "")
end
-- Changing worlds cancels an unfinished swing (its bars were set up for the old world).
function Actions.UnlockWorld(player, data, worldId)
	local ok, message = ShopService.UnlockWorld(player, data, num(worldId) or 0)
	if ok then
		SwingService.CancelSwing(player)
	end
	return ok, message
end
function Actions.Travel(player, data, worldId)
	local ok, message = ShopService.Travel(player, data, num(worldId) or 0)
	if ok then
		SwingService.CancelSwing(player)
	end
	return ok, message
end
function Actions.EquipPet(player, data, uid)
	return PetService.Equip(player, data, str(uid) or "")
end
function Actions.UnequipPet(player, data, uid)
	return PetService.Unequip(player, data, str(uid) or "")
end
function Actions.SellPet(player, data, uid)
	local ok, value = PetService.Sell(player, data, str(uid) or "")
	if ok then
		return true, "Sold for " .. Format.Cash(value)
	end
	return ok, value
end
function Actions.SellAllUnequipped(player, data)
	local _, total, count = PetService.SellAllUnequipped(player, data)
	return true, ("Sold %d pets for %s"):format(count, Format.Cash(total))
end
function Actions.EquipBest(player, data)
	return PetService.EquipBest(player, data)
end
function Actions.SetAutoSell(player, data, rarity, enabled)
	return PetService.SetAutoSell(player, data, str(rarity) or "", enabled == true)
end
function Actions.SetAutoSwing(player, data, enabled)
	return SwingService.SetAutoSwing(player, data, enabled == true)
end
function Actions.CancelSwing(player)
	SwingService.CancelSwing(player)
	return true
end
function Actions.ReturnToPlate(player)
	WorldService.TeleportToPlate(player)
	return true
end

-- Retention: daily reward, quests, rebirth
function Actions.ClaimDaily(player, data)
	return RetentionService.ClaimDaily(player, data)
end
function Actions.ClaimQuest(player, data, index)
	return RetentionService.ClaimQuest(player, data, math.floor(num(index) or 0))
end
function Actions.Rebirth(player, data)
	local ok, message = RetentionService.Rebirth(player, data)
	if ok then
		SwingService.CancelSwing(player)
		WorldService.TeleportToPlate(player)
		WorldService.UpdateBat(player)
	end
	return ok, message
end

-- First-time guide finished (or skipped)
function Actions.TutorialDone(_player, data)
	data.TutorialDone = true
	return true
end

-- Testing helpers (only in Studio or with Config.TestMode on)
function Actions.DebugTutorial(_player, data)
	if not Config.TestToolsEnabled() then
		return false, "Test tools are off"
	end
	data.TutorialDone = false -- the client restarts the guide when it sees this
	return true
end
function Actions.DebugCash(_player, data, amount)
	if not Config.TestToolsEnabled() then
		return false, "Test tools are off"
	end
	data.Cash += math.clamp(num(amount) or 0, 0, 1e15)
	return true
end
function Actions.DebugProduct(player, data, key)
	if not Config.TestToolsEnabled() or not Config.DevProducts[str(key) or ""] then
		return false, "Test tools are off"
	end
	return true, ProductService.Grant(player, data, key)
end
function Actions.DebugTogglePass(player, _data, key)
	if not Config.TestToolsEnabled() or not Config.GamePasses[str(key) or ""] then
		return false, "Test tools are off"
	end
	GamepassService.DebugToggle(player, key)
	return true
end

-- Simple rate limit so a client can't spam actions.
local actionBudget: { [Player]: { Tokens: number, Last: number } } = {}
local ACTIONS_PER_SECOND = 10
local ACTION_BURST = 20

Players.PlayerRemoving:Connect(function(player)
	actionBudget[player] = nil
end)

Remotes.Action.OnServerInvoke = function(player, actionName, ...)
	local handler = Actions[str(actionName) or ""]
	local data = DataService.Get(player)
	if not handler or not data then
		return false, "Unavailable"
	end

	local now = os.clock()
	local budget = actionBudget[player] or { Tokens = ACTION_BURST, Last = now }
	budget.Tokens = math.min(ACTION_BURST, budget.Tokens + (now - budget.Last) * ACTIONS_PER_SECOND)
	budget.Last = now
	actionBudget[player] = budget
	if budget.Tokens < 1 then
		return false, "Slow down!"
	end
	budget.Tokens -= 1

	local ok, message = handler(player, data, ...)
	Stats.Sync(player)
	return ok == true, message
end
