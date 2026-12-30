--[[
	Hud: cash display, menu tiles (+ music / sound toggles), SWING button and Auto Swing toggle.
	Everything is designed at scale 1 and follows the screen scale (UI.scaled). On touch screens the
	menu becomes a 2-column grid under the Roblox top bar (clear of the thumbstick) and the sound
	toggles move to the top-right.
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
local Tutorial = require(script.Parent.Tutorial)

local Hud = {}

local player = Players.LocalPlayer
local C = UI.Colors

-- Menu tiles: panel name, icon, colour (the panel header uses the same colour)
Hud.Menu = {
	{ Name = "Shop", Icon = "🛒", Color = C.Green },
	{ Name = "Pets", Icon = "🐾", Color = C.Blue },
	{ Name = "Worlds", Icon = "🌍", Color = C.Purple },
	{ Name = "Quests", Icon = "📜", Color = C.Orange },
	{ Name = "Daily", Icon = "🎁", Color = C.Red },
	{ Name = "Zones", Icon = "🎯", Color = C.Teal },
	{ Name = "Store", Icon = "⭐", Color = C.Gold },
}

local TILE = 72

-- The top display (cash pill + chips) starts this far from the very top of the screen and is
-- TOP_H design units tall (x screen scale). Panels, the hit result and the record banner go below it.
Hud.TOP_Y = 5
Hud.TOP_H = 96 -- cash pill + chips (the test-mode badge under them may be covered)

local function menuTile(parent: Instance, entry, order: number)
	local tile = UI.button({
		Name = entry.Name,
		Size = UDim2.fromOffset(TILE, TILE),
		Text = "",
		BackgroundColor3 = entry.Color,
		LayoutOrder = order,
		Parent = parent,
	}, function()
		Panels.Toggle(entry.Name)
	end, { Radius = 16 })
	UI.label({
		Name = "Icon",
		Position = UDim2.new(0, 0, 0, 6),
		Size = UDim2.new(1, 0, 0.52, 0),
		Text = entry.Icon,
		ZIndex = 2,
		Parent = tile,
	})
	UI.label({
		Name = "Caption",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.new(1, -8, 0.3, 0),
		Text = entry.Name,
		ZIndex = 2,
		Parent = tile,
	}, { UI.textStroke(2), UI.maxText(20) })
	-- red dot: something to claim here
	UI.new("Frame", {
		Name = "Dot",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -6, 0, 6),
		Size = UDim2.fromOffset(20, 20),
		BackgroundColor3 = C.Red,
		Visible = false,
		ZIndex = 4,
		Parent = tile,
	}, { UI.round(), UI.border(C.White, 2.5) })
	return tile
end

function Hud.Start()
	local gui = UI.new("ScreenGui", {
		Name = "HUD",
		ResetOnSpawn = false,
		DisplayOrder = 10,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	})
	local touch = UI.IsTouch()

	------------------------------------------------------------------
	-- Top: cash pill, income + world chips - up in the Roblox top bar row (its middle is empty),
	-- so this layer ignores the top bar inset
	------------------------------------------------------------------
	local topGui = UI.new("ScreenGui", {
		Name = "HUDTop",
		ResetOnSpawn = false,
		DisplayOrder = 9, -- under the panels (HUD, 10), which may cover the test-mode badge
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	})
	local top = UI.new("Frame", {
		Name = "Top",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, Hud.TOP_Y),
		Size = UDim2.fromOffset(330, 124),
		BackgroundTransparency = 1,
		Parent = topGui,
	})
	UI.scaled(top)
	local cashPill = UI.new("Frame", {
		Name = "Cash",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(250, 54),
		BackgroundColor3 = C.White,
		Parent = top,
	}, { UI.round(), UI.border(C.Ink, 3), UI.shade(0.1) })
	UI.label({
		Name = "Icon",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.5, 0),
		Size = UDim2.fromOffset(38, 38),
		Text = "💰",
		Parent = cashPill,
	})
	local cashLabel = UI.label({
		Name = "Amount",
		Position = UDim2.new(0, 50, 0, 4),
		Size = UDim2.new(1, -62, 1, -8),
		Text = "$0",
		TextColor3 = C.Money,
		Parent = cashPill,
	}, { UI.textStroke(3), UI.maxText(40) })

	local chips = UI.new("Frame", {
		Name = "Chips",
		Position = UDim2.fromOffset(0, 62),
		Size = UDim2.new(1, 0, 0, 28),
		BackgroundTransparency = 1,
		Parent = top,
	}, { UI.list(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center) })
	local incomeChip = UI.chip({
		Name = "Income",
		Size = UDim2.fromOffset(120, 28),
		Text = "+$0/s",
		BackgroundColor3 = C.GreenDark,
		LayoutOrder = 1,
		Parent = chips,
	})
	UI.maxText(18).Parent = incomeChip
	UI.border(C.Ink, 2).Parent = incomeChip
	local worldChip = UI.chip({
		Name = "World",
		Size = UDim2.fromOffset(190, 28),
		Text = "",
		BackgroundColor3 = C.Purple,
		LayoutOrder = 2,
		Parent = chips,
	})
	UI.maxText(18).Parent = worldChip
	local luckChip = UI.chip({
		Name = "LuckBoost",
		Size = UDim2.fromOffset(120, 28),
		Text = "",
		BackgroundColor3 = C.Teal,
		LayoutOrder = 3,
		Visible = false,
		Parent = chips,
	})
	UI.border(C.Ink, 2).Parent = luckChip
	UI.maxText(18).Parent = luckChip
	local luckEnds = 0
	local function tickLuck() -- once a second
		local left = math.max(0, math.floor(luckEnds - os.clock()))
		luckChip.Visible = left > 0
		luckChip.Text = ("🍀 x2 luck %d:%02d"):format(left // 60, left % 60)
		task.delay(1, tickLuck)
	end
	UI.border(C.Ink, 2).Parent = worldChip

	local function updateCash()
		cashLabel.Text = Format.Cash(ClientState.GetCash())
	end
	player:GetAttributeChangedSignal("Cash"):Connect(updateCash)
	updateCash()

	------------------------------------------------------------------
	-- Left: menu tiles
	------------------------------------------------------------------
	local menu
	if touch then
		-- 3 columns under the Roblox top bar (panels move right to make room: Panels.MenuWidth)
		menu = UI.new("Frame", {
			Name = "Menu",
			Position = UDim2.fromOffset(10, 6),
			-- (+4 slack: exactly 3 cells wide can round down to 2 columns)
			Size = UDim2.fromOffset(TILE * 3 + 20, TILE * 3 + 20),
			BackgroundTransparency = 1,
			Parent = gui,
		}, {
			UI.new("UIGridLayout", {
				CellSize = UDim2.fromOffset(TILE, TILE),
				CellPadding = UDim2.fromOffset(8, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		})
	else
		menu = UI.new("Frame", {
			Name = "Menu",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 12, 0.5, 0),
			Size = UDim2.fromOffset(TILE, #Hud.Menu * (TILE + 8) + 44),
			BackgroundTransparency = 1,
			Parent = gui,
		}, { UI.list(Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Center) })
	end
	UI.scaled(menu)
	if touch then
		Panels.MenuRight = 10 / UI.GetScale() + TILE * 3 + 16 -- panels shift right of this
	end
	local tiles = {}
	for i, entry in Hud.Menu do
		tiles[entry.Name] = menuTile(menu, entry, i)
	end

	-- Music / sound on-off (only for this session for now, not saved)
	local toggles = UI.new("Frame", {
		Name = "SoundToggles",
		Size = UDim2.fromOffset(TILE, 40),
		BackgroundTransparency = 1,
		LayoutOrder = #Hud.Menu + 1,
		Parent = menu,
	}, { UI.list(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Center) })
	if touch then
		toggles.AnchorPoint = Vector2.new(1, 0)
		toggles.Position = UDim2.new(1, -10, 0, 6)
		toggles.Size = UDim2.fromOffset(134, 64)
		toggles.Parent = gui
		UI.scaled(toggles)
	end
	local function soundToggle(icon: string, groups: { string }, order: number)
		local button, iconLabel
		local function paint()
			local on = Sounds.IsGroupEnabled(groups[1])
			iconLabel.Text = if on then icon else "🔇"
			button.BackgroundColor3 = if on then C.Blue else C.Grey
		end
		button = UI.button({
			Size = UDim2.fromOffset(if touch then 64 else 37, if touch then 64 else 37),
			Text = "",
			LayoutOrder = order,
			Parent = toggles,
		}, function()
			local on = not Sounds.IsGroupEnabled(groups[1])
			for _, group in groups do
				Sounds.SetGroupEnabled(group, on)
			end
			paint()
		end, { Radius = 10, Stroke = 2.5 })
		-- the emoji gets its own label without an outline (outlined emoji render as blank shapes)
		iconLabel = UI.label({
			Name = "Icon",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, -1),
			Size = UDim2.fromScale(0.66, 0.66),
			ZIndex = 2,
			Parent = button,
		})
		paint()
	end
	soundToggle("🎵", { "Music" }, 1)
	soundToggle("🔊", { "Sfx", "Ui", "Ambient" }, 2)

	------------------------------------------------------------------
	-- Bottom: SWING + Auto toggle
	------------------------------------------------------------------
	local bottom = UI.new("Frame", {
		Name = "Bottom",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.fromOffset(420, 84),
		BackgroundTransparency = 1,
		Parent = gui,
	}, { UI.list(Enum.FillDirection.Horizontal, 12, Enum.HorizontalAlignment.Center) })
	UI.scaled(bottom)
	bottom:FindFirstChildOfClass("UIListLayout").VerticalAlignment = Enum.VerticalAlignment.Center

	local readyText = "SWING!"
	local swingButton = UI.button({
		Name = "Swing",
		Size = UDim2.fromOffset(250, 80),
		Text = readyText,
		BackgroundColor3 = C.Gold,
		LayoutOrder = 1,
		Parent = bottom,
	}, function()
		SwingController.StartSwing()
	end, { MaxText = 44, Radius = 18, Stroke = 4 })
	if not touch then
		-- keyboard hint: a little key cap in the corner
		local key = UI.label({
			Name = "KeyHint",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -8, 0, 7),
			Size = UDim2.fromOffset(26, 26),
			Text = "E",
			BackgroundTransparency = 0,
			BackgroundColor3 = C.White,
			TextColor3 = C.Ink,
			ZIndex = 3,
			Parent = swingButton,
		}, { UI.corner(7), UI.border(C.Ink, 2), UI.padding(3) })
		key.Visible = true
	end
	-- Greyed out while a swing is in progress or the previous ball is still flying
	local wasReady = true
	RunService.Heartbeat:Connect(function()
		local ready = SwingController.IsReady()
		if ready ~= wasReady then
			wasReady = ready
			swingButton.BackgroundColor3 = if ready then C.Gold else C.Grey
			swingButton.Text = if ready then readyText else "..."
		end
	end)
	local autoButton = UI.button({
		Name = "Auto",
		Size = UDim2.fromOffset(140, 60),
		Text = "AUTO: OFF",
		BackgroundColor3 = C.Grey,
		LayoutOrder = 2,
		Parent = bottom,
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
	end, { MaxText = 24, Radius = 14 })

	local testBadge = UI.chip({
		Name = "TestMode",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 98),
		Size = UDim2.fromOffset(210, 22),
		Text = "TEST MODE: everything free",
		BackgroundColor3 = C.Red,
		Visible = false,
		Parent = top,
	})

	local dailyShown = false
	local luckTicking = false
	ClientState.OnChanged(function(s)
		testBadge.Visible = s.TestMode == true
		-- red dots on Daily / Quests when there's something to claim
		local questReady = false
		for _, q in s.Quests or {} do
			if not q.Claimed and q.Progress >= q.Target then
				questReady = true
			end
		end
		tiles.Quests.Dot.Visible = questReady
		tiles.Daily.Dot.Visible = s.Daily ~= nil and s.Daily.CanClaim == true
		luckEnds = os.clock() + (s.LuckBoostLeft or 0)
		if not luckTicking then
			luckTicking = true
			tickLuck()
		end
		-- the daily reward pops up by itself once per session when it's ready
		-- (not during the first-time guide: it points at the Daily tile itself at the end)
		if not dailyShown and s.TutorialDone ~= false and s.Daily and s.Daily.CanClaim and not Panels.IsOpen() then
			dailyShown = true
			task.delay(2, function()
				if not Panels.IsOpen() then
					Panels.Open("Daily")
				end
			end)
		end
		updateCash()
		incomeChip.Text = "+" .. Format.Cash(s.Income) .. "/s"
		local world = Worlds.ById[s.CurrentWorld]
		worldChip.Text = ("🌍 World %d: %s"):format(world.Id, world.Name)
		if not s.Passes.AutoSwing then
			autoButton.Text = "AUTO 🔒"
			autoButton.BackgroundColor3 = C.Grey
		elseif s.AutoSwing then
			autoButton.Text = "AUTO: ON"
			autoButton.BackgroundColor3 = C.Green
		else
			autoButton.Text = "AUTO: OFF"
			autoButton.BackgroundColor3 = C.Grey
		end
	end)

	Panels.Start(gui, Hud.Menu)

	-- Pressing SWING (or E) with a menu open closes the menu and swings.
	SwingController.SetBeforeSwing(function()
		if Panels.IsOpen() then
			Panels.Close()
		end
		return nil
	end)
	-- The first-time guide points at these
	Tutorial.Start({ Swing = swingButton, Tiles = tiles })
end

return Hud
