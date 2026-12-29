--[[
	PetService
	Giving pets from hits, equipping, selling, auto-sell.
]]

local Shared = game.ReplicatedStorage.Shared
local Pets = require(Shared.Pets)

local Stats = require(script.Parent.Stats)

local PetService = {}

local function findPet(data, uid: string)
	for i, pet in data.Pets do
		if pet.Uid == uid then
			return i, pet
		end
	end
	return nil, nil
end

local function equippedIndex(data, uid: string)
	return table.find(data.Equipped, uid)
end

local function addCash(data, amount: number)
	data.Cash += amount
	data.TotalEarned += amount
end

--[[
	Gives a rolled pet to the player. The pet is either kept (and auto-equipped if a slot is free)
	or sold right away (auto-sell filter, or inventory full).
]]
function PetService.Award(player: Player, data, def: Pets.PetDef)
	local result = {
		PetId = def.Id,
		Sold = false,
		SoldFor = 0,
		SoldReason = nil :: string?,
		Equipped = false,
		NewDiscovery = not data.PetIndex[def.Id],
	}
	data.PetIndex[def.Id] = true
	data.Stats.PetsFound += 1

	local sellReason = nil
	if data.AutoSell[def.Rarity] then
		sellReason = "AutoSell"
	elseif #data.Pets >= Stats.GetInventoryCap(player) then
		sellReason = "Full"
	end

	if sellReason then
		local value = Stats.GetSellValue(player, def.Id)
		addCash(data, value)
		result.Sold = true
		result.SoldFor = value
		result.SoldReason = sellReason
		return result
	end

	local uid = tostring(data.NextUid)
	data.NextUid += 1
	table.insert(data.Pets, { Uid = uid, Id = def.Id })
	if #data.Equipped < Stats.GetEquipSlots(player) then
		table.insert(data.Equipped, uid)
		result.Equipped = true
	end
	return result
end

function PetService.Equip(player: Player, data, uid: string)
	local _, pet = findPet(data, uid)
	if not pet then
		return false, "Pet not found"
	end
	if equippedIndex(data, uid) then
		return false, "Already equipped"
	end
	if #data.Equipped >= Stats.GetEquipSlots(player) then
		return false, "All pet slots are full - unequip a pet first"
	end
	table.insert(data.Equipped, uid)
	return true
end

function PetService.Unequip(_player: Player, data, uid: string)
	local i = equippedIndex(data, uid)
	if not i then
		return false, "Not equipped"
	end
	table.remove(data.Equipped, i)
	return true
end

function PetService.Sell(player: Player, data, uid: string)
	local i, pet = findPet(data, uid)
	if not i then
		return false, "Pet not found"
	end
	local ei = equippedIndex(data, uid)
	if ei then
		table.remove(data.Equipped, ei)
	end
	table.remove(data.Pets, i)
	local value = Stats.GetSellValue(player, pet.Id)
	addCash(data, value)
	return true, value
end

function PetService.SellAllUnequipped(player: Player, data)
	local keep = {}
	local total = 0
	local count = 0
	for _, pet in data.Pets do
		if equippedIndex(data, pet.Uid) then
			table.insert(keep, pet)
		else
			total += Stats.GetSellValue(player, pet.Id)
			count += 1
		end
	end
	data.Pets = keep
	addCash(data, total)
	return true, total, count
end

function PetService.EquipBest(player: Player, data)
	local sorted = table.clone(data.Pets)
	table.sort(sorted, function(a, b)
		local da, db = Pets.ById[a.Id], Pets.ById[b.Id]
		return (da and da.Income or 0) > (db and db.Income or 0)
	end)
	local equipped = {}
	for i = 1, math.min(#sorted, Stats.GetEquipSlots(player)) do
		table.insert(equipped, sorted[i].Uid)
	end
	data.Equipped = equipped
	return true
end

function PetService.SetAutoSell(_player: Player, data, rarity: string, enabled: boolean)
	if not Pets.RarityOrder[rarity] then
		return false, "Unknown rarity"
	end
	data.AutoSell[rarity] = if enabled then true else nil
	return true
end

-- Removes broken references (e.g. after editing pet lists) and duplicate equips.
-- (Doesn't trim to the slot count: gamepasses load after data, so +3 Slots may not be known yet.
-- Stats.GetIncome only counts as many equipped pets as the player has slots.)
function PetService.Sanitize(_player: Player, data)
	local valid = {}
	local pets = {}
	for _, pet in data.Pets do
		if type(pet) == "table" and Pets.ById[pet.Id] and not valid[pet.Uid] then
			valid[pet.Uid] = true
			table.insert(pets, pet)
		end
	end
	data.Pets = pets
	local equipped = {}
	for _, uid in data.Equipped do
		if valid[uid] and not table.find(equipped, uid) then
			table.insert(equipped, uid)
		end
	end
	data.Equipped = equipped
end

return PetService
