--[[
	Client entry point.
]]

local ClientState = require(script.ClientState)
local SwingController = require(script.SwingController)
local BallRenderer = require(script.BallRenderer)
local PetFollower = require(script.PetFollower)
local Hud = require(script.Hud)

ClientState.Start()
SwingController.Start()
BallRenderer.Start()
PetFollower.Start()
Hud.Start()
