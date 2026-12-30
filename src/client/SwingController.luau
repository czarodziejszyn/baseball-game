--[[
	SwingController
	The 3-click swing UI:
	  1. Power bar fills up, then drops to 0 -> click when it's FULL.
	  2. A horizontal line sweeps up/down over the ball -> click when it's in the middle.
	  3. A vertical line sweeps left/right over the ball -> click when it's in the middle.
	Start a swing with the SWING button or the E key. Click / tap / Space for the 3 clicks.
	Cancel with the Cancel button, Q, or B on a gamepad.
	Your character can't walk, jump or turn from the moment you press SWING until the follow-through ends.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local Pets = require(Shared.Pets)
local Worlds = require(Shared.Worlds)
local SwingMath = require(Shared.SwingMath)
local Remotes = require(Shared.Remotes)

local UI = require(script.Parent.UI)
local Notifications = require(script.Parent.Notifications)
local ClientState = require(script.Parent.ClientState)
local PetReveal = require(script.Parent.PetReveal)
local RecordBanner = require(script.Parent.RecordBanner)
local BatterAnimator = require(script.Parent.BatterAnimator)
local BallRenderer = require(script.Parent.BallRenderer)
local Sounds = require(script.Parent.Sounds)

local SwingController = {}

local player = Players.LocalPlayer

local LABEL_COLORS = {
	PERFECT = Color3.fromRGB(255, 205, 40),
	GREAT = Color3.fromRGB(90, 230, 110),
	GOOD = Color3.fromRGB(255, 255, 255),
	WEAK = Color3.fromRGB(170, 170, 180),
	AUTO = Color3.fromRGB(150, 200, 255),
}

local BALL_SIZE = 200

-- UI references
local gui, overlay, container, stageLabel, streakLabel, cancelButton
local powerFill, ballFrame, hLine, vLine
local resultFrame, resultTitle, resultDistance, resultPet
local autoLabel

-- Swing state
local swinging = false
local stage = 0
local params: SwingMath.Params? = nil
local startClock = 0
local clicks = {}
local renderConnection: RBXScriptConnection? = nil
local swingId = 0
local resultCounter = 0
local beforeSwing: (() -> string?)? = nil
local busyUntil = 0 -- no new swing until the previous ball has landed
local lastBusyHint = 0

-- Listeners for the first-time guide (Tutorial.luau): ("stage", 1..3), ("cancel"), ("landed", result).
local listeners: { (string, any?) -> () } = {}
local function emit(kind: string, info: any?)
	for _, fn in listeners do
		task.spawn(fn, kind, info)
	end
end
function SwingController.OnEvent(fn: (string, any?) -> ())
	table.insert(listeners, fn)
end
-- The swing UI's power bar and ball (the guide points at them).
SwingController.Elements = {} :: { PowerBar: Frame?, Ball: Frame? }

----------------------------------------------------------------------
-- Movement lock (the batter has to stay on the spot for the swing to line up with the ball)
----------------------------------------------------------------------

type SavedMovement = { humanoid: Humanoid, walk: number, jumpPower: number, jumpHeight: number, autoRotate: boolean }
local savedMovement: SavedMovement? = nil
local lockToken = 0

local function lockMovement()
	lockToken += 1
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or savedMovement then
		return
	end
	savedMovement = {
		humanoid = humanoid,
		walk = humanoid.WalkSpeed,
		jumpPower = humanoid.JumpPower,
		jumpHeight = humanoid.JumpHeight,
		autoRotate = humanoid.AutoRotate,
	}
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	humanoid.AutoRotate = false
	humanoid:Move(Vector3.zero)
end

local function unlockMovement()
	lockToken += 1
	local saved = savedMovement
	savedMovement = nil
	if saved and saved.humanoid.Parent then
		saved.humanoid.WalkSpeed = saved.walk
		saved.humanoid.JumpPower = saved.jumpPower
		saved.humanoid.JumpHeight = saved.jumpHeight
		saved.humanoid.AutoRotate = saved.autoRotate
	end
end

-- Unlock after `seconds`, unless something locked again in the meantime.
local function unlockAfter(seconds: number)
	local token = lockToken
	task.delay(seconds, function()
		if lockToken == token then
			unlockMovement()
		end
	end)
end

local function buildGui()
	gui = UI.new("ScreenGui", {
		Name = "Swing",
		ResetOnSpawn = false,
		DisplayOrder = 20,
		IgnoreGuiInset = true,
		Parent = player:WaitForChild("PlayerGui"),
	})

	-- Invisible full-screen button: while swinging, a click/tap anywhere counts.
	overlay = UI.new("TextButton", {
		Name = "ClickCatcher",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		Visible = false,
		ZIndex = 10, -- on top (it's invisible) so it always receives the clicks
		Parent = gui,
	})

	-- Cancel button (above the click catcher, so clicking it doesn't count as a swing click)
	-- (in a scaled holder: the button's own UIScale is its press animation)
	local cancelHolder = UI.new("Frame", {
		Name = "CancelHolder",
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(150, 44),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 11,
		Parent = gui,
	})
	UI.scaled(cancelHolder)
	cancelButton = UI.button({
		Name = "CancelSwing",
		Size = UDim2.fromScale(1, 1),
		Text = if UI.IsTouch() then "Cancel" else "Cancel (Q)",
		BackgroundColor3 = UI.Colors.Red,
		Visible = false,
		ZIndex = 11,
		Parent = cancelHolder,
	}, function()
		SwingController.CancelSwing()
	end, { MaxText = 24 })
	cancelButton:GetPropertyChangedSignal("Visible"):Connect(function()
		cancelHolder.Visible = cancelButton.Visible
	end)

	-- Bottom center of the screen (the batting camera keeps the batter on the left, clear of it)
	container = UI.new("Frame", {
		Name = "SwingUI",
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.new(0, BALL_SIZE + 90, 0, BALL_SIZE + 64),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 2,
		Parent = gui,
	})

	stageLabel = UI.label({
		Size = UDim2.new(1, 60, 0, 34),
		Position = UDim2.new(0, -30, 0, 0),
		Text = "",
		ZIndex = 3,
		Parent = container,
	}, { UI.textStroke(2) })

	streakLabel = UI.label({
		Size = UDim2.new(1, 60, 0, 22),
		Position = UDim2.new(0, -30, 0, -24),
		Text = "",
		TextColor3 = Color3.fromRGB(255, 150, 40),
		ZIndex = 3,
		Parent = container,
	}, { UI.textStroke(2) })

	-- Power bar (left): a glass tube that fills green -> yellow -> orange, gold PERFECT zone on top,
	-- an arrow on the side at the current level. powerFill is a clipping frame whose height is the power;
	-- the colours inside it stay put, so each height always has the same colour.
	local C = UI.Colors
	local BAR_H = BALL_SIZE
	local bar = UI.new("Frame", {
		Name = "PowerBar",
		Position = UDim2.new(0, 0, 0, 58),
		Size = UDim2.new(0, 44, 0, BAR_H),
		BackgroundColor3 = Color3.fromRGB(34, 29, 54),
		ZIndex = 3,
		Parent = container,
	}, { UI.corner(14), UI.border(C.Ink, 4) })
	SwingController.Elements.PowerBar = bar
	local well = UI.new("Frame", {
		Name = "Well",
		Position = UDim2.fromOffset(6, 6),
		Size = UDim2.new(1, -12, 1, -12),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = 3,
		Parent = bar,
	})
	local perfectShare = 1 - Config.Swing.PerfectPowerThreshold
	UI.new("Frame", { -- perfect zone at the top
		Name = "PerfectZone",
		Size = UDim2.fromScale(1, perfectShare),
		BackgroundColor3 = C.Gold,
		BackgroundTransparency = 0.55,
		ZIndex = 4,
		Parent = well,
	}, { UI.corner(8) })
	powerFill = UI.new("Frame", {
		Name = "Fill",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = 5,
		Parent = well,
	})
	UI.new("Frame", {
		Name = "Colours",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, BAR_H - 12),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 5,
		Parent = powerFill,
	}, {
		UI.corner(8),
		UI.new("UIGradient", {
			Rotation = 90, -- 0 = top, 1 = bottom
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 120, 40)),
				ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 210, 50)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(80, 215, 90)),
			}),
		}),
	})
	for _, at in { 0.25, 0.5, 0.75 } do -- tick marks
		UI.new("Frame", {
			Name = "Tick",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, 0, 1 - at, 0),
			Size = UDim2.new(0.45, 0, 0, 3),
			BackgroundColor3 = C.Ink,
			BackgroundTransparency = 0.25,
			BorderSizePixel = 0,
			ZIndex = 6,
			Parent = well,
		})
	end
	UI.new("Frame", { -- glass shine
		Name = "Shine",
		Position = UDim2.new(0, 3, 0, 8),
		Size = UDim2.new(0, 6, 1, -16),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.6,
		ZIndex = 7,
		Parent = well,
	}, { UI.round() })
	UI.label({ -- star badge on top of the tube
		Name = "Star",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.fromOffset(34, 34),
		Text = "⭐",
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Gold,
		ZIndex = 8,
		Parent = bar,
	}, { UI.round(), UI.border(C.Ink, 3), UI.padding(5) })
	local pointer = UI.new("Frame", { -- diamond marker at the current level, on the left edge
		Name = "Pointer",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, -4, 1, -6),
		Size = UDim2.fromOffset(16, 16),
		Rotation = 45,
		BackgroundColor3 = C.White,
		ZIndex = 8,
		Parent = bar,
	}, { UI.corner(3), UI.border(C.Ink, 3) })
	powerFill:GetPropertyChangedSignal("Size"):Connect(function()
		local p = powerFill.Size.Y.Scale
		pointer.Position = UDim2.new(0, -4, 0, 6 + (1 - p) * (BAR_H - 12))
	end)

	-- Ball (right): a baseball with red stitching, the GREAT ring and the gold PERFECT centre
	ballFrame = UI.new("Frame", {
		Name = "Ball",
		Position = UDim2.new(0, 70, 0, 58),
		Size = UDim2.fromOffset(BALL_SIZE, BALL_SIZE),
		BackgroundColor3 = Color3.fromRGB(252, 250, 244),
		ZIndex = 3,
		Parent = container,
	}, {
		UI.round(),
		UI.border(C.Ink, 4),
		UI.new("UIGradient", { -- light from the top left
			Rotation = 45,
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(214, 210, 204)),
		}),
	})
	SwingController.Elements.Ball = ballFrame
	-- Stitches: two seams curving in from the sides, drawn as short red dashes across the seam.
	local R = BALL_SIZE / 2
	for _, side in { -1, 1 } do
		-- seam = arc of a circle centred outside the ball, in the white band outside the GREAT ring
		-- (closest to the middle at 0.77 R)
		local cx = side * 1.77 * R
		local radius = R
		for i = -3, 3 do
			local angle = math.rad(i * 8.5)
			local dirX = -side * math.cos(angle)
			local dirY = math.sin(angle)
			local px, py = cx + radius * dirX, radius * dirY
			UI.new("Frame", {
				Name = "Stitch",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, px, 0.5, py),
				Size = UDim2.fromOffset(15, 4),
				Rotation = math.deg(math.atan2(dirY, dirX)) + side * 25,
				BackgroundColor3 = Color3.fromRGB(214, 48, 48),
				BorderSizePixel = 0,
				ZIndex = 4,
				Parent = ballFrame,
			}, { UI.round() })
		end
	end
	local function ring(radius: number, color: Color3, transparency: number, strokeColor: Color3)
		return UI.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(radius * 2, radius * 2),
			BackgroundColor3 = color,
			BackgroundTransparency = transparency,
			ZIndex = 5,
			Parent = ballFrame,
		}, { UI.round(), UI.border(strokeColor, 2.5) })
	end
	ring(Config.Swing.GreatContactRadius, C.Green, 0.72, C.GreenDark)
	ring(Config.Swing.PerfectContactRadius, C.Gold, 0, C.Ink)

	-- Aim lines: thick bars with round knobs at both ends, reaching past the ball's edge.
	-- Bright while moving, dark once clicked (setLineLocked).
	local function aimLine(name: string, horizontal: boolean): Frame
		local line = UI.new("Frame", {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = if horizontal then UDim2.new(1, 28, 0, 9) else UDim2.new(0, 9, 1, 28),
			BackgroundColor3 = C.Orange,
			ZIndex = 7,
			Visible = false,
			Parent = ballFrame,
		}, { UI.round(), UI.border(C.Ink, 2.5) })
		for _, at in { 0, 1 } do
			UI.new("Frame", {
				Name = "Knob",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = if horizontal then UDim2.fromScale(at, 0.5) else UDim2.fromScale(0.5, at),
				Size = UDim2.fromOffset(20, 20),
				BackgroundColor3 = C.Orange,
				ZIndex = 8,
				Parent = line,
			}, { UI.round(), UI.border(C.Ink, 2.5) })
		end
		return line
	end
	hLine = aimLine("VerticalAim", true)
	vLine = aimLine("HorizontalAim", false)

	-- Result popup (top center)
	resultFrame = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.new(0, 460, 0, 130),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	}, { UI.list(Enum.FillDirection.Vertical, 2, Enum.HorizontalAlignment.Center) })
	resultTitle = UI.label(
		{ Size = UDim2.new(1, 0, 0, 50), LayoutOrder = 1, Parent = resultFrame },
		{ UI.textStroke(3) }
	)
	resultDistance = UI.label(
		{ Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 2, Parent = resultFrame },
		{ UI.textStroke(2) }
	)
	resultPet = UI.label({
		Size = UDim2.new(1, 0, 0, 30),
		LayoutOrder = 3,
		RichText = true,
		Parent = resultFrame,
	}, { UI.textStroke(2) })

	-- Auto swing feed (small line above the swing button)
	autoLabel = UI.label({
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.new(0, 420, 0, 22),
		Text = "",
		RichText = true,
		Parent = gui,
	}, { UI.textStroke(1.5) })

	-- Screen scale. Offsets are in design units above the screen bottom, stacked over the HUD's
	-- SWING row (which takes the bottom 98): Cancel, then the power bar + target above it.
	-- The result popup sits just below the cash display at the top.
	for _, frame in { container, resultFrame, autoLabel } do
		UI.scaled(frame)
	end
	UI.OnScale(function(scale)
		cancelHolder.Position = UDim2.new(0.5, 0, 1, -106 * scale)
		autoLabel.Position = UDim2.new(0.5, 0, 1, -106 * scale)
		container.Position = UDim2.new(0.5, 0, 1, -160 * scale)
		resultFrame.Position = UDim2.new(0.5, 0, 0, 5 + 128 * scale) -- below the HUD top display (in the top bar row)
	end)
end

local function petLine(petResult): string
	local def = Pets.ById[petResult.PetId]
	if not def then
		return ""
	end
	local color = UI.hex(Pets.RarityColor[def.Rarity])
	local name = ('<font color="%s">%s (%s)</font>'):format(color, def.Name, def.Rarity)
	local discovery = if petResult.NewDiscovery then " ★NEW" else ""
	if petResult.Sold then
		local why = if petResult.SoldReason == "Full" then "inventory full, sold" else "sold"
		return ("%s%s - %s +%s"):format(name, discovery, why, Format.Cash(petResult.SoldFor))
	end
	return ("%s%s  %s/s"):format(name, discovery, Format.Cash(def.Income))
end

local function showResult(result)
	local title = result.Label .. "!"
	if result.Streak and result.Streak >= 2 then
		title ..= ("  x%d STREAK (+%d%%)"):format(result.Streak, math.floor(result.StreakBonus * 100 + 0.5))
		Sounds.Play("Streak", { Pitch = 1 + math.min(result.Streak - 2, 8) * 0.06 }) -- higher with a longer streak
	end
	resultTitle.Text = title
	resultTitle.TextColor3 = LABEL_COLORS[result.Label] or UI.Theme.Text
	resultDistance.Text = ("%s  •  Zone %d%s"):format(
		Format.Distance(result.Distance),
		result.Zone,
		if result.NewBest then "  •  NEW BEST!" else ""
	)
	-- Kept pets are revealed from a crate when the ball lands, so only sold pets are listed here.
	resultPet.Text = if result.Pet.Sold then petLine(result.Pet) else ""
	local replaced = result.Pet.Replaced
	local oldDef = replaced and Pets.ById[replaced.PetId]
	if replaced and oldDef then
		-- Inventory was full: the weakest unequipped pet made room for the new one
		resultPet.Text = ('Inventory full: sold <font color="%s">%s</font> +%s to make room'):format(
			UI.hex(Pets.RarityColor[oldDef.Rarity]),
			oldDef.Name,
			Format.Cash(replaced.SoldFor)
		)
	end

	resultFrame.Visible = true
	resultFrame.Position = UDim2.new(0.5, 0, 0, 90)
	TweenService:Create(resultFrame, TweenInfo.new(0.25, Enum.EasingStyle.Back), {
		Position = UDim2.new(0.5, 0, 0, 110),
	}):Play()

	resultCounter += 1
	local thisResult = resultCounter
	task.delay(2.5, function()
		if resultCounter == thisResult then
			resultFrame.Visible = false
		end
	end)
end

-- Everything about the result waits until the ball lands: distance popup, record banner, pet reveal.
-- Manual swings reveal every kept pet; auto swings only reveal Rare+ or new discoveries.
local function onLanding(result, manual: boolean)
	local landing, nextSwing = 1, 1.2
	if type(result.LandZ) == "number" then
		local _
		_, landing, nextSwing = Worlds.GetHitTimeline(result.LandZ, result.Perfect == true)
	end
	busyUntil = math.max(busyUntil, os.clock() + nextSwing)

	task.delay(landing, function()
		if manual then
			showResult(result)
		else
			autoLabel.Text = ("AUTO: %s → %s"):format(Format.Distance(result.Distance), petLine(result.Pet))
		end

		if result.PassedWall then
			local data = ClientState.Data
			local world = data and Worlds.ById[data.CurrentWorld]
			local nextWorld = world and Worlds.ById[world.Id + 1]
			RecordBanner.Show(
				result.Distance,
				result.PreviousBest or 0,
				if nextWorld then nextWorld.Name else "More worlds soon"
			)
		elseif result.NewRecord then
			RecordBanner.Show(result.Distance, result.PreviousBest or 0, nil)
		end

		local def = Pets.ById[result.Pet.PetId]
		local worthShowing = manual
			or result.Pet.NewDiscovery
			or (def ~= nil and Pets.RarityOrder[def.Rarity] >= Pets.RarityOrder.Rare)
		if worthShowing then
			PetReveal.Show(result.Pet)
		end
		if manual then
			emit("landed", result)
		end
	end)
end

-- Moving aim lines are bright; once clicked they turn dark ("locked in").
local function setLineLocked(line: Frame, locked: boolean)
	local color = if locked then UI.Colors.Ink else UI.Colors.Orange
	line.BackgroundColor3 = color
	for _, knob in line:GetChildren() do
		if knob:IsA("Frame") then
			knob.BackgroundColor3 = color
		end
	end
end

local function setLine(line: Frame, horizontalLine: boolean, value: number)
	-- value: -1..1. For the horizontal line, +1 = top. For the vertical line, +1 = right.
	if horizontalLine then
		line.Position = UDim2.fromScale(0.5, 0.5 - value * 0.5)
	else
		line.Position = UDim2.fromScale(0.5 + value * 0.5, 0.5)
	end
end

local STAGE_TEXT = {
	"1/3  Click when the power bar is FULL!",
	"2/3  Stop the line in the MIDDLE!",
	"3/3  Stop the line in the MIDDLE!",
}

local function endSwing()
	swinging = false
	stage = 0
	params = nil
	overlay.Visible = false
	cancelButton.Visible = false
	ContextActionService:UnbindAction("SwingClick")
	ContextActionService:UnbindAction("SwingCancel")
	if renderConnection then
		renderConnection:Disconnect()
		renderConnection = nil
	end
end

local function finishSwing()
	local p = params
	if not p then
		return
	end
	if renderConnection then
		renderConnection:Disconnect()
		renderConnection = nil
	end
	overlay.Visible = false
	cancelButton.Visible = false
	ContextActionService:UnbindAction("SwingClick")
	ContextActionService:UnbindAction("SwingCancel")
	stageLabel.Text = "..."

	local result = Remotes.SubmitSwing:InvokeServer(p.Token, clicks[1], clicks[2], clicks[3])
	if type(result) ~= "table" or result.Error then
		Notifications.Show(if type(result) == "table" then result.Error else "Swing failed", "Error")
		BatterAnimator.Reset(player.Character)
		BallRenderer.EndBattingCamera()
		unlockMovement()
		emit("cancel")
	else
		-- Stay on the spot until the bat has met the ball and the follow-through is done
		unlockAfter(Config.Swing.ContactDelay + Config.Swing.PerfectHitStop + 1)
		-- Show the server's verdict on the UI (should match what the player saw).
		powerFill.Size = UDim2.fromScale(1, result.Power)
		setLine(hLine, true, result.V)
		setLine(vLine, false, result.H)
		stageLabel.Text = result.Label .. "!"
		onLanding(result, true)
	end

	local thisSwing = swingId
	task.delay(0.7, function()
		if swingId == thisSwing then
			container.Visible = false
		end
	end)
	endSwing()
end

local function onClick()
	if not swinging or not params or stage < 1 or stage > 3 then
		return
	end
	local t = os.clock() - startClock
	local previous = clicks[stage - 1] or 0
	if t - previous < Config.Swing.MinClickGap then
		return -- ignore accidental double clicks
	end
	clicks[stage] = t
	Sounds.Play("SwingClick", { Pitch = 1 + (stage - 1) * 0.12 }) -- rises with each click
	-- Freeze the bar/line exactly at the value that counts, so what you see is what you get.
	local p = params :: SwingMath.Params
	if stage == 1 then
		powerFill.Size = UDim2.fromScale(1, SwingMath.PowerAt(p, t))
	elseif stage == 2 then
		setLine(hLine, true, SwingMath.VerticalAt(p, t - clicks[1]))
	elseif stage == 3 then
		setLine(vLine, false, SwingMath.HorizontalAt(p, t - clicks[2]))
	end
	stage += 1
	if stage == 2 then
		hLine.Visible = true
	elseif stage == 3 then
		setLineLocked(hLine, true)
		vLine.Visible = true
	else
		setLineLocked(vLine, true)
	end
	if stage > 3 then
		finishSwing()
	else
		stageLabel.Text = STAGE_TEXT[stage]
		emit("stage", stage)
	end
end

local function render()
	local p = params
	if not p then
		return
	end
	local t = os.clock() - startClock
	if t > Config.Swing.MaxSwingDuration - 1 then
		SwingController.CancelSwing("Swing timed out")
		return
	end
	if stage == 1 then
		powerFill.Size = UDim2.fromScale(1, SwingMath.PowerAt(p, t))
	elseif stage == 2 then
		setLine(hLine, true, SwingMath.VerticalAt(p, t - clicks[1]))
	elseif stage == 3 then
		setLine(vLine, false, SwingMath.HorizontalAt(p, t - clicks[2]))
	end
end

-- Runs right before every swing (e.g. to close open menus).
-- If it returns a message, the swing is cancelled and the message is shown.
function SwingController.SetBeforeSwing(callback: () -> string?)
	beforeSwing = callback
end

-- True when a new swing can start (not swinging, previous ball has landed).
function SwingController.IsReady(): boolean
	return not swinging and os.clock() >= busyUntil
end

function SwingController.StartSwing()
	if swinging then
		return
	end
	if os.clock() < busyUntil then
		if os.clock() - lastBusyHint > 2 then
			lastBusyHint = os.clock()
			Notifications.Show("Wait for the ball to land!", "Info")
		end
		return
	end
	local blockedMessage = beforeSwing and beforeSwing()
	if blockedMessage then
		Notifications.Show(blockedMessage, "Info")
		return
	end
	swinging = true
	swingId += 1
	lockMovement() -- right away, so the character can't run off while the server snaps it onto the spot
	local newParams = Remotes.RequestSwing:InvokeServer()
	if not newParams then
		swinging = false
		unlockMovement()
		return
	end
	params = newParams
	clicks = {}
	stage = 1
	startClock = os.clock()

	powerFill.Size = UDim2.fromScale(1, 0)
	hLine.Visible = false
	vLine.Visible = false
	setLineLocked(hLine, false)
	setLineLocked(vLine, false)
	setLine(hLine, true, 0)
	setLine(vLine, false, 0)
	stageLabel.Text = STAGE_TEXT[1]
	streakLabel.Text = if newParams.Streak and newParams.Streak > 0
		then ("🔥 STREAK x%d  •  bars %d%% faster"):format(
			newParams.Streak,
			math.floor((SwingMath.StreakSpeedMultiplier(newParams.Streak) - 1) * 100 + 0.5)
		)
		else ""
	container.Visible = true
	overlay.Visible = true
	Sounds.Play("SwingReady")
	emit("stage", 1)

	cancelButton.Visible = true
	ContextActionService:BindActionAtPriority("SwingCancel", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			SwingController.CancelSwing()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Q, Enum.KeyCode.ButtonB)

	ContextActionService:BindActionAtPriority("SwingClick", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			onClick()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)

	renderConnection = RunService.RenderStepped:Connect(render)
end

-- Cancels the swing in progress (button, Q / gamepad B, or timeout). The server drops it too.
function SwingController.CancelSwing(message: string?)
	if not swinging or not params or stage > 3 then
		return -- nothing to cancel (or the 3 clicks are already being submitted)
	end
	endSwing()
	container.Visible = false
	Sounds.Play("SwingCancel")
	BatterAnimator.Reset(player.Character)
	BallRenderer.EndBattingCamera()
	unlockMovement()
	Notifications.Show(message or "Swing cancelled", "Info")
	emit("cancel")
	task.spawn(function()
		Remotes.Action:InvokeServer("CancelSwing")
	end)
end

function SwingController.IsSwinging(): boolean
	return swinging
end

function SwingController.Start()
	buildGui()

	-- A new character starts with normal movement; forget the old one's saved values.
	player.CharacterAdded:Connect(function()
		savedMovement = nil
		lockToken += 1
	end)

	overlay.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			onClick()
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonX then
			SwingController.StartSwing()
		end
	end)

	Remotes.AutoResult.OnClientEvent:Connect(function(result)
		onLanding(result, false)
	end)
end

return SwingController
