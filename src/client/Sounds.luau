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
	Pitch           = { Id = PLACEHOLDER, Volume = 0.35, Group = "Sfx", Vary = 0.05 }, -- machine shoots the ball (whoosh / pneumatic pop)
	CrackPerfect    = { Id = PLACEHOLDER, Volume = 1.0,  Group = "Sfx", Vary = 0.03 }, -- huge, clean wooden crack
	CrackGreat      = { Id = PLACEHOLDER, Volume = 0.85, Group = "Sfx", Vary = 0.05 }, -- solid crack
	CrackGood       = { Id = PLACEHOLDER, Volume = 0.7,  Group = "Sfx", Vary = 0.06 }, -- normal bat hit (also Auto Swing)
	CrackWeak       = { Id = PLACEHOLDER, Volume = 0.55, Group = "Sfx", Vary = 0.08 }, -- dull "tock", off the end of the bat
	SlowMo          = { Id = PLACEHOLDER, Volume = 0.5,  Group = "Sfx" },              -- PERFECT freeze: deep "bwoom" / time-stop
	BallWhoosh      = { Id = PLACEHOLDER, Volume = 0.4,  Group = "Sfx", Vary = 0.08 }, -- ball leaves the bat
	BallFlame       = { Id = PLACEHOLDER, Volume = 0.5,  Group = "Sfx", Looped = true }, -- loop: roaring fire behind blazing balls
	Land            = { Id = PLACEHOLDER, Volume = 0.5,  Group = "Sfx", Vary = 0.1 },  -- ball thuds into the grass
	MeteorImpact    = { Id = PLACEHOLDER, Volume = 0.9,  Group = "Sfx", Vary = 0.05 }, -- PERFECT landing: boom + rumble

	-- PERFECT contact explosion, one per bat effect kind (Skins.luau -> Fx.Kind)
	ExplodeSparks   = { Id = PLACEHOLDER, Volume = 0.7,  Group = "Sfx" }, -- firework crackle
	ExplodeFire     = { Id = PLACEHOLDER, Volume = 0.8,  Group = "Sfx" }, -- fireball burst
	ExplodeGold     = { Id = PLACEHOLDER, Volume = 0.7,  Group = "Sfx" }, -- shimmering coins / chime burst
	ExplodeElectric = { Id = PLACEHOLDER, Volume = 0.8,  Group = "Sfx" }, -- thunder clap / zap
	ExplodeCrystal  = { Id = PLACEHOLDER, Volume = 0.7,  Group = "Sfx" }, -- glass shatter
	ExplodePlasma   = { Id = PLACEHOLDER, Volume = 0.8,  Group = "Sfx" }, -- sci-fi energy blast
	ExplodeCosmic   = { Id = PLACEHOLDER, Volume = 0.8,  Group = "Sfx" }, -- deep space boom with shimmer

	-- Crowd (Stadium only)
	CrowdCheer      = { Id = PLACEHOLDER, Volume = 0.6,  Group = "Ambient", Vary = 0.04 }, -- short cheer for a good hit
	CrowdRoar       = { Id = PLACEHOLDER, Volume = 0.9,  Group = "Ambient" },              -- big roar: PERFECT / record / over the wall

	------------------------------------------------------------------
	-- Swing UI
	------------------------------------------------------------------
	SwingReady      = { Id = PLACEHOLDER, Volume = 0.4,  Group = "Ui" },              -- stepping up to bat
	SwingClick      = { Id = PLACEHOLDER, Volume = 0.5,  Group = "Ui" },              -- each of the 3 clicks (pitch rises per click)
	SwingCancel     = { Id = PLACEHOLDER, Volume = 0.4,  Group = "Ui" },              -- swing cancelled
	Streak          = { Id = PLACEHOLDER, Volume = 0.6,  Group = "Ui" },              -- PERFECT streak goes up (pitch rises with the streak)

	------------------------------------------------------------------
	-- Rewards
	------------------------------------------------------------------
	CrateShake      = { Id = PLACEHOLDER, Volume = 0.4,  Group = "Ui", Vary = 0.1 }, -- pet ball wobbles
	CrateOpen       = { Id = PLACEHOLDER, Volume = 0.7,  Group = "Ui" },             -- pet ball bursts open
	RevealCommon    = { Id = PLACEHOLDER, Volume = 0.5,  Group = "Ui" },             -- Common / Uncommon pet
	RevealRare      = { Id = PLACEHOLDER, Volume = 0.6,  Group = "Ui" },             -- Rare / Epic pet
	RevealLegendary = { Id = PLACEHOLDER, Volume = 0.8,  Group = "Ui" },             -- Legendary / Mythical / Secret pet
	NewDiscovery    = { Id = PLACEHOLDER, Volume = 0.6,  Group = "Ui" },             -- first time you get this pet
	NewRecord       = { Id = PLACEHOLDER, Volume = 0.8,  Group = "Ui" },             -- new best distance fanfare
	WallSmash       = { Id = PLACEHOLDER, Volume = 0.9,  Group = "Ui" },             -- past the end wall: next world!

	------------------------------------------------------------------
	-- Menus
	------------------------------------------------------------------
	Click           = { Id = PLACEHOLDER, Volume = 0.35, Group = "Ui", Gap = 0.05 }, -- any button
	Purchase        = { Id = PLACEHOLDER, Volume = 0.6,  Group = "Ui" },             -- bought a bat / ball / world (cash register)
	Sell            = { Id = PLACEHOLDER, Volume = 0.5,  Group = "Ui" },             -- sold pets (coins)
	Equip           = { Id = PLACEHOLDER, Volume = 0.45, Group = "Ui" },             -- equipped something
	Travel          = { Id = PLACEHOLDER, Volume = 0.6,  Group = "Ui" },             -- teleport to another world
	Error           = { Id = PLACEHOLDER, Volume = 0.4,  Group = "Ui", Gap = 0.3 },  -- not enough cash etc.

	------------------------------------------------------------------
	-- Music: 3 tracks per world (~1.5 min each, with an intro and an ending) and ambience loops
	------------------------------------------------------------------
	MusicBackyard1  = { Id = PLACEHOLDER, Volume = 0.3,  Group = "Music" }, -- "Lazy Afternoon": guitar + e-piano, chill
	MusicBackyard2  = { Id = PLACEHOLDER, Volume = 0.3,  Group = "Music" }, -- "Lemonade Stand": lo-fi beat, Rhodes, flute
	MusicBackyard3  = { Id = PLACEHOLDER, Volume = 0.3,  Group = "Music" }, -- "Hammock Swing": ukulele, marimba, whistle
	MusicSandlot1   = { Id = PLACEHOLDER, Volume = 0.3,  Group = "Music" }, -- "Sandlot Heroes": chiptune-flavoured, bouncy
	MusicSandlot2   = { Id = PLACEHOLDER, Volume = 0.3,  Group = "Music" }, -- "Bike Ride": bright indie/surf guitar
	MusicSandlot3   = { Id = PLACEHOLDER, Volume = 0.3,  Group = "Music" }, -- "Bubblegum Bounce": funky clav + slap bass
	MusicStadium1   = { Id = PLACEHOLDER, Volume = 0.3,  Group = "Music" }, -- "Seventh Inning": ballpark organ
	MusicStadium2   = { Id = PLACEHOLDER, Volume = 0.3,  Group = "Music" }, -- "Big League": rock anthem
	MusicStadium3   = { Id = PLACEHOLDER, Volume = 0.3,  Group = "Music" }, -- "Stadium Lights": electronic, build-ups + drops
	AmbientBackyard = { Id = PLACEHOLDER, Volume = 0.3,  Group = "Ambient", Looped = true }, -- birds, light wind
	AmbientSandlot  = { Id = PLACEHOLDER, Volume = 0.3,  Group = "Ambient", Looped = true }, -- kids playing far away, cicadas
	AmbientStadium  = { Id = PLACEHOLDER, Volume = 0.4,  Group = "Ambient", Looped = true }, -- crowd murmur
}

-- Theme.Style -> playlist / ambience. New worlds: add their tracks + ambience above and a line here.
local MUSIC = {
	Backyard = { "MusicBackyard1", "MusicBackyard2", "MusicBackyard3" },
	Sandlot = { "MusicSandlot1", "MusicSandlot2", "MusicSandlot3" },
	Stadium = { "MusicStadium1", "MusicStadium2", "MusicStadium3" },
}
local AMBIENT = { Backyard = "AmbientBackyard", Sandlot = "AmbientSandlot", Stadium = "AmbientStadium" }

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

local function makeSound(def: SoundDef, options: { Volume: number?, Pitch: number? }?): Sound
	local sound = Instance.new("Sound")
	sound.SoundId = def.Id
	sound.Volume = def.Volume * (options and options.Volume or 1)
	local pitch = (def.Pitch or 1) * (options and options.Pitch or 1)
	if def.Vary then
		pitch *= 1 + (math.random() * 2 - 1) * def.Vary
	end
	sound.PlaybackSpeed = pitch
	sound.Looped = def.Looped == true
	sound.SoundGroup = getGroup(def.Group)
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 20
	sound.RollOffMaxDistance = MAX_3D_DISTANCE
	return sound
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
	local choices = {}
	for _, name in MUSIC[style] or {} do
		if hasId(LIBRARY[name]) and (name ~= lastTrack or #(MUSIC[style] or {}) == 1) then
			table.insert(choices, name)
		end
	end
	if #choices == 0 and lastTrack and hasId(LIBRARY[lastTrack]) and table.find(MUSIC[style] or {}, lastTrack) then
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
end

return Sounds
