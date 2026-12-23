--!strict
-- Rodustry: derived from Arc arc-core/src/arc/audio/Filters.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- The filters: Filters.EchoFilter.new(), then set() with its parameters.
local AudioFilter = require("./AudioFilter")
local Soloud = require("./Soloud")

local Filters = {}

Filters.paramWet = 0

local function extend(): any
	local class: any = setmetatable({}, AudioFilter :: any)
	class.__index = class
	return class
end

local BiquadFilter = extend()

function BiquadFilter.new(): any
	local self = setmetatable({}, BiquadFilter)
	AudioFilter.construct(self, Soloud.filterBiquad())
	return self
end

function BiquadFilter.set(self: any, type_: number, frequency: number, resonance: number)
	Soloud.biquadSet(self.handle, type_, frequency, resonance)
end

Filters.BiquadFilter = BiquadFilter

local EchoFilter = extend()

function EchoFilter.new(): any
	local self = setmetatable({}, EchoFilter)
	AudioFilter.construct(self, Soloud.filterEcho())
	return self
end

function EchoFilter.set(self: any, delayTime: number, decay: number, filter: number)
	Soloud.echoSet(self.handle, delayTime, decay, filter)
end

Filters.EchoFilter = EchoFilter

local LofiFilter = extend()

function LofiFilter.new(): any
	local self = setmetatable({}, LofiFilter)
	AudioFilter.construct(self, Soloud.filterLofi())
	return self
end

function LofiFilter.set(self: any, sampleRate: number, depth: number)
	Soloud.lofiSet(self.handle, sampleRate, depth)
end

Filters.LofiFilter = LofiFilter

local FlangerFilter = extend()

function FlangerFilter.new(): any
	local self = setmetatable({}, FlangerFilter)
	AudioFilter.construct(self, Soloud.filterFlanger())
	return self
end

function FlangerFilter.set(self: any, delayTime: number, frequency: number)
	Soloud.flangerSet(self.handle, delayTime, frequency)
end

Filters.FlangerFilter = FlangerFilter

local WaveShaperFilter = extend()

function WaveShaperFilter.new(): any
	local self = setmetatable({}, WaveShaperFilter)
	AudioFilter.construct(self, Soloud.filterWaveShaper())
	return self
end

function WaveShaperFilter.set(self: any, amount: number)
	Soloud.waveShaperSet(self.handle, amount)
end

Filters.WaveShaperFilter = WaveShaperFilter

local BassBoostFilter = extend()

function BassBoostFilter.new(): any
	local self = setmetatable({}, BassBoostFilter)
	AudioFilter.construct(self, Soloud.filterBassBoost())
	return self
end

function BassBoostFilter.set(self: any, amount: number)
	Soloud.bassBoostSet(self.handle, amount)
end

Filters.BassBoostFilter = BassBoostFilter

local RobotizeFilter = extend()

function RobotizeFilter.new(): any
	local self = setmetatable({}, RobotizeFilter)
	AudioFilter.construct(self, Soloud.filterRobotize())
	return self
end

function RobotizeFilter.set(self: any, freq: number, waveform: number)
	Soloud.robotizeSet(self.handle, freq, waveform)
end

Filters.RobotizeFilter = RobotizeFilter

local FreeverbFilter = extend()

function FreeverbFilter.new(): any
	local self = setmetatable({}, FreeverbFilter)
	AudioFilter.construct(self, Soloud.filterFreeverb())
	return self
end

function FreeverbFilter.set(self: any, mode: number, roomSize: number, damp: number, width: number)
	Soloud.freeverbSet(self.handle, mode, roomSize, damp, width)
end

Filters.FreeverbFilter = FreeverbFilter

return Filters
