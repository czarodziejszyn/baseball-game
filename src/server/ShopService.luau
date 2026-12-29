--[[
	ShopService
	Buying/equipping bats and balls, unlocking and travelling between worlds.
]]

local Shared = game.ReplicatedStorage.Shared
local Worlds = require(Shared.Worlds)
local Format = require(Shared.Format)

local WorldService = require(script.Parent.WorldService)

local ShopService = {}

local function isUnlocked(data, worldId: number): boolean
	return table.find(data.UnlockedWorlds, worldId) ~= nil
end
ShopService.IsUnlocked = isUnlocked

local function buy(data, def, ownedTable, kind: string)
	if not def then
		return false, "Unknown " .. kind
	end
	if ownedTable[def.Id] then
		return false, "You already own this"
	end
	if not isUnlocked(data, def.World) then
		return false, "Unlock " .. Worlds.ById[def.World].Name .. " first"
	end
	if data.Cash < def.Price then
		return false, "Not enough cash (need " .. Format.Cash(def.Price) .. ")"
	end
	data.Cash -= def.Price
	ownedTable[def.Id] = true
	return true
end

function ShopService.BuyBat(player: Player, data, id: string)
	local ok, err = buy(data, Worlds.Bats[id], data.OwnedBats, "bat")
	if ok then
		data.EquippedBat = id
		WorldService.UpdateBat(player)
	end
	return ok, err
end

function ShopService.EquipBat(player: Player, data, id: string)
	if not data.OwnedBats[id] or not Worlds.Bats[id] then
		return false, "You don't own this bat"
	end
	data.EquippedBat = id
	WorldService.UpdateBat(player)
	return true
end

function ShopService.BuyBall(_player: Player, data, id: string)
	local ok, err = buy(data, Worlds.Balls[id], data.OwnedBalls, "ball")
	if ok then
		data.EquippedBall = id
	end
	return ok, err
end

function ShopService.EquipBall(_player: Player, data, id: string)
	if not data.OwnedBalls[id] or not Worlds.Balls[id] then
		return false, "You don't own this ball"
	end
	data.EquippedBall = id
	return true
end

-- What's still missing to unlock a world (empty list = can unlock).
function ShopService.GetUnlockProblems(data, worldId: number): { string }
	local world = Worlds.ById[worldId]
	local previous = Worlds.ById[worldId - 1]
	local problems = {}
	if not world or not previous then
		table.insert(problems, "Unknown world")
		return problems
	end
	if not isUnlocked(data, previous.Id) then
		table.insert(problems, "Unlock " .. previous.Name .. " first")
	end
	local best = data.BestDistance[tostring(previous.Id)] or 0
	if best < previous.EndDistance then
		table.insert(problems, ("Hit %s in %s"):format(Format.Distance(previous.EndDistance), previous.Name))
	end
	if data.Cash < world.UnlockCash then
		table.insert(problems, "Need " .. Format.Cash(world.UnlockCash))
	end
	return problems
end

function ShopService.UnlockWorld(player: Player, data, worldId: number)
	if isUnlocked(data, worldId) then
		return false, "Already unlocked"
	end
	local problems = ShopService.GetUnlockProblems(data, worldId)
	if #problems > 0 then
		return false, table.concat(problems, ", ")
	end
	local world = Worlds.ById[worldId]
	data.Cash -= world.UnlockCash
	table.insert(data.UnlockedWorlds, worldId)
	return ShopService.Travel(player, data, worldId)
end

function ShopService.Travel(player: Player, data, worldId: number)
	if not isUnlocked(data, worldId) then
		return false, "World is locked"
	end
	data.CurrentWorld = worldId
	WorldService.TeleportToPlate(player)
	return true
end

return ShopService
