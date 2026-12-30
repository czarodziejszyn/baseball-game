--[[
	LeaderboardService: global top-10 boards standing in every world's lobby.
	  Longest Hit  - each player's longest hit in any world (feet)
	  Most Earned  - all cash ever earned
	Every 2 minutes: writes the players in this server to OrderedDataStores, reads the top 10, and
	updates the boards. Test mode / Studio use their own stores (like DataService), so test numbers
	never reach the real boards. Without DataStore access (Studio without API access) the boards say so.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game.ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local Worlds = require(Shared.Worlds)

local DataService = require(script.Parent.DataService)

local LeaderboardService = {}

local UPDATE_EVERY = 120
local MAX_VALUE = 2 ^ 52 -- OrderedDataStore values are integers

local suffix = if Config.TestMode then "_TestMode" elseif RunService:IsStudio() then "_Studio" else ""

type Board = {
	Id: string,
	Title: string,
	Value: (data: any) -> number,
	Show: (value: number) -> string,
	Color: Color3,
	Store: OrderedDataStore?,
	Rows: { TextLabel },
	Status: { TextLabel },
}

local boards: { Board } = {
	{
		Id = "LongestHit",
		Title = "🏆 LONGEST HIT",
		Value = function(data)
			local best = 0
			for _, d in data.BestDistance do
				best = math.max(best, d)
			end
			return best
		end,
		Show = Format.Distance,
		Color = Color3.fromRGB(40, 110, 210),
		Rows = {},
		Status = {},
	},
	{
		Id = "MostEarned",
		Title = "💰 MOST EARNED",
		Value = function(data)
			return data.TotalEarned or 0
		end,
		Show = Format.Cash,
		Color = Color3.fromRGB(40, 150, 80),
		Rows = {},
		Status = {},
	},
}

-- Where the two boards stand in each world (relative to the origin): back corners of the play area,
-- facing the field.
local SPOTS = {
	Backyard = { Vector3.new(-58, 0, -55), Vector3.new(58, 0, -55) },
	Sandlot = { Vector3.new(-60, 0, -40), Vector3.new(60, 0, -40) },
	Stadium = { Vector3.new(-84, 0, -45), Vector3.new(84, 0, -45) },
	Beach = { Vector3.new(-60, 0, -38), Vector3.new(60, 0, -38) },
}

local function label(parent: Instance, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.TextColor3 = Color3.new(1, 1, 1)
	for k, v in props do
		(l :: any)[k] = v
	end
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.5
	stroke.Parent = l
	l.Parent = parent
	return l
end

local function buildBoard(parent: Instance, board: Board, base: Vector3)
	local model = Instance.new("Model")
	model.Name = "Leaderboard_" .. board.Id
	local center = base + Vector3.new(0, 12, 0)
	local panel = Instance.new("Part")
	panel.Name = "Board"
	panel.Anchored = true
	panel.Size = Vector3.new(16, 18, 0.8)
	panel.CFrame = CFrame.lookAt(center, center + Vector3.new(0, 0, 1)) -- front faces the field
	panel.Color = Color3.fromRGB(30, 34, 48)
	panel.Material = Enum.Material.SmoothPlastic
	panel.Parent = model
	local trim = Instance.new("Part")
	trim.Anchored = true
	trim.Size = Vector3.new(16.6, 18.6, 0.5)
	trim.CFrame = panel.CFrame * CFrame.new(0, 0, 0.3)
	trim.Color = board.Color
	trim.Parent = model
	for _, dx in { -6, 6 } do
		local post = Instance.new("Part")
		post.Anchored = true
		post.Size = Vector3.new(0.8, 3.2, 0.8)
		post.CFrame = CFrame.new(base + Vector3.new(dx, 1.6, 0.5))
		post.Material = Enum.Material.Metal
		post.Color = Color3.fromRGB(80, 84, 92)
		post.Parent = model
	end

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.Parent = panel
	local title = label(gui, {
		Size = UDim2.new(1, 0, 0.12, 0),
		Text = board.Title,
		BackgroundTransparency = 0,
		BackgroundColor3 = board.Color,
	})
	title.Name = "Title"
	for i = 1, 10 do
		local row = label(gui, {
			Name = "Row" .. i,
			Position = UDim2.new(0.04, 0, 0.13 + (i - 1) * 0.082, 0),
			Size = UDim2.new(0.92, 0, 0.072, 0),
			Text = "",
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = if i == 1
				then Color3.fromRGB(255, 215, 60)
				elseif i == 2 then Color3.fromRGB(220, 224, 232)
				elseif i == 3 then Color3.fromRGB(226, 150, 90)
				else Color3.new(1, 1, 1),
		})
		table.insert(board.Rows, row)
	end
	local status = label(gui, {
		Name = "Status",
		Position = UDim2.new(0, 0, 0.95, 0),
		Size = UDim2.new(1, 0, 0.045, 0),
		Text = "Loading...",
		TextColor3 = Color3.fromRGB(170, 176, 190),
	})
	table.insert(board.Status, status)
	model.Parent = parent
end

local nameCache: { [number]: string } = {}
local function nameOf(userId: number): string
	if nameCache[userId] then
		return nameCache[userId]
	end
	local player = Players:GetPlayerByUserId(userId)
	if player then
		nameCache[userId] = player.DisplayName
		return player.DisplayName
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	nameCache[userId] = if ok and name then name else "Player " .. userId
	return nameCache[userId]
end

local function setStatus(board: Board, text: string)
	for _, s in board.Status do
		s.Text = text
	end
end

local function refresh()
	for _, board in boards do
		local store = board.Store
		if not store then
			setStatus(board, "Leaderboard unavailable here")
			continue
		end
		for _, player in Players:GetPlayers() do
			local data = DataService.Get(player)
			if data then
				local value = math.floor(math.min(board.Value(data), MAX_VALUE))
				if value > 0 then
					pcall(function()
						store:SetAsync(tostring(player.UserId), value)
					end)
				end
			end
		end
		local ok, page = pcall(function()
			return store:GetSortedAsync(false, 10):GetCurrentPage()
		end)
		if not ok then
			setStatus(board, "Couldn't load - retrying soon")
			continue
		end
		-- each board appears once per world: fill every copy's rows
		local lines = {}
		for i = 1, 10 do
			local entry = page[i]
			lines[i] = if entry
				then ("%d. %s  -  %s"):format(i, nameOf(tonumber(entry.key) or 0), board.Show(entry.value))
				else ""
		end
		for r, row in board.Rows do
			row.Text = lines[(r - 1) % 10 + 1]
		end
		setStatus(board, "Updates every 2 minutes")
	end
end

function LeaderboardService.Start()
	local map = workspace:FindFirstChild("Map")
	for _, world in Worlds.List do
		local spots = SPOTS[world.Theme.Style or ""]
		local model = map and map:FindFirstChild(world.Id .. "_" .. world.Name)
		if spots and model then
			for i, board in boards do
				buildBoard(model, board, Worlds.GetOrigin(world.Id) + spots[i])
			end
		end
	end
	for _, board in boards do
		local ok, store = pcall(function()
			return DataStoreService:GetOrderedDataStore("BaseballSim_" .. board.Id .. suffix)
		end)
		board.Store = if ok then store else nil
	end
	task.spawn(function()
		task.wait(10) -- let the first players load
		while true do
			local ok, err = pcall(refresh)
			if not ok then
				warn("[LeaderboardService]", err)
			end
			task.wait(UPDATE_EVERY)
		end
	end)
end

return LeaderboardService
