--[[
	PetReveal: the "you got a pet" moment.
	  1) A tall pill-shaped capsule drops in and bounces: a glossy dome in the rarity colour (rainbow for
	     Secret) on a baseball-style bottom with red stitching, a thin gold band between them.
	  2) It shakes with a squash-and-stretch, more times for rarer pets, and cracks appear.
	  3) It pops: the halves fly apart in a flash with confetti (more for rarer pets).
	  4) The 3D pet pops out on a little pedestal and turns slowly; Legendary+ get twinkling sparkles.
	  5) A name card (like the Pets panel cards) slides up: name, rarity, income, NEW DISCOVERY ribbon.
	Everything is plain shapes (no font symbols), so it looks the same on every device.
	Reveals are queued; if several are waiting (e.g. fast swings), they play faster.

	The capsule halves are full circles inside half-height clipping frames (Roblox can't cut a 3D ball
	at runtime). No rotation on the capsule itself: clipping doesn't work on rotated frames.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Format = require(Shared.Format)
local Pets = require(Shared.Pets)
local PetModels = require(Shared.PetModels)

local UI = require(script.Parent.UI)
local ClientState = require(script.Parent.ClientState)
local Sounds = require(script.Parent.Sounds)

local PetReveal = {}

-- Preview tool only: stop at a step ("drop", "crack", "open", "reveal") and leave it on screen.
PetReveal.PreviewPhase = nil :: string?

local C = UI.Colors
local W, H = 360, 420 -- design size of the whole reveal
local CW, CH = 128, 172 -- capsule width / height (a pill)
local S = 6 -- room for the outline inside the clipping frames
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

local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 90)),
	ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 210, 60)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(90, 230, 120)),
	ColorSequenceKeypoint.new(0.75, Color3.fromRGB(80, 170, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 100, 255)),
})

-- One half of the capsule: the whole pill seen through a half-height clipping frame.
local function half(parent: Instance, top: boolean, color: Color3, rainbow: boolean): Frame
	local clip = UI.new("Frame", {
		Name = if top then "TopHalf" else "BottomHalf",
		Position = UDim2.fromOffset(-S, if top then -S else CH / 2),
		Size = UDim2.fromOffset(CW + 2 * S, CH / 2 + S),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = 3,
		Parent = parent,
	})
	local shell = UI.new("Frame", {
		Name = "Shell",
		Position = UDim2.fromOffset(S, if top then S else -CH / 2),
		Size = UDim2.fromOffset(CW, CH),
		BackgroundColor3 = if top
			then (if rainbow then Color3.new(1, 1, 1) else color)
			else Color3.fromRGB(250, 248, 242),
		BackgroundTransparency = if top then 0.08 else 0,
		ZIndex = 3,
		Parent = clip,
	}, { UI.round(), UI.border(C.Ink, 4) })
	if top and rainbow then
		UI.new("UIGradient", { Color = RAINBOW, Rotation = 20, Parent = shell })
	else
		UI.shade(if top then 0.35 else 0.2).Parent = shell
	end
	if top then
		-- shiny highlights on the dome
		UI.new("Frame", {
			Name = "Gloss",
			Position = UDim2.fromOffset(24, 22),
			Size = UDim2.fromOffset(22, 44),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.3,
			ZIndex = 4,
			Parent = shell,
		}, { UI.round() })
		UI.new("Frame", {
			Name = "Gloss2",
			Position = UDim2.fromOffset(52, 16),
			Size = UDim2.fromOffset(12, 12),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.3,
			ZIndex = 4,
			Parent = shell,
		}, { UI.round() })
	else
		-- baseball stitching on the bottom half: two rows of red dashes curving up the sides
		for _, side in { -1, 1 } do
			for i = 0, 4 do
				local t = i / 4
				local x = CW / 2 + side * (CW * 0.3 - t * t * CW * 0.12)
				local y = CH / 2 + 12 + t * (CH / 2 - 30)
				UI.new("Frame", {
					Name = "Stitch",
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromOffset(x, y),
					Size = UDim2.fromOffset(13, 4),
					Rotation = side * (30 - t * 20),
					BackgroundColor3 = Color3.fromRGB(214, 48, 48),
					BorderSizePixel = 0,
					ZIndex = 4,
					Parent = shell,
				}, { UI.round() })
			end
		end
	end
	return clip
end

local function buildCapsule(root: Frame, rarityColor: Color3, rainbow: boolean)
	local capsule = UI.new("Frame", {
		Name = "Capsule",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(CX, CY),
		Size = UDim2.fromOffset(CW, CH),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = root,
	})
	local top = half(capsule, true, rarityColor, rainbow)
	local bottom = half(capsule, false, rarityColor, false)
	-- thin gold band where the halves meet
	local band = UI.new("Frame", {
		Name = "Band",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 4, 0, 9),
		BackgroundColor3 = C.Gold,
		ZIndex = 5,
		Parent = capsule,
	}, { UI.round(), UI.border(C.Ink, 3) })
	-- cracks (shown bit by bit while it shakes): a zig-zag across the dome
	local cracks = {}
	local x = 18
	for i = 1, 5 do
		local up = i % 2 == 1
		local crack = UI.new("Frame", {
			Name = "Crack",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x + 9, CH / 2 - 26 + (if up then -4 else 4)),
			Size = UDim2.fromOffset(22, 4),
			Rotation = if up then -38 else 38,
			BackgroundColor3 = C.Ink,
			BorderSizePixel = 0,
			Visible = false,
			ZIndex = 7,
			Parent = capsule,
		}, { UI.round() })
		table.insert(cracks, crack)
		x += 18
	end
	return capsule, top, bottom, band, cracks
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
		Position = UDim2.fromOffset(CX, CY + CH / 2 + 10),
		Size = UDim2.fromOffset(60, 14),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.65,
		ZIndex = 1,
		Parent = root,
	}, { UI.round() })
	local capsule, top, bottom, band, cracks = buildCapsule(root, rarityColor, def.Rarity == "Secret")
	local squash = UI.new("UIScale", { Scale = 1, Parent = capsule })

	-- 1) Drop in and bounce
	capsule.Position = UDim2.fromOffset(CX, CY - 260)
	tween(shadow, 0.5 * speed, { Size = UDim2.fromOffset(CW, 18) })
	tween(capsule, 0.55 * speed, { Position = UDim2.fromOffset(CX, CY) }, Enum.EasingStyle.Bounce).Completed:Wait()
	if preview == "drop" then
		return
	end

	-- 2) Shake (squash and stretch + side to side); cracks spread on the later shakes
	local shakes = if fast then 2 else 2 + rarityIndex
	for i = 1, shakes do
		Sounds.Play("CrateShake", { Pitch = 1 + i * 0.05 }) -- rising suspense
		local side = if i % 2 == 0 then -1 else 1
		tween(squash, 0.06, { Scale = 1.07 })
		tween(capsule, 0.07, { Position = UDim2.fromOffset(CX + side * 12, CY + 3) }).Completed:Wait()
		tween(squash, 0.06, { Scale = 1 })
		tween(capsule, 0.07, { Position = UDim2.fromOffset(CX, CY) }).Completed:Wait()
		local shown = math.floor(#cracks * i / shakes + 0.5)
		for c = 1, shown do
			cracks[c].Visible = true
		end
		task.wait(0.05 * speed)
	end
	if preview == "crack" then
		return
	end

	-- 3) Pop: the halves fly apart, flash + confetti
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
	for _, crack in cracks do
		crack.Visible = false
	end
	tween(top, 0.35, { Position = UDim2.fromOffset(-S, -S - 90) }, Enum.EasingStyle.Quad)
	tween(bottom, 0.35, { Position = UDim2.fromOffset(-S, CH / 2 + 50) }, Enum.EasingStyle.Quad)
	for _, part in { top, bottom, band, shadow } do
		fadeAll(part, 0.3)
	end
	confetti(root, if rare then 60 else 28, rarityColor)
	if preview == "open" then
		return
	end
	task.wait(0.12)
	capsule:Destroy()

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
