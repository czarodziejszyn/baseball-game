--[[
	PetFollower
	Draws everyone's equipped pets following them around (client-side, reads the "EquippedPets" attribute).
	Pets are simple colored spheres with eyes for now - swap `makePetModel` for real models later.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Pets = require(Shared.Pets)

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

local function update(dt: number)
	local t = os.clock()
	local alpha = 1 - math.exp(-dt * 8)
	for p, list in petsByPlayer do
		local character = p.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local count = #list
			for i, model in list do
				local body = model.PrimaryPart :: BasePart
				-- Two rows behind the player
				local row = if i <= 3 then 0 else 1
				local inRow = math.min(count - row * 3, 3)
				local col = (i - 1) % 3
				local x = (col - (inRow - 1) / 2) * 3.2
				local bob = math.sin(t * 4 + i) * 0.3
				local target = root.CFrame * CFrame.new(x, -1.6 + bob, 5 + row * 3.2)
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
