--[[
	Client entry point.
]]

local ClientState = require(script.ClientState)
local SwingController = require(script.SwingController)
local BallRenderer = require(script.BallRenderer)
local PetFollower = require(script.PetFollower)
local Hud = require(script.Hud)
local Sounds = require(script.Sounds)

Sounds.Start()
ClientState.Start()
ClientState.OnChanged(function(data)
	Sounds.SetWorld(data.CurrentWorld) -- music + ambience follow the world you are in
end)
SwingController.Start()
BallRenderer.Start()
PetFollower.Start()
Hud.Start()
