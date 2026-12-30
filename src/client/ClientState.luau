--[[
	ClientState: the latest state snapshot from the server, plus a helper for sending actions.
]]

local Players = game:GetService("Players")

local Remotes = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Remotes"))
local Notifications = require(script.Parent.Notifications)
local Sounds = require(script.Parent.Sounds)

local ClientState = {}
ClientState.Data = nil :: any

local listeners: { (any) -> () } = {}

function ClientState.Set(data)
	if not data then
		return
	end
	ClientState.Data = data
	for _, callback in listeners do
		task.spawn(callback, data)
	end
end

function ClientState.OnChanged(callback: (any) -> ())
	table.insert(listeners, callback)
	if ClientState.Data then
		task.spawn(callback, ClientState.Data)
	end
end

function ClientState.GetCash(): number
	local cash = Players.LocalPlayer:GetAttribute("Cash")
	if type(cash) == "number" then
		return cash
	end
	return ClientState.Data and ClientState.Data.Cash or 0
end

-- Sound played when an action succeeds (failures play the Error sound via the notification).
local ACTION_SOUNDS = {
	BuyBat = "Purchase",
	BuyBall = "Purchase",
	UnlockWorld = "Purchase",
	SellPet = "Sell",
	SellAllUnequipped = "Sell",
	EquipBat = "Equip",
	EquipBall = "Equip",
	EquipPet = "Equip",
	EquipBest = "Equip",
	Travel = "Travel",
}

-- Sends an action to the server and shows its message (if any) as a notification.
function ClientState.Action(name: string, ...): boolean
	local ok, message = Remotes.Action:InvokeServer(name, ...)
	if ok and ACTION_SOUNDS[name] then
		Sounds.Play(ACTION_SOUNDS[name])
	end
	if type(message) == "string" and message ~= "" then
		Notifications.Show(message, if ok then "Success" else "Error")
	end
	return ok
end

function ClientState.Start()
	Remotes.State.OnClientEvent:Connect(ClientState.Set)
	Remotes.Notify.OnClientEvent:Connect(function(text, kind)
		Notifications.Show(text, kind)
	end)
	-- Ask for the state in case it was sent before we started listening.
	task.spawn(function()
		while not ClientState.Data do
			local snapshot = Remotes.GetState:InvokeServer()
			if snapshot then
				ClientState.Set(snapshot)
				break
			end
			task.wait(1)
		end
	end)
end

return ClientState
