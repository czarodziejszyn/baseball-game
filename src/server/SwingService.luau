--[[
	SwingService
	Server side of the 3-click swing.

	How it stays (mostly) exploit-proof:
	1. The client asks to swing; the server picks the bar speeds and random line start positions.
	2. The client sends back only the 3 click TIMES. The server recomputes power/contact itself
	   with the same SwingMath, so a client can't just say "perfect hit, 9 trillion feet".
	3. The server checks that the times are in order and not longer than the real time that passed.
	(A determined exploiter could still compute perfect timings - that's true for every timing game.
	 Worst case they get perfect swings, not infinite money. You can add stat-based flags later.)
]]

local Players = game:GetService("Players")

local Shared = game.ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Worlds = require(Shared.Worlds)
local Pets = require(Shared.Pets)
local SwingMath = require(Shared.SwingMath)
local Remotes = require(Shared.Remotes)

local DataService = require(script.Parent.DataService)
local GamepassService = require(script.Parent.GamepassService)
local Stats = require(script.Parent.Stats)
local PetService = require(script.Parent.PetService)
local WorldService = require(script.Parent.WorldService)
local RetentionService = require(script.Parent.RetentionService)

local SwingService = {}

local rng = Random.new()
local tokenCounter = 0

type Pending = { Params: SwingMath.Params, Started: number, WorldId: number }
local pending: { [Player]: Pending } = {}
local lastSwing: { [Player]: number } = {}
local streaks: { [Player]: number } = {}
local nextAuto: { [Player]: number } = {}
-- Until when the player's previous ball is still in the air (no new swing before it lands).
local busyUntil: { [Player]: number } = {}

-- The player's unfinished swing, or nil. Swings left unfinished longer than MaxSwingDuration
-- (player walked away / closed the game UI) are dropped, so they can't block Auto Swing forever.
local function activeSwing(player: Player): Pending?
	local current = pending[player]
	if current and os.clock() - current.Started > Config.Swing.MaxSwingDuration then
		pending[player] = nil
		return nil
	end
	return current
end

local function isValidNumber(x): boolean
	return type(x) == "number" and x == x and x > -math.huge and x < math.huge
end

-- Turns an evaluated swing into distance -> pet -> rewards. Shared by manual and auto swings.
local function resolveHit(player: Player, data, evaluation: SwingMath.Evaluation, manual: boolean)
	local world = Worlds.ById[data.CurrentWorld] or Worlds.ById[1]
	local bat = Worlds.Bats[data.EquippedBat] or Worlds.Bats[Worlds.StartingBat]

	-- Combo streak (manual swings only): needs a full PERFECT (power AND contact).
	local streakBonus = 0
	if manual then
		if evaluation.Perfect then
			streaks[player] = (streaks[player] or 0) + 1
			streakBonus = math.min((streaks[player] - 1) * Config.Swing.StreakBonusPerHit, Config.Swing.StreakBonusMax)
		else
			streaks[player] = 0
		end
	end

	local distance = math.floor(bat.Power * evaluation.Quality * (1 + streakBonus))
	distance = math.max(distance, 1)
	local zoneIndex = Worlds.GetZoneIndex(world, distance)
	local zone = world.Zones[zoneIndex]

	local petDef = Pets.Roll(world.Id, zone.Odds, Stats.GetLuck(player, data), rng)
	local award = PetService.Award(player, data, petDef)

	-- Records
	local key = tostring(world.Id)
	local previousBest = data.BestDistance[key] or 0
	local newBest = distance > previousBest
	local passedWall = distance >= world.EndDistance and previousBest < world.EndDistance
	if newBest then
		data.BestDistance[key] = distance
	end
	data.Stats.Swings += 1
	if evaluation.PerfectContact then
		data.Stats.Perfects += 1
	end
	RetentionService.Progress(player, data, "Swings", 1)
	if evaluation.Perfect then
		RetentionService.Progress(player, data, "Perfects", 1)
	end
	RetentionService.Progress(player, data, "Distance", distance)

	Stats.Sync(player)

	-- Celebrate records, but not the very first hit in a world (that's always a "record").
	local celebrate = newBest and previousBest > 0

	local origin = WorldService.GetBattingCFrame(player).Position
	local landZ = Worlds.DistanceToStuds(world, distance)
	local _, _, nextSwing = Worlds.GetHitTimeline(landZ, evaluation.Perfect)
	busyUntil[player] = os.clock() + nextSwing
	Remotes.BallHit:FireAllClients(player, {
		WorldId = world.Id,
		Origin = origin,
		LandZ = landZ,
		NewRecord = celebrate,
		Distance = distance,
		BallId = data.EquippedBall,
		BatId = data.EquippedBat, -- picks the PERFECT hit explosion
		Label = evaluation.Label,
		Perfect = evaluation.Perfect,
		Manual = manual,
	})

	return {
		Distance = distance,
		Zone = zoneIndex,
		Label = evaluation.Label,
		Power = evaluation.Power,
		V = evaluation.V,
		H = evaluation.H,
		PerfectPower = evaluation.PerfectPower,
		Perfect = evaluation.Perfect,
		Streak = if manual then streaks[player] or 0 else 0,
		StreakBonus = streakBonus,
		NewBest = newBest,
		NewRecord = celebrate,
		PreviousBest = previousBest,
		PassedWall = passedWall,
		OriginZ = origin.Z,
		LandZ = landZ,
		Pet = award,
	}
end

local function onRequestSwing(player: Player)
	local data = DataService.Get(player)
	if not data then
		return nil
	end
	local now = os.clock()
	if activeSwing(player) then
		return nil -- already swinging
	end
	if now - (lastSwing[player] or 0) < Config.Swing.Cooldown then
		return nil
	end
	if now < (busyUntil[player] or 0) then
		return nil -- previous ball hasn't landed yet
	end

	-- Always snap exactly onto the batting spot (position and facing), so the swing lines up with the ball.
	-- The client locks movement until the swing is over.
	WorldService.TeleportToPlate(player)

	local world = Worlds.ById[data.CurrentWorld] or Worlds.ById[1]
	local streak = streaks[player] or 0
	-- World speed x gloves (slower) x streak (every streak hit makes the next swing faster)
	local speed = world.BarSpeed * Stats.GetBarSpeedMultiplier(player) * SwingMath.StreakSpeedMultiplier(streak)
	tokenCounter += 1
	local params: SwingMath.Params = {
		Token = tokenCounter,
		Streak = streak,
		PowerSpeed = Config.Swing.PowerCyclesPerSecond * speed,
		AimSpeed = Config.Swing.AimCyclesPerSecond * speed,
		PhaseV = rng:NextNumber(),
		PhaseH = rng:NextNumber(),
	}
	pending[player] = { Params = params, Started = now, WorldId = world.Id }
	Remotes.SwingStance:FireAllClients(player, WorldService.GetBattingCFrame(player).Position)
	return params
end

local function onSubmitSwing(player: Player, token, t1, t2, t3)
	local current = activeSwing(player)
	local data = DataService.Get(player)
	if not current or not data or current.Params.Token ~= token then
		return { Error = "No swing in progress" }
	end
	pending[player] = nil
	-- The bars were set up for the world the swing started in
	if current.WorldId ~= data.CurrentWorld then
		return { Error = "Swing cancelled (you changed worlds)" }
	end
	lastSwing[player] = os.clock()

	if not (isValidNumber(t1) and isValidNumber(t2) and isValidNumber(t3)) then
		return { Error = "Invalid swing" }
	end
	local elapsed = os.clock() - current.Started
	local gap = Config.Swing.MinClickGap
	if t1 < 0 or t2 < t1 + gap or t3 < t2 + gap or t3 > elapsed + 0.25 then
		return { Error = "Invalid swing timing" }
	end

	local evaluation = SwingMath.Evaluate(current.Params, t1, t2, t3)
	return resolveHit(player, data, evaluation, true)
end

function SwingService.SetAutoSwing(player: Player, data, enabled: boolean)
	if enabled and not GamepassService.Owns(player, "AutoSwing") then
		return false, "You need the Auto Swing gamepass"
	end
	data.AutoSwing = enabled
	return true
end

-- Drops the player's unfinished swing (e.g. when they travel to another world or press Cancel).
function SwingService.CancelSwing(player: Player)
	if pending[player] then
		pending[player] = nil
		Remotes.SwingCancel:FireAllClients(player)
	end
end

function SwingService.Release(player: Player)
	pending[player] = nil
	lastSwing[player] = nil
	streaks[player] = nil
	nextAuto[player] = nil
	busyUntil[player] = nil
end

function SwingService.Start()
	Remotes.RequestSwing.OnServerInvoke = onRequestSwing
	Remotes.SubmitSwing.OnServerInvoke = onSubmitSwing

	-- Auto Swing loop: runs on the server, so it keeps working while the player is AFK.
	task.spawn(function()
		while true do
			task.wait(0.25)
			local now = os.clock()
			for _, player in Players:GetPlayers() do
				local data = DataService.Get(player)
				if
					data
					and data.AutoSwing
					and GamepassService.Owns(player, "AutoSwing")
					and not activeSwing(player)
					and now >= (nextAuto[player] or 0)
					and now >= (busyUntil[player] or 0)
				then
					nextAuto[player] = now + Config.Swing.AutoSwingInterval
					local result = resolveHit(player, data, SwingMath.AutoEvaluation(), false)
					Remotes.AutoResult:FireClient(player, result)
				end
			end
		end
	end)
end

return SwingService
