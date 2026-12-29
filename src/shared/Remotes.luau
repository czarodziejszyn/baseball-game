--[[
	Remotes
	The server creates all RemoteEvents/RemoteFunctions; the client waits for them.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FUNCTIONS = {
	"GetState", -- client -> server: give me my full state (returns nil until data has loaded)
	"RequestSwing", -- client -> server: I want to swing (returns swing params)
	"SubmitSwing", -- client -> server: my 3 click times (returns the hit result)
	"Action", -- client -> server: shop / pets / worlds / settings actions
}

local EVENTS = {
	"State", -- server -> client: full state snapshot
	"BallHit", -- server -> all clients: someone hit a ball (for drawing it)
	"SwingStance", -- server -> all clients: someone stepped up to swing (batting stance)
	"SwingCancel", -- server -> all clients: someone cancelled their swing (batter relaxes)
	"AutoResult", -- server -> client: result of an auto swing
	"Notify", -- server -> client: a message to show
}

local Remotes = {}

if RunService:IsServer() then
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Remotes"
		folder.Parent = ReplicatedStorage
	end
	for _, name in FUNCTIONS do
		local r = folder:FindFirstChild(name) or Instance.new("RemoteFunction")
		r.Name = name
		r.Parent = folder
		Remotes[name] = r
	end
	for _, name in EVENTS do
		local r = folder:FindFirstChild(name) or Instance.new("RemoteEvent")
		r.Name = name
		r.Parent = folder
		Remotes[name] = r
	end
else
	local folder = ReplicatedStorage:WaitForChild("Remotes")
	for _, name in FUNCTIONS do
		Remotes[name] = folder:WaitForChild(name)
	end
	for _, name in EVENTS do
		Remotes[name] = folder:WaitForChild(name)
	end
end

return Remotes
