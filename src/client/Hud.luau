--[[
	Hud: cash counter, menu buttons (+ music / sound toggles), SWING button and Auto Swing toggle.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Format = require(Shared.Format)
local Worlds = require(Shared.Worlds)

local UI = require(script.Parent.UI)
local ClientState = require(script.Parent.ClientState)
local Panels = require(script.Parent.Panels)
local SwingController = require(script.Parent.SwingController)
local Notifications = require(script.Parent.Notifications)
local Sounds = require(script.Parent.Sounds)

local Hud = {}

local player = Players.LocalPlayer
local T = UI.Theme

function Hud.Start()
	local gui = UI.new("ScreenGui", {
		Name = "HUD",
		ResetOnSpawn = false,
		DisplayOrder = 10,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	})

	-- Top: cash + income + world
	local top = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.fromOffset(300, 86),
		BackgroundTransparency = 1,
		Parent = gui,
	}, { UI.list(Enum.FillDirection.Vertical, 0, Enum.HorizontalAlignment.Center) })
	local cashLabel = UI.label({
		Size = UDim2.new(1, 0, 0, 42),
		Text = "$0",
		TextColor3 = Color3.fromRGB(120, 240, 120),
		LayoutOrder = 1,
		Parent = top,
	}, { UI.textStroke(3) })
	local incomeLabel = UI.label(
		{ Size = UDim2.new(1, 0, 0, 22), Text = "", LayoutOrder = 2, Parent = top },
		{ UI.textStroke(2) }
	)
	local worldLabel = UI.label({
		Size = UDim2.new(1, 0, 0, 20),
		Text = "",
		TextColor3 = T.Accent,
		LayoutOrder = 3,
		Parent = top,
	}, { UI.textStroke(2) })

	local function updateCash()
		cashLabel.Text = Format.Cash(ClientState.GetCash())
	end
	player:GetAttributeChangedSignal("Cash"):Connect(updateCash)
	updateCash()

	-- Left: menu buttons
	local menu = UI.new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, 0.5, 0),
		Size = UDim2.fromOffset(110, 340),
		BackgroundTransparency = 1,
		Parent = gui,
	}, { UI.list(Enum.FillDirection.Vertical, 8) })
	local MENU = {
		{ "Shop", T.Green },
		{ "Pets", T.Blue },
		{ "Worlds", Color3.fromRGB(150, 90, 230) },
		{ "Zones", Color3.fromRGB(60, 170, 170) },
		{ "Store", T.Accent },
	}
	for i, entry in MENU do
		UI.button({
			Size = UDim2.fromOffset(110, 48),
			Text = entry[1],
			BackgroundColor3 = entry[2],
			LayoutOrder = i,
			Parent = menu,
		}, function()
			Panels.Toggle(entry[1])
		end)
	end

	-- Music / sound on-off, under the menu. (Only for this session for now, not saved.)
	local toggles = UI.new("Frame", {
		Size = UDim2.fromOffset(110, 40),
		BackgroundTransparency = 1,
		LayoutOrder = #MENU + 1,
		Parent = menu,
	}, { UI.list(Enum.FillDirection.Horizontal, 8) })
	local function soundToggle(icon: string, groups: { string }, order: number)
		local button
		local function paint()
			local on = Sounds.IsGroupEnabled(groups[1])
			button.Text = if on then icon else icon .. "✕"
			button.BackgroundColor3 = if on then T.Panel2 else T.Grey
		end
		button = UI.button({
			Size = UDim2.fromOffset(51, 40),
			LayoutOrder = order,
			Parent = toggles,
		}, function()
			local on = not Sounds.IsGroupEnabled(groups[1])
			for _, group in groups do
				Sounds.SetGroupEnabled(group, on)
			end
			paint()
		end)
		paint()
	end
	soundToggle("🎵", { "Music" }, 1)
	soundToggle("🔊", { "Sfx", "Ui", "Ambient" }, 2)

	-- Bottom: SWING + Auto toggle
	local swingButton = UI.button({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -30),
		Size = UDim2.fromOffset(220, 70),
		Text = "SWING! (E)",
		BackgroundColor3 = T.Accent,
		Parent = gui,
	}, function()
		SwingController.StartSwing()
	end)
	-- Greyed out while a swing is in progress or the previous ball is still flying
	local wasReady = true
	RunService.Heartbeat:Connect(function()
		local ready = SwingController.IsReady()
		if ready ~= wasReady then
			wasReady = ready
			swingButton.BackgroundColor3 = if ready then T.Accent else T.Grey
			swingButton.Text = if ready then "SWING! (E)" else "..."
		end
	end)
	local autoButton = UI.button({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0.5, 122, 1, -40),
		Size = UDim2.fromOffset(120, 50),
		Text = "AUTO: OFF",
		BackgroundColor3 = T.Panel2,
		Parent = gui,
	}, function()
		local s = ClientState.Data
		if not s then
			return
		end
		if not s.Passes.AutoSwing then
			Notifications.Show("Auto Swing is a gamepass - check the Store!", "Info")
			Panels.Open("Store")
			return
		end
		ClientState.Action("SetAutoSwing", not s.AutoSwing)
	end)

	local testBadge = UI.label({
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -10, 1, -10),
		Size = UDim2.fromOffset(190, 26),
		Text = "TEST MODE: everything free",
		TextColor3 = Color3.fromRGB(255, 120, 120),
		Visible = false,
		Parent = gui,
	}, { UI.textStroke(2) })

	ClientState.OnChanged(function(s)
		testBadge.Visible = s.TestMode == true
		updateCash()
		incomeLabel.Text = "+" .. Format.Cash(s.Income) .. "/s"
		local world = Worlds.ById[s.CurrentWorld]
		worldLabel.Text = ("World %d: %s"):format(world.Id, world.Name)
		if not s.Passes.AutoSwing then
			autoButton.Text = "AUTO 🔒"
			autoButton.BackgroundColor3 = T.Panel2
		elseif s.AutoSwing then
			autoButton.Text = "AUTO: ON"
			autoButton.BackgroundColor3 = T.Green
		else
			autoButton.Text = "AUTO: OFF"
			autoButton.BackgroundColor3 = T.Panel2
		end
	end)

	Panels.Start(gui)

	-- Pressing SWING (or E) with a menu open closes the menu and swings.
	SwingController.SetBeforeSwing(function()
		if Panels.IsOpen() then
			Panels.Close()
		end
		return nil
	end)
end

return Hud
