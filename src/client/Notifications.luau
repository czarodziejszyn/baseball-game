--[[
	Notifications: small cartoon cards on the right side, a third of the way down (the top-right
	corner belongs to Roblox's player list). Newest at the bottom; each fades after 4 seconds.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local UI = require(script.Parent.UI)
local Sounds = require(script.Parent.Sounds)

local Notifications = {}

local C = UI.Colors
local KINDS = {
	Info = { Color = C.Blue, Icon = "💬" },
	Success = { Color = C.Green, Icon = "✅" },
	Error = { Color = C.Red, Icon = "⚠️" },
	Rare = { Color = C.Purple, Icon = "✨" },
}

local holder: Frame? = nil

local function getHolder(): Frame
	if holder then
		return holder
	end
	local gui = UI.new("ScreenGui", {
		Name = "Notifications",
		ResetOnSpawn = false,
		DisplayOrder = 50,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	local frame = UI.new("Frame", {
		Name = "Toasts",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0.3, 0),
		Size = UDim2.fromOffset(330, 320),
		BackgroundTransparency = 1,
		Parent = gui,
	}, { UI.list(Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Right) })
	UI.scaled(frame)
	holder = frame
	return frame
end

function Notifications.Show(text: string, kind: string?)
	if kind == "Error" then
		Sounds.Play("Error")
	end
	local k = KINDS[kind or "Info"] or KINDS.Info
	local toast = UI.card({
		Name = "Toast",
		Size = UDim2.new(1, -6, 0, 50),
		Parent = getHolder(),
	})
	-- coloured badge with the icon on the left
	UI.label({
		Name = "Badge",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 7, 0.5, 0),
		Size = UDim2.fromOffset(36, 36),
		Text = k.Icon,
		BackgroundTransparency = 0,
		BackgroundColor3 = k.Color,
		Parent = toast,
	}, { UI.round(), UI.border(C.Ink, 2), UI.padding(6) })
	local label = UI.label({
		Name = "Text",
		Position = UDim2.fromOffset(52, 5),
		Size = UDim2.new(1, -60, 1, -10),
		Text = text,
		TextColor3 = C.Ink,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Parent = toast,
	}, { UI.maxText(20) })
	task.delay(4, function()
		local info = TweenInfo.new(0.4)
		local tween = TweenService:Create(toast, info, { BackgroundTransparency = 1 })
		tween:Play()
		TweenService:Create(label, info, { TextTransparency = 1 }):Play()
		for _, d in toast:GetDescendants() do
			if d:IsA("UIStroke") then
				TweenService:Create(d, info, { Transparency = 1 }):Play()
			elseif d:IsA("TextLabel") and d ~= label then
				TweenService:Create(d, info, { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
			end
		end
		tween.Completed:Wait()
		toast:Destroy()
	end)
end

return Notifications
