--[[
	Notifications: small toasts in the top-right corner.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local UI = require(script.Parent.UI)
local Sounds = require(script.Parent.Sounds)

local Notifications = {}

local COLORS = {
	Info = UI.Theme.Panel2,
	Success = Color3.fromRGB(40, 140, 70),
	Error = Color3.fromRGB(170, 50, 50),
	Rare = Color3.fromRGB(150, 70, 220),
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
	holder = UI.new("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 60),
		Size = UDim2.new(0, 320, 1, -120),
		BackgroundTransparency = 1,
		Parent = gui,
	}, { UI.list(Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Right) })
	return holder :: Frame
end

function Notifications.Show(text: string, kind: string?)
	if kind == "Error" then
		Sounds.Play("Error")
	end
	local toast = UI.new("Frame", {
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundColor3 = COLORS[kind or "Info"] or COLORS.Info,
		BackgroundTransparency = 0.1,
		Parent = getHolder(),
	}, {
		UI.corner(8),
		UI.border(Color3.new(0, 0, 0), 1.5),
		UI.padding(6),
		UI.label({ Text = text, TextWrapped = true }, { UI.textStroke(1) }),
	})
	task.delay(4, function()
		local tween = TweenService:Create(toast, TweenInfo.new(0.4), { BackgroundTransparency = 1 })
		tween:Play()
		local label = toast:FindFirstChildOfClass("TextLabel")
		if label then
			TweenService:Create(label, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
		end
		tween.Completed:Wait()
		toast:Destroy()
	end)
end

return Notifications
