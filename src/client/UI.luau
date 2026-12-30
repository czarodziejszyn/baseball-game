--[[
	UI helpers: build instances with less boilerplate, plus the shared color theme.
]]

local Sounds = require(script.Parent.Sounds)

local UI = {}

UI.Theme = {
	Background = Color3.fromRGB(24, 26, 38),
	Panel = Color3.fromRGB(36, 40, 58),
	Panel2 = Color3.fromRGB(48, 53, 75),
	Accent = Color3.fromRGB(255, 195, 40),
	Green = Color3.fromRGB(70, 200, 100),
	Red = Color3.fromRGB(225, 70, 70),
	Blue = Color3.fromRGB(70, 145, 255),
	Grey = Color3.fromRGB(110, 115, 130),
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

function UI.corner(radius: number?): UICorner
	return UI.new("UICorner", { CornerRadius = UDim.new(0, radius or 8) })
end

function UI.round(): UICorner
	return UI.new("UICorner", { CornerRadius = UDim.new(1, 0) })
end

-- Outline around a frame/button
function UI.border(color: Color3?, thickness: number?): UIStroke
	return UI.new("UIStroke", {
		Color = color or Color3.new(0, 0, 0),
		Thickness = thickness or 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

-- Outline around text
function UI.textStroke(thickness: number?): UIStroke
	return UI.new("UIStroke", { Thickness = thickness or 1.5, Color = Color3.new(0, 0, 0) })
end

function UI.padding(px: number): UIPadding
	local u = UDim.new(0, px)
	return UI.new("UIPadding", { PaddingTop = u, PaddingBottom = u, PaddingLeft = u, PaddingRight = u })
end

function UI.list(direction: Enum.FillDirection?, padding: number?, hAlign: Enum.HorizontalAlignment?): UIListLayout
	return UI.new("UIListLayout", {
		FillDirection = direction or Enum.FillDirection.Vertical,
		Padding = UDim.new(0, padding or 6),
		HorizontalAlignment = hAlign or Enum.HorizontalAlignment.Left,
		SortOrder = Enum.SortOrder.LayoutOrder,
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

function UI.button(props: { [string]: any }, onClick: (() -> ())?): TextButton
	local defaults = {
		BackgroundColor3 = UI.Theme.Accent,
		Font = UI.Font,
		TextColor3 = UI.Theme.Text,
		TextScaled = true,
		AutoButtonColor = true,
	}
	for k, v in props do
		defaults[k] = v
	end
	local button = UI.new("TextButton", defaults, {
		UI.corner(8),
		UI.textStroke(1.5),
		UI.new("UIPadding", {
			PaddingTop = UDim.new(0, 4),
			PaddingBottom = UDim.new(0, 4),
			PaddingLeft = UDim.new(0, 6),
			PaddingRight = UDim.new(0, 6),
		}),
	})
	-- Click sound on press (feels instant); Activated only fires on release. Gamepad presses have
	-- no MouseButton1Down, so they get the click on Activated instead.
	local pressedAt = 0
	button.MouseButton1Down:Connect(function()
		pressedAt = os.clock()
		Sounds.Play("Click")
	end)
	button.Activated:Connect(function()
		if os.clock() - pressedAt > 1 then
			Sounds.Play("Click")
		end
	end)
	if onClick then
		button.Activated:Connect(onClick)
	end
	return button
end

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
		ScrollBarThickness = 6,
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
