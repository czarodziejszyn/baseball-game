--[[
	ProductService: Robux developer products (Config.DevProducts) - cash packs and luck potions.

	MarketplaceService.ProcessReceipt can be called more than once for the same purchase (retries,
	server crashes). So every granted receipt id is remembered in the player's data (data.Receipts) and
	saved BEFORE we tell Roblox "PurchaseGranted": a repeated receipt is acknowledged without paying
	twice, and a purchase is never marked done without being saved.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Shared = game.ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local Remotes = require(Shared.Remotes)
local Retention = require(Shared.Retention)

local DataService = require(script.Parent.DataService)
local Stats = require(script.Parent.Stats)

local ProductService = {}

local MAX_RECEIPTS = 200 -- remembered receipt ids per player (oldest are dropped)

-- Gives the product's contents. Returns a message for the player.
function ProductService.Grant(player: Player, data, key: string): string?
	local product = Config.DevProducts[key]
	if not product then
		return nil
	end
	if product.LuckMinutes then
		data.Boosts.LuckUntil = math.max(data.Boosts.LuckUntil, os.time()) + product.LuckMinutes * 60
		return ("🍀 x%d luck for %d more minutes!"):format(Retention.LuckBoost, product.LuckMinutes)
	end
	local cash = math.max(product.MinCash or 0, math.floor(Stats.GetIncome(player, data) * 60 * (product.Minutes or 0)))
	data.Cash += cash
	data.TotalEarned += cash
	return ("💰 +%s!"):format(Format.Cash(cash))
end

local function keyForProductId(productId: number): string?
	for key, product in Config.DevProducts do
		if product.Id ~= 0 and product.Id == productId then
			return key
		end
	end
	return nil
end

local function processReceipt(receipt)
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local data = player and DataService.Get(player)
	if not player or not data then
		return Enum.ProductPurchaseDecision.NotProcessedYet -- not loaded (or left): Roblox retries later
	end
	local id = tostring(receipt.PurchaseId)
	if data.Receipts[id] then
		return Enum.ProductPurchaseDecision.PurchaseGranted -- already given
	end
	local key = keyForProductId(receipt.ProductId)
	if not key then
		warn("[ProductService] Unknown product id " .. tostring(receipt.ProductId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local message = ProductService.Grant(player, data, key)
	data.Receipts[id] = os.time()
	-- forget the oldest receipts so the save doesn't grow forever
	local count, oldestId, oldestTime = 0, nil, math.huge
	for rid, t in data.Receipts do
		count += 1
		if t < oldestTime then
			oldestId, oldestTime = rid, t
		end
	end
	if count > MAX_RECEIPTS and oldestId then
		data.Receipts[oldestId] = nil
	end
	DataService.Save(player) -- saved before we confirm the purchase
	Stats.Sync(player)
	if message then
		Remotes.Notify:FireClient(player, message, "Success")
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function ProductService.Start()
	MarketplaceService.ProcessReceipt = processReceipt
end

return ProductService
