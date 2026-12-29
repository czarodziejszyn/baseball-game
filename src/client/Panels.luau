--[[
	Panels: Shop, Pets, Worlds, Zones (odds), Store (Robux).
	Only one panel is open at a time. Each panel has a Build function that creates its layout once
	and returns a Refresh function that is called whenever the state changes.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local Pets = require(Shared.Pets)
local PetModels = require(Shared.PetModels)
local Worlds = require(Shared.Worlds)
local Skins = require(Shared.Skins)

local UI = require(script.Parent.UI)
local ClientState = require(script.Parent.ClientState)
local Notifications = require(script.Parent.Notifications)

local Panels = {}

local player = Players.LocalPlayer
local T = UI.Theme

local window: Frame
local titleLabel: TextLabel
local content: Frame
local currentName: string? = nil
local refreshFn: ((any) -> ())? = nil

local defs: { [string]: { Title: string, Build: (Frame) -> (any) -> () } } = {}

----------------------------------------------------------------------
-- Shared row helper
----------------------------------------------------------------------

-- A list row: colored circle (or a 3D preview), title, subtitle, and a button on the right.
-- `preview`: optional function that fills a ViewportFrame (used for bat/ball skins).
local function row(
	parent: Instance,
	order: number,
	color: Color3,
	title: string,
	subtitle: string,
	preview: ((ViewportFrame) -> ())?
)
	local frame = UI.new("Frame", {
		Size = UDim2.new(1, -10, 0, 58),
		BackgroundColor3 = T.Panel2,
		LayoutOrder = order,
		Parent = parent,
	}, { UI.corner(8) })
	local textX = 58
	if preview then
		local viewport = UI.new("ViewportFrame", {
			Position = UDim2.fromOffset(6, 4),
			Size = UDim2.fromOffset(66, 50),
			BackgroundColor3 = T.Panel,
			Parent = frame,
		}, { UI.corner(6) })
		preview(viewport)
		textX = 80
	else
		UI.new("Frame", {
			Position = UDim2.fromOffset(9, 9),
			Size = UDim2.fromOffset(40, 40),
			BackgroundColor3 = color,
			Parent = frame,
		}, { UI.round(), UI.border(Color3.new(0, 0, 0), 2) })
	end
	UI.label({
		Position = UDim2.fromOffset(textX, 6),
		Size = UDim2.new(1, -210, 0, 26),
		Text = title,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = frame,
	}, { UI.textStroke(1.5) })
	UI.label({
		Position = UDim2.fromOffset(textX, 32),
		Size = UDim2.new(1, -210, 0, 20),
		Text = subtitle,
		TextColor3 = T.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		RichText = true,
		Parent = frame,
	})
	return frame
end

local function rowButton(frame: Frame, text: string, color: Color3, onClick: (() -> ())?)
	return UI.button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -9, 0.5, 0),
		Size = UDim2.fromOffset(140, 40),
		Text = text,
		BackgroundColor3 = color,
		AutoButtonColor = onClick ~= nil,
		Parent = frame,
	}, onClick)
end

local function sectionHeader(parent: Instance, order: number, text: string)
	UI.label({
		Size = UDim2.new(1, -10, 0, 26),
		Text = text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = T.Accent,
		LayoutOrder = order,
		Parent = parent,
	}, { UI.textStroke(1.5) })
end

----------------------------------------------------------------------
-- Shop (bats & balls)
----------------------------------------------------------------------

defs.Shop = {
	Title = "Shop",
	Build = function(root)
		local tab = "Bats"
		local list = UI.scroller({ Position = UDim2.fromOffset(0, 46), Size = UDim2.new(1, 0, 1, -46), Parent = root })
		UI.list(Enum.FillDirection.Vertical, 6).Parent = list

		local refresh
		local tabs = UI.new("Frame", { Size = UDim2.new(1, 0, 0, 38), BackgroundTransparency = 1, Parent = root }, {
			UI.list(Enum.FillDirection.Horizontal, 8),
		})
		local tabButtons = {}
		for i, name in { "Bats", "Balls" } do
			tabButtons[name] = UI.button({
				Size = UDim2.fromOffset(120, 38),
				Text = name,
				LayoutOrder = i,
				Parent = tabs,
			}, function()
				tab = name
				refresh(ClientState.Data)
			end)
		end

		local function itemRow(order: number, item, isBat: boolean, s)
			local owned = if isBat then s.OwnedBats[item.Id] else s.OwnedBalls[item.Id]
			local equipped = if isBat then s.EquippedBat == item.Id else s.EquippedBall == item.Id
			local stat = if isBat
				then ("Power %s  •  Perfect hit: up to %s"):format(
					Format.Number(item.Power),
					Format.Distance(item.Power * Config.Swing.PerfectPowerMax * Config.Swing.PerfectContactMax)
				)
				else "Luck: x" .. item.Luck .. " (better pet odds)"
			local frame = row(list, order, item.Color, item.Name, stat, function(viewport)
				Skins.FillViewport(viewport, item, isBat)
			end)
			if equipped then
				rowButton(frame, "EQUIPPED", T.Grey)
			elseif owned then
				rowButton(frame, "EQUIP", T.Blue, function()
					ClientState.Action(if isBat then "EquipBat" else "EquipBall", item.Id)
				end)
			else
				local affordable = ClientState.GetCash() >= item.Price
				local text = if item.Price == 0 then "FREE" else Format.Cash(item.Price)
				rowButton(frame, text, if affordable then T.Green else T.Red, function()
					ClientState.Action(if isBat then "BuyBat" else "BuyBall", item.Id)
				end)
			end
		end

		refresh = function(s)
			for name, button in tabButtons do
				button.BackgroundColor3 = if name == tab then T.Accent else T.Panel2
			end
			UI.clear(list)
			local isBat = tab == "Bats"
			local world = Worlds.ById[s.CurrentWorld]
			local order = 0
			sectionHeader(list, order, world.Name .. " " .. string.lower(tab))
			for _, item in (if isBat then world.Bats else world.Balls) do
				order += 1
				itemRow(order, item, isBat, s)
			end
			-- Owned items from other worlds, so you can re-equip them anywhere
			local others = {}
			for _, w in Worlds.List do
				if w.Id ~= world.Id then
					for _, item in (if isBat then w.Bats else w.Balls) do
						if if isBat then s.OwnedBats[item.Id] else s.OwnedBalls[item.Id] then
							table.insert(others, item)
						end
					end
				end
			end
			if #others > 0 then
				order += 1
				sectionHeader(list, order, "Owned from other worlds")
				for _, item in others do
					order += 1
					itemRow(order, item, isBat, s)
				end
			end
		end
		return refresh
	end,
}

----------------------------------------------------------------------
-- Pets
----------------------------------------------------------------------

defs.Pets = {
	Title = "Pets",
	Build = function(root)
		local info = UI.label({
			Size = UDim2.new(1, -330, 0, 30),
			TextXAlignment = Enum.TextXAlignment.Left,
			RichText = true,
			Parent = root,
		}, { UI.textStroke(1.5) })

		UI.button({
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -170, 0, 0),
			Size = UDim2.fromOffset(150, 32),
			Text = "Equip Best",
			BackgroundColor3 = T.Blue,
			Parent = root,
		}, function()
			ClientState.Action("EquipBest")
		end)

		local confirming = false
		local sellAll
		sellAll = UI.button({
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -6, 0, 0),
			Size = UDim2.fromOffset(158, 32),
			Text = "Sell Unequipped",
			BackgroundColor3 = T.Red,
			Parent = root,
		}, function()
			if not confirming then
				confirming = true
				sellAll.Text = "Are you sure?"
				task.delay(3, function()
					confirming = false
					sellAll.Text = "Sell Unequipped"
				end)
				return
			end
			confirming = false
			sellAll.Text = "Sell Unequipped"
			ClientState.Action("SellAllUnequipped")
		end)

		-- Auto-sell toggles
		local autoRow = UI.new("Frame", {
			Position = UDim2.fromOffset(0, 38),
			Size = UDim2.new(1, 0, 0, 28),
			BackgroundTransparency = 1,
			Parent = root,
		}, { UI.list(Enum.FillDirection.Horizontal, 4) })
		UI.label({ Size = UDim2.fromOffset(84, 28), Text = "Auto-sell:", LayoutOrder = 0, Parent = autoRow })
		local toggles = {}
		for i, rarity in Pets.Rarities do
			if rarity.Name ~= "Secret" then
				toggles[rarity.Name] = UI.button({
					Size = UDim2.fromOffset(78, 28),
					Text = rarity.Name,
					TextColor3 = rarity.Color,
					LayoutOrder = i,
					Parent = autoRow,
				}, function()
					local s = ClientState.Data
					ClientState.Action("SetAutoSell", rarity.Name, not s.AutoSell[rarity.Name])
				end)
			end
		end

		local grid = UI.scroller({ Position = UDim2.fromOffset(0, 74), Size = UDim2.new(1, 0, 1, -74), Parent = root })
		UI.new("UIGridLayout", {
			CellSize = UDim2.fromOffset(108, 150),
			CellPadding = UDim2.fromOffset(6, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = grid,
		})

		local lastGrid = ""
		return function(s)
			local equippedSet = {}
			for _, uid in s.Equipped do
				equippedSet[uid] = true
			end
			info.Text = ('Pets %d/%d  •  Equipped %d/%d  •  <font color="#5EE07A">+%s/s</font>'):format(
				#s.Pets,
				s.InventoryCap,
				#s.Equipped,
				s.Slots,
				Format.Cash(s.Income)
			)
			for name, button in toggles do
				local on = s.AutoSell[name] == true
				button.BackgroundColor3 = if on then T.Red else T.Panel2
				button.Text = if on then name .. " ✓" else name
			end

			local sorted = table.clone(s.Pets)
			table.sort(sorted, function(a, b)
				local ea, eb = equippedSet[a.Uid] == true, equippedSet[b.Uid] == true
				if ea ~= eb then
					return ea
				end
				local da, db = Pets.ById[a.Id], Pets.ById[b.Id]
				local ia, ib = da and da.Income or 0, db and db.Income or 0
				if ia ~= ib then
					return ia > ib
				end
				return a.Uid < b.Uid
			end)

			-- Only rebuild the cards (with their 3D previews) when something on them changed
			local parts = { tostring(s.CashMultiplier) }
			for _, pet in sorted do
				table.insert(parts, pet.Uid .. (if equippedSet[pet.Uid] then "E" else ""))
			end
			local signature = table.concat(parts, ",")
			if signature == lastGrid then
				return
			end
			lastGrid = signature

			UI.clear(grid)
			for i, pet in sorted do
				local def = Pets.ById[pet.Id]
				if def then
					local equipped = equippedSet[pet.Uid] == true
					local card = UI.new("Frame", {
						BackgroundColor3 = if equipped then Color3.fromRGB(40, 80, 55) else T.Panel2,
						LayoutOrder = i,
						Parent = grid,
					}, { UI.corner(8), UI.border(Pets.RarityColor[def.Rarity], 2) })
					local preview = UI.new("ViewportFrame", {
						AnchorPoint = Vector2.new(0.5, 0),
						Position = UDim2.new(0.5, 0, 0, 3),
						Size = UDim2.fromOffset(74, 56),
						BackgroundTransparency = 1,
						Parent = card,
					})
					PetModels.FillViewport(preview, def)
					UI.label({
						Position = UDim2.fromOffset(4, 60),
						Size = UDim2.new(1, -8, 0, 18),
						Text = def.Name,
						Parent = card,
					}, { UI.textStroke(1) })
					UI.label({
						Position = UDim2.fromOffset(4, 78),
						Size = UDim2.new(1, -8, 0, 14),
						Text = def.Rarity,
						TextColor3 = Pets.RarityColor[def.Rarity],
						Parent = card,
					})
					UI.label({
						Position = UDim2.fromOffset(4, 93),
						Size = UDim2.new(1, -8, 0, 16),
						Text = Format.Cash(def.Income * s.CashMultiplier) .. "/s",
						TextColor3 = Color3.fromRGB(94, 224, 122),
						Parent = card,
					})
					UI.button({
						Position = UDim2.new(0, 4, 1, -32),
						Size = UDim2.new(0.5, -6, 0, 28),
						Text = if equipped then "Unequip" else "Equip",
						BackgroundColor3 = if equipped then T.Grey else T.Blue,
						Parent = card,
					}, function()
						ClientState.Action(if equipped then "UnequipPet" else "EquipPet", pet.Uid)
					end)
					UI.button({
						Position = UDim2.new(0.5, 2, 1, -32),
						Size = UDim2.new(0.5, -6, 0, 28),
						Text = "Sell",
						BackgroundColor3 = T.Red,
						Parent = card,
					}, function()
						ClientState.Action("SellPet", pet.Uid)
					end)
				end
			end
		end
	end,
}

----------------------------------------------------------------------
-- Worlds
----------------------------------------------------------------------

defs.Worlds = {
	Title = "Worlds",
	Build = function(root)
		local list = UI.scroller({ Size = UDim2.fromScale(1, 1), Parent = root })
		UI.list(Enum.FillDirection.Vertical, 6).Parent = list

		return function(s)
			UI.clear(list)
			for i, world in Worlds.List do
				local unlocked = table.find(s.UnlockedWorlds, world.Id) ~= nil
				local best = s.BestDistance[tostring(world.Id)] or 0
				local previous = Worlds.ById[world.Id - 1]
				local previousUnlocked = previous ~= nil and table.find(s.UnlockedWorlds, previous.Id) ~= nil

				local subtitle
				if unlocked then
					subtitle = ("Best: %s  •  Wall at %s"):format(
						Format.Distance(best),
						Format.Distance(world.EndDistance)
					)
				elseif previousUnlocked then
					local prevBest = s.BestDistance[tostring(previous.Id)] or 0
					local hitOk = prevBest >= previous.EndDistance
					local cashOk = ClientState.GetCash() >= world.UnlockCash
					subtitle = ('<font color="%s">%s Hit %s in %s (best %s)</font>   <font color="%s">%s %s</font>'):format(
						if hitOk then "#5EE07A" else "#FF7070",
						if hitOk then "✓" else "✗",
						Format.Distance(previous.EndDistance),
						previous.Name,
						Format.Distance(prevBest),
						if cashOk then "#5EE07A" else "#FF7070",
						if cashOk then "✓" else "✗",
						Format.Cash(world.UnlockCash)
					)
				else
					subtitle = "Unlock the previous world first"
				end

				local frame = row(list, i, world.Theme.Grass, ("World %d: %s"):format(world.Id, world.Name), subtitle)
				if s.CurrentWorld == world.Id then
					rowButton(frame, "YOU ARE HERE", T.Grey)
				elseif unlocked then
					rowButton(frame, "TRAVEL", T.Blue, function()
						ClientState.Action("Travel", world.Id)
					end)
				elseif previousUnlocked then
					rowButton(frame, "UNLOCK", T.Green, function()
						ClientState.Action("UnlockWorld", world.Id)
					end)
				else
					rowButton(frame, "LOCKED", T.Grey)
				end
			end
			row(list, #Worlds.List + 1, T.Grey, "More worlds", "Coming soon...")
		end
	end,
}

----------------------------------------------------------------------
-- Zones (real odds, with the player's luck applied)
----------------------------------------------------------------------

defs.Zones = {
	Title = "Zones & Pet Odds",
	Build = function(root)
		local list = UI.scroller({ Size = UDim2.fromScale(1, 1), Parent = root })
		UI.list(Enum.FillDirection.Vertical, 6).Parent = list

		return function(s)
			UI.clear(list)
			local world = Worlds.ById[s.CurrentWorld]
			local found, total = 0, 0
			for id, def in Pets.ById do
				if def.World == world.Id then
					total += 1
					if s.PetIndex[id] then
						found += 1
					end
				end
			end
			sectionHeader(
				list,
				0,
				("%s  •  Your luck: x%.2f  •  Pets found: %d/%d"):format(world.Name, s.Luck, found, total)
			)
			for i, zone in world.Zones do
				local parts = {}
				for _, entry in Pets.GetOdds(zone.Odds, s.Luck) do
					table.insert(
						parts,
						('<font color="%s">%s %s</font>'):format(
							UI.hex(Pets.RarityColor[entry.Rarity]),
							entry.Rarity,
							Format.Percent(entry.Chance)
						)
					)
				end
				local range = ("%s - %s"):format(
					Format.Distance(zone.Min),
					Format.Distance(Worlds.GetZoneMax(world, i))
				)
				local color = if i % 2 == 1 then world.Theme.Grass else world.Theme.Grass2
				row(list, i, color, ("Zone %d  (%s)"):format(i, range), table.concat(parts, "  "))
			end
		end
	end,
}

----------------------------------------------------------------------
-- Store (Robux)
----------------------------------------------------------------------

defs.Store = {
	Title = "Store",
	Build = function(root)
		local list = UI.scroller({ Size = UDim2.fromScale(1, 1), Parent = root })
		UI.list(Enum.FillDirection.Vertical, 6).Parent = list

		return function(s)
			UI.clear(list)
			local keys = {}
			for key in Config.GamePasses do
				table.insert(keys, key)
			end
			table.sort(keys, function(a, b)
				return Config.GamePasses[a].Order < Config.GamePasses[b].Order
			end)

			for i, key in keys do
				local pass = Config.GamePasses[key]
				local owned = s.Passes[key] == true
				local frame = row(list, i, if owned then T.Green else T.Accent, pass.Name, pass.Description)
				if s.TestMode then
					-- Test mode: passes are free and can be switched on/off
					rowButton(
						frame,
						if owned then "ON (test)" else "OFF (test)",
						if owned then T.Green else T.Grey,
						function()
							ClientState.Action("DebugTogglePass", key)
						end
					)
				elseif owned then
					rowButton(frame, "OWNED", T.Grey)
				else
					rowButton(frame, "R$ " .. pass.PriceHint, T.Green, function()
						if pass.Id == 0 then
							Notifications.Show(
								"This gamepass isn't set up yet. Create it and put its ID in Config.luau.",
								"Error"
							)
							return
						end
						MarketplaceService:PromptGamePassPurchase(player, pass.Id)
					end)
				end
				if s.TestTools and not s.TestMode then
					UI.button({
						AnchorPoint = Vector2.new(1, 0.5),
						Position = UDim2.new(1, -156, 0.5, 0),
						Size = UDim2.fromOffset(90, 28),
						Text = "Studio: toggle",
						BackgroundColor3 = T.Panel,
						Parent = frame,
					}, function()
						ClientState.Action("DebugTogglePass", key)
					end)
				end
			end

			if s.TestTools then
				local frame = row(
					list,
					100,
					T.Grey,
					"Test tools",
					if s.TestMode then "Test mode is ON (Config.TestMode)" else "Only visible in Roblox Studio"
				)
				for j, amount in { 1e6, 1e9 } do
					UI.button({
						AnchorPoint = Vector2.new(1, 0.5),
						Position = UDim2.new(1, -9 - (j - 1) * 110, 0.5, 0),
						Size = UDim2.fromOffset(100, 36),
						Text = "+" .. Format.Cash(amount),
						BackgroundColor3 = T.Blue,
						Parent = frame,
					}, function()
						ClientState.Action("DebugCash", amount)
					end)
				end
			end
		end
	end,
}

----------------------------------------------------------------------
-- Window
----------------------------------------------------------------------

function Panels.Close()
	currentName = nil
	refreshFn = nil
	window.Visible = false
	UI.clear(content)
end

function Panels.Open(name: string)
	local def = defs[name]
	if not def then
		return
	end
	UI.clear(content)
	currentName = name
	titleLabel.Text = def.Title
	window.Visible = true
	refreshFn = def.Build(content)
	if ClientState.Data and refreshFn then
		refreshFn(ClientState.Data)
	end
end

function Panels.IsOpen(): boolean
	return currentName ~= nil
end

function Panels.Toggle(name: string)
	if currentName == name then
		Panels.Close()
	else
		Panels.Open(name)
	end
end

function Panels.Start(parentGui: ScreenGui)
	window = UI.new("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.fromScale(0.62, 0.7),
		BackgroundColor3 = T.Background,
		BackgroundTransparency = 0.05,
		Visible = false,
		Parent = parentGui,
	}, {
		UI.corner(12),
		UI.border(Color3.new(0, 0, 0), 3),
		UI.new("UISizeConstraint", { MinSize = Vector2.new(420, 300), MaxSize = Vector2.new(760, 520) }),
	})
	titleLabel = UI.label({
		Position = UDim2.fromOffset(14, 8),
		Size = UDim2.new(1, -70, 0, 36),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = window,
	}, { UI.textStroke(2) })
	UI.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 8),
		Size = UDim2.fromOffset(36, 36),
		Text = "X",
		BackgroundColor3 = T.Red,
		Parent = window,
	}, Panels.Close)
	content = UI.new("Frame", {
		Position = UDim2.fromOffset(12, 52),
		Size = UDim2.new(1, -24, 1, -64),
		BackgroundTransparency = 1,
		Parent = window,
	})

	ClientState.OnChanged(function(s)
		if refreshFn then
			refreshFn(s)
		end
	end)
end

return Panels
