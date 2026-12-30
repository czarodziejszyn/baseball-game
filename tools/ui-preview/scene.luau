--[[
	lune run scene.luau <scene> <width> <height> [touch]
	Starts the real client UI against a made-up player state, sets up the scene and prints the whole
	PlayerGui as JSON (for render.py).
	Scenes: hud, shop, shop_balls, pets, index, quests, daily, worlds, zones, store, store_products, swing, swing_aim, toasts, reveal_drop, reveal_shake, reveal_open, reveal,
	tut_swing, tut_power, tut_aimUp, tut_pets, tut_shop, tut_daily, tut_done (first-time guide; two passes for real positions)
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")

local rt = require("./runtime")

local scene = process.args[1] or "hud"
local width = tonumber(process.args[2]) or 1586
local height = tonumber(process.args[3]) or 768
local touch = process.args[4] == "touch"
rt.setViewport(width, height, touch)

local Inst = rt.Instance

-- 3D previews can't be drawn here: viewports just get a label for the renderer.
local function fillViewport(viewport, def)
	viewport:SetAttribute("Preview", def and (def.Name or def.Id) or "?")
end
local function fakeModel()
	local m = Inst.new("Model")
	local p = Inst.new("Part")
	p.Parent = m
	m.PrimaryPart = p
	return m
end
rt.stub("PetModels", setmetatable({ FillViewport = fillViewport, Build = fakeModel }, {
	__index = function()
		return function() end
	end,
}))
rt.stub("Skins", setmetatable({
	FillViewport = function(viewport, item)
		fillViewport(viewport, item)
	end,
	BuildBall = fakeModel,
	BuildBat = fakeModel,
	BALL_SIZE = 1,
}, {
	__index = function()
		return function() end
	end,
}))

local Pets = rt.require(rt.shared.Pets)
local Worlds = rt.require(rt.shared.Worlds)
local Config = rt.require(rt.shared.Config)

----------------------------------------------------------------------
-- A believable mid-game player: World 2, a mix of pets of every rarity
----------------------------------------------------------------------

local petIds = {}
for id, def in Pets.ById do
	if def.World <= 2 then
		table.insert(petIds, id)
	end
end
table.sort(petIds, function(a, b)
	local da, db = Pets.ById[a], Pets.ById[b]
	if Pets.RarityOrder[da.Rarity] ~= Pets.RarityOrder[db.Rarity] then
		return Pets.RarityOrder[da.Rarity] > Pets.RarityOrder[db.Rarity]
	end
	return a < b
end)
local pets, equipped, index = {}, {}, {}
for i = 1, 14 do
	local id = petIds[(i - 1) % #petIds + 1]
	table.insert(pets, { Uid = "p" .. i, Id = id })
	index[id] = true
	if i <= 3 then
		table.insert(equipped, "p" .. i)
	end
end

local ownedBats, ownedBalls = {}, {}
for _, w in Worlds.List do
	if w.Id <= 2 then
		for i, b in w.Bats do
			if w.Id == 1 or i <= 2 then
				ownedBats[b.Id] = true
			end
		end
		for i, b in w.Balls do
			if w.Id == 1 or i <= 1 then
				ownedBalls[b.Id] = true
			end
		end
	end
end
local w2 = Worlds.ById[2]

local state = {
	Cash = 1_284_500,
	CurrentWorld = 2,
	UnlockedWorlds = { 1, 2 },
	OwnedBats = ownedBats,
	EquippedBat = w2.Bats[2].Id,
	OwnedBalls = ownedBalls,
	EquippedBall = w2.Balls[1].Id,
	Pets = pets,
	Equipped = equipped,
	AutoSell = { Common = true },
	AutoSwing = false,
	BestDistance = { ["1"] = Worlds.ById[1].EndDistance + 120, ["2"] = math.floor(w2.EndDistance * 0.45) },
	PetIndex = index,
	Stats = {},
	Passes = { AutoSwing = true },
	Slots = 3,
	InventoryCap = Config.Economy.InventoryCap,
	Luck = 1.35,
	Income = 0,
	CashMultiplier = 1,
	BarSpeed = 1,
	IsStudio = true,
	TestMode = Config.TestMode,
	TestTools = true,
	-- retention
	Daily = { Day = 3, CanClaim = true, Rewards = { 1860, 3720, 5580, 7440, 11160, 14880, 23250 }, SecondsToReset = 5 * 3600 + 720 },
	Quests = {
		{ Kind = "Perfects", Target = 3, Reward = 7440, Progress = 3, Claimed = false },
		{ Kind = "Distance", Target = 11250, Reward = 7440, Progress = 6200, Claimed = false },
		{ Kind = "Sell", Target = 12, Reward = 6000, Progress = 12, Claimed = true },
	},
	Rebirths = 1,
	RebirthCost = 5e9,
	IndexComplete = { 1 },
	LuckBoostLeft = 540,
}
-- every World 1 pet found (index complete), some of World 2
for id, def in Pets.ById do
	if def.World == 1 then
		state.PetIndex[id] = true
	end
end
for _, uid in equipped do
	for _, p in pets do
		if p.Uid == uid then
			state.Income += Pets.ById[p.Id].Income
		end
	end
end
rt.player:SetAttribute("Cash", state.Cash)

-- Remotes: GetState answers with the state above, everything else does nothing.
local remotes = {}
rt.stub("Remotes", setmetatable({}, {
	__index = function(_, name)
		if not remotes[name] then
			local r = Inst.new(if name == "GetState" or name == "RequestSwing" or name == "SubmitSwing" or name == "Action" then "RemoteFunction" else "RemoteEvent")
			r.Name = name
			rawget(r, "_props").InvokeServer = function()
				if name == "GetState" then
					return state
				elseif name == "RequestSwing" then
					-- a swing in progress: stage 1 (power bar), a small streak
					return { Token = 1, Streak = 2, PowerSpeed = 1, AimSpeed = 1, PhaseV = 0, PhaseH = 0 }
				elseif name == "Action" then
					return true, ""
				end
				return nil
			end
			rawget(r, "_props").FireServer = function() end
			remotes[name] = r
		end
		return remotes[name]
	end,
}))

rt.startClient()

local Panels = rt.require(rt.client.Panels)
local PANELS = {
	shop = "Shop",
	pets = "Pets",
	worlds = "Worlds",
	zones = "Zones",
	store = "Store",
	store_products = "Store",
	shop_balls = "Shop",
	quests = "Quests",
	daily = "Daily",
	index = "Pets",
}
if PANELS[scene] then
	Panels.Open(PANELS[scene])
	local pressTab = ({ shop_balls = "Balls", index = "Index" })[scene]
	if scene == "store_products" then
		-- no scrolling here: drop the gamepass rows so the product rows move into view
		for _, d in rt.playerGui:GetDescendants() do
			if d:IsA("ScrollingFrame") then
				for _, row in d:GetChildren() do
					if row:IsA("GuiObject") and row.LayoutOrder > 0 and row.LayoutOrder < 50 then
						row.Parent = nil
					end
				end
			end
		end
	end
	if pressTab then
		for _, d in rt.playerGui:GetDescendants() do
			if d:IsA("GuiButton") and d:GetAttribute("Tab") == pressTab then
				d.Activated:Fire()
			end
		end
	end
elseif scene == "toasts" then
	local Notifications = rt.require(rt.client.Notifications)
	Notifications.Show("Bought Thunder Bat!", "Success")
	Notifications.Show("Not enough cash - you need $2.5M", "Error")
	Notifications.Show("Wait for the ball to land!", "Info")
	local RecordBanner = rt.require(rt.client.RecordBanner)
	RecordBanner.Show(12_480, 11_200, nil)
elseif scene:match("^reveal") then
	-- the pet reveal, stopped at a step: reveal_drop, reveal_shake, reveal_open, reveal (pet + card)
	local PetReveal = rt.require(rt.client.PetReveal)
	PetReveal.PreviewPhase = scene:match("^reveal_(%a+)") or "reveal"
	local mythical
	for id, def in Pets.ById do
		if def.Rarity == "Mythical" and (not mythical or id < mythical) then
			mythical = id
		end
	end
	PetReveal.Show({ PetId = mythical, NewDiscovery = true, Equipped = false })
elseif scene == "swing" or scene == "swing_aim" then
	local SwingController = rt.require(rt.client.SwingController)
	SwingController.StartSwing()
	if scene == "swing_aim" then
		-- pose a swing at click 3: power locked at 72%, vertical aim locked, horizontal aim moving
		local C = rt.require(rt.client.UI).Colors
		for _, d in rt.playerGui:GetDescendants() do
			if d.Name == "Fill" then
				d.Size = roblox.UDim2.fromScale(1, 0.72)
			elseif d.Name == "VerticalAim" then
				d.Visible = true
				d.Position = roblox.UDim2.fromScale(0.5, 0.42)
				d.BackgroundColor3 = C.Ink
				for _, k in d:GetChildren() do
					if k.Name == "Knob" then
						k.BackgroundColor3 = C.Ink
					end
				end
			elseif d.Name == "HorizontalAim" then
				d.Visible = true
				d.Position = roblox.UDim2.fromScale(0.63, 0.5)
			end
		end
	end
end

-- The first-time guide, stopped at a step: tut_swing, tut_power, tut_aimUp, tut_pets, tut_shop, tut_daily, tut_done
local tutStep = scene:match("^tut_(%a+)")
if tutStep then
	if tutStep == "power" or tutStep == "aimUp" then
		local SwingController = rt.require(rt.client.SwingController)
		SwingController.StartSwing()
		if tutStep == "aimUp" then
			for _, d in rt.playerGui:GetDescendants() do
				if d.Name == "Fill" then
					d.Size = roblox.UDim2.fromScale(1, 0.9)
				elseif d.Name == "HorizontalAim" then
					d.Visible = true
					d.Position = roblox.UDim2.fromScale(0.5, 0.3)
				end
			end
		end
	end
	local Tutorial = rt.require(rt.client.Tutorial)
	Tutorial.PreviewStep(tutStep)
	-- second pass (render_all.sh): real screen rects from the first render, so the pointer lands right
	local rectsFile = process.env.RECTS
	if rectsFile and fs.isFile(rectsFile) then
		local rects = serde.decode("json", fs.readFile(rectsFile))
		local function walk(inst, path)
			local r = rects[path]
			if r and inst:IsA("GuiBase2d") then
				inst.AbsolutePosition = roblox.Vector2.new(r[1], r[2])
				inst.AbsoluteSize = roblox.Vector2.new(r[3], r[4])
			end
			for _, c in inst:GetChildren() do
				walk(c, path .. "/" .. c.Name)
			end
		end
		-- (all rects are whole-screen pixels, ScreenGuis included, like Roblox's shared Absolute space)
		for _, g in rt.playerGui:GetChildren() do
			walk(g, g.Name)
		end
		Tutorial.PreviewStep(tutStep)
	end
end

print(serde.encode("json", { scene = scene, width = width, height = height, touch = touch, tree = rt.dump() }))
