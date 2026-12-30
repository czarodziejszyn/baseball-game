--[[
	PetReveal: the "you got a pet" moment.
	  1) A 3D capsule (RevealCapsule: glossy dome in the rarity colour - rainbow for Secret - on a white
	     base with a gold ridge) drops in and bounces.
	  2) It wobbles from its base, more times for rarer pets; light in the rarity colour leaks out of the
	     seam and gets brighter with every shake.
	  3) It pops: the lid flies up and flips back, the base drops away, a flash and confetti.
	  4) The 3D pet pops out on a little pedestal and turns slowly; Legendary+ get twinkling sparkles.
	  5) A name card (like the Pets panel cards) slides up: name, rarity, income, NEW DISCOVERY ribbon.
	Everything is plain shapes (no font symbols), so it looks the same on every device.
	Reveals are queued; if several are waiting (e.g. fast swings), they play faster.

	The capsule is 3D (a ViewportFrame); the flash, confetti, pedestal and card are 2D.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Format = require(Shared.Format)
local Pets = require(Shared.Pets)
local PetModels = require(Shared.PetModels)

local UI = require(script.Parent.UI)
local RevealCapsule = require(script.Parent.RevealCapsule)
local ClientState = require(script.Parent.ClientState)
local Sounds = require(script.Parent.Sounds)

local PetReveal = {}

-- Preview tool only: stop at a step ("drop", "crack", "open", "reveal") and leave it on screen.
PetReveal.PreviewPhase = nil :: string?

local C = UI.Colors
local W, H = 360, 420 -- design size of the whole reveal
local VIEW_W, VIEW_H = 220, 260 -- the capsule's viewport
local CX, CY = W / 2, 150 -- capsule centre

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

-- Fades a frame and everything in it (backgrounds, strokes, text).
local function fadeAll(root: Instance, seconds: number)
	for _, d in { root, table.unpack(root:GetDescendants()) } do
		if d:IsA("GuiObject") then
			tween(d, seconds, { BackgroundTransparency = 1 })
			if d:IsA("TextLabel") then
				tween(d, seconds, { TextTransparency = 1 })
			end
		elseif d:IsA("UIStroke") then
			tween(d, seconds, { Transparency = 1 })
		end
	end
end

local CONFETTI_COLORS = {
	Color3.fromRGB(255, 90, 120),
	Color3.fromRGB(255, 210, 60),
	Color3.fromRGB(90, 200, 255),
	Color3.fromRGB(120, 230, 120),
	Color3.fromRGB(200, 120, 255),
	Color3.new(1, 1, 1),
}

local function confetti(root: Frame, count: number, rarityColor: Color3)
	local rng = Random.new()
	for i = 1, count do
		local piece = UI.new("Frame", {
			Name = "Confetti",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(CX, CY),
			Size = UDim2.fromOffset(rng:NextInteger(7, 11), rng:NextInteger(12, 18)),
			Rotation = rng:NextInteger(0, 180),
			BackgroundColor3 = if i % 3 == 0
				then rarityColor
				else CONFETTI_COLORS[rng:NextInteger(1, #CONFETTI_COLORS)],
			BorderSizePixel = 0,
			ZIndex = 9,
			Parent = root,
		}, { UI.corner(2) })
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = rng:NextNumber(90, 190)
		local out = Vector2.new(math.cos(angle) * dist, math.sin(angle) * dist * 0.7 - 40)
		tween(piece, 0.5, {
			Position = UDim2.fromOffset(CX + out.X, CY + out.Y),
			Rotation = piece.Rotation + rng:NextInteger(-200, 200),
		})
		task.delay(0.5, function()
			if piece.Parent then
				tween(piece, 0.9, {
					Position = UDim2.fromOffset(CX + out.X * 1.1, CY + out.Y + 120),
					BackgroundTransparency = 1,
				}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			end
		end)
	end
end

local function sparkles(root: Frame, color: Color3)
	local spots = { { -95, -70 }, { 100, -50 }, { -80, 45 }, { 92, 52 }, { 0, -105 } }
	for i, spot in spots do
		local star = UI.new("Frame", {
			Name = "Sparkle",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(CX + spot[1], CY + spot[2]),
			Size = UDim2.fromOffset(14, 14),
			Rotation = 45,
			BackgroundColor3 = if i % 2 == 0 then Color3.new(1, 1, 1) else color,
			ZIndex = 9,
			Parent = root,
		}, { UI.corner(3), UI.border(C.Ink, 2) })
		local twinkle = UI.new("UIScale", { Scale = 0.4, Parent = star })
		TweenService:Create(
			twinkle,
			TweenInfo.new(0.45 + i * 0.07, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Scale = 1.15 }
		):Play()
	end
end

local function nameCard(root: Frame, item, def, rarityColor: Color3)
	local card = UI.card({
		Name = "NameCard",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(CX, 270),
		Size = UDim2.fromOffset(300, 126),
		ZIndex = 10,
		Parent = root,
	})
	-- rarity stripe along the top
	UI.new("Frame", {
		Name = "Stripe",
		Size = UDim2.new(1, 0, 0, 14),
		BackgroundColor3 = rarityColor,
		ZIndex = 10,
		Parent = card,
	}, { UI.corner(12), UI.shade(0.2) })
	UI.chip({
		Name = "Ribbon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.fromOffset(if item.NewDiscovery then 220 else 130, 30),
		Text = if item.NewDiscovery then "★ NEW DISCOVERY ★" else "NEW PET!",
		BackgroundColor3 = if item.NewDiscovery then C.Gold else C.Blue,
		ZIndex = 12,
		Parent = card,
	})
	UI.label({
		Name = "PetName",
		Position = UDim2.fromOffset(10, 26),
		Size = UDim2.new(1, -20, 0, 34),
		Text = def.Name,
		TextColor3 = C.Ink,
		ZIndex = 11,
		Parent = card,
	}, { UI.maxText(32) })
	UI.chip({
		Name = "Rarity",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 62),
		Size = UDim2.fromOffset(140, 24),
		Text = string.upper(def.Rarity),
		BackgroundColor3 = C.Ink,
		TextColor3 = UI.lighten(rarityColor, 0.25),
		ZIndex = 11,
		Parent = card,
	})
	local cashMultiplier = ClientState.Data and ClientState.Data.CashMultiplier or 1
	UI.label({
		Name = "Income",
		Position = UDim2.fromOffset(10, 92),
		Size = UDim2.new(1, -20, 0, 24),
		Text = ("%s/s  •  %s"):format(
			Format.Cash(def.Income * cashMultiplier),
			if item.Equipped then "Equipped!" else "Added to inventory"
		),
		TextColor3 = C.GreenDark,
		ZIndex = 11,
		Parent = card,
	}, { UI.maxText(20) })
	return card
end

local function play(item, fast: boolean)
	local def = Pets.ById[item.PetId]
	if not def then
		return
	end
	local rarityIndex = Pets.RarityOrder[def.Rarity]
	local rarityColor = Pets.RarityColor[def.Rarity]
	local rare = rarityIndex >= Pets.RarityOrder.Legendary
	local speed = if fast then 0.6 else 1
	local preview = PetReveal.PreviewPhase

	local root = UI.new("Frame", {
		Name = "Reveal",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.fromOffset(W, H),
		BackgroundTransparency = 1,
		Parent = getGui(),
	})
	local rootScale = UI.new("UIScale", { Scale = UI.GetScale(), Parent = root }) -- screen scale

	-- floor shadow under the capsule (grows as it lands)
	local shadow = UI.new("Frame", {
		Name = "Shadow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(CX, CY + 104),
		Size = UDim2.fromOffset(50, 12),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.6,
		ZIndex = 1,
		Parent = root,
	}, { UI.round() })

	-- the 3D capsule
	local view = UI.new("ViewportFrame", {
		Name = "CapsuleView",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(CX, CY),
		Size = UDim2.fromOffset(VIEW_W, VIEW_H),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(150, 150, 162),
		LightColor = Color3.fromRGB(255, 250, 240),
		LightDirection = Vector3.new(0.5, -1, 0.6), -- from the upper left, in front
		ZIndex = 3,
		Parent = root,
	})
	view:SetAttribute("Preview", "Capsule") -- (label for the UI preview tool)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.CFrame = CFrame.lookAt(Vector3.new(-0.5, 0.9, -7.2), Vector3.new(0, 0.1, 0))
	camera.Parent = view
	view.CurrentCamera = camera
	local capsule = RevealCapsule.Build(rarityColor)
	capsule.Model.Parent = view
	local rainbow = def.Rarity == "Secret"

	-- Animated each frame from two numbers: tilt (degrees, rocking on its base) and open (0..1).
	local tilt = Instance.new("NumberValue")
	local open = Instance.new("NumberValue")
	local parts = {}
	for _, d in capsule.Model:GetDescendants() do
		if d:IsA("BasePart") and d ~= capsule.Glow then
			parts[d] = d.Transparency
		end
	end
	local half = RevealCapsule.Height / 2
	local animate = RunService.RenderStepped:Connect(function()
		local o = open.Value
		-- rock around the bottom of the capsule, like something standing on the floor
		local base = CFrame.new(0, -half, 0) * CFrame.Angles(0, 0, math.rad(tilt.Value)) * CFrame.new(0, half, 0)
		capsule.Bottom:PivotTo(base * CFrame.new(0, -o * 1.2, 0))
		capsule.Top:PivotTo(base * CFrame.new(o * 0.7, o * 2.6, o * 0.9) * CFrame.Angles(-o * 1.5, 0, -o * 0.8))
		if o > 0 then
			for p, t in parts do
				p.Transparency = math.max(t, o)
			end
			capsule.Glow.Transparency = math.max(capsule.Glow.Transparency, o)
		end
		if rainbow then
			RevealCapsule.Tint(capsule, Color3.fromHSV((os.clock() * 0.35) % 1, 0.65, 1))
		end
	end)

	-- 1) Drop in and bounce
	view.Position = UDim2.fromOffset(CX, CY - 280)
	tween(shadow, 0.5 * speed, { Size = UDim2.fromOffset(136, 20) })
	tween(view, 0.55 * speed, { Position = UDim2.fromOffset(CX, CY) }, Enum.EasingStyle.Bounce).Completed:Wait()
	if preview == "drop" then
		return
	end

	-- 2) Wobble; the seam glows brighter with every shake
	local shakes = if fast then 2 else 2 + rarityIndex
	for i = 1, shakes do
		Sounds.Play("CrateShake", { Pitch = 1 + i * 0.05 }) -- rising suspense
		local side = if i % 2 == 0 then -1 else 1
		local lean = 9 + 9 * i / shakes
		tween(tilt, 0.08, { Value = side * lean }, Enum.EasingStyle.Sine).Completed:Wait()
		tween(tilt, 0.1, { Value = -side * lean * 0.4 }, Enum.EasingStyle.Sine).Completed:Wait()
		tween(tilt, 0.08, { Value = 0 }, Enum.EasingStyle.Sine).Completed:Wait()
		capsule.Glow.Transparency = 1 - 0.9 * i / shakes
		task.wait(0.06 * speed)
	end
	if preview == "shake" then
		return
	end

	-- 3) Pop: lid flies off, base drops, flash + confetti
	Sounds.Play("CrateOpen")
	local flash = UI.new("Frame", {
		Name = "Flash",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(CX, CY),
		Size = UDim2.fromOffset(60, 60),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 8,
		Parent = root,
	}, { UI.round() })
	tween(flash, 0.35, { Size = UDim2.fromOffset(320, 320), BackgroundTransparency = 1 })
	tween(open, 0.45, { Value = 1 }, Enum.EasingStyle.Quad)
	fadeAll(shadow, 0.3)
	confetti(root, if rare then 60 else 28, rarityColor)
	if preview == "open" then
		return
	end
	task.wait(0.3)
	animate:Disconnect()
	view:Destroy()

	-- 4) The pet on its pedestal
	Sounds.Play(
		if rare then "RevealLegendary" elseif rarityIndex >= Pets.RarityOrder.Rare then "RevealRare" else "RevealCommon"
	)
	if item.NewDiscovery then
		Sounds.Play("NewDiscovery")
	end
	local pedestal = UI.new("Frame", {
		Name = "Pedestal",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(CX, CY + 72),
		Size = UDim2.fromOffset(170, 40),
		BackgroundColor3 = rarityColor,
		ZIndex = 2,
		Parent = root,
	}, { UI.round(), UI.border(C.Ink, 4), UI.shade(0.35) })
	UI.new("Frame", { -- top face of the pedestal
		Name = "Top",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 3),
		Size = UDim2.new(1, -16, 0, 20),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.55,
		ZIndex = 2,
		Parent = pedestal,
	}, { UI.round() })
	local pedestalScale = UI.new("UIScale", { Scale = 0, Parent = pedestal })
	tween(pedestalScale, 0.25 * speed, { Scale = 1 }, Enum.EasingStyle.Back)

	local angle = 0
	local petModel: Model? = nil
	local spin = RunService.RenderStepped:Connect(function(dt)
		angle = (angle + dt * 40) % 360
		if petModel then
			petModel:PivotTo(CFrame.Angles(0, math.rad(angle), 0)) -- turntable
		end
	end)
	local pet = UI.new("ViewportFrame", {
		Name = "Pet",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(CX, CY - 10),
		Size = UDim2.fromOffset(210, 210),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = root,
	})
	petModel = PetModels.FillViewport(pet, def)
	local petScale = UI.new("UIScale", { Scale = 0, Parent = pet })
	tween(petScale, 0.35 * speed, { Scale = 1 }, Enum.EasingStyle.Back)
	if rare then
		sparkles(root, rarityColor)
	end

	-- 5) Name card slides up
	local card = nameCard(root, item, def, rarityColor)
	card.Position = UDim2.fromOffset(CX, 330)
	local cardScale = UI.new("UIScale", { Scale = 0.6, Parent = card })
	tween(card, 0.3 * speed, { Position = UDim2.fromOffset(CX, 270) }, Enum.EasingStyle.Back)
	tween(cardScale, 0.3 * speed, { Scale = 1 }, Enum.EasingStyle.Back)
	if preview == "reveal" then
		return
	end

	-- 6) Hold, then shrink away
	task.wait((if fast then 0.7 else 1.5 + rarityIndex * 0.12))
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
