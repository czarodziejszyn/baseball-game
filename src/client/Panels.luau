--[[
	Panels: Shop, Pets, Worlds, Zones (odds), Store (Robux).
	Only one panel is open at a time. Each panel has a Build function that creates its layout once
	and returns a Refresh function that is called whenever the state changes.

	Look: cream window with a coloured header (same colour + icon as the panel's menu tile), white
	rows, rarity-coloured pet cards. It pops open and shrinks away when closed.
	Size: designed at 760 x 520 (desktop, placed just below the cash display) or a more compact
	620 x 400 on touch screens, which is then scaled up to fill the phone's height, so buttons stay
	big enough for fingers.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local Pets = require(Shared.Pets)
local PetModels = require(Shared.PetModels)
local Worlds = require(Shared.Worlds)
local Skins = require(Shared.Skins)
local Retention = require(Shared.Retention)

local UI = require(script.Parent.UI)
local ClientState = require(script.Parent.ClientState)
local Notifications = require(script.Parent.Notifications)

local Panels = {}

local player = Players.LocalPlayer
local C = UI.Colors

local TOUCH = UI.IsTouch()
-- right edge of the phone menu in design units (x the screen scale), set by the HUD
Panels.MenuRight = 0
local WINDOW_W, WINDOW_H = if TOUCH then 620 else 760, if TOUCH then 400 else 520
local HEADER_H = 60

local holder: Frame
local holderScale: UIScale
local header: Frame
local headerFill: Frame
local titleLabel: TextLabel
local content: Frame
local currentName: string? = nil
local refreshFn: ((any) -> ())? = nil
local style: { [string]: { Icon: string, Color: Color3 } } = {}
local closeToken = 0

local defs: { [string]: { Title: string, Build: (Frame) -> (any) -> () } } = {}

local GOOD = UI.hex(C.GreenDark)
local BAD = UI.hex(C.RedDark)

----------------------------------------------------------------------
-- Shared row helpers
----------------------------------------------------------------------

-- A list row: coloured circle (or a 3D preview), title, subtitle, and a button on the right.
-- `preview`: optional function that fills a ViewportFrame (used for bat/ball skins).
-- Puts an icon into a row's round badge (replacing any icon already there).
local function setBadgeIcon(badge: Frame, icon: string)
	for _, child in badge:GetChildren() do
		if child.Name == "Icon" then
			child:Destroy()
		end
	end
	if icon:sub(1, 13) == "rbxassetid://" then
		UI.new("ImageLabel", {
			Name = "Icon",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = icon,
			ScaleType = Enum.ScaleType.Crop,
			Parent = badge,
		}, { UI.round() })
	elseif icon:match("^[%w%+%-]+$") then -- a number or short text: white with an outline
		UI.label({
			Name = "Icon",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.7, 0.7),
			Text = icon,
			TextColor3 = C.White,
			Parent = badge,
		}, { UI.textStroke(2, C.Ink) })
	else -- emoji (no outline: outlined emoji render as blank shapes)
		UI.label({
			Name = "Icon",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.52),
			Size = UDim2.fromScale(0.66, 0.66),
			Text = icon,
			Parent = badge,
		})
	end
end

-- The Store's pass / product pictures from Roblox (looked up once; emoji until they arrive).
local productIcons: { [number]: string | boolean } = {}
local function storeIcon(frame: Frame, id: number, infoType: Enum.InfoType)
	local badge = frame:FindFirstChild("Badge") :: Frame?
	if not badge or id == 0 then
		return
	end
	local known = productIcons[id]
	if type(known) == "string" then
		setBadgeIcon(badge, known)
		return
	elseif known ~= nil then
		return -- looking it up, or it has no picture
	end
	productIcons[id] = false
	task.spawn(function()
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(id, infoType)
		end)
		local image = ok and type(info) == "table" and info.IconImageAssetId
		if type(image) == "number" and image > 0 then
			productIcons[id] = "rbxassetid://" .. image
			if badge.Parent then
				setBadgeIcon(badge, productIcons[id] :: string)
			end
		end
	end)
end

local function row(
	parent: Instance,
	order: number,
	color: Color3,
	title: string,
	subtitle: string,
	preview: ((ViewportFrame) -> ())?,
	height: number?,
	icon: string? -- in the round badge: an emoji, a short text (e.g. "3") or "rbxassetid://..." image
)
	local h = height or 66
	local frame = UI.card({
		Size = UDim2.new(1, -14, 0, h),
		LayoutOrder = order,
		Parent = parent,
	})
	local textX = 64
	if preview then
		local viewport = UI.new("ViewportFrame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 8, 0.5, 0),
			Size = UDim2.fromOffset(70, 52),
			BackgroundColor3 = C.CreamDark,
			Parent = frame,
		}, { UI.corner(10) })
		preview(viewport)
		textX = 88
	else
		local badge = UI.new("Frame", {
			Name = "Badge",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 10, 0.5, 0),
			Size = UDim2.fromOffset(44, 44),
			BackgroundColor3 = color,
			Parent = frame,
		}, { UI.round(), UI.border(C.Ink, 2.5), UI.shade(0.25) })
		if icon then
			setBadgeIcon(badge, icon)
		end
	end
	UI.label({
		Name = "Title",
		Position = UDim2.fromOffset(textX, 8),
		Size = UDim2.new(1, -textX - 160, 0, 26),
		Text = title,
		TextColor3 = C.Ink,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = frame,
	}, { UI.maxText(24) })
	UI.label({
		Name = "Subtitle",
		Position = UDim2.fromOffset(textX, 36),
		Size = UDim2.new(1, -textX - 160, 0, h - 46), -- taller rows give long texts a second line
		Text = subtitle,
		TextColor3 = C.InkSoft,
		TextXAlignment = Enum.TextXAlignment.Left,
		RichText = true,
		Parent = frame,
	}, { UI.maxText(18) })
	return frame
end

local function rowButton(frame: Frame, text: string, color: Color3, onClick: (() -> ())?)
	return UI.button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(140, 46),
		Text = text,
		BackgroundColor3 = color,
		Parent = frame,
	}, onClick, { MaxText = 24 })
end

-- A small purple Studio-only shortcut left of the row's main button; the row's text makes room for it.
local function studioButton(frame: Frame, text: string, onClick: () -> ())
	for _, name in { "Title", "Subtitle" } do
		local l = frame:FindFirstChild(name) :: TextLabel?
		if l then
			l.Size -= UDim2.fromOffset(104, 0)
		end
	end
	return UI.button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -158, 0.5, 0),
		Size = UDim2.fromOffset(96, 32),
		Text = text,
		BackgroundColor3 = C.Purple,
		Parent = frame,
	}, onClick, { MaxText = 14, Radius = 8, Stroke = 2 })
end

local function sectionHeader(parent: Instance, order: number, text: string)
	UI.label({
		Name = "Section",
		Size = UDim2.new(1, -14, 0, 28),
		Text = text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.Ink,
		LayoutOrder = order,
		RichText = true,
		Parent = parent,
	}, { UI.maxText(24) })
end

local function listIn(root: Instance, top: number?): ScrollingFrame
	local list = UI.scroller({
		Position = UDim2.fromOffset(0, top or 0),
		Size = UDim2.new(1, 0, 1, -(top or 0)),
		Parent = root,
	})
	local layout = UI.list(Enum.FillDirection.Vertical, 8)
	layout.Parent = list
	-- room for the row outlines at the edges
	UI.new("UIPadding", {
		PaddingTop = UDim.new(0, 4),
		PaddingLeft = UDim.new(0, 4),
		PaddingBottom = UDim.new(0, 6),
		Parent = list,
	})
	return list
end

----------------------------------------------------------------------
-- Shop (bats & balls)
----------------------------------------------------------------------

defs.Shop = {
	Title = "Shop",
	Build = function(root)
		local tab = "Bats"
		local list = listIn(root, 52)

		local refresh
		local tabs = UI.new("Frame", {
			Size = UDim2.new(1, 0, 0, 44),
			BackgroundTransparency = 1,
			Parent = root,
		}, {
			UI.list(Enum.FillDirection.Horizontal, 10),
		})
		local tabButtons = {}
		for i, name in { "Bats", "Balls" } do
			tabButtons[name] = UI.button({
				Size = UDim2.fromOffset(130, 42),
				Text = (if name == "Bats" then "🏏 " else "⚾ ") .. name,
				LayoutOrder = i,
				Parent = tabs,
			}, function()
				tab = name
				refresh(ClientState.Data)
			end, { MaxText = 24 })
			tabButtons[name]:SetAttribute("Tab", name)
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
				rowButton(frame, "EQUIPPED", C.Grey)
			elseif owned then
				rowButton(frame, "EQUIP", C.Blue, function()
					ClientState.Action(if isBat then "EquipBat" else "EquipBall", item.Id)
				end)
			else
				local affordable = ClientState.GetCash() >= item.Price
				local text = if item.Price == 0 then "FREE" else Format.Cash(item.Price)
				rowButton(frame, text, if affordable then C.Green else C.Red, function()
					ClientState.Action(if isBat then "BuyBat" else "BuyBall", item.Id)
				end)
			end
		end

		refresh = function(s)
			for name, button in tabButtons do
				button.BackgroundColor3 = if name == tab then C.Green else C.Grey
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

local function petCard(grid: Instance, order: number, pet, def, equipped: boolean, s)
	local rarityColor = Pets.RarityColor[def.Rarity]
	local rarityIndex = Pets.RarityOrder[def.Rarity]
	local card = UI.new("Frame", {
		Name = "Pet",
		BackgroundColor3 = rarityColor,
		LayoutOrder = order,
		Parent = grid,
	}, { UI.corner(14), UI.border(C.Ink, 3), UI.shade(0.35) })
	-- soft light behind the pet
	UI.new("Frame", {
		Name = "Glow",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 6),
		Size = UDim2.fromOffset(66, 66),
		BackgroundColor3 = C.White,
		BackgroundTransparency = if rarityIndex >= 5 then 0.35 else 0.6,
		Parent = card,
	}, { UI.round() })
	local preview = UI.new("ViewportFrame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 4),
		Size = UDim2.fromOffset(84, 66),
		BackgroundTransparency = 1,
		Parent = card,
	})
	PetModels.FillViewport(preview, def)
	if equipped then
		UI.label({
			Name = "Equipped",
			Position = UDim2.fromOffset(6, 6),
			Size = UDim2.fromOffset(26, 26),
			Text = "✓",
			BackgroundTransparency = 0,
			BackgroundColor3 = C.Green,
			ZIndex = 2,
			Parent = card,
		}, { UI.round(), UI.border(C.Ink, 2.5), UI.textStroke(1.5), UI.padding(3) })
	end
	UI.label({
		Name = "PetName",
		Position = UDim2.fromOffset(5, 72),
		Size = UDim2.new(1, -10, 0, 20),
		Text = def.Name,
		Parent = card,
	}, { UI.textStroke(2), UI.maxText(18) })
	UI.chip({
		Name = "Rarity",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 94),
		Size = UDim2.fromOffset(86, 18),
		Text = string.upper(def.Rarity),
		BackgroundColor3 = C.Ink,
		TextColor3 = UI.lighten(rarityColor, 0.25),
		Parent = card,
	})
	UI.label({
		Name = "Income",
		Position = UDim2.fromOffset(5, 114),
		Size = UDim2.new(1, -10, 0, 17),
		Text = Format.Cash(def.Income * s.CashMultiplier) .. "/s",
		TextColor3 = C.Money,
		Parent = card,
	}, { UI.textStroke(2), UI.maxText(16) })
	local small = { MaxText = 15, Radius = 8, Stroke = 2 }
	UI.button({
		Name = "Equip",
		Position = UDim2.new(0, 5, 1, -33),
		Size = UDim2.new(0.58, -7, 0, 28),
		Text = if equipped then "Unequip" else "Equip",
		BackgroundColor3 = if equipped then C.Grey else C.Blue,
		Parent = card,
	}, function()
		ClientState.Action(if equipped then "UnequipPet" else "EquipPet", pet.Uid)
	end, small)
	UI.button({
		Name = "Sell",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -5, 1, -33),
		Size = UDim2.new(0.42, -5, 0, 28),
		Text = "Sell",
		BackgroundColor3 = C.Red,
		Parent = card,
	}, function()
		ClientState.Action("SellPet", pet.Uid)
	end, small)
	return card
end

-- "My Pets" tab: inventory, equip / sell, auto-sell.
local function buildMyPets(root: Frame)
	local info = UI.label({
		Size = UDim2.new(1, -350, 0, 34),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.Ink,
		RichText = true,
		Parent = root,
	}, { UI.maxText(22) })

	UI.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -186, 0, 0),
		Size = UDim2.fromOffset(150, 40),
		Text = "Equip Best",
		BackgroundColor3 = C.Blue,
		Parent = root,
	}, function()
		ClientState.Action("EquipBest")
	end, { MaxText = 22 })

	local confirming = false
	local sellAll
	sellAll = UI.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -4, 0, 0),
		Size = UDim2.fromOffset(172, 40),
		Text = "Sell Unequipped",
		BackgroundColor3 = C.Red,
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
	end, { MaxText = 22 })

	-- Auto-sell toggles
	local autoRow = UI.new("Frame", {
		Position = UDim2.fromOffset(0, 48),
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundTransparency = 1,
		Parent = root,
	}, { UI.list(Enum.FillDirection.Horizontal, 6) })
	autoRow:FindFirstChildOfClass("UIListLayout").VerticalAlignment = Enum.VerticalAlignment.Center
	UI.label({
		Size = UDim2.new(0.13, -6, 0, 26),
		Text = "Auto-sell:",
		TextColor3 = C.Ink,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 0,
		Parent = autoRow,
	}, { UI.maxText(20) })
	local toggles = {}
	for i, rarity in Pets.Rarities do
		if rarity.Name ~= "Secret" then
			toggles[rarity.Name] = UI.button({
				Size = UDim2.new(0.145, -6, 0, 30),
				Text = rarity.Name,
				LayoutOrder = i,
				Parent = autoRow,
			}, function()
				local s = ClientState.Data
				ClientState.Action("SetAutoSell", rarity.Name, not s.AutoSell[rarity.Name])
			end, { MaxText = 16, Radius = 8, Stroke = 2 })
		end
	end

	local grid = UI.scroller({ Position = UDim2.fromOffset(0, 90), Size = UDim2.new(1, 0, 1, -90), Parent = root })
	UI.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(112, 168),
		CellPadding = UDim2.fromOffset(8, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = grid,
	})
	UI.new("UIPadding", {
		PaddingTop = UDim.new(0, 4),
		PaddingLeft = UDim.new(0, 4),
		PaddingBottom = UDim.new(0, 6),
		Parent = grid,
	})

	local lastGrid = ""
	return function(s)
		local equippedSet = {}
		for _, uid in s.Equipped do
			equippedSet[uid] = true
		end
		info.Text = ('🐾 <b>%d</b>/%d   ✓ <b>%d</b>/%d   <font color="%s">+%s/s</font>'):format(
			#s.Pets,
			s.InventoryCap,
			#s.Equipped,
			s.Slots,
			GOOD,
			Format.Cash(s.Income)
		)
		for name, button in toggles do
			local on = s.AutoSell[name] == true
			button.BackgroundColor3 = if on then Pets.RarityColor[name] else C.Grey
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
				petCard(grid, i, pet, def, equippedSet[pet.Uid] == true, s)
			end
		end
	end
end

-- "Index" tab: every pet of every world; undiscovered ones are dark silhouettes.
local function buildIndex(root: Frame)
	local list = listIn(root)
	local built = ""
	return function(s)
		local parts = {}
		for id in s.PetIndex do
			table.insert(parts, id)
		end
		table.sort(parts)
		local signature = table.concat(parts, ",") .. "|" .. table.concat(s.IndexComplete or {}, ",")
		if signature == built then
			return
		end
		built = signature
		UI.clear(list)
		local order = 0
		for _, world in Worlds.List do
			local defsInWorld = {}
			for _, def in Pets.ById do
				if def.World == world.Id then
					table.insert(defsInWorld, def)
				end
			end
			table.sort(defsInWorld, function(x, y)
				if Pets.RarityOrder[x.Rarity] ~= Pets.RarityOrder[y.Rarity] then
					return Pets.RarityOrder[x.Rarity] < Pets.RarityOrder[y.Rarity]
				end
				return x.Name < y.Name
			end)
			local found = 0
			for _, def in defsInWorld do
				if s.PetIndex[def.Id] then
					found += 1
				end
			end
			local complete = table.find(s.IndexComplete or {}, world.Id) ~= nil
			order += 1
			sectionHeader(
				list,
				order,
				("%s  •  %d/%d found  •  %s"):format(
					world.Name,
					found,
					#defsInWorld,
					if complete
						then ('<font color="%s">✓ +%d%% cash forever</font>'):format(
							GOOD,
							math.floor(Retention.IndexBonusPerWorld * 100 + 0.5)
						)
						else ("complete it for +%d%% cash"):format(
							math.floor(Retention.IndexBonusPerWorld * 100 + 0.5)
						)
				)
			)
			order += 1
			local cards = UI.new("Frame", {
				Size = UDim2.new(1, -14, 0, 136 * math.ceil(#defsInWorld / 6)),
				BackgroundTransparency = 1,
				LayoutOrder = order,
				Parent = list,
			}, {
				UI.new("UIGridLayout", {
					CellSize = UDim2.fromOffset(104, 128),
					CellPadding = UDim2.fromOffset(8, 8),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			})
			for i, def in defsInWorld do
				local known = s.PetIndex[def.Id] == true
				local card = UI.new("Frame", {
					Name = "IndexCard",
					BackgroundColor3 = if known then Pets.RarityColor[def.Rarity] else Color3.fromRGB(70, 66, 90),
					LayoutOrder = i,
					Parent = cards,
				}, { UI.corner(12), UI.border(C.Ink, 3), UI.shade(0.3) })
				local view = UI.new("ViewportFrame", {
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.new(0.5, 0, 0, 4),
					Size = UDim2.fromOffset(80, 70),
					BackgroundTransparency = 1,
					Parent = card,
				})
				PetModels.FillViewport(view, def)
				if not known then
					-- silhouette: no light at all
					view.Ambient = Color3.new(0, 0, 0)
					view.LightColor = Color3.new(0, 0, 0)
				end
				UI.label({
					Position = UDim2.fromOffset(4, 76),
					Size = UDim2.new(1, -8, 0, 20),
					Text = if known then def.Name else "???",
					Parent = card,
				}, { UI.textStroke(2), UI.maxText(17) })
				UI.chip({
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.new(0.5, 0, 0, 100),
					Size = UDim2.fromOffset(84, 18),
					Text = string.upper(def.Rarity),
					BackgroundColor3 = C.Ink,
					TextColor3 = UI.lighten(Pets.RarityColor[def.Rarity], 0.25),
					Parent = card,
				})
			end
		end
	end
end

defs.Pets = {
	Title = "Pets",
	Build = function(root)
		local tab = "My Pets"
		local pages = {}
		local refreshers = {}
		local tabButtons = {}
		local tabs = UI.new("Frame", {
			Size = UDim2.new(1, 0, 0, 40),
			BackgroundTransparency = 1,
			Parent = root,
		}, { UI.list(Enum.FillDirection.Horizontal, 10) })
		local function show()
			for name, page in pages do
				page.Visible = name == tab
				tabButtons[name].BackgroundColor3 = if name == tab then C.Blue else C.Grey
			end
		end
		for i, name in { "My Pets", "Index" } do
			pages[name] = UI.new("Frame", {
				Name = name,
				Position = UDim2.fromOffset(0, 48),
				Size = UDim2.new(1, 0, 1, -48),
				BackgroundTransparency = 1,
				Parent = root,
			})
			tabButtons[name] = UI.button({
				Size = UDim2.fromOffset(140, 38),
				Text = (if name == "Index" then "📖 " else "🐾 ") .. name,
				LayoutOrder = i,
				Parent = tabs,
			}, function()
				tab = name
				show()
				if ClientState.Data then
					refreshers[name](ClientState.Data)
				end
			end, { MaxText = 22 })
			tabButtons[name]:SetAttribute("Tab", name)
		end
		refreshers["My Pets"] = buildMyPets(pages["My Pets"])
		refreshers.Index = buildIndex(pages.Index)
		show()
		return function(s)
			refreshers[tab](s)
		end
	end,
}

----------------------------------------------------------------------
-- Worlds
----------------------------------------------------------------------

-- Rebirth: reset for a permanent cash bonus (rules in Shared/Retention). Two clicks to confirm.
local rebirthConfirmUntil = 0
local function rebirthCard(list: Instance, order: number, s)
	local rules = Retention.Rebirth
	local nextBonus = 1 + ((s.Rebirths or 0) + 1) * rules.CashBonus
	local frame = row(
		list,
		order,
		C.Orange,
		("Rebirth%s"):format(if (s.Rebirths or 0) > 0 then ("  (you have %d)"):format(s.Rebirths) else ""),
		("Reset cash, bats, balls and worlds - keep every pet. Pets earn <b>x%.1f</b> forever."):format(nextBonus),
		nil,
		80,
		"🔄"
	)
	local hasWorld = table.find(s.UnlockedWorlds, rules.RequiredWorld) ~= nil
	local cost = s.RebirthCost or Retention.RebirthCost(s.Rebirths or 0)
	if not hasWorld then
		rowButton(frame, ("🔒 World %d"):format(rules.RequiredWorld), C.Grey)
	elseif ClientState.GetCash() < cost then
		rowButton(frame, Format.Cash(cost), C.Grey)
	else
		local button
		button = rowButton(frame, "REBIRTH " .. Format.Cash(cost), C.Orange, function()
			if os.clock() > rebirthConfirmUntil then
				rebirthConfirmUntil = os.clock() + 3
				button.Text = "Sure? Click again"
				return
			end
			rebirthConfirmUntil = 0
			ClientState.Action("Rebirth")
		end)
	end
end

defs.Worlds = {
	Title = "Worlds",
	Build = function(root)
		local list = listIn(root)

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
						if hitOk then GOOD else BAD,
						if hitOk then "✓" else "✗",
						Format.Distance(previous.EndDistance),
						previous.Name,
						Format.Distance(prevBest),
						if cashOk then GOOD else BAD,
						if cashOk then "✓" else "✗",
						Format.Cash(world.UnlockCash)
					)
				else
					subtitle = "Unlock the previous world first"
				end

				local frame = row(
					list,
					i,
					world.Theme.Grass,
					("World %d: %s"):format(world.Id, world.Name),
					subtitle,
					nil,
					nil,
					world.Theme.Icon
				)
				if s.CurrentWorld == world.Id then
					rowButton(frame, "YOU'RE HERE", C.Grey)
				elseif unlocked then
					rowButton(frame, "TRAVEL", C.Blue, function()
						ClientState.Action("Travel", world.Id)
					end)
				elseif previousUnlocked then
					rowButton(frame, "UNLOCK", C.Green, function()
						ClientState.Action("UnlockWorld", world.Id)
					end)
				else
					rowButton(frame, "🔒 LOCKED", C.Grey)
				end
			end
			row(list, #Worlds.List + 1, C.Grey, "More worlds", "Coming soon...", nil, nil, "🚧")
			rebirthCard(list, #Worlds.List + 2, s)
		end
	end,
}

----------------------------------------------------------------------
-- Zones (real odds, with the player's luck applied)
----------------------------------------------------------------------

defs.Zones = {
	Title = "Zones & Pet Odds",
	Build = function(root)
		local list = listIn(root)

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
				("%s  •  🍀 Luck x%.2f  •  🐾 Found %d/%d"):format(world.Name, s.Luck, found, total)
			)
			for i, zone in world.Zones do
				local parts = {}
				for _, entry in Pets.GetOdds(zone.Odds, s.Luck) do
					table.insert(
						parts,
						('<font color="%s">%s %s</font>'):format(
							UI.hex(UI.darken(Pets.RarityColor[entry.Rarity], 0.25)),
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
				local frame = row(
					list,
					i,
					color,
					("Zone %d  (%s)"):format(i, range),
					table.concat(parts, "  "),
					nil,
					nil,
					tostring(i)
				)
				-- odds need the full width (no button in this panel)
				for _, name in { "Title", "Subtitle" } do
					local label = frame:FindFirstChild(name)
					if label then
						label.Size = UDim2.new(1, -76, 0, label.Size.Y.Offset)
					end
				end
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
		local list = listIn(root)

		return function(s)
			UI.clear(list)
			local keys = {}
			for key in Config.GamePasses do
				table.insert(keys, key)
			end
			table.sort(keys, function(a, b)
				return Config.GamePasses[a].Order < Config.GamePasses[b].Order
			end)

			sectionHeader(list, 0, "⭐ Gamepasses - yours forever")
			for i, key in keys do
				local pass = Config.GamePasses[key]
				local owned = s.Passes[key] == true
				local frame =
					row(list, i, if owned then C.Green else C.Gold, pass.Name, pass.Description, nil, 80, pass.Icon)
				storeIcon(frame, pass.Id, Enum.InfoType.GamePass)
				if s.TestMode then
					-- Test mode: passes are free and can be switched on/off
					rowButton(
						frame,
						if owned then "ON (test)" else "OFF (test)",
						if owned then C.Green else C.Grey,
						function()
							ClientState.Action("DebugTogglePass", key)
						end
					)
				elseif owned then
					rowButton(frame, "OWNED", C.Grey)
				else
					rowButton(frame, "R$ " .. pass.PriceHint, C.Green, function()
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
					studioButton(frame, "Studio: toggle", function()
						ClientState.Action("DebugTogglePass", key)
					end)
				end
			end

			-- Developer products: buy as often as you like
			sectionHeader(list, 50, "💰 Cash & Boosts")
			local productKeys = {}
			for key in Config.DevProducts do
				table.insert(productKeys, key)
			end
			table.sort(productKeys, function(a, b)
				return Config.DevProducts[a].Order < Config.DevProducts[b].Order
			end)
			for i, key in productKeys do
				local product = Config.DevProducts[key]
				local frame = row(
					list,
					50 + i,
					if product.LuckMinutes then C.Teal else C.Green,
					product.Name,
					product.Description,
					nil,
					nil,
					product.Icon
				)
				storeIcon(frame, product.Id, Enum.InfoType.Product)
				if s.TestMode then
					rowButton(frame, "FREE (test)", C.Blue, function()
						ClientState.Action("DebugProduct", key)
					end)
				else
					-- Studio: the R$ button opens Roblox's test purchase (no Robux charged) and runs the
					-- real receipt code; "Studio: free" skips the prompt.
					if s.TestTools then
						studioButton(frame, "Studio: free", function()
							ClientState.Action("DebugProduct", key)
						end)
					end
					rowButton(frame, "R$ " .. product.PriceHint, C.Green, function()
						if product.Id == 0 then
							Notifications.Show(
								"This product isn't set up yet. Create it and put its ID in Config.DevProducts.",
								"Error"
							)
							return
						end
						MarketplaceService:PromptProductPurchase(player, product.Id)
					end)
				end
			end

			if s.TestTools then
				local frame = row(
					list,
					100,
					C.Grey,
					"Test tools",
					if s.TestMode then "Test mode is ON (Config.TestMode)" else "Only visible in Roblox Studio",
					nil,
					nil,
					"🛠️"
				)
				for j, amount in { 1e6, 1e9 } do
					UI.button({
						AnchorPoint = Vector2.new(1, 0.5),
						Position = UDim2.new(1, -10 - (j - 1) * 112, 0.5, 0),
						Size = UDim2.fromOffset(102, 40),
						Text = "+" .. Format.Cash(amount),
						BackgroundColor3 = C.Blue,
						Parent = frame,
					}, function()
						ClientState.Action("DebugCash", amount)
					end, { MaxText = 20 })
				end
				studioButton(frame, "Tutorial again", function()
					Panels.Close()
					ClientState.Action("DebugTutorial")
				end).Position =
					UDim2.new(1, -234, 0.5, 0)
			end
		end
	end,
}

----------------------------------------------------------------------
-- Quests
----------------------------------------------------------------------

local function timeLeft(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return ("%dh %02dm"):format(seconds // 3600, (seconds % 3600) // 60)
end

defs.Quests = {
	Title = "Daily Quests",
	Build = function(root)
		local list = listIn(root)
		return function(s)
			UI.clear(list)
			sectionHeader(
				list,
				0,
				("Three new quests every day  •  new ones in %s"):format(
					timeLeft(s.Daily and s.Daily.SecondsToReset or 0)
				)
			)
			for i, quest in s.Quests or {} do
				local kind = Retention.QuestKindById[quest.Kind]
				local target = if quest.Kind == "Distance"
					then Format.Distance(quest.Target)
					else tostring(quest.Target)
				local text = if kind then (string.format(kind.Text, target)) else quest.Kind
				local done = quest.Progress >= quest.Target
				local frame = row(
					list,
					i,
					if done then C.Green else C.Orange,
					text,
					"",
					nil,
					84,
					if done then "✅" else (kind and kind.Icon or "📜")
				)
				-- progress bar in place of the subtitle
				local subtitle = frame:FindFirstChild("Subtitle")
				if subtitle then
					subtitle:Destroy()
				end
				local bar = UI.new("Frame", {
					Name = "Progress",
					Position = UDim2.fromOffset(64, 42),
					Size = UDim2.new(1, -228, 0, 22),
					BackgroundColor3 = C.CreamDark,
					Parent = frame,
				}, { UI.round(), UI.border(C.Ink, 2) })
				UI.new("Frame", {
					Size = UDim2.fromScale(math.clamp(quest.Progress / math.max(quest.Target, 1), 0, 1), 1),
					BackgroundColor3 = if done then C.Green else C.Orange,
					Parent = bar,
				}, { UI.round(), UI.shade(0.25) })
				UI.label({
					Text = ("%s / %s   •   💰 %s"):format(
						if quest.Kind == "Distance" then Format.Distance(quest.Progress) else tostring(quest.Progress),
						target,
						Format.Cash(quest.Reward)
					),
					TextColor3 = C.Ink,
					ZIndex = 2,
					Parent = bar,
				}, { UI.maxText(15), UI.padding(2) })
				if quest.Claimed then
					rowButton(frame, "CLAIMED ✓", C.Grey)
				elseif done then
					rowButton(frame, "CLAIM", C.Green, function()
						ClientState.Action("ClaimQuest", i)
					end)
				else
					rowButton(frame, "IN PROGRESS", C.Grey)
				end
			end
		end
	end,
}

----------------------------------------------------------------------
-- Daily rewards
----------------------------------------------------------------------

defs.Daily = {
	Title = "Daily Rewards",
	Build = function(root)
		local headline = UI.label({
			Size = UDim2.new(1, 0, 0, 30),
			TextColor3 = C.Ink,
			RichText = true,
			Parent = root,
		}, { UI.maxText(22) })
		local days = UI.new("Frame", {
			Position = UDim2.fromOffset(0, 40),
			Size = UDim2.new(1, 0, 0, 190),
			BackgroundTransparency = 1,
			Parent = root,
		}, { UI.list(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center) })
		local claim = UI.button({
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 246),
			Size = UDim2.fromOffset(260, 64),
			Text = "CLAIM",
			BackgroundColor3 = C.Green,
			Parent = root,
		}, function()
			ClientState.Action("ClaimDaily")
		end, { MaxText = 34, Radius = 16, Stroke = 4 })
		return function(s)
			local info = s.Daily
			if not info then
				return
			end
			UI.clear(days)
			for d = 1, 7 do
				local past = d < info.Day or (d == info.Day and not info.CanClaim)
				local today = d == info.Day and info.CanClaim
				local big = d == Retention.Daily.LuckBoostDay
				local card = UI.new("Frame", {
					Name = "Day" .. d,
					Size = UDim2.fromOffset(if big then 118 else 86, 180),
					BackgroundColor3 = if today
						then C.Gold
						elseif past then C.Green
						elseif big then C.Purple
						else C.White,
					LayoutOrder = d,
					Parent = days,
				}, { UI.corner(14), UI.border(C.Ink, if today then 4 else 3), UI.shade(0.2) })
				UI.label({
					Position = UDim2.fromOffset(4, 8),
					Size = UDim2.new(1, -8, 0, 26),
					Text = "Day " .. d,
					TextColor3 = if today or past or big then C.White else C.Ink,
					Parent = card,
				}, { UI.maxText(22), if today or past or big then UI.textStroke(2) else nil } :: any)
				UI.label({
					Position = UDim2.fromOffset(4, 44),
					Size = UDim2.new(1, -8, 0, 50),
					Text = if past then "✓" elseif big then "💰🍀" else "💰",
					Parent = card,
				})
				UI.label({
					Position = UDim2.fromOffset(4, 104),
					Size = UDim2.new(1, -8, 0, 26),
					Text = Format.Cash(info.Rewards[d] or 0),
					TextColor3 = if today or past or big then C.White else C.GreenDark,
					Parent = card,
				}, { UI.maxText(20), if today or past or big then UI.textStroke(2) else nil } :: any)
				if big then
					UI.label({
						Position = UDim2.fromOffset(4, 134),
						Size = UDim2.new(1, -8, 0, 36),
						Text = ("+ x%d luck\n%d min"):format(Retention.LuckBoost, Retention.Daily.LuckBoostMinutes),
						Parent = card,
					}, { UI.maxText(16), UI.textStroke(1.5) })
				end
			end
			headline.Text = if info.CanClaim
				then ("Day <b>%d</b> of your streak - claim it! (miss a day and it starts over)"):format(info.Day)
				else ("Come back in <b>%s</b> for day %d"):format(timeLeft(info.SecondsToReset), info.Day % 7 + 1)
			claim.Text = if info.CanClaim
				then "CLAIM " .. Format.Cash(info.Rewards[info.Day] or 0)
				else "COME BACK TOMORROW"
			claim.BackgroundColor3 = if info.CanClaim then C.Green else C.Grey
		end
	end,
}

----------------------------------------------------------------------
-- Window
----------------------------------------------------------------------

local OPEN = TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local CLOSE = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

local TOP_BAR = 58 -- Roblox top bar (the ScreenGui starts below it)

-- Places the window and returns its scale.
-- Desktop: just below the cash display at the screen scale (centred, covering the cash, if there's
-- no room). Touch: centred and as big as fits (up to 1.35x the screen scale), for finger-sized buttons.
local function fitScale(): number
	local camera = workspace.CurrentCamera
	local view = if camera then camera.ViewportSize else Vector2.new(1600, 800)
	local guiH = view.Y - TOP_BAR
	local s = UI.GetScale()
	if TOUCH then
		local scale = math.min(s * 1.35, (guiH - 12) / WINDOW_H, (view.X - 40) / WINDOW_W)
		-- keep clear of the menu on the left: shift right if the centred window would touch it
		local parentW = if holder.Parent and holder.Parent:IsA("GuiBase2d")
			then holder.Parent.AbsoluteSize.X
			else view.X
		if parentW < view.X * 0.5 then
			parentW = view.X - 88 -- not laid out yet: assume the phone's safe-area insets (notch)
		end
		local left = parentW / 2 - WINDOW_W * scale / 2
		local shift = math.max(0, Panels.MenuRight * s + 8 - left)
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.Position = UDim2.new(0.5, shift, 0.5, 0)
		return scale
	end
	local top = math.max(8, 5 + 96 * s - TOP_BAR) -- below the cash pill and chips (they sit in the top bar row)
	local below = math.min(s, (guiH - top - 8) / WINDOW_H, (view.X - 220) / WINDOW_W)
	if below >= s * 0.9 then
		holder.AnchorPoint = Vector2.new(0.5, 0)
		holder.Position = UDim2.new(0.5, 0, 0, top)
		return below
	end
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	return math.min(s, (guiH - 16) / WINDOW_H, (view.X - 20) / WINDOW_W)
end

local openListeners: { (string) -> () } = {}

function Panels.Close()
	if not currentName then
		return
	end
	currentName = nil
	refreshFn = nil
	closeToken += 1
	local token = closeToken
	local tween = TweenService:Create(holderScale, CLOSE, { Scale = fitScale() * 0.7 })
	tween.Completed:Once(function()
		if closeToken == token then
			holder.Visible = false
			UI.clear(content)
		end
	end)
	tween:Play()
end

function Panels.Open(name: string)
	local def = defs[name]
	if not def then
		return
	end
	closeToken += 1
	UI.clear(content)
	currentName = name
	local st = style[name] or { Icon = "", Color = C.Blue }
	titleLabel.Text = (if st.Icon ~= "" then st.Icon .. "  " else "") .. def.Title
	header.BackgroundColor3 = st.Color
	headerFill.BackgroundColor3 = st.Color
	local wasVisible = holder.Visible
	holder.Visible = true
	if not wasVisible then
		holderScale.Scale = fitScale() * 0.7
	end
	TweenService:Create(holderScale, OPEN, { Scale = fitScale() }):Play()
	refreshFn = def.Build(content)
	if ClientState.Data and refreshFn then
		refreshFn(ClientState.Data)
	end
	for _, fn in openListeners do
		task.spawn(fn, name)
	end
end

-- Called with the panel's name whenever one opens (the first-time guide waits for the Shop / Daily).
function Panels.OnOpen(fn: (string) -> ())
	table.insert(openListeners, fn)
end

function Panels.CurrentName(): string?
	return currentName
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

-- menu: the HUD's tile list ({ Name, Icon, Color }), so headers match their tiles.
function Panels.Start(parentGui: ScreenGui, menu: { any }?)
	for _, entry in menu or {} do
		style[entry.Name] = { Icon = entry.Icon, Color = entry.Color }
	end

	holder = UI.new("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WINDOW_W, WINDOW_H),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 5,
		Parent = parentGui,
	})
	holderScale = UI.new("UIScale", { Parent = holder })
	UI.OnScale(function()
		if holder.Visible then
			holderScale.Scale = fitScale()
		end
	end)

	-- drop shadow
	UI.new("Frame", {
		Name = "Shadow",
		Position = UDim2.fromOffset(0, 9),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.6,
		Parent = holder,
	}, { UI.corner(22) })

	local body = UI.new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.Cream,
		Parent = holder,
	}, { UI.corner(22), UI.border(C.Ink, 4) })

	header = UI.new("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, HEADER_H),
		BackgroundColor3 = C.Blue,
		Parent = body,
	}, {
		UI.corner(22),
		UI.new("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.86, 0.86, 0.86)),
		}),
	})
	-- squares off the header's bottom corners (shading continues from the header)
	headerFill = UI.new("Frame", {
		Name = "HeaderFill",
		Position = UDim2.fromOffset(0, HEADER_H / 2),
		Size = UDim2.new(1, 0, 0, HEADER_H / 2),
		BackgroundColor3 = C.Blue,
		BorderSizePixel = 0,
		Parent = body,
	}, {
		UI.new("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Color3.new(0.93, 0.93, 0.93), Color3.new(0.86, 0.86, 0.86)),
		}),
	})
	UI.new("Frame", {
		Name = "HeaderLine",
		Position = UDim2.fromOffset(0, HEADER_H),
		Size = UDim2.new(1, 0, 0, 4),
		BackgroundColor3 = C.Ink,
		BorderSizePixel = 0,
		Parent = body,
	})
	titleLabel = UI.label({
		Name = "Title",
		Position = UDim2.fromOffset(22, 9),
		Size = UDim2.new(1, -110, 0, HEADER_H - 16),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 2,
		Parent = body,
	}, { UI.textStroke(3), UI.maxText(36) })

	UI.button({
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 14, 0, -14),
		Size = UDim2.fromOffset(54, 54),
		Text = "X",
		BackgroundColor3 = C.Red,
		ZIndex = 3,
		Parent = holder,
	}, Panels.Close, { MaxText = 32, Radius = 27, Stroke = 4 })

	content = UI.new("Frame", {
		Name = "Content",
		Position = UDim2.fromOffset(18, HEADER_H + 16),
		Size = UDim2.new(1, -36, 1, -(HEADER_H + 30)),
		BackgroundTransparency = 1,
		Parent = body,
	})

	ClientState.OnChanged(function(s)
		if refreshFn then
			refreshFn(s)
		end
	end)
end

return Panels
