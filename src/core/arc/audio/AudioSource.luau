--!strict
-- Rodustry: derived from Arc arc-core/src/arc/audio/AudioSource.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- What can be played: a Sound, a Music or an AudioBus. A subclass's constructor calls AudioSource.construct, and defines
-- getLength().
local AudioFilter = require("./AudioFilter")
local Core = require("../Core")
local Disposable = require("../util/Disposable")
local Num = require("../../java/Num")
local Soloud = require("./Soloud")

type AudioFilter = AudioFilter.AudioFilter

local f32 = Num.f32

local AudioSource = {}
AudioSource.__index = AudioSource
AudioSource.isDisposed = Disposable.isDisposed

export type AudioSource = any

function AudioSource.construct(self: AudioSource)
	self.handle = 0
	self.maxConcurrent = 0
	self.concurrentGroup = 0
	self.minInterruptAbsolute = 0
	self.minInterruptFraction = 0
	self.priority = 0
end

function AudioSource.valid(self: AudioSource): boolean
	return self.handle ~= 0
end

-- setFilter(index, filter) or setFilter(filter), at index 0. A nil filter takes it off.
function AudioSource.setFilter(self: AudioSource, a: any, b: AudioFilter?)
	local index: number, filter: AudioFilter? = 0, a
	if type(a) == "number" then
		index, filter = a, b
	end
	if self.handle == 0 then
		return
	end
	Soloud.sourceFilter(self.handle, index, if filter == nil then 0 else filter.handle)
end

function AudioSource.setParamsAfterLoad(self: AudioSource)
	if self.priority ~= 0 then
		self:setPriority(self.priority)
	end
	if self.maxConcurrent ~= 0 then
		self:setMaxConcurrent(self.maxConcurrent)
	end
	if self.concurrentGroup ~= 0 then
		self:setConcurrentGroup(self.concurrentGroup)
	end
	if self.minInterruptFraction ~= 0 then
		self:setMinConcurrentInterruptFraction(self.minInterruptAbsolute, self.minInterruptFraction)
	elseif self.minInterruptAbsolute ~= 0 then
		self:setMinConcurrentInterrupt(self.minInterruptAbsolute)
	end
end

-- Sets the priority of this source. Sources with higher priorities will not get cut off by those of lower priorities.
function AudioSource.setPriority(self: AudioSource, priority: number)
	self.priority = priority
	if self.handle == 0 then
		return
	end
	Soloud.sourcePriority(self.handle, priority)
end

-- Sets the most instances of this source that play at once.
function AudioSource.setMaxConcurrent(self: AudioSource, max: number)
	self.maxConcurrent = max
	if self.handle == 0 then
		return
	end
	Soloud.sourceMaxConcurrent(self.handle, max)
end

-- Sets the group ID of this source, for which maxConcurrent will be enforced. If unset, a unique group will be created for
-- this sound.
function AudioSource.setConcurrentGroup(self: AudioSource, group: number)
	self.concurrentGroup = group
	if self.handle == 0 then
		return
	end
	Soloud.sourceConcurrentGroup(self.handle, group)
end

-- Sets the minimum playtime (in seconds) that a sound must have in order to be interrupted when its concurrent limit is
-- reached.
function AudioSource.setMinConcurrentInterrupt(self: AudioSource, seconds: number)
	self.minInterruptAbsolute = seconds
	self.minInterruptFraction = 0
	if self.handle == 0 then
		return
	end
	Soloud.sourceMinConcurrentInterrupt(self.handle, seconds)
end

-- Sets the minimum playtime (in seconds) that a sound must have in order to be interrupted when its concurrent limit is
-- reached. This is a fraction of length.
function AudioSource.setMinConcurrentInterruptFraction(self: AudioSource, min: number, fraction: number)
	self.minInterruptFraction = fraction
	self.minInterruptAbsolute = min
	if self.handle == 0 then
		return
	end
	Soloud.sourceMinConcurrentInterrupt(self.handle, Num.min(min, f32(self:getLength() * fraction)))
end

-- The number of currently playing instances.
function AudioSource.countPlaying(self: AudioSource): number
	if self.handle == 0 then
		return 0
	end
	return Core.audio:countPlaying(self)
end

function AudioSource.setSingleInstance(self: AudioSource, singleInstance: boolean)
	if self.handle == 0 or not Core.audio:initialized() then
		return
	end
	Soloud.sourceSingleInstance(self.handle, singleInstance)
end

function AudioSource.stop(self: AudioSource)
	if self.handle == 0 then
		return
	end
	Soloud.sourceStop(self.handle)
end

-- Whether this is a lazily loaded source (only loaded once played).
function AudioSource.isLazy(_self: AudioSource): boolean
	return false
end

function AudioSource.dispose(self: AudioSource)
	if self.handle ~= 0 then
		Soloud.sourceDestroy(self.handle)
	end
	self.handle = 0
end

return AudioSource
