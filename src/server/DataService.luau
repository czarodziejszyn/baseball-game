--[[
	DataService
	Loads and saves player data with DataStoreService.

	NOTE: This is a simple, prototype-grade saver (retries + autosave + save on leave/shutdown).
	Before a public release, switch to ProfileStore (https://github.com/MadStudioRoblox/ProfileStore),
	which adds session locking so data can't be overwritten when a player quickly switches servers.

	To test saving in Studio: publish the place, then Game Settings -> Security -> "Enable Studio Access to API Services".

	Test data never mixes with real data: test mode (free items, cash buttons) and Roblox Studio (cash buttons,
	free gamepass toggles) save to their own DataStores. Turning test mode off starts from the real saves.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Config = require(game.ReplicatedStorage.Shared.Config)
local Worlds = require(game.ReplicatedStorage.Shared.Worlds)

local DataService = {}

local AUTOSAVE_INTERVAL = 60

-- Real saves only in a live game with test mode off.
local function storeName(): string
	if Config.TestMode then
		return Config.DataStoreName .. "_TestMode"
	elseif RunService:IsStudio() then
		return Config.DataStoreName .. "_Studio"
	end
	return Config.DataStoreName
end

local store: DataStore? = nil
do
	local name = storeName()
	if name ~= Config.DataStoreName then
		warn(("[DataService] Using the test DataStore '%s' (real saves are not touched)."):format(name))
	end
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(name)
	end)
	if ok then
		store = result
	else
		warn("[DataService] DataStore unavailable, progress will NOT be saved:", result)
	end
end

type Profile = { Data: any, CanSave: boolean }
local profiles: { [Player]: Profile } = {}

local function defaultData()
	return {
		Version = 1,
		Cash = 0,
		TotalEarned = 0,
		CurrentWorld = 1,
		UnlockedWorlds = { 1 },
		OwnedBats = { [Worlds.StartingBat] = true },
		EquippedBat = Worlds.StartingBat,
		OwnedBalls = { [Worlds.StartingBall] = true },
		EquippedBall = Worlds.StartingBall,
		Pets = {}, -- { { Uid = "1", Id = "w1_puppy" }, ... }
		Equipped = {}, -- { uid, ... }
		NextUid = 1,
		AutoSell = {}, -- { Common = true, ... }
		AutoSwing = false,
		BestDistance = {}, -- { ["1"] = 1234, ... } (string keys so the DataStore JSON stays valid)
		PetIndex = {}, -- { petId = true } every pet ever found
		LastOnline = 0,
		Stats = { Swings = 0, Perfects = 0, PetsFound = 0 },
		-- retention (Shared/Retention.luau, RetentionService)
		Daily = { LastDay = 0, Streak = 0 },
		Quests = { Day = 0, List = {} },
		Rebirths = 0,
		Boosts = { LuckUntil = 0 },
		-- Robux purchases already handled (receipt id -> true), so a retried receipt never pays twice
		Receipts = {},
	}
end

local function deepCopy(t)
	if type(t) ~= "table" then
		return t
	end
	local c = {}
	for k, v in t do
		c[k] = deepCopy(v)
	end
	return c
end

-- Fills in any fields added to defaultData() after the player's data was first saved.
local function reconcile(data, defaults)
	for k, v in defaults do
		if data[k] == nil then
			data[k] = deepCopy(v)
		elseif type(v) == "table" and type(data[k]) == "table" and next(v) ~= nil and #v == 0 then
			reconcile(data[k], v)
		end
	end
end

local function keyFor(player: Player): string
	return "player_" .. player.UserId
end

function DataService.Load(player: Player)
	local data = nil
	local canSave = store ~= nil

	if store then
		local success = false
		for attempt = 1, 3 do
			local ok, result = pcall(function()
				return store:GetAsync(keyFor(player))
			end)
			if ok then
				data = result
				success = true
				break
			end
			warn(("[DataService] Load attempt %d failed for %s: %s"):format(attempt, player.Name, tostring(result)))
			task.wait(2 * attempt)
		end
		if not success then
			-- Don't save over their real data with an empty profile.
			canSave = false
		end
	end

	if type(data) ~= "table" then
		data = defaultData()
	else
		reconcile(data, defaultData())
	end

	if not canSave then
		warn("[DataService] Data for " .. player.Name .. " will not be saved this session.")
	end

	profiles[player] = { Data = data, CanSave = canSave }
	return data, canSave
end

function DataService.Get(player: Player)
	local profile = profiles[player]
	return profile and profile.Data
end

function DataService.Save(player: Player)
	local profile = profiles[player]
	if not profile or not profile.CanSave or not store then
		return
	end
	profile.Data.LastOnline = os.time()
	local ok, err = pcall(function()
		store:UpdateAsync(keyFor(player), function()
			return profile.Data
		end)
	end)
	if not ok then
		warn("[DataService] Save failed for " .. player.Name .. ": " .. tostring(err))
	end
end

function DataService.Release(player: Player)
	DataService.Save(player)
	profiles[player] = nil
end

function DataService.Start()
	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_INTERVAL)
			for _, player in Players:GetPlayers() do
				if profiles[player] then
					task.spawn(DataService.Save, player)
				end
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for player in profiles do
			pending += 1
			task.spawn(function()
				DataService.Save(player)
				pending -= 1
			end)
		end
		local started = os.clock()
		while pending > 0 and os.clock() - started < 25 do
			task.wait(0.1)
		end
	end)
end

return DataService
