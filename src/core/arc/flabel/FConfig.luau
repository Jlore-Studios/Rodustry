--!strict
-- Rodustry: derived from Arc extensions/flabel/src/arc/flabel/FConfig.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a char is its number, as a key too.

-- Configuration class that easily allows the user to fine tune the library's functionality.
local BlinkEffect = require("./effects/BlinkEffect")
local Color = require("../graphics/Color")
local EaseEffect = require("./effects/EaseEffect")
local FadeEffect = require("./effects/FadeEffect")
local GradientEffect = require("./effects/GradientEffect")
local JumpEffect = require("./effects/JumpEffect")
local Num = require("../../java/Num")
local ObjectFloatMap = require("../struct/ObjectFloatMap")
local ObjectMap = require("../struct/ObjectMap")
local RainbowEffect = require("./effects/RainbowEffect")
local ShakeEffect = require("./effects/ShakeEffect")
local SickEffect = require("./effects/SickEffect")
local WaveEffect = require("./effects/WaveEffect")
local WindEffect = require("./effects/WindEffect")

local FConfig = {}

-- Whether or not LibGDX's Color Markup Language should be enabled when parsing a FLabel. Note that this library doesn't
-- truly handle colors, but simply convert them to the markup format. If markup is disabled, color tokens will be ignored.
FConfig.forceColorMarkupByDefault = true

-- Default time in seconds that an empty WAIT token should wait for.
FConfig.defaultWaitValue = 0.25

-- Time in seconds that takes for each char to appear in the default speed.
FConfig.defaultSpeedPerChar = Num.f32(0.035)

-- Defines how many chars can appear per frame. Use a value less than 1 to disable this limit.
FConfig.charLimitPerFrame = -1

-- Default color for the CLEARCOLOR token. Can be overriden by FLabel.getClearColor().
FConfig.defaultClearColor = Color.new(Color.white)

-- A map of characters and their respective interval multipliers, of which the interval to the next char should be multiplied
-- for.
FConfig.intervalMultipliersByChar = ObjectFloatMap.new()

-- Map of global variables that affect all FLabel instances at once.
FConfig.globalVars = ObjectMap.new()

-- Map of start tokens and their effect classes. Internal use only.
FConfig.effects = ObjectMap.new()

-- Whether or not effect tokens are dirty and need to be recalculated.
FConfig.dirtyEffectMaps = true

-- Registers a new effect to FLabel. tokenName is the name of the token that starts the effect, such as WAVE.
function FConfig.registerEffect(tokenName: string, effect: () -> any)
	FConfig.effects:put(tokenName, effect)
	FConfig.dirtyEffectMaps = true
end

-- Unregisters an effect from FLabel.
function FConfig.unregisterEffect(tokenName: string)
	FConfig.effects:remove(tokenName)
	FConfig.dirtyEffectMaps = true
end

-- Generate default char intervals
FConfig.intervalMultipliersByChar:put(string.byte(" "), 0)
FConfig.intervalMultipliersByChar:put(string.byte(":"), 1.5)
FConfig.intervalMultipliersByChar:put(string.byte(","), 2.5)
FConfig.intervalMultipliersByChar:put(string.byte("."), 2.5)
FConfig.intervalMultipliersByChar:put(string.byte("!"), 5)
FConfig.intervalMultipliersByChar:put(string.byte("?"), 5)
FConfig.intervalMultipliersByChar:put(string.byte("\n"), 20)

-- Register default tokens
FConfig.registerEffect("ease", EaseEffect.new)
FConfig.registerEffect("jump", JumpEffect.new)
FConfig.registerEffect("shake", ShakeEffect.new)
FConfig.registerEffect("sick", SickEffect.new)
FConfig.registerEffect("wave", WaveEffect.new)
FConfig.registerEffect("wind", WindEffect.new)
FConfig.registerEffect("rainbow", RainbowEffect.new)
FConfig.registerEffect("gradient", GradientEffect.new)
FConfig.registerEffect("fade", FadeEffect.new)
FConfig.registerEffect("blink", BlinkEffect.new)

return FConfig
