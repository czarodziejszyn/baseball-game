--[[
	DataService
	Loads and saves player data with DataStoreService.

	Session locking: every save carries `_Lock = { JobId, Time }` - the server that owns the data right
	now. A server loading a player whose data is locked by another live server waits (retrying) for that
	server to save and release it; a lock older than LOCK_STALE seconds (crashed server) is taken over.
	A server that finds its lock taken by someone else stops saving, so an old session can never
	overwrite newer progress (e.g. when a player quickly switches servers).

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
local LOCK_STALE = 600 -- seconds: a lock this old belongs to a dead server (autosave refreshes it)
local LOCK_RETRIES = 6 -- waits of LOCK_WAIT seconds for another server to release the data
local LOCK_WAIT = 5
local jobId = if game.JobId ~= "" then game.JobId else "studio-" .. tostring(math.random(1, 1e9))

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
		-- the first-time guide (client/Tutorial.luau) has been finished or skipped
		TutorialDone = false,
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
		for attempt = 1, LOCK_RETRIES + 1 do
			local lockedByOther = false
			local ok, result = pcall(function()
				return (store :: DataStore):UpdateAsync(keyFor(player), function(old)
					local lock = type(old) == "table" and old._Lock
					if
						lock
						and lock.JobId ~= jobId
						and os.time() - (lock.Time or 0) < LOCK_STALE
						and attempt <= LOCK_RETRIES
					then
						lockedByOther = true
						return nil -- another server still has it: don't write, try again shortly
					end
					local claimed = if type(old) == "table" then old else {}
					claimed._Lock = { JobId = jobId, Time = os.time() }
					return claimed
				end)
			end)
			if ok and not lockedByOther then
				data = result
				success = true
				break
			end
			if not ok then
				warn(("[DataService] Load attempt %d failed for %s: %s"):format(attempt, player.Name, tostring(result)))
			end
			if not player.Parent then
				break
			end
			task.wait(LOCK_WAIT)
		end
		if not success then
			-- Don't save over their real data with an empty profile.
			canSave = false
		end
	end

	if type(data) ~= "table" or data.Version == nil then
		-- brand new player (the fresh record only holds our lock)
		data = defaultData()
	else
		if data.TutorialDone == nil then
			data.TutorialDone = true -- saved before the tutorial existed: not a first-timer
		end
		reconcile(data, defaultData())
	end
	data._Lock = nil -- kept in the store only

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

-- Saves and refreshes our lock (or releases it when `release` is true). If another server has taken
-- the data over meanwhile, nothing is written and this session stops saving.
function DataService.Save(player: Player, release: boolean?)
	local profile = profiles[player]
	if not profile or not profile.CanSave or not store then
		return
	end
	profile.Data.LastOnline = os.time()
	local stolen = false
	local ok, err = pcall(function()
		(store :: DataStore):UpdateAsync(keyFor(player), function(old)
			local lock = type(old) == "table" and old._Lock
			if lock and lock.JobId ~= jobId then
				stolen = true
				return nil -- another server owns it now: keep their newer data
			end
			local copy = table.clone(profile.Data)
			copy._Lock = if release then nil else { JobId = jobId, Time = os.time() }
			return copy
		end)
	end)
	if not ok then
		warn("[DataService] Save failed for " .. player.Name .. ": " .. tostring(err))
	elseif stolen then
		profile.CanSave = false
		warn("[DataService] " .. player.Name .. "'s data was taken over by another server; this session stops saving.")
	end
end

function DataService.Release(player: Player)
	DataService.Save(player, true) -- final save, and release the lock for the next server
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
				DataService.Save(player, true)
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
