--[[
	Pets
	Rarities, every pet in the game, and the pet roll (which pet you get from a hit).
]]

local Pets = {}

Pets.Rarities = {
	{ Name = "Common", Color = Color3.fromRGB(200, 200, 200) },
	{ Name = "Uncommon", Color = Color3.fromRGB(90, 210, 90) },
	{ Name = "Rare", Color = Color3.fromRGB(70, 150, 255) },
	{ Name = "Epic", Color = Color3.fromRGB(175, 85, 255) },
	{ Name = "Legendary", Color = Color3.fromRGB(255, 175, 0) },
	{ Name = "Mythical", Color = Color3.fromRGB(255, 60, 125) },
	{ Name = "Secret", Color = Color3.fromRGB(30, 255, 230) },
}

Pets.RarityOrder = {} :: { [string]: number }
Pets.RarityColor = {} :: { [string]: Color3 }
for i, r in Pets.Rarities do
	Pets.RarityOrder[r.Name] = i
	Pets.RarityColor[r.Name] = r.Color
end

-- Cash per second of a pet in World 1. Each next world multiplies this by WorldIncomeScale.
local BASE_INCOME = {
	Common = 1,
	Uncommon = 3,
	Rare = 8,
	Epic = 20,
	Legendary = 55,
	Mythical = 150,
	Secret = 1000,
}
Pets.WorldIncomeScale = 30

-- { Name, Rarity, Color }
local PET_LISTS = {
	[1] = { -- Backyard
		{ "Puppy", "Common", Color3.fromRGB(210, 170, 120) },
		{ "Kitten", "Common", Color3.fromRGB(240, 200, 160) },
		{ "Bunny", "Uncommon", Color3.fromRGB(245, 245, 245) },
		{ "Hamster", "Uncommon", Color3.fromRGB(230, 160, 80) },
		{ "Fox", "Rare", Color3.fromRGB(235, 110, 40) },
		{ "Owl", "Epic", Color3.fromRGB(140, 100, 70) },
		{ "Golden Retriever", "Legendary", Color3.fromRGB(255, 200, 60) },
		{ "Unicorn Pup", "Mythical", Color3.fromRGB(255, 150, 230) },
		{ "Cosmic Corgi", "Secret", Color3.fromRGB(80, 40, 160) },
	},
	[2] = { -- Sandlot
		{ "Lizard", "Common", Color3.fromRGB(120, 170, 80) },
		{ "Crab", "Common", Color3.fromRGB(220, 80, 60) },
		{ "Turtle", "Uncommon", Color3.fromRGB(60, 140, 80) },
		{ "Parrot", "Uncommon", Color3.fromRGB(40, 200, 90) },
		{ "Raccoon", "Rare", Color3.fromRGB(120, 120, 130) },
		{ "Desert Wolf", "Epic", Color3.fromRGB(200, 160, 110) },
		{ "Phoenix Chick", "Legendary", Color3.fromRGB(255, 120, 30) },
		{ "Sand Dragon", "Mythical", Color3.fromRGB(230, 200, 120) },
		{ "Pharaoh Cat", "Secret", Color3.fromRGB(255, 215, 0) },
	},
	[3] = { -- Stadium
		{ "Hot Dog Pup", "Common", Color3.fromRGB(200, 90, 60) },
		{ "Popcorn Bunny", "Common", Color3.fromRGB(255, 240, 170) },
		{ "Mascot Bear", "Uncommon", Color3.fromRGB(110, 70, 40) },
		{ "Foam Finger Fox", "Uncommon", Color3.fromRGB(40, 90, 255) },
		{ "Eagle", "Rare", Color3.fromRGB(90, 60, 40) },
		{ "MVP Tiger", "Epic", Color3.fromRGB(255, 140, 0) },
		{ "Champion Lion", "Legendary", Color3.fromRGB(240, 190, 60) },
		{ "Diamond Griffin", "Mythical", Color3.fromRGB(150, 230, 255) },
		{ "Grand Slam Dragon", "Secret", Color3.fromRGB(200, 20, 40) },
	},
	[4] = { -- Beach
		{ "Sand Crab", "Common", Color3.fromRGB(235, 150, 80) },
		{ "Beach Pup", "Common", Color3.fromRGB(225, 185, 110) },
		{ "Sea Turtle", "Uncommon", Color3.fromRGB(60, 170, 150) },
		{ "Seagull", "Uncommon", Color3.fromRGB(235, 238, 240) },
		{ "Surf Otter", "Rare", Color3.fromRGB(130, 90, 60) },
		{ "Pelican", "Epic", Color3.fromRGB(245, 240, 230) },
		{ "Golden Iguana", "Legendary", Color3.fromRGB(240, 190, 50) },
		{ "Tide Dragon", "Mythical", Color3.fromRGB(30, 170, 200) },
		{ "Pearl Pegasus", "Secret", Color3.fromRGB(250, 245, 255) },
	},
}

export type PetDef = {
	Id: string,
	Name: string,
	Rarity: string,
	World: number,
	Income: number,
	Color: Color3,
}

Pets.ById = {} :: { [string]: PetDef }
-- Pets.ByWorldRarity[worldId][rarityName] = { PetDef, ... }
Pets.ByWorldRarity = {} :: { [number]: { [string]: { PetDef } } }

for worldId, list in PET_LISTS do
	Pets.ByWorldRarity[worldId] = {}
	for _, entry in list do
		local name, rarity, color = entry[1], entry[2], entry[3]
		local id = "w" .. worldId .. "_" .. string.lower((string.gsub(name, "%s+", "_")))
		local def: PetDef = {
			Id = id,
			Name = name,
			Rarity = rarity,
			World = worldId,
			Income = BASE_INCOME[rarity] * Pets.WorldIncomeScale ^ (worldId - 1),
			Color = color,
		}
		Pets.ById[id] = def
		local bucket = Pets.ByWorldRarity[worldId][rarity]
		if not bucket then
			bucket = {}
			Pets.ByWorldRarity[worldId][rarity] = bucket
		end
		table.insert(bucket, def)
	end
end

--[[
	Applies luck to a zone's odds table ({ Common = 85, Uncommon = 15 }).
	Luck multiplies the weight of every rarity except the lowest one in the zone.
	Returns a list sorted from lowest to highest rarity: { { Rarity = "Common", Chance = 0.85 }, ... }
	(This is also what the Zones panel shows, so displayed odds are always the real odds.)
]]
function Pets.GetOdds(odds: { [string]: number }, luck: number): { { Rarity: string, Chance: number } }
	local lowestOrder = math.huge
	for rarity in odds do
		lowestOrder = math.min(lowestOrder, Pets.RarityOrder[rarity])
	end

	local list = {}
	local total = 0
	for rarity, weight in odds do
		local w = weight
		if Pets.RarityOrder[rarity] > lowestOrder then
			w *= luck
		end
		total += w
		table.insert(list, { Rarity = rarity, Chance = w })
	end
	for _, entry in list do
		entry.Chance /= total
	end
	table.sort(list, function(a, b)
		return Pets.RarityOrder[a.Rarity] < Pets.RarityOrder[b.Rarity]
	end)
	return list
end

function Pets.Roll(worldId: number, odds: { [string]: number }, luck: number, rng: Random): PetDef
	local list = Pets.GetOdds(odds, luck)
	local roll = rng:NextNumber()
	local chosen = list[#list].Rarity
	local acc = 0
	for _, entry in list do
		acc += entry.Chance
		if roll <= acc then
			chosen = entry.Rarity
			break
		end
	end
	local bucket = Pets.ByWorldRarity[worldId][chosen]
	return bucket[rng:NextInteger(1, #bucket)]
end

return Pets
