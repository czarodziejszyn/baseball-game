--[[
	PetFollower
	Draws everyone's equipped pets following them around (client-side, reads the "EquippedPets" attribute).
	Pets are simple colored spheres with eyes for now - swap `makePetModel` for real models later.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Pets = require(Shared.Pets)
local Worlds = require(Shared.Worlds)

local PetFollower = {}

local folder: Folder
local petsByPlayer: { [Player]: { Model } } = {}

local function makePetModel(def): Model
	local model = Instance.new("Model")
	model.Name = def.Name

	local body = Instance.new("Part")
	body.Name = "Body"
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.new(2, 2, 2)
	body.Color = def.Color
	body.Material = if Pets.RarityOrder[def.Rarity] >= Pets.RarityOrder.Legendary
		then Enum.Material.Neon
		else Enum.Material.SmoothPlastic
	body.Anchored = true
	body.CanCollide = false
	body.CanQuery = false
	body.CanTouch = false
	body.CastShadow = false
	body.Parent = model
	model.PrimaryPart = body

	for _, side in { -1, 1 } do
		local eye = Instance.new("Part")
		eye.Shape = Enum.PartType.Ball
		eye.Size = Vector3.new(0.45, 0.45, 0.45)
		eye.Color = Color3.new(0.05, 0.05, 0.05)
		eye.Anchored = true
		eye.CanCollide = false
		eye.CanQuery = false
		eye.CanTouch = false
		eye.Name = "Eye"
		eye:SetAttribute("Offset", Vector3.new(side * 0.42, 0.3, -0.85))
		eye.Parent = model
	end

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(120, 22)
	billboard.StudsOffset = Vector3.new(0, 1.8, 0)
	billboard.MaxDistance = 60
	billboard.Parent = body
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

	return model
end

local function rebuild(p: Player)
	for _, model in petsByPlayer[p] or {} do
		model:Destroy()
	end
	local list = {}
	local ids = p:GetAttribute("EquippedPets")
	if type(ids) == "string" and ids ~= "" then
		for _, id in string.split(ids, ",") do
			local def = Pets.ById[id]
			if def then
				local model = makePetModel(def)
				model.Parent = folder
				table.insert(list, model)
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
local function battingSlot(spot: CFrame, i: number): CFrame
	local row = (i - 1) // 3
	local col = (i - 1) % 3
	local position = (spot * CFrame.new(8 + row * 3.2, 0, 1.5 + col * 3)).Position
	local plate = spot.Position + Worlds.ContactOffset
	return CFrame.lookAt(position, Vector3.new(plate.X, position.Y, plate.Z)) -- watch the plate
end

local function update(dt: number)
	local t = os.clock()
	local alpha = 1 - math.exp(-dt * 8)
	for p, list in petsByPlayer do
		local character = p.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local count = #list
			local spot = battingSpotAt(root.Position)
			for i, model in list do
				local body = model.PrimaryPart :: BasePart
				-- Two rows behind the player
				local row = if i <= 3 then 0 else 1
				local inRow = math.min(count - row * 3, 3)
				local col = (i - 1) % 3
				local x = (col - (inRow - 1) / 2) * 3.2
				local bob = math.sin(t * 4 + i) * 0.3
				local target = if spot
					then battingSlot(spot, i) * CFrame.new(0, -1.6 + bob, 0)
					else root.CFrame * CFrame.new(x, -1.6 + bob, 5 + row * 3.2)
				local current = body.CFrame
				local newCFrame = current:Lerp(target, alpha)
				-- Teleported far away (e.g. changed worlds)? Snap instead of flying across the map.
				if (current.Position - target.Position).Magnitude > 80 then
					newCFrame = target
				end
				body.CFrame = newCFrame
				for _, child in model:GetChildren() do
					if child.Name == "Eye" and child:IsA("BasePart") then
						child.CFrame = newCFrame * CFrame.new(child:GetAttribute("Offset"))
					end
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
		for _, model in petsByPlayer[p] or {} do
			model:Destroy()
		end
		petsByPlayer[p] = nil
	end)

	RunService.RenderStepped:Connect(update)
end

return PetFollower
