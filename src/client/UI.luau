--[[
	UI kit: instance helpers, the colour palette, and the "bright cartoon" building blocks every
	screen uses (chunky buttons, cream panels, white cards, chips).

	Screen scale: everything is designed at one reference size and scaled to the screen with UIScale
	(UI.scaled / UI.GetScale), so phones get the same layout, just smaller - about 0.6x on a phone,
	1x on a 1600x800 window, up to 1.3x on big screens.

	Buttons: UI.button returns a TextButton. Its own text is invisible; a child label mirrors Text and
	TextColor3, so code can keep doing `button.Text = ...` / `button.BackgroundColor3 = ...`. The shading
	(gradient, gloss, bottom lip) is drawn with see-through overlays, so any BackgroundColor3 works.
]]

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Sounds = require(script.Parent.Sounds)

local UI = {}

-- Cartoon palette
UI.Colors = {
	Ink = Color3.fromRGB(43, 36, 66), -- outlines and dark text
	InkSoft = Color3.fromRGB(112, 104, 140), -- secondary text on light backgrounds
	Cream = Color3.fromRGB(255, 248, 232), -- panel background
	CreamDark = Color3.fromRGB(244, 231, 204), -- sections / wells inside panels
	White = Color3.fromRGB(255, 255, 255),
	Green = Color3.fromRGB(86, 210, 96),
	GreenDark = Color3.fromRGB(38, 150, 60), -- "good" text on light backgrounds
	Blue = Color3.fromRGB(62, 154, 255),
	Purple = Color3.fromRGB(160, 102, 245),
	Teal = Color3.fromRGB(38, 196, 186),
	Gold = Color3.fromRGB(255, 198, 44),
	Orange = Color3.fromRGB(255, 146, 48),
	Red = Color3.fromRGB(243, 78, 78),
	RedDark = Color3.fromRGB(200, 50, 50), -- "bad" text on light backgrounds
	Grey = Color3.fromRGB(158, 160, 176),
	Money = Color3.fromRGB(112, 232, 104),
}
local C = UI.Colors

-- Older screens (swing bar, notifications, reveal) still use these names.
UI.Theme = {
	Background = Color3.fromRGB(24, 26, 38),
	Panel = Color3.fromRGB(36, 40, 58),
	Panel2 = Color3.fromRGB(48, 53, 75),
	Accent = C.Gold,
	Green = C.Green,
	Red = C.Red,
	Blue = C.Blue,
	Grey = C.Grey,
	Text = Color3.fromRGB(255, 255, 255),
	SubText = Color3.fromRGB(185, 190, 205),
}
UI.Font = Enum.Font.FredokaOne

function UI.new(className: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(className)
	local parent = nil
	if props then
		for k, v in props do
			if k == "Parent" then
				parent = v
			else
				(inst :: any)[k] = v
			end
		end
	end
	if children then
		for _, child in children do
			child.Parent = inst
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

function UI.darken(color: Color3, amount: number): Color3
	return color:Lerp(Color3.new(0, 0, 0), amount)
end

function UI.lighten(color: Color3, amount: number): Color3
	return color:Lerp(Color3.new(1, 1, 1), amount)
end

----------------------------------------------------------------------
-- Screen scale
----------------------------------------------------------------------

local scaleListeners: { (number) -> () } = {}
local currentScale = 1

local function computeScale(): number
	local camera = workspace.CurrentCamera
	local size = camera and camera.ViewportSize or Vector2.new(1600, 800)
	return math.clamp(math.min(size.X / 1400, size.Y / 760), 0.58, 1.3)
end

-- Scale factor for the current screen (designs are made for scale 1).
function UI.GetScale(): number
	return currentScale
end

-- True on touch screens without a keyboard (phones / tablets): hide keyboard hints there.
function UI.IsTouch(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

-- Calls back now and whenever the screen scale changes.
function UI.OnScale(callback: (number) -> ())
	table.insert(scaleListeners, callback)
	callback(currentScale)
end

-- Adds a UIScale to a top-level frame that follows the screen scale (times an optional factor).
-- Not for UI.button itself: buttons already have a UIScale (press animation) and Roblox only uses one
-- per object - put the button in a scaled frame instead.
function UI.scaled(frame: GuiObject, factor: number?): UIScale
	if frame:FindFirstChildOfClass("UIScale") then
		warn("[UI] " .. frame:GetFullName() .. " already has a UIScale; scale a frame around it instead")
	end
	local uiScale = UI.new("UIScale", { Parent = frame })
	UI.OnScale(function(s)
		uiScale.Scale = s * (factor or 1)
	end)
	return uiScale
end

local function refreshScale()
	local s = computeScale()
	if math.abs(s - currentScale) < 0.001 then
		return
	end
	currentScale = s
	for _, callback in scaleListeners do
		task.spawn(callback, s)
	end
end
currentScale = computeScale()
task.spawn(function()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale)
	end
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		local cam = workspace.CurrentCamera
		if cam then
			cam:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale)
			refreshScale()
		end
	end)
end)

----------------------------------------------------------------------
-- Small helpers
----------------------------------------------------------------------

function UI.corner(radius: number?): UICorner
	return UI.new("UICorner", { CornerRadius = UDim.new(0, radius or 8) })
end

function UI.round(): UICorner
	return UI.new("UICorner", { CornerRadius = UDim.new(1, 0) })
end

-- Outline around a frame/button
function UI.border(color: Color3?, thickness: number?): UIStroke
	return UI.new("UIStroke", {
		Color = color or C.Ink,
		Thickness = thickness or 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

-- Outline around text
function UI.textStroke(thickness: number?, color: Color3?): UIStroke
	return UI.new("UIStroke", { Thickness = thickness or 1.5, Color = color or C.Ink })
end

function UI.padding(px: number): UIPadding
	local u = UDim.new(0, px)
	return UI.new("UIPadding", { PaddingTop = u, PaddingBottom = u, PaddingLeft = u, PaddingRight = u })
end

function UI.maxText(size: number, min: number?): UITextSizeConstraint
	return UI.new("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = min or 1 })
end

function UI.list(direction: Enum.FillDirection?, padding: number?, hAlign: Enum.HorizontalAlignment?): UIListLayout
	return UI.new("UIListLayout", {
		FillDirection = direction or Enum.FillDirection.Vertical,
		Padding = UDim.new(0, padding or 6),
		HorizontalAlignment = hAlign or Enum.HorizontalAlignment.Left,
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
end

-- Top-to-bottom light-to-dark shading (multiplies whatever colour the object has).
function UI.shade(amount: number?): UIGradient
	local dark = 1 - (amount or 0.22)
	return UI.new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(dark, dark, dark)),
	})
end

function UI.label(props: { [string]: any }, children: { Instance }?): TextLabel
	local defaults = {
		BackgroundTransparency = 1,
		Font = UI.Font,
		TextColor3 = UI.Theme.Text,
		TextScaled = true,
		Size = UDim2.fromScale(1, 1),
	}
	for k, v in props do
		defaults[k] = v
	end
	return UI.new("TextLabel", defaults, children)
end

----------------------------------------------------------------------
-- Chunky button
----------------------------------------------------------------------

local PRESS = TweenInfo.new(0.07, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local RELEASE = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

export type ButtonOptions = {
	MaxText: number?, -- largest text size (default 30)
	Radius: number?, -- corner radius (default 10)
	Stroke: number?, -- outline thickness (default 3)
}

--[[
	A chunky cartoon button. props are TextButton properties (Text, BackgroundColor3, Size...).
	Keeps working when code later changes Text, TextColor3 or BackgroundColor3.
]]
function UI.button(props: { [string]: any }, onClick: (() -> ())?, options: ButtonOptions?): TextButton
	local o = options or {}
	local radius = o.Radius or 10
	local defaults = {
		BackgroundColor3 = C.Gold,
		Font = UI.Font,
		TextColor3 = C.White,
		TextScaled = true,
		TextTransparency = 1, -- the visible text is the child label (drawn above the shading)
		AutoButtonColor = false,
	}
	for k, v in props do
		defaults[k] = v
	end
	defaults.TextTransparency = 1
	local button = UI.new("TextButton", defaults, {
		UI.new("UICorner", { CornerRadius = UDim.new(0, radius) }),
		UI.border(C.Ink, o.Stroke or 3),
		UI.shade(0.2),
	})
	-- gloss on the upper half
	UI.new("Frame", {
		Name = "Gloss",
		Position = UDim2.new(0, 4, 0, 3),
		Size = UDim2.new(1, -8, 0.42, 0),
		BackgroundColor3 = C.White,
		BackgroundTransparency = 0.78,
		Active = false,
		Parent = button,
	}, { UI.new("UICorner", { CornerRadius = UDim.new(0, math.max(radius - 3, 2)) }) })
	-- darker bottom lip (the "3D" edge)
	UI.new("Frame", {
		Name = "Lip",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		Active = false,
		Parent = button,
	}, {
		UI.new("UICorner", { CornerRadius = UDim.new(0, radius) }),
		UI.new("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.8, 1),
				NumberSequenceKeypoint.new(0.81, 0.72),
				NumberSequenceKeypoint.new(1, 0.72),
			}),
		}),
	})
	local label = UI.label({
		Name = "Label",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, -2),
		Size = UDim2.new(1, -14, 1, -14),
		Text = button.Text,
		TextColor3 = button.TextColor3,
		Font = button.Font,
		ZIndex = 2,
		Parent = button,
	}, { UI.textStroke(2), UI.maxText(o.MaxText or 30) })
	button:GetPropertyChangedSignal("Text"):Connect(function()
		label.Text = button.Text
	end)
	button:GetPropertyChangedSignal("TextColor3"):Connect(function()
		label.TextColor3 = button.TextColor3
	end)

	-- feel: grows a little on hover, squashes when pressed
	local pop = UI.new("UIScale", { Parent = button })
	local hovering = false
	button.MouseEnter:Connect(function()
		hovering = true
		TweenService:Create(pop, RELEASE, { Scale = 1.05 }):Play()
	end)
	button.MouseLeave:Connect(function()
		hovering = false
		TweenService:Create(pop, RELEASE, { Scale = 1 }):Play()
	end)
	-- Click sound on press (feels instant); Activated only fires on release. Gamepad presses have
	-- no MouseButton1Down, so they get the click on Activated instead.
	local pressedAt = 0
	button.MouseButton1Down:Connect(function()
		pressedAt = os.clock()
		Sounds.Play("Click")
		TweenService:Create(pop, PRESS, { Scale = 0.92 }):Play()
	end)
	button.MouseButton1Up:Connect(function()
		TweenService:Create(pop, RELEASE, { Scale = if hovering then 1.05 else 1 }):Play()
	end)
	button.Activated:Connect(function()
		if os.clock() - pressedAt > 1 then
			Sounds.Play("Click")
		end
		if os.clock() - pressedAt > 0.3 then
			TweenService:Create(pop, RELEASE, { Scale = 1 }):Play()
		end
	end)
	if onClick then
		button.Activated:Connect(onClick)
	end
	return button
end

----------------------------------------------------------------------
-- Cards & chips
----------------------------------------------------------------------

-- White rounded card with an ink outline (list rows, sections).
function UI.card(props: { [string]: any }, children: { Instance }?): Frame
	local defaults = { BackgroundColor3 = C.White }
	for k, v in props do
		defaults[k] = v
	end
	local frame = UI.new("Frame", defaults, children)
	UI.new("UICorner", { CornerRadius = UDim.new(0, 12), Parent = frame })
	UI.border(C.Ink, 2.5).Parent = frame
	return frame
end

-- Small rounded label with a coloured background (rarity tags, stats).
function UI.chip(props: { [string]: any }): TextLabel
	local defaults = {
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Ink,
		TextColor3 = C.White,
		Size = UDim2.fromOffset(80, 22),
	}
	for k, v in props do
		defaults[k] = v
	end
	local chip = UI.label(defaults, {
		UI.round(),
		UI.textStroke(1.5),
		UI.new("UIPadding", {
			PaddingLeft = UDim.new(0, 8),
			PaddingRight = UDim.new(0, 8),
			PaddingTop = UDim.new(0, 3),
			PaddingBottom = UDim.new(0, 3),
		}),
	})
	return chip
end

----------------------------------------------------------------------
-- Misc
----------------------------------------------------------------------

-- Removes all GuiObjects in a container (keeps layouts/padding).
function UI.clear(container: Instance)
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

function UI.scroller(props: { [string]: any }): ScrollingFrame
	local defaults = {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = C.Ink,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}
	for k, v in props do
		defaults[k] = v
	end
	return UI.new("ScrollingFrame", defaults)
end

function UI.hex(color: Color3): string
	return string.format(
		"#%02X%02X%02X",
		math.floor(color.R * 255 + 0.5),
		math.floor(color.G * 255 + 0.5),
		math.floor(color.B * 255 + 0.5)
	)
end

return UI
