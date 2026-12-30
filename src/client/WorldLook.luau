--[[
	WorldLook: each world has its own time of day and colour mood, applied on this client only
	(Lighting changes made by a LocalScript don't replicate). Fades over a couple of seconds when you
	travel.
	  Backyard - bright, clear midday
	  Sandlot  - warm golden afternoon, low sun, long shadows
	  Stadium  - dusk: pink-orange sky, the floodlights and lamp glows doing the work
	  Beach    - tropical noon: high sun, clear turquoise-tinted air
	The server's MapBuilder sets the Backyard look as the default (before the first state arrives).
]]

local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Worlds = require(Shared.Worlds)

local WorldLook = {}

local rgb = Color3.fromRGB

type Look = {
	ClockTime: number,
	Brightness: number,
	OutdoorAmbient: Color3,
	ExposureCompensation: number,
	Atmosphere: { Density: number, Color: Color3, Decay: Color3, Haze: number, Glare: number },
	ColorCorrection: { TintColor: Color3, Saturation: number, Contrast: number, Brightness: number },
	Bloom: { Intensity: number, Threshold: number },
}

local LOOKS: { [string]: Look } = {
	Backyard = {
		ClockTime = 13.5,
		Brightness = 3,
		OutdoorAmbient = rgb(128, 130, 140),
		ExposureCompensation = 0,
		Atmosphere = {
			Density = 0.28,
			Color = rgb(190, 214, 240),
			Decay = rgb(96, 128, 170),
			Haze = 1.1,
			Glare = 0.3,
		},
		ColorCorrection = { TintColor = rgb(255, 255, 255), Saturation = 0.2, Contrast = 0.1, Brightness = 0.02 },
		Bloom = { Intensity = 0.4, Threshold = 1.4 },
	},
	Sandlot = {
		ClockTime = 16.7,
		Brightness = 2.8,
		OutdoorAmbient = rgb(150, 132, 118),
		ExposureCompensation = 0.05,
		Atmosphere = {
			Density = 0.32,
			Color = rgb(240, 212, 170),
			Decay = rgb(176, 120, 84),
			Haze = 1.6,
			Glare = 0.6,
		},
		ColorCorrection = { TintColor = rgb(255, 242, 226), Saturation = 0.22, Contrast = 0.1, Brightness = 0.02 },
		Bloom = { Intensity = 0.5, Threshold = 1.3 },
	},
	Beach = {
		ClockTime = 12.5,
		Brightness = 3.3,
		OutdoorAmbient = rgb(140, 146, 156),
		ExposureCompensation = 0,
		Atmosphere = {
			Density = 0.24,
			Color = rgb(196, 232, 246),
			Decay = rgb(90, 150, 190),
			Haze = 0.9,
			Glare = 0.4,
		},
		ColorCorrection = { TintColor = rgb(250, 255, 255), Saturation = 0.25, Contrast = 0.1, Brightness = 0.03 },
		Bloom = { Intensity = 0.45, Threshold = 1.35 },
	},
	Stadium = {
		ClockTime = 18.25,
		Brightness = 1.8,
		OutdoorAmbient = rgb(112, 110, 140),
		ExposureCompensation = 0.15,
		Atmosphere = {
			Density = 0.3,
			Color = rgb(236, 176, 160),
			Decay = rgb(110, 90, 140),
			Haze = 1.4,
			Glare = 0.8,
		},
		ColorCorrection = { TintColor = rgb(255, 244, 240), Saturation = 0.25, Contrast = 0.12, Brightness = 0.03 },
		Bloom = { Intensity = 0.7, Threshold = 1.1 },
	},
}
WorldLook.Looks = LOOKS

local current: string? = nil
local FADE = TweenInfo.new(2.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

local function effect(className: string): Instance
	local existing = Lighting:FindFirstChildOfClass(className)
	if existing then
		return existing
	end
	local e = Instance.new(className)
	e.Parent = Lighting
	return e
end

local function tween(instance: Instance, goal)
	TweenService:Create(instance, FADE, goal):Play()
end

function WorldLook.Apply(style: string, instant: boolean?)
	local look = LOOKS[style]
	if not look or style == current then
		return
	end
	current = style
	local set = if instant
		then function(instance: Instance, goal)
			for k, v in goal do
				(instance :: any)[k] = v
			end
		end
		else tween
	set(Lighting, {
		ClockTime = look.ClockTime,
		Brightness = look.Brightness,
		OutdoorAmbient = look.OutdoorAmbient,
		ExposureCompensation = look.ExposureCompensation,
	})
	set(effect("Atmosphere"), look.Atmosphere)
	set(effect("ColorCorrectionEffect"), look.ColorCorrection)
	set(effect("BloomEffect"), look.Bloom)
end

local firstWorld = true
function WorldLook.SetWorld(worldId: number)
	local world = Worlds.ById[worldId]
	local style = world and world.Theme.Style
	if style then
		WorldLook.Apply(style, firstWorld) -- no fade on joining
		firstWorld = false
	end
end

return WorldLook
