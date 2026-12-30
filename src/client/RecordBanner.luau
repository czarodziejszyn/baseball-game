--[[
	RecordBanner
	Big "NEW RECORD!" banner with a bounce and a confetti burst when you beat your best distance.
	Smashing through the world's end wall gets a special "WALL SMASHED!" version.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Format = require(Shared.Format)

local UI = require(script.Parent.UI)
local Sounds = require(script.Parent.Sounds)

local RecordBanner = {}

local gui: ScreenGui? = nil
local current: Frame? = nil
local rng = Random.new()

local CONFETTI_COLORS = {
	Color3.fromRGB(255, 205, 40),
	Color3.fromRGB(255, 80, 120),
	Color3.fromRGB(80, 200, 255),
	Color3.fromRGB(120, 240, 120),
	Color3.fromRGB(190, 110, 255),
	Color3.new(1, 1, 1),
}

local function getGui(): ScreenGui
	if not gui then
		gui = UI.new("ScreenGui", {
			Name = "RecordBanner",
			ResetOnSpawn = false,
			DisplayOrder = 16,
			IgnoreGuiInset = true,
			Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
		})
	end
	return gui :: ScreenGui
end

local function confetti(parent: Frame, count: number)
	for _ = 1, count do
		local piece = UI.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(rng:NextInteger(8, 14), rng:NextInteger(5, 9)),
			BackgroundColor3 = CONFETTI_COLORS[rng:NextInteger(1, #CONFETTI_COLORS)],
			BorderSizePixel = 0,
			Rotation = rng:NextNumber(0, 360),
			Parent = parent,
		})
		local angle = rng:NextNumber(0, math.pi * 2)
		local distance = rng:NextNumber(140, 330)
		local target = UDim2.new(
			0.5,
			math.cos(angle) * distance,
			0.5,
			math.sin(angle) * distance * 0.6 + rng:NextNumber(40, 120) -- drifts down a bit
		)
		local duration = rng:NextNumber(0.9, 1.5)
		TweenService:Create(piece, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = target,
			Rotation = piece.Rotation + rng:NextNumber(-540, 540),
			BackgroundTransparency = 1,
		}):Play()
		task.delay(duration, function()
			piece:Destroy()
		end)
	end
end

--[[
	distance / previousBest in feet.
	wallSmashedFor: name of the world that can now be unlocked (nil if the wall wasn't smashed).
]]
function RecordBanner.Show(distance: number, previousBest: number, wallSmashedFor: string?)
	Sounds.Play(if wallSmashedFor then "WallSmash" else "NewRecord")
	if current then
		current:Destroy()
		current = nil
	end

	local root = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		-- below the cash display and the hit-result popup that shows at the same moment
		-- (top bar 58 + HUD top 136 + result 130, in design units x screen scale; half the banner)
		Position = UDim2.new(0.5, 0, 0, 58 + (136 + 130 + 60) * UI.GetScale()),
		Size = UDim2.fromOffset(560, 120),
		BackgroundTransparency = 1,
		Parent = getGui(),
	})
	current = root
	local scale = UI.new("UIScale", { Scale = 0, Parent = root })

	local title = UI.label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(1, 0, 0, 70),
		Text = if wallSmashedFor then "WALL SMASHED!" else "NEW RECORD!",
		TextColor3 = if wallSmashedFor then Color3.fromRGB(255, 120, 60) else Color3.fromRGB(255, 210, 40),
		ZIndex = 2,
		Parent = root,
	}, { UI.textStroke(4) })
	UI.new("UIGradient", {
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(255, 170, 0)),
		Rotation = 90,
		Parent = title,
	})

	local subtitle = ("%s   (old best: %s)"):format(Format.Distance(distance), Format.Distance(previousBest))
	if wallSmashedFor then
		subtitle = ("%s   •   %s can now be unlocked!"):format(Format.Distance(distance), wallSmashedFor)
	end
	UI.label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 72),
		Size = UDim2.new(1, 0, 0, 34),
		Text = subtitle,
		ZIndex = 2,
		Parent = root,
	}, { UI.textStroke(2.5) })

	-- Pop in: overshoot, settle, little wobble
	TweenService
		:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = UI.GetScale() })
		:Play()
	confetti(root, if wallSmashedFor then 70 else 40)
	task.delay(0.35, function()
		for i = 1, 4 do
			if not root.Parent then
				return
			end
			local rotation = if i % 2 == 0 then -4 else 4
			TweenService:Create(title, TweenInfo.new(0.08), { Rotation = rotation }):Play()
			task.wait(0.08)
		end
		title.Rotation = 0
	end)

	task.delay(if wallSmashedFor then 3.5 else 2.3, function()
		if current ~= root then
			return
		end
		local out = TweenService:Create(
			scale,
			TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.In),
			{ Scale = 0 }
		)
		out:Play()
		out.Completed:Wait()
		root:Destroy()
		if current == root then
			current = nil
		end
	end)
end

return RecordBanner
