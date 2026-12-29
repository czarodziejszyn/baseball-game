--[[
	PetFollower
	Draws everyone's equipped pets following them around (client-side, reads the "EquippedPets" attribute).
	Models come from Shared/PetModels (real animal shapes with rarity effects).

	Behaviour:
	  - Walking: pets follow in rows behind you and hop while you move (birds and winged pets fly and flap).
	  - Batting: pets line up behind your back shoulder inside your own lane and watch the plate.
	  - Tails wag (faster while moving), wings flap, Legendary+ halos spin.
	  - PetFollower.Cheer(player): pets jump for joy (called on PERFECT hits).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Pets = require(Shared.Pets)
local Worlds = require(Shared.Worlds)
local PetModels = require(Shared.PetModels)

local PetFollower = {}

local SPACING = 3.6 -- between pets in a row
local ANIMATE_DISTANCE = 160 -- pets further from the camera only move (no tail/wing animation)
local DRAW_DISTANCE = 220 -- pets further from the camera aren't drawn at all (detailed pets have many parts)

type Joint = { weld: Weld, base: CFrame, anim: string, side: number }
type PetState = {
	model: Model,
	root: BasePart,
	joints: { Joint },
	flying: boolean,
	position: Vector3, -- smoothed ground position
	velocity: Vector3,
	facing: Vector3,
	phase: number,
	shown: boolean,
}

local folder: Folder
local petsByPlayer: { [Player]: { PetState } } = {}
local cheerUntil: { [Player]: number } = {}

local function makePet(def, index: number): PetState
	local model = PetModels.Build(def, { effects = true })
	local root = model.PrimaryPart :: BasePart
	local joints: { Joint } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Weld") and d.Name == "AnimJoint" then
			table.insert(joints, {
				weld = d,
				base = d:GetAttribute("BaseC0") or d.C0,
				anim = d:GetAttribute("Anim") or "",
				side = d:GetAttribute("Side") or 1,
			})
		end
	end

	-- Name tag above the pet, in the rarity color
	local height = model:GetAttribute("Height") or 2.5
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(120, 22)
	billboard.StudsOffset = Vector3.new(0, height + 0.6, 0)
	billboard.MaxDistance = 60
	billboard.Parent = root
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Pets.RarityColor[def.Rarity]
	label.Text = def.Name
	label.Parent = billboard
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.5
	stroke.Parent = label

	model.Parent = folder
	return {
		model = model,
		root = root,
		joints = joints,
		flying = model:GetAttribute("Flying") == true,
		position = Vector3.new(0, -1000, 0), -- snaps into place on the first frame
		velocity = Vector3.zero,
		facing = Vector3.new(0, 0, -1),
		phase = index * 1.7,
		shown = true,
	}
end

local function rebuild(p: Player)
	for _, pet in petsByPlayer[p] or {} do
		pet.model:Destroy()
	end
	local list = {}
	local ids = p:GetAttribute("EquippedPets")
	if type(ids) == "string" and ids ~= "" then
		for i, id in string.split(ids, ",") do
			local def = Pets.ById[id]
			if def then
				table.insert(list, makePet(def, i))
			end
		end
	end
	petsByPlayer[p] = list
end

local function track(p: Player)
	rebuild(p)
	p:GetAttributeChangedSignal("EquippedPets"):Connect(function()
		rebuild(p)
	end)
end

-- Pets of `player` jump for joy for a moment.
function PetFollower.Cheer(player: Player)
	cheerUntil[player] = os.clock() + 1.4
end

----------------------------------------------------------------------
-- Where pets go
----------------------------------------------------------------------

-- Every batting spot in every world (same for all clients).
local battingSpots: { CFrame } = {}
for _, world in Worlds.List do
	for lane = 1, Worlds.LaneCount do
		table.insert(battingSpots, Worlds.GetBattingCFrame(world.Id, lane))
	end
end

-- The batting spot the player is standing on, or nil if they're walking around.
local function battingSpotAt(position: Vector3): CFrame?
	for _, spot in battingSpots do
		local offset = spot.Position - position
		if Vector3.new(offset.X, 0, offset.Z).Magnitude < 4 then
			return spot
		end
	end
	return nil
end

--[[
	Where pet #i sits while its owner is batting. In the batter's frame (X = batter's right = toward the
	catcher / backstop, Z = behind the batter = toward the neighbor lane). Rows of 3 behind the batter's
	right shoulder: inside the own lane (the neighbor's plate starts ~6.8 studs away in +Z and their batter's
	box ~10 studs away), off the pitch line, and below the batting camera so they don't block the view.
]]
local function battingSlot(spot: CFrame, i: number): (Vector3, Vector3)
	local row = (i - 1) // 3
	local col = (i - 1) % 3
	local position = (spot * CFrame.new(8 + row * 3.2, 0, 1.5 + col * 3)).Position
	local plate = spot.Position + Worlds.ContactOffset
	return position, (Vector3.new(plate.X, position.Y, plate.Z) - position).Unit -- watch the plate
end

-- Rows of 3 behind the player while walking.
local function followSlot(root: BasePart, i: number, count: number): Vector3
	local row = (i - 1) // 3
	local inRow = math.min(count - row * 3, 3)
	local col = (i - 1) % 3
	local x = (col - (inRow - 1) / 2) * SPACING
	return (root.CFrame * CFrame.new(x, 0, 5 + row * SPACING)).Position
end

-- Height of the ground under a character (feet level).
local function groundY(character: Model, root: BasePart): number
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.RigType == Enum.HumanoidRigType.R15 then
		return root.Position.Y - humanoid.HipHeight - root.Size.Y / 2
	end
	return root.Position.Y - 3 -- R6: legs are 2 studs + half the root
end

----------------------------------------------------------------------
-- Animation
----------------------------------------------------------------------

local function animateJoints(pet: PetState, t: number, moving: number)
	for _, j in pet.joints do
		local extra
		if j.anim == "Wag" then
			local speed = 6 + moving * 8
			extra = CFrame.Angles(0, math.sin(t * speed + pet.phase) * (0.3 + moving * 0.15), 0)
		elseif j.anim == "Flap" then
			local speed = if pet.flying then 9 else 3
			local amount = if pet.flying then 0.55 else 0.15
			extra = CFrame.Angles(0, 0, j.side * math.sin(t * speed + pet.phase) * amount)
		elseif j.anim == "Spin" then
			extra = CFrame.Angles(0, t * 1.2, 0)
		end
		if extra then
			j.weld.C0 = j.base * extra
		end
	end
end

local function update(dt: number)
	local t = os.clock()
	local follow = 1 - math.exp(-dt * 7)
	local turn = 1 - math.exp(-dt * 10)
	local camera = workspace.CurrentCamera
	local cameraPos = if camera then camera.CFrame.Position else Vector3.zero

	for p, list in petsByPlayer do
		local character = p.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if character and root then
			local ground = groundY(character, root)
			local spot = battingSpotAt(root.Position)
			local cheering = t < (cheerUntil[p] or 0)
			for i, pet in list do
				-- Target spot on the ground, and which way to look when standing still
				local target, idleFacing
				if spot then
					target, idleFacing = battingSlot(spot, i)
				else
					target, idleFacing = followSlot(root, i, #list), root.CFrame.LookVector
				end
				target = Vector3.new(target.X, ground, target.Z)

				local previous = pet.position
				local position
				if (previous - target).Magnitude > 80 then
					position = target -- teleported (e.g. changed worlds): snap instead of flying across the map
				else
					position = previous:Lerp(target, follow)
				end
				local velocity = if dt > 0 then (position - previous) / dt else Vector3.zero
				pet.velocity = pet.velocity:Lerp(velocity, 0.2)
				pet.position = position
				local flat = Vector3.new(pet.velocity.X, 0, pet.velocity.Z)
				local moving = math.clamp(flat.Magnitude / 10, 0, 1)

				-- Face where we're going, or the idle direction
				local wanted = if flat.Magnitude > 1.5 then flat.Unit else Vector3.new(idleFacing.X, 0, idleFacing.Z)
				if wanted.Magnitude > 0.01 then
					pet.facing = pet.facing:Lerp(wanted.Unit, turn)
				end

				-- Hop / hover / cheer
				local lift
				if pet.flying then
					lift = 1.4 + math.sin(t * 3 + pet.phase) * 0.25
				else
					lift = math.abs(math.sin(t * 10 + pet.phase)) * 0.55 * moving
				end
				if cheering then
					lift += math.abs(math.sin(t * 11 + pet.phase)) * 1.4
				end
				local tilt = CFrame.Angles(-moving * 0.12, 0, 0) -- lean forward while running
				local look = if pet.facing.Magnitude > 0.01 then pet.facing.Unit else Vector3.new(0, 0, -1)
				local spin = if cheering
					then CFrame.Angles(0, math.sin(t * 8 + pet.phase) * 0.4, 0)
					else CFrame.identity
				pet.root.CFrame = CFrame.lookAt(
					position + Vector3.new(0, lift, 0),
					position + Vector3.new(0, lift, 0) + look
				) * spin * tilt

				local toCamera = (position - cameraPos).Magnitude
				local show = toCamera < DRAW_DISTANCE
				if show ~= pet.shown then
					pet.shown = show
					pet.model.Parent = if show then folder else nil
				end
				if show and toCamera < ANIMATE_DISTANCE then
					animateJoints(pet, t, moving)
				end
			end
		end
	end
end

function PetFollower.Start()
	folder = Instance.new("Folder")
	folder.Name = "ClientPets"
	folder.Parent = workspace

	for _, p in Players:GetPlayers() do
		track(p)
	end
	Players.PlayerAdded:Connect(track)
	Players.PlayerRemoving:Connect(function(p)
		for _, pet in petsByPlayer[p] or {} do
			pet.model:Destroy()
		end
		petsByPlayer[p] = nil
		cheerUntil[p] = nil
	end)

	RunService.RenderStepped:Connect(update)
end

return PetFollower
