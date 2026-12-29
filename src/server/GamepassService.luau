--[[
	GamepassService
	Tracks which gamepasses each player owns.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")

local Config = require(game.ReplicatedStorage.Shared.Config)

local GamepassService = {}

local owned: { [Player]: { [string]: boolean } } = {}
local changedCallback: ((Player) -> ())? = nil

function GamepassService.OnChanged(callback: (Player) -> ())
	changedCallback = callback
end

-- Checks every gamepass in parallel and returns once all checks finished (or after a timeout).
function GamepassService.Load(player: Player)
	local set = {}
	owned[player] = set
	local pending = 0
	for key, pass in Config.GamePasses do
		if RunService:IsStudio() and Config.StudioGiveAllPasses then
			set[key] = true
		elseif pass.Id ~= 0 then
			pending += 1
			task.spawn(function()
				local ok, result = pcall(function()
					return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.Id)
				end)
				if ok and result then
					set[key] = true
				end
				pending -= 1
			end)
		end
	end
	local started = os.clock()
	while pending > 0 and os.clock() - started < 10 do
		task.wait(0.1)
	end
end

function GamepassService.Owns(player: Player, key: string): boolean
	local set = owned[player]
	return set ~= nil and set[key] == true
end

function GamepassService.GetOwned(player: Player): { [string]: boolean }
	return table.clone(owned[player] or {})
end

-- Test helper (Studio / test mode) so you can test every pass without buying them.
function GamepassService.DebugToggle(player: Player, key: string)
	if not Config.TestToolsEnabled() or not Config.GamePasses[key] then
		return
	end
	local set = owned[player]
	if set then
		set[key] = not set[key] or nil
		if changedCallback then
			changedCallback(player)
		end
	end
end

function GamepassService.Release(player: Player)
	owned[player] = nil
end

function GamepassService.Start()
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if not purchased then
			return
		end
		for key, pass in Config.GamePasses do
			if pass.Id == passId and owned[player] then
				owned[player][key] = true
				if changedCallback then
					changedCallback(player)
				end
			end
		end
	end)
end

return GamepassService
