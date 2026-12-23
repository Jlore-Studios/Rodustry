--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/effect/SoundEffect.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: everything but playing the sound.

-- Plays a sound effect when created and simultaneously renders another effect.
--
-- Partial (port/status.json): the sound itself, which errors "not yet ported" (arc.audio.Sound). sound is nil for
-- Sounds.none, the default, which plays nothing.
local Effect = require("../Effect")
local Time = require("../../arc/util/Time")
local Num = require("../../java/Num")

local SoundEffect = setmetatable({}, Effect)
SoundEffect.__index = SoundEffect

export type SoundEffect = any

-- SoundEffect() and SoundEffect(sound, effect).
function SoundEffect.new(sound: any?, effect: any?): SoundEffect
	local self: any = setmetatable(Effect.new() :: any, SoundEffect)
	self.sound = sound
	self.minPitch = Num.f32(0.8)
	self.maxPitch = Num.f32(1.2)
	self.minVolume = 1
	self.maxVolume = 1
	self.effect = effect
	self.startDelay = -1
	return self
end

function SoundEffect.init(self: SoundEffect)
	if self.startDelay < 0 then
		self.startDelay = self.effect.startDelay
	end
end

-- sound.at(x, y, random pitch, random volume)
local function play(self: SoundEffect)
	if self.sound ~= nil then
		error("SoundEffect: not yet ported (arc.audio.Sound)", 3)
	end
end

function SoundEffect.create(self: SoundEffect, x: number, y: number, rotation: number, color: any, data: any)
	if not self:shouldCreate() then
		return
	end

	if self.startDelay > 0 then
		Time.run(self.startDelay, function()
			play(self)
		end)
	else
		play(self)
	end

	self.effect:create(x, y, rotation, color, data)
end

return SoundEffect
