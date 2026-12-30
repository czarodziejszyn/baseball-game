--[[
	WorldService
	Batting lanes, moving players between worlds, and the bat model in the player's hand.
]]

local Shared = game.ReplicatedStorage.Shared
local Worlds = require(Shared.Worlds)
local Skins = require(Shared.Skins)

local DataService = require(script.Parent.DataService)
local GamepassService = require(script.Parent.GamepassService)

local WorldService = {}

local lanes: { [Player]: number } = {}

function WorldService.AssignLane(player: Player)
	if not player.Parent then
		return 1 -- already left: never reserve a lane for them
	end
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
	-- R15 hand, or the bottom of an R6 arm. The client animates C0 = hand offset * grip orientation.
	local handOffset = if hand.Name == "RightHand" then Skins.HAND_OFFSET_R15 else Skins.HAND_OFFSET_R6
	grip:SetAttribute("HandOffset", handOffset)
	grip.C0 = CFrame.new(handOffset) * Skins.GRIP_IDLE
	grip.C1 = handle.CFrame:Inverse() * CFrame.new(Skins.GRIP_X, 0, 0)
	grip.Parent = handle
	bat.Parent = character
end

-- Batting gloves on both hands if the player owns a gloves gamepass.
local GLOVE_LOOKS = {
	GlovesII = { Color = Color3.fromRGB(25, 25, 30), Accent = Color3.fromRGB(255, 200, 40) }, -- Pro: black + gold
	GlovesI = { Color = Color3.fromRGB(245, 245, 240), Accent = Color3.fromRGB(200, 30, 30) }, -- white + red
}

function WorldService.UpdateGloves(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local look = nil
	local lookName = ""
	if GamepassService.Owns(player, "GlovesII") then
		look, lookName = GLOVE_LOOKS.GlovesII, "GlovesII"
	elseif GamepassService.Owns(player, "GlovesI") then
		look, lookName = GLOVE_LOOKS.GlovesI, "GlovesI"
	end

	local existing = character:FindFirstChild("BattingGloves")
	if existing and existing:GetAttribute("Look") == lookName then
		return
	end
	if existing then
		existing:Destroy()
	end
	if not look then
		return
	end

	local folder = Instance.new("Model")
	folder.Name = "BattingGloves"
	folder:SetAttribute("Look", lookName)
	-- Classic Weld with an explicit offset (a WeldConstraint made outside the world can lose its offset)
	local function weldTo(hand: BasePart, p: BasePart)
		local weld = Instance.new("Weld")
		weld.Part0 = hand
		weld.Part1 = p
		weld.C0 = hand.CFrame:ToObjectSpace(p.CFrame)
		weld.Parent = p
		p.Parent = folder
	end
	local function ghost(p: BasePart)
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CastShadow = false
	end
	for _, handName in { "RightHand", "LeftHand" } do
		-- R15: the glove is a copy of the hand itself, a little bigger, in leather - so it fits any hand
		-- shape (blocky hands, mesh hands with fingers...).
		local hand = character:FindFirstChild(handName) :: BasePart?
		if hand then
			local glove = hand:Clone()
			glove:ClearAllChildren() -- no joints, attachments, wraps or skin textures
			glove.Name = "Glove"
			glove.Size = hand.Size * 1.08
			glove.CFrame = hand.CFrame
			glove.Color = look.Color
			glove.Material = Enum.Material.Leather
			glove.Transparency = 0
			if glove:IsA("MeshPart") then
				pcall(function()
					glove.TextureID = "" -- show the glove colour, not the hand's texture
				end)
			end
			ghost(glove)
			weldTo(hand, glove)
		end
	end
	for _, armName in { "Right Arm", "Left Arm" } do
		-- R6: a glove box on the end of the arm
		local arm = character:FindFirstChild(armName) :: BasePart?
		if arm then
			local glove = Instance.new("Part")
			glove.Name = "Glove"
			glove.Size = Vector3.new(1.08, 0.55, 1.08)
			glove.Color = look.Color
			glove.Material = Enum.Material.Leather
			glove.CFrame = arm.CFrame * CFrame.new(0, -0.75, 0)
			ghost(glove)
			weldTo(arm, glove)
			local strap = Instance.new("Part")
			strap.Name = "Strap"
			strap.Size = Vector3.new(1.12, 0.17, 1.12)
			strap.Color = look.Accent
			strap.Material = Enum.Material.SmoothPlastic
			strap.CFrame = glove.CFrame * CFrame.new(0, 0.19, 0)
			ghost(strap)
			weldTo(arm, strap)
		end
	end
	folder.Parent = character
end

return WorldService
