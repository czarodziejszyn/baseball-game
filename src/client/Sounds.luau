--[[
	Sounds
	Every sound in the game lives in the LIBRARY table below, so all IDs are in one place.

	>>> PLACEHOLDERS <<<
	Every Id is "rbxassetid://0" until a real sound is set. A sound with no real Id is simply
	silent, so the game works fine before the sounds are uploaded.
	Every sound here has a generated file in assets/sounds/<Name>.ogg (made by tools/sound-gen).
	Upload them and fill in the IDs with tools/sound-gen/upload.py (see tools/sound-gen/README.md),
	or replace any single one with a Creator Store sound: Id = "rbxassetid://1234567890".
	In Studio, the Output lists every sound that still needs an Id when the game starts.

	Per sound:
	  Id      asset id
	  Volume  0..1 (multiplied by its group's volume)
	  Group   "Sfx" | "Ui" | "Music" | "Ambient"  (each can be muted / turned down as a whole)
	  Pitch   optional PlaybackSpeed (1 = normal)
	  Vary    optional random pitch change (+-), so repeated sounds don't sound identical
	  Looped  optional, for music / ambience / sounds that follow a flying ball
	  Gap     optional minimum seconds between two plays (stops spam, e.g. UI clicks)

	Timing: every sound is preloaded when the game starts, and 2D one-shots play from a small pool of
	ready Sound objects (no new object + no download at the moment of the hit), so they start right
	on the action.

	Playing:
	  Sounds.Play(name)                              -- 2D, heard the same everywhere
	  Sounds.Play(name, { At = position })           -- 3D at a point in the world (quieter further away)
	  Sounds.Play(name, { Attach = part })           -- 3D, follows a part (removed with it)
	  extra options: Volume (multiplier), Pitch (multiplier)
	Music and ambience follow the player's current world (MUSIC / AMBIENT below, by Theme.Style).
	Each world has a playlist: its tracks play one after another in shuffled order (never the same
	track twice in a row), with a short pause between them. Ambience loops underneath.
]]

local RunService = game:GetService("RunService")
local ContentProvider = game:GetService("ContentProvider")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Worlds = require(Shared.Worlds)

local Sounds = {}

export type SoundDef = {
	Id: string,
	Volume: number,
	Group: "Sfx" | "Ui" | "Music" | "Ambient",
	Pitch: number?,
	Vary: number?,
	Looped: boolean?,
	Gap: number?,
}

local PLACEHOLDER = "rbxassetid://0"

-- stylua: ignore
local LIBRARY: { [string]: SoundDef } = {
	------------------------------------------------------------------
	-- Batting
	------------------------------------------------------------------
	Pitch           = { Id = "rbxassetid://75813283163487", Volume = 0.35, Group = "Sfx", Vary = 0.05 }, -- machine shoots the ball (whoosh / pneumatic pop)
	CrackPerfect    = { Id = "rbxassetid://95901971126795", Volume = 1.0,  Group = "Sfx", Vary = 0.03 }, -- huge, clean wooden crack
	CrackGreat      = { Id = "rbxassetid://119518946669693", Volume = 0.85, Group = "Sfx", Vary = 0.05 }, -- solid crack
	CrackGood       = { Id = "rbxassetid://85037199305666", Volume = 0.7,  Group = "Sfx", Vary = 0.06 }, -- normal bat hit (also Auto Swing)
	CrackWeak       = { Id = "rbxassetid://125006070850146", Volume = 0.55, Group = "Sfx", Vary = 0.08 }, -- dull "tock", off the end of the bat
	SlowMo          = { Id = "rbxassetid://132653702571239", Volume = 0.5,  Group = "Sfx" },              -- PERFECT freeze: deep "bwoom" / time-stop
	BallWhoosh      = { Id = "rbxassetid://93961079042089", Volume = 0.4,  Group = "Sfx", Vary = 0.08 }, -- ball leaves the bat
	BallFlame       = { Id = "rbxassetid://70437557463984", Volume = 0.5,  Group = "Sfx", Looped = true }, -- loop: roaring fire behind blazing balls
	Land            = { Id = "rbxassetid://108296484154238", Volume = 0.5,  Group = "Sfx", Vary = 0.1 },  -- ball thuds into the grass
	MeteorImpact    = { Id = "rbxassetid://105884922699395", Volume = 0.9,  Group = "Sfx", Vary = 0.05 }, -- PERFECT landing: boom + rumble

	-- PERFECT contact explosion, one per bat effect kind (Skins.luau -> Fx.Kind)
	ExplodeSparks   = { Id = "rbxassetid://97700698942251", Volume = 0.7,  Group = "Sfx" }, -- firework crackle
	ExplodeFire     = { Id = "rbxassetid://127295900753873", Volume = 0.8,  Group = "Sfx" }, -- fireball burst
	ExplodeGold     = { Id = "rbxassetid://74054830456767", Volume = 0.7,  Group = "Sfx" }, -- shimmering coins / chime burst
	ExplodeElectric = { Id = "rbxassetid://74321957532647", Volume = 0.8,  Group = "Sfx" }, -- thunder clap / zap
	ExplodeCrystal  = { Id = "rbxassetid://110180678317059", Volume = 0.7,  Group = "Sfx" }, -- glass shatter
	ExplodePlasma   = { Id = "rbxassetid://72447818097191", Volume = 0.8,  Group = "Sfx" }, -- sci-fi energy blast
	ExplodeCosmic   = { Id = "rbxassetid://94861410717106", Volume = 0.8,  Group = "Sfx" }, -- deep space boom with shimmer

	-- Crowd (Stadium only)
	CrowdCheer      = { Id = "rbxassetid://137154196606887", Volume = 0.4,  Group = "Ambient", Vary = 0.04 }, -- short cheer for a GREAT hit
	CrowdRoar       = { Id = "rbxassetid://90706914837945", Volume = 0.6,  Group = "Ambient" },              -- big roar: PERFECT / record / over the wall

	------------------------------------------------------------------
	-- Swing UI
	------------------------------------------------------------------
	SwingReady      = { Id = "rbxassetid://87578103813044", Volume = 0.4,  Group = "Ui" },              -- stepping up to bat
	SwingClick      = { Id = "rbxassetid://71562698659291", Volume = 0.5,  Group = "Ui" },              -- each of the 3 clicks (pitch rises per click)
	SwingCancel     = { Id = "rbxassetid://114559208003425", Volume = 0.4,  Group = "Ui" },              -- swing cancelled
	Streak          = { Id = "rbxassetid://137761484660486", Volume = 0.6,  Group = "Ui" },              -- PERFECT streak goes up (pitch rises with the streak)

	------------------------------------------------------------------
	-- Rewards
	------------------------------------------------------------------
	CrateShake      = { Id = "rbxassetid://129265522096521", Volume = 0.4,  Group = "Ui", Vary = 0.1 }, -- pet ball wobbles
	CrateOpen       = { Id = "rbxassetid://139143641261761", Volume = 0.7,  Group = "Ui" },             -- pet ball bursts open
	RevealCommon    = { Id = "rbxassetid://74100207753096", Volume = 0.5,  Group = "Ui" },             -- Common / Uncommon pet
	RevealRare      = { Id = "rbxassetid://120057321637723", Volume = 0.6,  Group = "Ui" },             -- Rare / Epic pet
	RevealLegendary = { Id = "rbxassetid://92523328347909", Volume = 0.8,  Group = "Ui" },             -- Legendary / Mythical / Secret pet
	NewDiscovery    = { Id = "rbxassetid://75653830051619", Volume = 0.6,  Group = "Ui" },             -- first time you get this pet
	NewRecord       = { Id = "rbxassetid://131616525469699", Volume = 0.8,  Group = "Ui" },             -- new best distance fanfare
	WallSmash       = { Id = "rbxassetid://92213118852999", Volume = 0.9,  Group = "Ui" },             -- past the end wall: next world!

	------------------------------------------------------------------
	-- Menus
	------------------------------------------------------------------
	Click           = { Id = "rbxassetid://107738314432383", Volume = 0.35, Group = "Ui", Gap = 0.05 }, -- any button
	Purchase        = { Id = "rbxassetid://131702889358490", Volume = 0.6,  Group = "Ui" },             -- bought a bat / ball / world (cash register)
	Sell            = { Id = "rbxassetid://103584287724512", Volume = 0.5,  Group = "Ui" },             -- sold pets (coins)
	Equip           = { Id = "rbxassetid://77757933002349", Volume = 0.45, Group = "Ui" },             -- equipped something
	Travel          = { Id = "rbxassetid://78518264820148", Volume = 0.6,  Group = "Ui" },             -- teleport to another world
	Error           = { Id = "rbxassetid://134561444347120", Volume = 0.4,  Group = "Ui", Gap = 0.3 },  -- not enough cash etc.

	------------------------------------------------------------------
	-- Music: 3 tracks per world (~1.5 min each, with an intro and an ending) and ambience loops
	------------------------------------------------------------------
	MusicBackyard1  = { Id = "rbxassetid://112944036121606", Volume = 0.3,  Group = "Music" }, -- "Lazy Afternoon": guitar + e-piano, chill
	MusicBackyard2  = { Id = "rbxassetid://86572512102673", Volume = 0.3,  Group = "Music" }, -- "Lemonade Stand": lo-fi beat, Rhodes, flute
	MusicBackyard3  = { Id = "rbxassetid://82646757844660", Volume = 0.3,  Group = "Music" }, -- "Hammock Swing": ukulele, marimba, whistle
	MusicSandlot1   = { Id = "rbxassetid://121621050661071", Volume = 0.3,  Group = "Music" }, -- "Sandlot Heroes": chiptune-flavoured, bouncy
	MusicSandlot2   = { Id = "rbxassetid://105024248514700", Volume = 0.3,  Group = "Music" }, -- "Bike Ride": bright indie/surf guitar
	MusicSandlot3   = { Id = "rbxassetid://138243422944350", Volume = 0.3,  Group = "Music" }, -- "Bubblegum Bounce": funky clav + slap bass
	MusicStadium1   = { Id = "rbxassetid://103950373270206", Volume = 0.3,  Group = "Music" }, -- "Seventh Inning": ballpark organ
	MusicStadium2   = { Id = "rbxassetid://82266108490775", Volume = 0.3,  Group = "Music" }, -- "Big League": rock anthem
	MusicStadium3   = { Id = "rbxassetid://113910545421856", Volume = 0.3,  Group = "Music" }, -- "Stadium Lights": electronic, build-ups + drops
	MusicBeach1     = { Id = "rbxassetid://95139604516230", Volume = 0.3,  Group = "Music" }, -- "Island Breeze": steel pan + reggae, sunny
	MusicBeach2     = { Id = "rbxassetid://130139858857471", Volume = 0.3,  Group = "Music" }, -- "Surf Rider": surf guitar, driving
	MusicBeach3     = { Id = "rbxassetid://139363421626781", Volume = 0.3,  Group = "Music" }, -- "Sunset Tiki": tropical house
	AmbientBackyard = { Id = "rbxassetid://106761755317661", Volume = 0.3,  Group = "Ambient", Looped = true }, -- birds, light wind
	AmbientSandlot  = { Id = "rbxassetid://71787153147526", Volume = 0.3,  Group = "Ambient", Looped = true }, -- breeze, trees, birds, distant bat knocks
	AmbientStadium  = { Id = "rbxassetid://72532877346239", Volume = 0.25, Group = "Ambient", Looped = true }, -- breeze, far crowd air, a clap chant (no voices)
	AmbientBeach    = { Id = "rbxassetid://91580909023348", Volume = 0.3,  Group = "Ambient", Looped = true }, -- waves rolling in, seagulls
}

-- Theme.Style -> playlist / ambience. New worlds: add their tracks + ambience above and a line here.
local MUSIC = {
	Backyard = { "MusicBackyard1", "MusicBackyard2", "MusicBackyard3" },
	Sandlot = { "MusicSandlot1", "MusicSandlot2", "MusicSandlot3" },
	Stadium = { "MusicStadium1", "MusicStadium2", "MusicStadium3" },
	Beach = { "MusicBeach1", "MusicBeach2", "MusicBeach3" },
}
-- Played instead while none of a world's own tracks has an ID yet (freshly added, not uploaded).
local MUSIC_FALLBACK = {
	Beach = { "MusicBackyard2", "MusicSandlot2", "MusicBackyard3" },
}
local AMBIENT = {
	Backyard = "AmbientBackyard",
	Sandlot = "AmbientSandlot",
	Stadium = "AmbientStadium",
	Beach = "AmbientBeach",
}

local GROUP_VOLUME = { Sfx = 1, Ui = 0.8, Music = 0.6, Ambient = 0.8 }

local FADE_TIME = 1.5
local MAX_3D_DISTANCE = 250 -- 3D sounds further than this are not heard

local groups: { [string]: SoundGroup } = {}
local lastPlayed: { [string]: number } = {}
local folder: Folder? = nil
local currentStyle: string? = nil
local loops: { Sound } = {} -- ambience currently playing
local MUSIC_GAP = 3 -- seconds of quiet between two tracks
local musicToken = 0 -- bumped on every world change, so a finished track from the old world doesn't queue the next
local musicSound: Sound? = nil
local lastTrack: string? = nil
local POOL_SIZE = 4 -- ready copies per 2D one-shot, so overlapping plays (fast clicks, several hits) work
local pools: { [string]: { Sound } } = {}
local poolNext: { [string]: number } = {}

Sounds.Library = LIBRARY

local function hasId(def: SoundDef?): boolean
	return def ~= nil and def.Id ~= "" and def.Id ~= PLACEHOLDER
end

local function getGroup(name: string): SoundGroup
	local group = groups[name]
	if not group then
		group = Instance.new("SoundGroup")
		group.Name = name
		group.Volume = GROUP_VOLUME[name] or 1
		group.Parent = SoundService
		groups[name] = group
	end
	return group
end

local function getFolder(): Folder
	if not folder or not folder.Parent then
		local f = Instance.new("Folder")
		f.Name = "ClientSounds"
		f.Parent = workspace
		folder = f
	end
	return folder :: Folder
end

-- Applies per-play volume / pitch (incl. the random Vary) to a sound.
local function tune(sound: Sound, def: SoundDef, options: { Volume: number?, Pitch: number? }?)
	sound.Volume = def.Volume * (options and options.Volume or 1)
	local pitch = (def.Pitch or 1) * (options and options.Pitch or 1)
	if def.Vary then
		pitch *= 1 + (math.random() * 2 - 1) * def.Vary
	end
	sound.PlaybackSpeed = pitch
end

local function makeSound(def: SoundDef, options: { Volume: number?, Pitch: number? }?): Sound
	local sound = Instance.new("Sound")
	sound.SoundId = def.Id
	tune(sound, def, options)
	sound.Looped = def.Looped == true
	sound.SoundGroup = getGroup(def.Group)
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 20
	sound.RollOffMaxDistance = MAX_3D_DISTANCE
	return sound
end

-- A ready 2D copy of a one-shot: a free one from the pool, or the one that started longest ago.
local function pooled(name: string, def: SoundDef): Sound
	local pool = pools[name]
	if not pool then
		pool = {}
		pools[name] = pool
	end
	for _, sound in pool do
		if not sound.IsPlaying then
			return sound
		end
	end
	if #pool < POOL_SIZE then
		local sound = makeSound(def)
		sound.Name = name
		sound.Parent = SoundService
		table.insert(pool, sound)
		return sound
	end
	local i = (poolNext[name] or 0) % #pool + 1
	poolNext[name] = i
	return pool[i]
end

export type PlayOptions = {
	At: Vector3?, -- 3D at this point
	Attach: BasePart?, -- 3D, follows this part (destroyed with it)
	Volume: number?, -- volume multiplier
	Pitch: number?, -- pitch multiplier
}

-- Plays a sound from LIBRARY. Returns the Sound (nil if it has no Id yet or is throttled).
-- One-shot sounds clean themselves up; looped ones must be stopped/destroyed by the caller
-- (or go away with the part they're attached to).
function Sounds.Play(name: string, options: PlayOptions?): Sound?
	local def = LIBRARY[name]
	if not def then
		warn("[Sounds] unknown sound: " .. tostring(name))
		return nil
	end
	if not hasId(def) then
		return nil
	end
	local now = os.clock()
	if def.Gap and lastPlayed[name] and now - lastPlayed[name] < def.Gap then
		return nil
	end
	lastPlayed[name] = now

	local is3D = options ~= nil and (options.At ~= nil or options.Attach ~= nil)
	if not is3D and not def.Looped then
		local sound = pooled(name, def)
		tune(sound, def, options)
		sound.TimePosition = 0
		sound:Play()
		return sound -- pooled: callers must not destroy it
	end

	local sound = makeSound(def, options)
	local holder: Instance
	local cleanup: Instance? = nil
	if options and options.Attach then
		holder = options.Attach
	elseif options and options.At then
		if (workspace.CurrentCamera.CFrame.Position - options.At).Magnitude > MAX_3D_DISTANCE then
			sound:Destroy()
			return nil -- too far away to hear
		end
		local anchor = Instance.new("Part")
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.Transparency = 1
		anchor.Size = Vector3.one * 0.2
		anchor.Position = options.At
		anchor.Parent = getFolder()
		holder = anchor
		cleanup = anchor
	else
		holder = SoundService -- 2D
	end
	sound.Parent = holder

	if not sound.Looped then
		sound.Ended:Once(function()
			sound:Destroy()
			if cleanup then
				cleanup:Destroy()
			end
		end)
		-- Safety net in case Ended never fires (sound failed to load)
		task.delay(15, function()
			if sound.Parent then
				sound:Destroy()
			end
			if cleanup and cleanup.Parent then
				cleanup:Destroy()
			end
		end)
	end
	sound:Play()
	return sound
end

-- Mute / unmute a whole group ("Music", "Sfx", "Ui", "Ambient").
function Sounds.SetGroupEnabled(groupName: string, enabled: boolean)
	getGroup(groupName).Volume = if enabled then GROUP_VOLUME[groupName] or 1 else 0
end

function Sounds.IsGroupEnabled(groupName: string): boolean
	return getGroup(groupName).Volume > 0
end

local function fadeOut(sound: Sound)
	local tween = TweenService:Create(sound, TweenInfo.new(FADE_TIME), { Volume = 0 })
	tween.Completed:Once(function()
		sound:Destroy()
	end)
	tween:Play()
end

local function startLoop(name: string?)
	local def = name and LIBRARY[name]
	if not def or not hasId(def) then
		return
	end
	local sound = makeSound(def)
	local target = sound.Volume
	sound.Volume = 0
	sound.Parent = SoundService
	sound:Play()
	TweenService:Create(sound, TweenInfo.new(FADE_TIME), { Volume = target }):Play()
	table.insert(loops, sound)
end

-- Picks the next track for a style: random, but not the one that just played (if there is a choice).
-- Only tracks that have an asset ID count.
local function pickTrack(style: string): string?
	local list = MUSIC[style] or {}
	local anyId = false
	for _, name in list do
		anyId = anyId or hasId(LIBRARY[name])
	end
	if not anyId and MUSIC_FALLBACK[style] then
		list = MUSIC_FALLBACK[style]
	end
	local choices = {}
	for _, name in list do
		if hasId(LIBRARY[name]) and (name ~= lastTrack or #list == 1) then
			table.insert(choices, name)
		end
	end
	if #choices == 0 and lastTrack and hasId(LIBRARY[lastTrack]) and table.find(list, lastTrack) then
		table.insert(choices, lastTrack) -- only one track has an ID so far: repeat it
	end
	if #choices == 0 then
		return nil
	end
	return choices[math.random(#choices)]
end

local function playMusic(style: string, token: number)
	local name = pickTrack(style)
	if not name then
		return
	end
	lastTrack = name
	local sound = makeSound(LIBRARY[name])
	local target = sound.Volume
	sound.Volume = 0
	sound.Parent = SoundService
	sound:Play()
	TweenService:Create(sound, TweenInfo.new(FADE_TIME), { Volume = target }):Play()
	musicSound = sound
	sound.Ended:Once(function()
		if musicToken ~= token then
			return -- world changed meanwhile; the new world's playlist is already running
		end
		sound:Destroy()
		musicSound = nil
		task.delay(MUSIC_GAP, function()
			if musicToken == token then
				playMusic(style, token)
			end
		end)
	end)
end

-- Switches music + ambience to a world's style (crossfade). Called when the current world changes.
function Sounds.SetWorld(worldId: number)
	local world = Worlds.ById[worldId]
	local style = world and world.Theme.Style or "Backyard"
	if style == currentStyle then
		return
	end
	currentStyle = style
	for _, sound in loops do
		fadeOut(sound)
	end
	loops = {}
	musicToken += 1
	if musicSound then
		fadeOut(musicSound)
		musicSound = nil
	end
	playMusic(style, musicToken)
	startLoop(AMBIENT[style])
end

-- Theme.Style of the world the local player is in (nil before the first state arrives).
function Sounds.CurrentStyle(): string?
	return currentStyle
end

function Sounds.Start()
	for name in GROUP_VOLUME do
		getGroup(name)
	end
	-- In Studio, list the sounds that still need a real asset ID.
	if RunService:IsStudio() then
		local missing = {}
		for name, def in LIBRARY do
			if not hasId(def) then
				table.insert(missing, name)
			end
		end
		if #missing > 0 then
			table.sort(missing)
			print(
				("[Sounds] %d sounds have no asset ID yet (silent until set in client/Sounds.luau): %s"):format(
					#missing,
					table.concat(missing, ", ")
				)
			)
		end
	end
	task.spawn(Sounds.Preload)
end

-- Loads every sound up front (so nothing has to download at the moment it should play) and fills the
-- 2D pools. In Studio it also prints one report, so silent sounds aren't a mystery.
-- (Roblox also prints its own "Failed to load sound ..." line with the exact reason above it.)
function Sounds.Preload()
	-- one ready copy of every 2D one-shot, so even the first play comes from the pool
	for name, def in LIBRARY do
		if hasId(def) and not def.Looped and def.Group ~= "Music" then
			pooled(name, def)
		end
	end
	local byId: { [string]: string } = {}
	local ids = {}
	for name, def in LIBRARY do
		if hasId(def) then
			byId[def.Id] = name
			table.insert(ids, def.Id)
		end
	end
	if #ids == 0 then
		return
	end
	local failed = {}
	local ok = 0
	local success, err = pcall(function()
		ContentProvider:PreloadAsync(ids, function(contentId: string, status: Enum.AssetFetchStatus)
			if status == Enum.AssetFetchStatus.Success then
				ok += 1
			else
				table.insert(failed, ("%s (%s, %s)"):format(byId[contentId] or "?", contentId, status.Name))
			end
		end)
	end)
	if not success then
		warn("[Sounds] could not preload the sounds: " .. tostring(err))
		return
	end
	if not RunService:IsStudio() then
		return
	end
	if #failed == 0 then
		print(("[Sounds] all %d sounds loaded OK"):format(ok))
		return
	end
	table.sort(failed)
	warn(
		("[Sounds] %d of %d sounds FAILED to load, %d OK. Usual causes:\n"):format(#failed, #ids, ok)
			.. "  1) still in moderation - Creator Dashboard -> Creations -> Audio\n"
			.. "  2) the place is not published, or is owned by someone else than the audio\n"
			.. "     (File -> Publish to Roblox, with the same account/group that uploaded the sounds)\n"
			.. "  3) the audio is not allowed in this experience - open the audio on the Creator Dashboard\n"
			.. "     and check its permissions / which experiences may use it\n"
			.. "  Failed: "
			.. table.concat(failed, ", ")
	)
end

return Sounds
