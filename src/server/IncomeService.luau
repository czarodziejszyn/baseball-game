--[[
	IncomeService
	Equipped pets earn cash every second, plus capped offline earnings when you come back.
]]

local Players = game:GetService("Players")

local Shared = game.ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local Remotes = require(Shared.Remotes)

local DataService = require(script.Parent.DataService)
local Stats = require(script.Parent.Stats)

local IncomeService = {}

function IncomeService.GiveOfflineEarnings(player: Player, data)
	if not data.LastOnline or data.LastOnline <= 0 then
		return
	end
	local away = os.time() - data.LastOnline
	if away < Config.Economy.OfflineMinSeconds then
		return
	end
	local seconds = math.min(away, Config.Economy.OfflineCapSeconds)
	local earned = math.floor(Stats.GetIncome(player, data) * seconds * Config.Economy.OfflineRate)
	if earned <= 0 then
		return
	end
	data.Cash += earned
	data.TotalEarned += earned
	local capped = away > Config.Economy.OfflineCapSeconds
	Remotes.Notify:FireClient(
		player,
		("While you were away, your pets earned %s!%s"):format(
			Format.Cash(earned),
			if capped then (" (max %d hours)"):format(Config.Economy.OfflineCapSeconds // 3600) else ""
		),
		"Success"
	)
end

function IncomeService.Start()
	task.spawn(function()
		while true do
			task.wait(1)
			for _, player in Players:GetPlayers() do
				local data = DataService.Get(player)
				if data then
					local income = Stats.GetIncome(player, data)
					if income > 0 then
						data.Cash += income
						data.TotalEarned += income
						Stats.UpdateCash(player)
					end
				end
			end
		end
	end)
end

return IncomeService
