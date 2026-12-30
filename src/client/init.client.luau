--[[
	Client entry point.
]]

local ClientState = require(script.ClientState)
local SwingController = require(script.SwingController)
local BallRenderer = require(script.BallRenderer)
local PetFollower = require(script.PetFollower)
local Hud = require(script.Hud)
local Sounds = require(script.Sounds)
local WorldLook = require(script.WorldLook)

Sounds.Start()
ClientState.Start()
ClientState.OnChanged(function(data)
	Sounds.SetWorld(data.CurrentWorld) -- music + ambience follow the world you are in
	WorldLook.SetWorld(data.CurrentWorld) -- and so do the time of day and colour mood
end)
SwingController.Start()
BallRenderer.Start()
PetFollower.Start()
Hud.Start()
