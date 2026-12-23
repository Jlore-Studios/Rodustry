--!strict
-- Rodustry: derived from Arc arc-core/src/arc/audio/RandomSound.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Plays a sound from an array at random.
local AudioBus = require("./AudioBus")
local Sound = require("./Sound")
local Structs = require("../util/Structs")

local RandomSound: any = setmetatable({}, Sound)
RandomSound.__index = RandomSound

export type RandomSound = any

function RandomSound.new(sounds: { Sound.Sound }?): RandomSound
	local self: any = setmetatable({ sounds = sounds or {} }, RandomSound)
	Sound.construct(self)
	return self
end

-- load(file) does nothing. load(bytes, stream) is Sound's.
function RandomSound.load(self: RandomSound, a: any, stream: boolean?)
	if type(a) == "buffer" then
		Sound.load(self, a, stream)
	end
end

function RandomSound.playAudioBus(
	self: RandomSound,
	volume: number,
	pitch: number,
	pan: number,
	loop: boolean,
	checkFrame: boolean,
	bus: AudioBus.AudioBus?
): number
	if #self.sounds > 0 then
		return Structs.random(self.sounds):playAudioBus(volume, pitch, pan, loop, checkFrame, bus)
	end
	return -1
end

return RandomSound
