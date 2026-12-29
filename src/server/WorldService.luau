--[[
	WorldService
	Batting lanes, moving players between worlds, and the bat model in the player's hand.
]]

local Shared = game.ReplicatedStorage.Shared
local Worlds = require(Shared.Worlds)
local Skins = require(Shared.Skins)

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

-- Puts the equipped bat's model (see Skins.luau) in the character's right hand.
function WorldService.UpdateBat(player: Player)
	local data = DataService.Get(player)
	local character = player.Character
	if not data or not character then
		return
	end
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	local batDef = Worlds.Bats[data.EquippedBat]
	if not hand or not batDef then
		return
	end

	local existing = character:FindFirstChild("BatModel")
	if existing and existing:GetAttribute("BatId") == batDef.Id then
		return
	end
	if existing then
		existing:Destroy()
	end

	local bat = Skins.BuildBat(batDef)
	bat:SetAttribute("BatId", batDef.Id)
	local handle = bat.PrimaryPart :: BasePart

	-- Attach the grip point (Skins.GRIP_X along the bat) to the hand.
	local grip = Instance.new("Motor6D")
	grip.Name = "BatGrip"
	grip.Part0 = hand :: BasePart
	grip.Part1 = handle
	grip.C0 = Skins.GRIP_IDLE
	grip.C1 = handle.CFrame:Inverse() * CFrame.new(Skins.GRIP_X, 0, 0)
	grip.Parent = handle
	bat.Parent = character
end

return WorldService
