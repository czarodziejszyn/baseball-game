--[[
	WorldService
	Batting lanes, moving players between worlds, and the bat model in the player's hand.
]]

local Shared = game.ReplicatedStorage.Shared
local Worlds = require(Shared.Worlds)

local DataService = require(script.Parent.DataService)

local WorldService = {}

local lanes: { [Player]: number } = {}

function WorldService.AssignLane(player: Player)
	local used = {}
	for _, lane in lanes do
		used[lane] = (used[lane] or 0) + 1
	end
	-- Pick the least crowded lane (lanes are shared if there are more players than lanes).
	local best, bestCount = 1, math.huge
	for lane = 1, Worlds.LaneCount do
		local count = used[lane] or 0
		if count < bestCount then
			best, bestCount = lane, count
		end
	end
	lanes[player] = best
	return best
end

function WorldService.GetLane(player: Player): number
	return lanes[player] or 1
end

function WorldService.ReleaseLane(player: Player)
	lanes[player] = nil
end

function WorldService.GetBattingCFrame(player: Player): CFrame
	local data = DataService.Get(player)
	local worldId = if data then data.CurrentWorld else 1
	return Worlds.GetBattingCFrame(worldId, WorldService.GetLane(player))
end

function WorldService.TeleportToPlate(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root then
		character:PivotTo(WorldService.GetBattingCFrame(player))
	end
end

-- True if the player's character is standing near their plate.
function WorldService.IsAtPlate(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	return (root.Position - WorldService.GetBattingCFrame(player).Position).Magnitude < 6
end

-- Puts (or updates) a simple bat part in the character's right hand.
function WorldService.UpdateBat(player: Player)
	local data = DataService.Get(player)
	local character = player.Character
	if not data or not character then
		return
	end
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not hand then
		return
	end
	local batDef = Worlds.Bats[data.EquippedBat]
	if not batDef then
		return
	end

	local bat = character:FindFirstChild("BatModel") :: Part?
	if not bat then
		local newBat = Instance.new("Part")
		newBat.Name = "BatModel"
		newBat.Shape = Enum.PartType.Cylinder
		newBat.Size = Vector3.new(4, 0.45, 0.45) -- cylinder length is along X
		newBat.CanCollide = false
		newBat.CanQuery = false
		newBat.CanTouch = false
		newBat.Massless = true
		newBat.Material = Enum.Material.SmoothPlastic

		local weld = Instance.new("Motor6D")
		weld.Name = "BatGrip"
		weld.Part0 = hand :: BasePart
		weld.Part1 = newBat
		-- Bat sticks out forward from the hand.
		weld.C0 = CFrame.new(0, -0.2, 0) * CFrame.Angles(0, math.rad(90), 0) * CFrame.new(1.8, 0, 0)
		weld.Parent = newBat
		newBat.Parent = character
		bat = newBat
	end
	(bat :: Part).Color = batDef.Color
end

return WorldService
