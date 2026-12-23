--!strict
-- Rodustry: derived from Arc arc-core/src/arc/audio/AudioBus.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- A channel that sounds play through, with a volume and filters of its own.
local AudioSource = require("./AudioSource")
local Core = require("../Core")
local Soloud = require("./Soloud")

local AudioBus: any = setmetatable({}, AudioSource :: any)
AudioBus.__index = AudioBus

export type AudioBus = any

function AudioBus.new(): AudioBus
	local self: any = setmetatable({ id = 0 }, AudioBus)
	AudioSource.construct(self)
	if Core.audio ~= nil and Core.audio:initialized() then
		self:init()
	end
	return self
end

function AudioBus.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == AudioBus
end

function AudioBus.init(self: AudioBus): AudioBus
	if self.handle ~= 0 then
		return self
	end
	self.handle = Soloud.busNew()
	self.id = Soloud.sourcePlay(self.handle)
	return self
end

function AudioBus.playing(self: AudioBus): boolean
	return self.handle ~= 0 and Core.audio:isPlaying(self.id)
end

function AudioBus.play(self: AudioBus)
	if self.handle == 0 or Soloud.idValid(self.id) then
		return
	end
	self.id = Soloud.sourcePlay(self.handle)
end

function AudioBus.stop(self: AudioBus)
	Core.audio:stop(self.id)
	self.id = 0
end

function AudioBus.getLength(_self: AudioBus): number
	return 0
end

function AudioBus.fadeFilterParam(self: AudioBus, filter: number, attribute: number, value: number, timeSec: number)
	Core.audio:fadeFilterParam(self.id, filter, attribute, value, timeSec)
end

function AudioBus.setFilterParam(self: AudioBus, filter: number, attribute: number, value: number)
	Core.audio:setFilterParam(self.id, filter, attribute, value)
end

function AudioBus.setVolume(self: AudioBus, volume: number)
	Core.audio:setVolume(self.id, volume)
end

return AudioBus
