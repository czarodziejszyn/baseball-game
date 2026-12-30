--[[
	PetReveal
	When you get a pet, a big 3D baseball appears and wobbles (longer for rarer pets, glowing in the rarity
	color), bursts open, and the 3D pet pops out turning around, with spinning light rays, its name,
	rarity and income.
	Reveals are queued; if several are waiting (e.g. fast swings), they play faster.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Format = require(Shared.Format)
local Pets = require(Shared.Pets)
local PetModels = require(Shared.PetModels)
local Skins = require(Shared.Skins)

local UI = require(script.Parent.UI)
local ClientState = require(script.Parent.ClientState)
local Sounds = require(script.Parent.Sounds)

local PetReveal = {}

local gui: ScreenGui? = nil
local queue = {}
local playing = false

local function getGui(): ScreenGui
	if not gui then
		gui = UI.new("ScreenGui", {
			Name = "PetReveal",
			ResetOnSpawn = false,
			DisplayOrder = 15,
			IgnoreGuiInset = true,
			Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
		})
	end
	return gui :: ScreenGui
end

local function tween(
	instance: Instance,
	seconds: number,
	goal,
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?
)
	local t = TweenService:Create(
		instance,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
		goal
	)
	t:Play()
	return t
end

local function centered(props)
	props.AnchorPoint = Vector2.new(0.5, 0.5)
	return props
end

local function play(item, fast: boolean)
	local def = Pets.ById[item.PetId]
	if not def then
		return
	end
	local rarityIndex = Pets.RarityOrder[def.Rarity]
	local rarityColor = Pets.RarityColor[def.Rarity]
	local speed = if fast then 0.6 else 1

	local root = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.47),
		Size = UDim2.fromOffset(340, 320),
		BackgroundTransparency = 1,
		Parent = getGui(),
	})
	local rootScale = UI.new("UIScale", { Scale = UI.GetScale(), Parent = root }) -- screen scale

	-- Light rays behind everything (hidden until the crate opens)
	local rays = UI.new(
		"Frame",
		centered({
			Position = UDim2.fromOffset(170, 115),
			Size = UDim2.fromOffset(300, 300),
			BackgroundTransparency = 1,
			Visible = false,
			Parent = root,
		})
	)
	-- (GUI rotation isn't inherited by children, so each ray is rotated on its own.)
	local rayBars = {}
	for i = 0, 5 do
		rayBars[i + 1] = UI.new(
			"Frame",
			centered({
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.new(0, 26, 1, 0),
				Rotation = i * 30,
				BackgroundColor3 = rarityColor,
				BackgroundTransparency = 0.55,
				BorderSizePixel = 0,
				Parent = rays,
			}),
			{ UI.corner(13) }
		)
	end
	local glow = UI.new(
		"Frame",
		centered({
			Position = UDim2.fromOffset(170, 115),
			Size = UDim2.fromOffset(170, 170),
			BackgroundColor3 = rarityColor,
			BackgroundTransparency = 0.45,
			Visible = false,
			Parent = root,
		}),
		{ UI.round() }
	)

	-- The "crate": a big 3D baseball (glowing behind it for Rare and better)
	local crate = UI.new(
		"ViewportFrame",
		centered({
			Position = UDim2.fromOffset(170, 115),
			Size = UDim2.fromOffset(150, 150),
			BackgroundTransparency = 1,
			Ambient = Color3.fromRGB(180, 180, 185),
			LightDirection = Vector3.new(-0.5, -1, -0.7),
			ZIndex = 2,
			Parent = root,
		})
	)
	local crateScale = UI.new("UIScale", { Scale = 0, Parent = crate })
	local ballCamera = Instance.new("Camera")
	ballCamera.FieldOfView = 30
	ballCamera.CFrame = CFrame.lookAt(Vector3.new(0.6, 0.5, -2.9), Vector3.zero)
	ballCamera.Parent = crate
	crate.CurrentCamera = ballCamera
	local ballModel = Skins.BuildBall({ Id = "w1_baseball", Color = Color3.new(1, 1, 1) })
	ballModel.Parent = crate
	glow.Visible = rarityIndex >= 3

	-- 1) Crate pops in
	tween(crateScale, 0.25 * speed, { Scale = 1 }, Enum.EasingStyle.Back).Completed:Wait()

	-- 2) Shake side to side: rarer pets = more suspense
	local shakes = if fast then 2 else 2 + rarityIndex
	for i = 1, shakes do
		local offset = if i % 2 == 0 then -9 else 9
		Sounds.Play("CrateShake", { Pitch = 1 + i * 0.05 }) -- rising suspense
		ballModel:PivotTo(CFrame.Angles(0, i * 0.5, math.rad(offset * 2.5))) -- wobble
		tween(crate, 0.06, { Position = UDim2.fromOffset(170 + offset, 115) }).Completed:Wait()
	end
	crate.Position = UDim2.fromOffset(170, 115)

	-- 3) Burst: crate grows and vanishes, white flash
	Sounds.Play("CrateOpen")
	local flash = UI.new(
		"Frame",
		centered({
			Position = UDim2.fromOffset(170, 115),
			Size = UDim2.fromOffset(60, 60),
			BackgroundColor3 = Color3.new(1, 1, 1),
			ZIndex = 5,
			Parent = root,
		}),
		{ UI.round() }
	)
	tween(flash, 0.3, { Size = UDim2.fromOffset(300, 300), BackgroundTransparency = 1 })
	tween(crateScale, 0.12, { Scale = 1.5 })
	task.wait(0.1)
	crate:Destroy()

	-- 4) The pet appears
	local rarest = Pets.RarityOrder.Legendary
	Sounds.Play(
		if rarityIndex >= rarest
			then "RevealLegendary"
			elseif rarityIndex >= Pets.RarityOrder.Rare then "RevealRare"
			else "RevealCommon"
	)
	if item.NewDiscovery then
		Sounds.Play("NewDiscovery")
	end
	rays.Visible = true
	glow.Visible = true
	local angle = 0
	local petModel: Model? = nil
	local spin = RunService.RenderStepped:Connect(function(dt)
		angle = (angle + dt * 40) % 360
		for i, bar in rayBars do
			bar.Rotation = angle + (i - 1) * 30
		end
		if petModel then
			petModel:PivotTo(CFrame.Angles(0, math.rad(angle), 0)) -- turntable
		end
	end)

	local pet = UI.new(
		"ViewportFrame",
		centered({
			Position = UDim2.fromOffset(170, 115),
			Size = UDim2.fromOffset(200, 200),
			BackgroundTransparency = 1,
			ZIndex = 3,
			Parent = root,
		})
	)
	petModel = PetModels.FillViewport(pet, def)
	local petScale = UI.new("UIScale", { Scale = 0, Parent = pet })
	tween(petScale, 0.35 * speed, { Scale = 1 }, Enum.EasingStyle.Back)

	local function text(y: number, height: number, value: string, color: Color3, stroke: number)
		return UI.label({
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromOffset(170, y),
			Size = UDim2.fromOffset(340, height),
			Text = value,
			TextColor3 = color,
			ZIndex = 4,
			Parent = root,
		}, { UI.textStroke(stroke) })
	end
	local cashMultiplier = ClientState.Data and ClientState.Data.CashMultiplier or 1
	text(
		198,
		34,
		if item.NewDiscovery then "★ NEW DISCOVERY! ★" else "NEW PET!",
		if item.NewDiscovery then UI.Theme.Accent else UI.Theme.Text,
		2.5
	)
	text(232, 28, def.Name, UI.Theme.Text, 2)
	text(260, 24, def.Rarity, rarityColor, 2)
	text(
		286,
		22,
		("%s/s  •  %s"):format(
			Format.Cash(def.Income * cashMultiplier),
			if item.Equipped then "Equipped!" else "Added to inventory"
		),
		Color3.fromRGB(120, 240, 120),
		1.5
	)

	-- 5) Hold, then shrink away
	task.wait((if fast then 0.7 else 1.4 + rarityIndex * 0.1))
	tween(rootScale, 0.2, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In).Completed:Wait()
	spin:Disconnect()
	root:Destroy()
end

local function run()
	playing = true
	while #queue > 0 do
		local item = table.remove(queue, 1)
		local ok, err = pcall(play, item, #queue > 0)
		if not ok then
			warn("[PetReveal]", err)
		end
	end
	playing = false
end

-- petResult = the `Pet` table from a hit result (PetId, Sold, Equipped, NewDiscovery...)
function PetReveal.Show(petResult)
	if not petResult or petResult.Sold then
		return
	end
	-- Don't let a long backlog build up (e.g. Auto Swing): keep the newest few.
	if #queue >= 3 then
		table.remove(queue, 1)
	end
	table.insert(queue, petResult)
	if not playing then
		task.spawn(run)
	end
end

return PetReveal
