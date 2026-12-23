--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/audio/SoundLoop.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau; update's overloads are one method.

-- A simple class for playing a looping sound at a position.
local Core = require("../arc/Core")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Time = require("../arc/util/Time")

local f32 = Num.f32

local fadeSpeed = f32(0.05)

local SoundLoop = {}
SoundLoop.__index = SoundLoop

type Fields = {
	sound: any,
	id: number,
	volume: number,
	baseVolume: number,
}

export type SoundLoop = typeof(setmetatable({} :: Fields, SoundLoop))

function SoundLoop.new(sound: any, baseVolume: number): SoundLoop
	return setmetatable(
		{
			sound = sound,
			id = -1,
			volume = 0,
			baseVolume = f32(baseVolume),
		} :: Fields,
		SoundLoop
	)
end

-- volumeScl is 1 if not given.
function SoundLoop.update(self: SoundLoop, x: number, y: number, play: boolean, volumeScl: number?)
	if self.baseVolume <= 0 then
		return
	end

	local sound = self.sound
	local function volume(): number
		return f32(f32(f32(sound:calcVolume(x, y) * self.volume) * self.baseVolume) * (volumeScl or 1))
	end
	if self.id < 0 then
		if play then
			self.id = sound:loop(volume(), 1, sound:calcPan(x, y))
		end
	else
		--fade the sound in or out
		if play then
			self.volume = Mathf.clamp(f32(self.volume + f32(fadeSpeed * Time.delta)))
		else
			self.volume = Mathf.clamp(f32(self.volume - f32(fadeSpeed * Time.delta)))
			if self.volume <= f32(0.001) then
				Core.audio:stop(self.id)
				self.id = -1
				return
			end
		end

		Core.audio:set(self.id, sound:calcPan(x, y), volume())
	end
end

function SoundLoop.stop(self: SoundLoop)
	if self.id ~= -1 then
		Core.audio:stop(self.id)
		self.id = -1
		self.volume = 0
	end
end

return SoundLoop
