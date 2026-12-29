--[[
	BallRenderer
	Draws every player's hit ball flying down the field (client-side only, so it's smooth and cheap).
	Your own manual hits get a follow camera.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Format = require(Shared.Format)
local Worlds = require(Shared.Worlds)
local Remotes = require(Shared.Remotes)

local BallRenderer = {}

local player = Players.LocalPlayer
local folder: Folder

BallRenderer.FollowCamera = true
local cameraToken = 0

local function swingBat(character: Model?)
	local bat = character and character:FindFirstChild("BatModel")
	local grip = bat and bat:FindFirstChild("BatGrip") :: Motor6D?
	if not grip then
		return
	end
	local rest = grip:GetAttribute("RestC0") or grip.C0
	grip:SetAttribute("RestC0", rest)
	local swung = CFrame.Angles(0, math.rad(-110), 0) * rest
	local out = TweenService:Create(grip, TweenInfo.new(0.1, Enum.EasingStyle.Quad), { C0 = swung })
	out:Play()
	out.Completed:Once(function()
		TweenService:Create(grip, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { C0 = rest }):Play()
	end)
end

local function landingLabel(position: Vector3, text: string, big: boolean)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = position
	anchor.Parent = folder

	local billboard = Instance.new("BillboardGui")
	billboard.Size = if big then UDim2.fromOffset(260, 60) else UDim2.fromOffset(160, 36)
	billboard.StudsOffset = Vector3.new(0, 4, 0)
	billboard.AlwaysOnTop = big
	billboard.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = if big then Color3.fromRGB(255, 220, 60) else Color3.new(1, 1, 1)
	label.Text = text
	label.Parent = billboard
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Parent = label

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
		camera.CFrame = camera.CFrame:Lerp(desired, 1 - math.exp(-dt * sharpness))
	end)
end

local function restoreCamera(token: number)
	if cameraToken == token then
		workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
	end
end

-- How long a ball is in the air. Also used to time the pet reveal / record banner to the landing.
function BallRenderer.GetFlightDuration(originZ: number, landZ: number): number
	local distanceStuds = landZ - (originZ + 3)
	return math.clamp(0.8 + distanceStuds / 550, 0.8, 4.5)
end

-- Tall golden light beam + sparkles where a record-breaking ball landed.
local function recordBeam(position: Vector3)
	local beam = Instance.new("Part")
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CastShadow = false
	beam.Material = Enum.Material.Neon
	beam.Color = Color3.fromRGB(255, 200, 40)
	beam.Shape = Enum.PartType.Cylinder
	beam.Size = Vector3.new(120, 3, 3) -- cylinder length is along X, so rotate it upright
	beam.CFrame = CFrame.new(position + Vector3.new(0, 60, 0)) * CFrame.Angles(0, 0, math.rad(90))
	beam.Transparency = 0.2
	beam.Parent = folder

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

local function onBallHit(hitter: Player, info)
	if typeof(info) ~= "table" or typeof(info.Origin) ~= "Vector3" then
		return
	end
	swingBat(hitter.Character)

	local ballDef = Worlds.Balls[info.BallId]
	local start = info.Origin + Vector3.new(0.8, -0.5, 3)
	local land = Vector3.new(info.Origin.X, 0.75, info.LandZ)
	local distanceStuds = land.Z - start.Z
	local duration = BallRenderer.GetFlightDuration(info.Origin.Z, info.LandZ)
	local height = 6 + math.min(distanceStuds * 0.25, 300)
	-- Balls that land past the end wall must fly over it, not through it.
	local world = Worlds.ById[info.WorldId]
	local wallZ = if world then Worlds.GetWallZ(world) else math.huge
	if land.Z > wallZ and distanceStuds > 0 then
		local a = math.clamp((wallZ - start.Z) / distanceStuds, 0.01, 0.99)
		local needed = (Worlds.WallHeight + 4 - start.Y) / (4 * a * (1 - a))
		height = math.max(height, needed)
	end

	local ball = Instance.new("Part")
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.new(1.4, 1.4, 1.4)
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.Material = Enum.Material.Neon
	ball.Color = if ballDef then ballDef.Color else Color3.new(1, 1, 1)
	ball.Position = start
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.5, 0)
	a0.Parent = ball
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.5, 0)
	a1.Parent = ball
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.6
	trail.Color = ColorSequence.new(ball.Color)
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.Parent = ball
	ball.Parent = folder

	local isMine = hitter == player
	local token = 0
	if isMine and info.Manual and BallRenderer.FollowCamera then
		cameraToken += 1
		token = cameraToken
		followBall(ball, token)
	end

	local elapsed = 0
	local connection
	connection = RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		local alpha = math.min(elapsed / duration, 1)
		ball.Position = start:Lerp(land, alpha) + Vector3.new(0, 4 * height * alpha * (1 - alpha), 0)
		if alpha >= 1 then
			connection:Disconnect()
			local text = if isMine
				then Format.Distance(info.Distance)
				else ("%s: %s"):format(hitter.DisplayName, Format.Distance(info.Distance))
			landingLabel(land, text, isMine)
			local celebrate = isMine and info.NewRecord == true
			if celebrate then
				recordBeam(land)
			end
			-- Linger a bit longer on a record so you can see the beam.
			task.delay(if celebrate then 1.8 else 0.8, function()
				ball:Destroy()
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
	Remotes.BallHit.OnClientEvent:Connect(onBallHit)
end

return BallRenderer
