--[[
	PetFollower
	Draws everyone's equipped pets following them around (client-side, reads the "EquippedPets" attribute).
	Models come from Shared/PetModels (real animal shapes with rarity effects).

	Behaviour:
	  - Walking: pets follow freely. Each has its own leash length (4-9 studs) and only starts walking
	    when you get further than that, trailing you along its own path (no rigid formation that swings
	    around when you turn). When you stop they stop, look at you, and now and then wander to a new
	    spot near you. They keep a little space between each other and you, and stay inside the fences.
	    They hop while walking (birds and winged pets fly and flap).
	  - Batting: pets walk to spots behind your back shoulder inside your own lane and watch the plate.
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

local ANIMATE_DISTANCE = 160 -- pets further from the camera only move (no tail/wing animation)
local DRAW_DISTANCE = 220 -- pets further from the camera aren't drawn at all (detailed pets have many parts)

type Joint = { weld: Weld, base: CFrame, anim: string, side: number }
type PetState = {
	model: Model,
	root: BasePart,
	joints: { Joint },
	flying: boolean,
	position: Vector3, -- ground position
	velocity: Vector3,
	facing: Vector3,
	phase: number,
	shown: boolean,
	leash: number, -- how far from its owner it's happy to stay
	wander: Vector3?, -- a spot it's strolling to while the owner stands still
	nextWander: number, -- when it may pick a new spot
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
		leash = 4.5 + (index - 1) * 0.9 + math.random() * 1.5,
		wander = nil,
		nextWander = os.clock() + 2 + math.random() * 4,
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

-- Keeps a ground position inside the play area of the world it's in (so pets don't walk through fences).
local function clampToPlayArea(position: Vector3): Vector3
	local worldId = math.floor(position.X / Worlds.WorldSpacing + 0.5) + 1
	local world = Worlds.ById[worldId]
	if not world then
		return position
	end
	local origin = Worlds.GetOrigin(world.Id)
	local x0, x1, z0, z1 = Worlds.GetPlayArea(world)
	local margin = 1.6
	return Vector3.new(
		math.clamp(position.X, origin.X + x0 + margin, origin.X + x1 - margin),
		position.Y,
		math.clamp(position.Z, origin.Z + z0 + margin, origin.Z + z1 - margin)
	)
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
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

local SNAP_DISTANCE = 70 -- further than this (e.g. after travelling): appear next to the owner
local SPACE = 3 -- pets keep this much room between each other
local OWNER_SPACE = 3.6 -- ...and this much from their owner

local function update(dt: number)
	local t = os.clock()
	local turn = 1 - math.exp(-dt * 9)
	local accel = 1 - math.exp(-dt * 6)
	local camera = workspace.CurrentCamera
	local cameraPos = if camera then camera.CFrame.Position else Vector3.zero

	for p, list in petsByPlayer do
		local character = p.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if character and root then
			local ground = groundY(character, root)
			local owner = Vector3.new(root.Position.X, ground, root.Position.Z)
			local ownerSpeed = flat(root.AssemblyLinearVelocity).Magnitude
			local spot = battingSpotAt(root.Position)
			local cheering = t < (cheerUntil[p] or 0)
			for i, pet in list do
				local position = Vector3.new(pet.position.X, ground, pet.position.Z)
				if (position - owner).Magnitude > SNAP_DISTANCE then
					-- teleported (changed worlds, respawned): appear just behind the owner
					position = owner
						- flat(root.CFrame.LookVector) * pet.leash
						+ Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 2
					pet.velocity = Vector3.zero
					pet.wander = nil
				end

				-- Where does it want to go?
				local target: Vector3
				local lookAt: Vector3? = nil
				if spot then
					local slot, idleFacing = battingSlot(spot, i)
					target = Vector3.new(slot.X, ground, slot.Z)
					lookAt = target + idleFacing
					pet.wander = nil
				else
					local away = flat(position - owner)
					local distance = away.Magnitude
					local leash = if ownerSpeed > 1 then pet.leash * 0.7 else pet.leash -- closer while walking
					if distance > leash + 1.2 then
						-- too far: walk back to leash length, along its own line to the owner
						target = owner + away.Unit * leash
						pet.wander = nil
					elseif pet.wander then
						target = pet.wander
						if flat(pet.wander - position).Magnitude < 0.8 then
							pet.wander = nil
						end
					else
						target = position -- happy where it is
						if ownerSpeed < 1 and t > pet.nextWander then
							-- owner is standing around: stroll to a new spot nearby
							local angle = math.random() * math.pi * 2
							local r = 4.5 + math.random() * math.max(0.5, pet.leash - 4.5)
							pet.wander =
								clampToPlayArea(owner + Vector3.new(math.cos(angle) * r, 0, math.sin(angle) * r))
							pet.nextWander = t + 3 + math.random() * 5
						end
					end
					if flat(target - position).Magnitude < 0.5 then
						lookAt = owner -- standing: look at the owner
					end
				end

				-- Keep some room between pets and from the owner
				local push = Vector3.zero
				for j, other in list do
					if j ~= i then
						local d = flat(position - other.position)
						if d.Magnitude < SPACE and d.Magnitude > 0.01 then
							push += d.Unit * (SPACE - d.Magnitude)
						end
					end
				end
				local fromOwner = flat(position - owner)
				if not spot and fromOwner.Magnitude < OWNER_SPACE and fromOwner.Magnitude > 0.01 then
					push += fromOwner.Unit * (OWNER_SPACE - fromOwner.Magnitude)
				end

				-- Steer: speed grows with distance, capped a bit above the owner's speed
				local toTarget = flat(target - position) + push * 3
				local maxSpeed = math.max(12, ownerSpeed * 1.25 + 4)
				local desired = if toTarget.Magnitude > 0.05
					then toTarget.Unit * math.min(toTarget.Magnitude * 3, maxSpeed)
					else Vector3.zero
				pet.velocity = pet.velocity:Lerp(desired, accel)
				position = clampToPlayArea(position + pet.velocity * dt)
				pet.position = position
				local speed = pet.velocity.Magnitude
				local moving = math.clamp(speed / 10, 0, 1)

				-- Face where it's walking; when standing, look at the owner (or the plate while batting)
				local wanted
				if speed > 1.5 then
					wanted = pet.velocity.Unit
				elseif lookAt then
					wanted = flat(lookAt - position)
				end
				if wanted and wanted.Magnitude > 0.01 then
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
