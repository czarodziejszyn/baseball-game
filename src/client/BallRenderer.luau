--[[
	BallRenderer
	Plays the whole hit for every player (client-side only, so it's smooth and cheap):
	  1. The batter takes a stance (when they start a swing).
	  2. The ball is tossed up in front of the batter while the batter swings.
	  3. Contact: flash, shockwave, sparks. A PERFECT hit freezes for a moment and shakes your camera.
	  4. The ball flies down the field (your own manual hits get a follow camera and a live distance counter).
	  5. Landing: distance label, dust, and a golden beam for a new record.
	Timings come from Worlds.GetHitTimeline so they match the server (which blocks the next swing until landing).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local Worlds = require(Shared.Worlds)
local Skins = require(Shared.Skins)
local Remotes = require(Shared.Remotes)

local UI = require(script.Parent.UI)
local BatterAnimator = require(script.Parent.BatterAnimator)

local BallRenderer = {}

local player = Players.LocalPlayer
local folder: Folder
local counterLabel: TextLabel

BallRenderer.FollowCamera = true
local cameraToken = 0
local shakeUntil = 0
local SHAKE_TIME = 0.3

----------------------------------------------------------------------
-- Effects
----------------------------------------------------------------------

local function effectPart(props): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = folder
	return p
end

local function billboardText(
	anchor: BasePart,
	text: string,
	color: Color3,
	size: UDim2,
	offsetY: number,
	onTop: boolean
)
	local billboard = Instance.new("BillboardGui")
	billboard.Size = size
	billboard.StudsOffset = Vector3.new(0, offsetY, 0)
	billboard.AlwaysOnTop = onTop
	billboard.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = color
	label.Text = text
	label.Parent = billboard
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Parent = label
	return label
end

-- Flash + shockwave ring + sparks where the bat meets the ball.
local function impactEffect(position: Vector3, perfect: boolean, label: string?)
	local color = if perfect then Color3.fromRGB(255, 210, 60) else Color3.new(1, 1, 1)

	local flash = effectPart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.6,
		Position = position,
		Material = Enum.Material.Neon,
		Color = color,
	})
	TweenService:Create(flash, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.one * (if perfect then 7 else 4),
		Transparency = 1,
	}):Play()

	-- Flat disc facing the field that expands like a shockwave
	local ring = effectPart({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.15, 1, 1),
		CFrame = CFrame.new(position) * CFrame.Angles(0, math.rad(90), 0),
		Material = Enum.Material.Neon,
		Color = color,
		Transparency = 0.3,
	})
	TweenService:Create(ring, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.15, if perfect then 16 else 9, if perfect then 16 else 9),
		Transparency = 1,
	}):Play()

	local sparkHolder = effectPart({ Size = Vector3.one * 0.2, Position = position, Transparency = 1 })
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Rate = 0
	sparks.EmissionDirection = Enum.NormalId.Back -- toward the field (+Z)
	sparks.SpreadAngle = Vector2.new(55, 55)
	sparks.Speed = NumberRange.new(20, 45)
	sparks.Lifetime = NumberRange.new(0.25, 0.55)
	sparks.Size = NumberSequence.new(if perfect then 0.7 else 0.45, 0)
	sparks.LightEmission = 1
	sparks.Color = ColorSequence.new(color)
	sparks.Parent = sparkHolder
	sparks:Emit(if perfect then 50 else 20)

	if label == "PERFECT" or label == "GREAT" then
		billboardText(
			sparkHolder,
			label .. "!",
			if perfect then Color3.fromRGB(255, 210, 60) else Color3.fromRGB(90, 230, 110),
			UDim2.fromOffset(160, 44),
			3,
			false
		)
	end

	task.delay(1, function()
		flash:Destroy()
		ring:Destroy()
		sparkHolder:Destroy()
	end)
end

local function landingEffect(position: Vector3, text: string, big: boolean)
	local anchor = effectPart({ Size = Vector3.one, Position = position, Transparency = 1 })
	billboardText(
		anchor,
		text,
		if big then Color3.fromRGB(255, 220, 60) else Color3.new(1, 1, 1),
		if big then UDim2.fromOffset(260, 60) else UDim2.fromOffset(160, 36),
		4,
		big
	)
	local dust = Instance.new("ParticleEmitter")
	dust.Rate = 0
	dust.Lifetime = NumberRange.new(0.4, 0.8)
	dust.Speed = NumberRange.new(6, 12)
	dust.SpreadAngle = Vector2.new(180, 30)
	dust.Size = NumberSequence.new(1.2, 0)
	dust.Color = ColorSequence.new(Color3.fromRGB(230, 220, 190))
	dust.Parent = anchor
	dust:Emit(if big then 30 else 10)
	task.delay(2.5, function()
		anchor:Destroy()
	end)
end

-- Tall golden light beam + sparkles where a record-breaking ball landed.
local function recordBeam(position: Vector3)
	local beam = effectPart({
		Material = Enum.Material.Neon,
		Color = Color3.fromRGB(255, 200, 40),
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(120, 3, 3), -- cylinder length is along X, so rotate it upright
		CFrame = CFrame.new(position + Vector3.new(0, 60, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Transparency = 0.2,
	})
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Rate = 0
	sparkles.Lifetime = NumberRange.new(1, 1.6)
	sparkles.Speed = NumberRange.new(15, 30)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Size = NumberSequence.new(0.8, 0)
	sparkles.LightEmission = 1
	sparkles.Color = ColorSequence.new(Color3.fromRGB(255, 230, 120), Color3.fromRGB(255, 150, 0))
	sparkles.Parent = beam
	sparkles:Emit(60)

	TweenService:Create(beam, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Size = Vector3.new(120, 6, 6) }):Play()
	task.delay(1.6, function()
		local fade = TweenService:Create(beam, TweenInfo.new(0.8), { Transparency = 1, Size = Vector3.new(120, 1, 1) })
		fade:Play()
		fade.Completed:Wait()
		beam:Destroy()
	end)
end

----------------------------------------------------------------------
-- Camera
----------------------------------------------------------------------

local function followBall(ball: BasePart, token: number)
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	local connection
	local elapsed = 0
	connection = RunService.RenderStepped:Connect(function(dt)
		if cameraToken ~= token or not ball.Parent then
			connection:Disconnect()
			return
		end
		elapsed += dt
		local target = ball.Position
		local desired = CFrame.lookAt(target + Vector3.new(14, 8, -26), target)
		-- Smooth blend at the start, then locks on tightly (long hits are fast, a loose camera falls behind).
		local sharpness = 8 + elapsed * 60
		local cf = camera.CFrame:Lerp(desired, 1 - math.exp(-dt * sharpness))
		local shakeLeft = shakeUntil - os.clock()
		if shakeLeft > 0 then
			local strength = 0.6 * shakeLeft / SHAKE_TIME
			cf *= CFrame.new((math.random() - 0.5) * strength, (math.random() - 0.5) * strength, 0)
		end
		camera.CFrame = cf
	end)
end

local function restoreCamera(token: number)
	if cameraToken == token then
		workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
	end
end

----------------------------------------------------------------------
-- The hit
----------------------------------------------------------------------

local function buildBall(ballId: string): (Model, BasePart)
	local def = Worlds.Balls[ballId] or Worlds.Balls[Worlds.StartingBall]
	local model = Skins.BuildBall(def)
	local core = model.PrimaryPart :: BasePart
	core.Anchored = true
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.45, 0)
	a0.Parent = core
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.45, 0)
	a1.Parent = core
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.6
	trail.Color = ColorSequence.new(core:GetAttribute("TrailColor") or core.Color)
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.Enabled = false -- only during the flight, not the toss
	trail.Parent = core
	return model, core
end

local function onBallHit(hitter: Player, info)
	if typeof(info) ~= "table" or typeof(info.Origin) ~= "Vector3" then
		return
	end
	local isMine = hitter == player
	local perfect = info.Perfect == true
	local s = Config.Swing
	local contactAt = s.ContactDelay -- bat meets ball
	local launchAt, landAt = Worlds.GetHitTimeline(info.LandZ, perfect) -- launch = after the perfect freeze
	local flightTime = landAt - launchAt

	BatterAnimator.Swing(hitter.Character, contactAt)

	-- Path: toss from low in front of the batter up to the contact point, then the flight.
	local contactPoint = info.Origin + Worlds.ContactOffset
	local tossStart = info.Origin + Vector3.new(0.8, -1.4, 2.6)
	local land = Vector3.new(info.Origin.X, 0.6, info.LandZ)
	local distanceStuds = land.Z - contactPoint.Z
	local height = 6 + math.min(distanceStuds * 0.25, 300)
	-- Balls that land past the end wall must fly over it, not through it.
	local world = Worlds.ById[info.WorldId]
	local wallZ = if world then Worlds.GetWallZ(world) else math.huge
	if land.Z > wallZ and distanceStuds > 0 then
		local a = math.clamp((wallZ - contactPoint.Z) / distanceStuds, 0.01, 0.99)
		local needed = (Worlds.WallHeight + 4 - contactPoint.Y) / (4 * a * (1 - a))
		height = math.max(height, needed)
	end

	local model, ball = buildBall(info.BallId)
	ball.CFrame = CFrame.new(tossStart)
	model.Parent = folder
	local trail = ball:FindFirstChildOfClass("Trail")

	local showCounter = isMine and info.Manual
	local token = 0
	local elapsed = 0
	local hitDone = false
	local connection
	connection = RunService.Heartbeat:Connect(function(dt)
		elapsed += dt

		if elapsed < contactAt then
			-- 1) Toss: rises above the contact point, then drops into it
			local t = elapsed / contactAt
			local position = tossStart:Lerp(contactPoint, t) + Vector3.new(0, 2.2 * math.sin(math.pi * t), 0)
			ball.CFrame = CFrame.new(position) * CFrame.Angles(t * 6, t * 4, 0)
			return
		end

		if not hitDone then
			-- 2) Contact
			hitDone = true
			ball.CFrame = CFrame.new(contactPoint)
			impactEffect(contactPoint, perfect, info.Label)
			if isMine and perfect then
				shakeUntil = os.clock() + SHAKE_TIME
			end
			if isMine and info.Manual and BallRenderer.FollowCamera then
				cameraToken += 1
				token = cameraToken
				followBall(ball, token)
			end
		end

		if elapsed < launchAt then
			return -- PERFECT freeze
		end

		-- 3) Flight
		if trail then
			trail.Enabled = true
		end
		local alpha = math.min((elapsed - launchAt) / flightTime, 1)
		local position = contactPoint:Lerp(land, alpha) + Vector3.new(0, 4 * height * alpha * (1 - alpha), 0)
		ball.CFrame = CFrame.new(position) * CFrame.Angles(elapsed * 12, elapsed * 7, 0)
		if showCounter then
			counterLabel.Visible = true
			counterLabel.Text = Format.Distance(math.min(Worlds.StudsToFeet(position.Z), info.Distance))
		end

		if alpha >= 1 then
			-- 4) Landing
			connection:Disconnect()
			if showCounter then
				counterLabel.Visible = false
			end
			local text = if isMine
				then Format.Distance(info.Distance)
				else ("%s: %s"):format(hitter.DisplayName, Format.Distance(info.Distance))
			landingEffect(land, text, isMine)
			local celebrate = isMine and info.NewRecord == true
			if celebrate then
				recordBeam(land)
			end
			-- Linger a bit longer on a record so you can see the beam.
			task.delay(if celebrate then 1.8 else 0.8, function()
				model:Destroy()
				if token ~= 0 then
					restoreCamera(token)
				end
			end)
		end
	end)
end

function BallRenderer.Start()
	folder = Instance.new("Folder")
	folder.Name = "ClientBalls"
	folder.Parent = workspace

	-- Live distance counter while your ball is in the air (the real result is shown on landing)
	local gui = UI.new("ScreenGui", {
		Name = "DistanceCounter",
		ResetOnSpawn = false,
		DisplayOrder = 12,
		Parent = player:WaitForChild("PlayerGui"),
	})
	counterLabel = UI.label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 110),
		Size = UDim2.fromOffset(400, 56),
		Text = "",
		TextColor3 = Color3.fromRGB(255, 255, 255),
		Visible = false,
		Parent = gui,
	}, { UI.textStroke(3) })

	Remotes.BallHit.OnClientEvent:Connect(onBallHit)
	Remotes.SwingStance.OnClientEvent:Connect(function(hitter: Player)
		BatterAnimator.Stance(hitter.Character)
	end)
end

return BallRenderer
