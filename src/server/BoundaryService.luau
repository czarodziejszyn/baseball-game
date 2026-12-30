--[[
	BoundaryService: the safety net behind the real barriers (fences, the house, backstops, padded walls
	and nets - checked by tools/map-preview/barriers.luau).
	Twice a second it checks every character: anyone below the ground or outside their world's play
	area (Worlds.IsInPlayArea, with some leeway) is put back on their plate with a short message.
	Catches whatever the walls miss (glitching through a corner, flinging, falling off).
]]

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Worlds = require(Shared.Worlds)
local Remotes = require(Shared.Remotes)

local DataService = require(script.Parent.DataService)
local WorldService = require(script.Parent.WorldService)

local BoundaryService = {}

local CHECK_EVERY = 0.5
local LEEWAY = 6 -- studs past the walls before it counts as "out"

local function check(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local data = DataService.Get(player)
	if not root or not data then
		return
	end
	local world = Worlds.ById[data.CurrentWorld]
	if not world or Worlds.IsInPlayArea(world, root.Position, LEEWAY) then
		return
	end
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	WorldService.TeleportToPlate(player)
	Remotes.Notify:FireClient(player, "Whoops! Back to your plate.", "Info")
end

function BoundaryService.Start()
	task.spawn(function()
		while true do
			task.wait(CHECK_EVERY)
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(check, player)
				if not ok then
					warn("[BoundaryService]", err)
				end
			end
		end
	end)
end

return BoundaryService
