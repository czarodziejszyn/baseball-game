--[[
	Tutorial: the first-time guide. Speech bubbles with a bouncing pointer walk a new player through
	their first swing (SWING -> power -> two aim clicks), explain pets, then point at the Shop and the
	Daily reward. Shown once per account: the server keeps `TutorialDone` (saves from before the guide
	existed count as done). "Skip" ends it early; Studio's Store test tools can replay it.

	Steps advance on real game events (SwingController.OnEvent, Panels.OnOpen), so it never gets in
	the way: bubbles don't take clicks during the swing (a tap anywhere still counts).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local UI = require(script.Parent.UI)
local ClientState = require(script.Parent.ClientState)
local SwingController = require(script.Parent.SwingController)
local Panels = require(script.Parent.Panels)
local PetReveal = require(script.Parent.PetReveal)
local Sounds = require(script.Parent.Sounds)

local Tutorial = {}

local player = Players.LocalPlayer
local C = UI.Colors

export type Targets = { Swing: GuiObject, Tiles: { [string]: GuiObject } }

type Step = {
	Id: string,
	Text: string,
	Target: (() -> GuiObject?)?, -- what the pointer points at (nil = a centred message)
	Side: string?, -- where the bubble sits next to the target: "above", "left", "right"
	Beside: (() -> GuiObject?)?, -- "right": start from this object's right edge (the whole menu, not one tile)
	Button: string?, -- a button that moves on (otherwise a game event does)
	Skip: boolean?, -- show "Skip tutorial"
}

local targets: Targets? = nil
local gui: ScreenGui
local bubble: Frame
local bubbleText: TextLabel
local bubbleButton: TextButton
local skipButton: TextButton
local pointer: TextLabel
local active = false
local doneLocally = false -- finished this session (until the server's data says so too)
local stepIndex = 0
local steps: { Step } = {}
local follow: RBXScriptConnection? = nil

local function isTouch(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

steps = {
	{
		Id = "swing",
		Text = "Welcome, slugger! Press <b>SWING</b> to step up to the plate.",
		Target = function()
			return targets and targets.Swing
		end,
		Side = "above",
		Skip = true,
	},
	{
		Id = "power",
		Text = "Tap anywhere when the bar is at the <b>TOP</b>. The gold zone = PERFECT power!",
		Target = function()
			return SwingController.Elements.PowerBar
		end,
		Side = "left",
	},
	{
		Id = "aimUp",
		Text = "Now tap when the line crosses the <b>MIDDLE</b> of the ball.",
		Target = function()
			return SwingController.Elements.Ball
		end,
		Side = "right",
	},
	{
		Id = "aimSide",
		Text = "Last one: stop this line in the <b>MIDDLE</b> too!",
		Target = function()
			return SwingController.Elements.Ball
		end,
		Side = "right",
	},
	{
		Id = "pets",
		Text = "Every hit finds a <b>PET</b>! 🐾 Pets earn cash every second.\nHit the ball farther for rarer pets.",
		Button = "Nice!",
		Skip = true,
	},
	{
		Id = "shop",
		Text = "Spend your cash on better <b>BATS</b> and <b>BALLS</b> - they hit much farther. Open the Shop!",
		Target = function()
			return targets and targets.Tiles.Shop
		end,
		Beside = function()
			local tile = targets and targets.Tiles.Shop
			return tile and tile.Parent :: GuiObject?
		end,
		Side = "right",
		Skip = true,
	},
	{
		Id = "daily",
		Text = "One more thing: a free <b>reward</b> waits for you every day. Claim it here!",
		Target = function()
			return targets and targets.Tiles.Daily
		end,
		Beside = function()
			local tile = targets and targets.Tiles.Daily
			return tile and tile.Parent :: GuiObject?
		end,
		Side = "right",
		Skip = true,
	},
	{
		Id = "done",
		Text = "You're ready! Finish daily <b>Quests</b> for extra cash and hit the ball over the <b>wall</b> to unlock new worlds. Have fun! ⚾",
		Button = "Let's go!",
	},
}

local function stepId(): string?
	local step = steps[stepIndex]
	return step and step.Id
end

----------------------------------------------------------------------
-- Bubble + pointer
----------------------------------------------------------------------

local POINTER = { above = "👇", left = "👉", right = "👈" }

local function build()
	gui = UI.new("ScreenGui", {
		Name = "Tutorial",
		ResetOnSpawn = false,
		DisplayOrder = 30, -- above the HUD, panels and the swing UI
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Enabled = false,
		Parent = player:WaitForChild("PlayerGui"),
	})
	bubble = UI.new("Frame", {
		Name = "Bubble",
		Size = UDim2.fromOffset(330, 96),
		BackgroundColor3 = C.Cream,
		Parent = gui,
	}, { UI.corner(18), UI.border(C.Ink, 3.5) })
	UI.scaled(bubble)
	bubbleText = UI.label({
		Name = "Text",
		Position = UDim2.fromOffset(14, 10),
		Size = UDim2.new(1, -28, 1, -20),
		TextColor3 = C.Ink,
		RichText = true,
		TextWrapped = true,
		Parent = bubble,
	}, { UI.maxText(22, 12) })
	bubbleButton = UI.button({
		Name = "Next",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, -24),
		Size = UDim2.fromOffset(150, 46),
		Text = "OK",
		BackgroundColor3 = C.Green,
		Visible = false,
		Parent = bubble,
	}, function()
		Tutorial.Next()
	end, { MaxText = 24 })
	skipButton = UI.button({
		Name = "Skip",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 6, 0, -18),
		Size = UDim2.fromOffset(104, 28),
		Text = "Skip tutorial",
		BackgroundColor3 = C.Grey,
		Visible = false,
		Parent = bubble,
	}, function()
		Tutorial.Finish()
	end, { MaxText = 14, Radius = 8, Stroke = 2 })
	pointer = UI.label({
		Name = "Pointer",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(56, 56),
		Text = "👇",
		Parent = gui,
	})
	UI.scaled(pointer)
end

-- A gui object's top-left + size in this layer's own coordinates. AbsolutePosition is in one shared
-- space for every ScreenGui, so subtracting this layer's origin handles the top bar inset and phone
-- safe areas alike.
local function screenRect(target: GuiObject): (Vector2, Vector2)
	return target.AbsolutePosition - gui.AbsolutePosition, target.AbsoluteSize
end

local GAP = 18 -- between the target and the pointer

local function place()
	local step = steps[stepIndex]
	if not step then
		return
	end
	local view = gui.AbsoluteSize
	local s = UI.GetScale()
	local target = step.Target and step.Target()
	local bounce = math.sin(os.clock() * 7) * 6 * s
	if not target or not target.Visible then
		-- centred message
		bubble.AnchorPoint = Vector2.new(0.5, 0.5)
		bubble.Position = UDim2.new(0.5, 0, 0.36, 0)
		pointer.Visible = false
		return
	end
	local pos, size = screenRect(target)
	local side = step.Side or "above"
	pointer.Visible = true
	pointer.Text = POINTER[side]
	local pw = 56 * s
	local bw, bh = bubble.AbsoluteSize.X, bubble.AbsoluteSize.Y
	local px, py, bx, by
	if side == "above" then
		px, py = pos.X + size.X / 2, pos.Y - GAP * s - pw / 2 + bounce
		bx, by = px - bw / 2, py - pw / 2 - bh - 4 * s
	elseif side == "left" then
		px, py = pos.X - GAP * s - pw / 2 + bounce, pos.Y + size.Y / 2
		bx, by = px - pw / 2 - bw - 4 * s, py - bh / 2
	else -- right
		local right = pos.X + size.X
		local beside = step.Beside and step.Beside()
		if beside then
			local bpos, bsize = screenRect(beside)
			right = math.max(right, bpos.X + bsize.X)
		end
		px, py = right + GAP * s + pw / 2 - bounce, pos.Y + size.Y / 2
		bx, by = px + pw / 2 + 4 * s, py - bh / 2
	end
	-- keep the bubble on screen (if it doesn't fit beside the target, it overlaps a little)
	bx = math.clamp(bx, 8, math.max(8, view.X - bw - 8))
	by = math.clamp(by, 8, math.max(8, view.Y - bh - 8))
	pointer.Position = UDim2.fromOffset(px, py)
	bubble.AnchorPoint = Vector2.zero
	bubble.Position = UDim2.fromOffset(bx, by)
end

local function show(index: number)
	stepIndex = index
	local step = steps[index]
	if not step then
		Tutorial.Finish()
		return
	end
	local text = step.Text
	if step.Id == "swing" and not isTouch() then
		text ..= " (or press <b>E</b>)"
	end
	bubbleText.Text = text
	bubbleButton.Visible = step.Button ~= nil
	bubbleButton.Text = step.Button or ""
	skipButton.Visible = step.Skip == true
	-- during the swing the bubble must not catch taps (a tap anywhere counts for the swing)
	local interactive = step.Button ~= nil or step.Skip == true
	bubble.Interactable = interactive
	bubble.Size = UDim2.fromOffset(330, if step.Button then 128 else 96)
	bubbleText.Size = UDim2.new(1, -28, 1, if step.Button then -52 else -20)
	gui.Enabled = true
	place()
	-- pop in
	local scale = bubble:FindFirstChildOfClass("UIScale")
	if scale then
		local target = scale.Scale
		scale.Scale = target * 0.6
		TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = target }):Play()
	end
	Sounds.Play("Click")
end

function Tutorial.Next()
	show(stepIndex + 1)
end

function Tutorial.Finish()
	if not active then
		return
	end
	active = false
	doneLocally = true
	stepIndex = 0
	gui.Enabled = false
	if follow then
		follow:Disconnect()
		follow = nil
	end
	task.spawn(function()
		ClientState.Action("TutorialDone")
	end)
end

function Tutorial.IsActive(): boolean
	return active
end

local function begin()
	if active then
		return
	end
	active = true
	show(1)
	follow = RunService.RenderStepped:Connect(place)
end

----------------------------------------------------------------------
-- Game events move the guide on
----------------------------------------------------------------------

local function onSwing(kind: string, info: any?)
	if not active then
		return
	end
	local id = stepId()
	if kind == "stage" then
		local want = ({ "swing", "power", "aimUp" })[info :: number]
		if id == want then
			Tutorial.Next()
		end
	elseif kind == "cancel" then
		if id == "power" or id == "aimUp" or id == "aimSide" then
			show(1) -- try again
		end
	elseif kind == "landed" and id == "aimSide" then
		gui.Enabled = false -- watch the ball and the pet reveal first
		local function waitReveal()
			if not active then
				return
			end
			if PetReveal.IsBusy() then
				task.delay(0.3, waitReveal)
			else
				task.delay(0.6, function()
					if active and stepId() == "aimSide" then
						Tutorial.Next()
					end
				end)
			end
		end
		task.delay(0.5, waitReveal)
	end
end

local function onPanel(name: string)
	if not active then
		return
	end
	local id = stepId()
	if id == "shop" and name == "Shop" then
		-- let them look around; the next hint waits until the Shop is closed again
		gui.Enabled = false
		local function waitClosed()
			if not active or stepId() ~= "shop" then
				return
			end
			if Panels.IsOpen() then
				task.delay(0.3, waitClosed)
			else
				Tutorial.Next()
			end
		end
		task.delay(0.3, waitClosed)
	elseif id == "daily" and name == "Daily" then
		gui.Enabled = false
		local function waitClosed()
			if not active or stepId() ~= "daily" then
				return
			end
			if Panels.IsOpen() then
				task.delay(0.3, waitClosed)
			else
				Tutorial.Next()
			end
		end
		task.delay(0.3, waitClosed)
	end
end

-- targets: the HUD's SWING button and menu tiles (the pointer's targets).
function Tutorial.Start(t: Targets)
	targets = t
	build()
	SwingController.OnEvent(onSwing)
	Panels.OnOpen(onPanel)
	ClientState.OnChanged(function(s)
		if s.TutorialDone == true then
			doneLocally = false
		elseif s.TutorialDone == false and not active and not doneLocally then
			task.delay(1.5, function() -- let the world and HUD appear first
				if not active and ClientState.Data and ClientState.Data.TutorialDone == false then
					begin()
				end
			end)
		end
	end)
end

-- For the UI preview: show one step without the game running.
function Tutorial.PreviewStep(id: string)
	for i, step in steps do
		if step.Id == id then
			active = true
			show(i)
			place()
		end
	end
end

return Tutorial
