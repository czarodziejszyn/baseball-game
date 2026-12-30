--[[
	BallRenderer
	Plays the whole hit for every player (client-side only, so it's smooth and cheap):
	  1. The batter takes a stance (when they start a swing).
	  2. The ball is tossed up in front of the batter while the batter swings.
	  3. Contact: flash, shockwave, sparks. A PERFECT hit freezes for a moment, shakes your camera and
	     explodes in the style of the equipped bat (HitEffects).
	  4. The ball flies down the field (your own manual hits get a follow camera and a live distance counter).
	     PERFECT hits (and special balls) leave a flame / glowing streak in the ball's style.
	  5. Landing: distance label, dust, and a golden beam for a new record. PERFECT hits crash down like a meteor.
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
local HitEffects = require(script.Parent.HitEffects)
local PetFollower = require(script.Parent.PetFollower)
local Sounds = require(script.Parent.Sounds)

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
-- One camera controller with two modes:
--   "batting": TV-style side view while you bat (stance, pitch, slow-motion contact)
--   "follow":  chases your ball down the field
----------------------------------------------------------------------

--[[
	TV camera TUNING. Offsets are in the batter's own frame, measured from the contact point:
	  X = to the batter's right (toward the catcher), Y = up, Z = behind the batter (negative = in front of them).
	Default: behind the batter and off to his right, so you see his back and right shoulder.
	The batter (with the whole raised bat) stands in the left part of the screen and the contact point is just
	left of center, so the swing UI at the bottom center covers neither.
]]
local TV_CAMERA_OFFSET = Vector3.new(16, 6, 8)
local TV_LOOK_OFFSET = Vector3.new(6, 1.8, -1) -- aim to the right of the contact point, so the batter sits on the left
local TV_FOV = 62
local SLOWMO_FOV = 50 -- zooms in during the slow motion

local camMode: "none" | "batting" | "follow" = "none"
local camBattingOrigin: Vector3? = nil
local camBall: BasePart? = nil
local camFov = TV_FOV
local defaultFov = 70
local camConnection: RBXScriptConnection? = nil

local function battingCameraCFrame(origin: Vector3): CFrame
	local batter = CFrame.lookAt(origin, origin + Vector3.new(-1, 0, 0)) -- same facing as the server uses
	local contact = origin + Worlds.ContactOffset
	local position = contact + batter:VectorToWorldSpace(TV_CAMERA_OFFSET)
	return CFrame.lookAt(position, contact + batter:VectorToWorldSpace(TV_LOOK_OFFSET))
end

local function cameraStep(dt: number)
	local camera = workspace.CurrentCamera
	local desired: CFrame? = nil
	local sharpness = 6
	if camMode == "batting" and camBattingOrigin then
		desired = battingCameraCFrame(camBattingOrigin)
	elseif camMode == "follow" and camBall and camBall.Parent then
		local target = camBall.Position
		desired = CFrame.lookAt(target + Vector3.new(14, 8, -26), target)
		sharpness = 30 -- long hits are fast; a loose camera would fall behind
	end
	if not desired then
		return
	end
	local cf = camera.CFrame:Lerp(desired, 1 - math.exp(-dt * sharpness))
	local shakeLeft = shakeUntil - os.clock()
	if shakeLeft > 0 then
		local strength = 0.5 * shakeLeft / SHAKE_TIME
		cf *= CFrame.new((math.random() - 0.5) * strength, (math.random() - 0.5) * strength, 0)
	end
	camera.CFrame = cf
	camera.FieldOfView += (camFov - camera.FieldOfView) * (1 - math.exp(-dt * 6))
end

local function setCameraMode(mode: "none" | "batting" | "follow")
	local camera = workspace.CurrentCamera
	if mode == camMode then
		return
	end
	if camMode == "none" then
		defaultFov = camera.FieldOfView
	end
	camMode = mode
	if mode == "none" then
		if camConnection then
			camConnection:Disconnect()
			camConnection = nil
		end
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = defaultFov
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	if not camConnection then
		camConnection = RunService.RenderStepped:Connect(cameraStep)
	end
end

-- TV camera on: called when you step up to bat (your own manual swings).
function BallRenderer.BeginBattingCamera(origin: Vector3)
	if not BallRenderer.FollowCamera then
		return
	end
	cameraToken += 1
	camBattingOrigin = origin
	camFov = TV_FOV
	setCameraMode("batting")
end

-- Back to the normal camera (e.g. swing cancelled).
function BallRenderer.EndBattingCamera()
	cameraToken += 1
	setCameraMode("none")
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
	a0.Position = Vector3.new(0, 0.5, 0)
	a0.Parent = core
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.5, 0)
	a1.Parent = core
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.FaceCamera = true -- stays a wide ribbon even though the ball spins
	trail.Lifetime = 0.6
	trail.LightEmission = 0.6
	trail.Color = ColorSequence.new(core:GetAttribute("TrailColor") or core.Color)
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.WidthScale = NumberSequence.new(1, 0.2)
	trail.Parent = core
	return model, core
end

-- Bat crack by hit quality (SwingMath labels)
local CRACK_SOUNDS = {
	PERFECT = "CrackPerfect",
	GREAT = "CrackGreat",
	GOOD = "CrackGood",
	AUTO = "CrackGood",
	WEAK = "CrackWeak",
}

local function smoothstep(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function onBallHit(hitter: Player, info)
	if typeof(info) ~= "table" or typeof(info.Origin) ~= "Vector3" then
		return
	end
	local isMine = hitter == player
	local isMyManualHit = isMine and info.Manual == true
	local perfect = info.Perfect == true
	local s = Config.Swing
	local contactAt = s.ContactDelay -- bat meets ball
	local launchAt, landAt = Worlds.GetHitTimeline(info.LandZ, perfect) -- launch = after a PERFECT freeze
	local flightDuration = landAt - launchAt - s.LaunchSlowMo * (1 - s.SlowMoFactor)

	local character = hitter.Character
	BatterAnimator.Swing(character, contactAt)

	-- The pitch: from the machine toward the planned contact point. During the slow-motion part
	-- the ball is steered onto the bat's real sweet spot, so bat and ball always connect.
	local plannedContact = info.Origin + Worlds.ContactOffset
	local pitchStart = plannedContact + Worlds.PitchOffset

	local model, ball = buildBall(info.BallId)
	ball.CFrame = CFrame.new(pitchStart)
	model.Parent = folder
	local trail = ball:FindFirstChildOfClass("Trail")

	-- Your own hits are heard in full (2D); other players' hits come from where they happen (3D).
	local function hitSound(name: string, position: Vector3, options: Sounds.PlayOptions?): Sound?
		local o: Sounds.PlayOptions = options or {}
		if not isMine then
			o.At = position
			o.Volume = (o.Volume or 1) * 0.7
		end
		return Sounds.Play(name, o)
	end
	local inStadium = isMine and Sounds.CurrentStyle() == "Stadium"
	hitSound("Pitch", pitchStart)

	local token = cameraToken
	local elapsed = 0
	local contact: Vector3? = nil -- where the bat actually met the ball
	local land, height, flightStart
	local flightFxAdded = false
	local passedWall = false
	local flameSound: Sound? = nil
	local connection
	connection = RunService.Heartbeat:Connect(function(dt)
		elapsed += dt

		-- 1) Pitch
		if elapsed < contactAt then
			local progress = Worlds.PitchProgress(elapsed)
			local position = pitchStart:Lerp(plannedContact, progress)
				+ Vector3.new(0, 0.8 * math.sin(math.pi * progress), 0) -- slight arc
			local slowT = (elapsed - s.SlowMoStart) / (contactAt - s.SlowMoStart)
			if slowT > 0 then
				local sweet = BatterAnimator.GetSweetSpot(character)
				if sweet and (sweet - plannedContact).Magnitude < 8 then
					-- Aim for where the bat will be: blend toward the sweet spot as contact nears
					local aim = plannedContact:Lerp(sweet, smoothstep(slowT))
					position = position + (aim - plannedContact) * smoothstep(slowT)
				end
				if isMyManualHit and camMode == "batting" and cameraToken == token then
					camFov = SLOWMO_FOV
				end
			end
			ball.CFrame = CFrame.new(position) * CFrame.Angles(elapsed * 20, 0, 0)
			return
		end

		-- 2) Contact
		if not contact then
			contact = ball.Position
			local c = contact :: Vector3
			impactEffect(c, perfect, info.Label)
			hitSound(CRACK_SOUNDS[info.Label] or "CrackGood", c)
			if perfect then
				HitEffects.Contact(c, info.BatId)
				hitSound("Explode" .. Skins.GetBatFx(info.BatId).Kind, c)
				if isMine then
					Sounds.Play("SlowMo")
				end
				if inStadium then
					Sounds.Play("CrowdRoar")
				end
				PetFollower.Cheer(hitter) -- the hitter's pets jump for joy
			end
			if isMine and perfect then
				shakeUntil = os.clock() + SHAKE_TIME
			end
			if trail then
				trail.Enabled = false -- restart the trail for the flight
			end
			land = Vector3.new(c.X, 0.6, info.LandZ)
			local distanceStuds = land.Z - c.Z
			height = 6 + math.min(distanceStuds * 0.25, 300)
			-- Balls that land past the end wall must fly over it, not through it.
			local world = Worlds.ById[info.WorldId]
			local wallZ = if world then Worlds.GetWallZ(world) else math.huge
			passedWall = land.Z > wallZ
			if land.Z > wallZ and distanceStuds > 0 then
				local a = math.clamp((wallZ - c.Z) / distanceStuds, 0.01, 0.99)
				height = math.max(height, (Worlds.WallHeight + 4 - c.Y) / (4 * a * (1 - a)))
			end
			flightStart = c
		end
		if elapsed < launchAt then
			return -- PERFECT freeze
		end

		-- 3) Flight: slow motion off the bat, then full speed with the follow camera
		if not flightFxAdded then
			flightFxAdded = true
			local blazing = HitEffects.AttachFlight(ball, info.BallId, perfect)
			hitSound("BallWhoosh", ball.Position)
			if blazing then
				-- roaring flame that flies along with the ball
				flameSound = Sounds.Play("BallFlame", { Attach = ball, Volume = if perfect then 1 else 0.6 })
			end
			if trail then
				trail.Enabled = true
				if blazing then
					-- match the flame colors; PERFECT hits get a thick blazing streak
					trail.Color = ColorSequence.new(HitEffects.TrailColors(info.BallId))
					if perfect then
						trail.WidthScale = NumberSequence.new(1.8, 0.3)
						trail.Lifetime = 0.8
					end
				end
			end
		end
		local sinceLaunch = elapsed - launchAt
		local alpha = math.min(Worlds.FlightTime(sinceLaunch) / flightDuration, 1)
		local position = flightStart:Lerp(land, alpha) + Vector3.new(0, 4 * height * alpha * (1 - alpha), 0)
		ball.CFrame = CFrame.new(position) * CFrame.Angles(elapsed * 12, elapsed * 7, 0)

		if isMyManualHit and cameraToken == token then
			if sinceLaunch >= s.LaunchSlowMo and camMode == "batting" then
				camBall = ball
				camFov = defaultFov
				setCameraMode("follow")
			end
			counterLabel.Visible = true
			counterLabel.Text = Format.Distance(math.min(Worlds.StudsToFeet(position.Z), info.Distance))
		end

		if alpha >= 1 then
			-- 4) Landing
			connection:Disconnect()
			if isMyManualHit then
				counterLabel.Visible = false
			end
			local text = if isMine
				then Format.Distance(info.Distance)
				else ("%s: %s"):format(hitter.DisplayName, Format.Distance(info.Distance))
			landingEffect(land, text, isMine)
			if flameSound then
				flameSound:Destroy()
			end
			local meteor = HitEffects.Landing(land, info.BallId, perfect)
			if meteor and isMine and perfect then
				shakeUntil = os.clock() + SHAKE_TIME
			end
			Sounds.Play(if meteor then "MeteorImpact" else "Land", {
				At = land,
				Volume = if meteor and not perfect then 0.6 else 1, -- Fx.Always balls: smaller meteor
			})
			local celebrate = isMine and info.NewRecord == true
			-- The crowd only reacts to hits worth shouting about (not every GOOD / Auto Swing hit).
			-- PERFECT hits already got their roar at contact.
			if inStadium and not perfect then
				if celebrate or passedWall then
					Sounds.Play("CrowdRoar")
				elseif info.Label == "GREAT" then
					Sounds.Play("CrowdCheer")
				end
			end
			if celebrate then
				recordBeam(land)
			end
			-- Linger a bit longer on a record so you can see the beam.
			task.delay(if celebrate then 1.8 else 0.8, function()
				model:Destroy()
				if isMyManualHit and cameraToken == token and camBall == ball then
					camBall = nil
					setCameraMode("none")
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
	Remotes.SwingCancel.OnClientEvent:Connect(function(hitter: Player)
		BatterAnimator.Reset(hitter.Character)
	end)
	Remotes.SwingStance.OnClientEvent:Connect(function(hitter: Player, origin: Vector3?)
		BatterAnimator.Stance(hitter.Character)
		if hitter == player and typeof(origin) == "Vector3" then
			BallRenderer.BeginBattingCamera(origin)
		end
	end)
end

return BallRenderer
