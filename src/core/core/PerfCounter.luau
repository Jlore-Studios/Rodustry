--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/core/PerfCounter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constants share a metatable; the clock is a host's.

-- Simple per-frame time counter.
--
-- The translation:
-- - A constant is a table with its name, ordinal and own state, whose metatable holds the enum's methods
--   (PerfCounter.update:begin()). They are PerfCounter's fields, beside its statics.
-- - end is a Luau keyword, so end() and end(long) are the one method end_(subtract?).
-- - Java measures with Time.nanos(). The port's Time stands still while a frame runs, since the core reads no clock, so
--   PerfCounter.nanos is Time.nanos until a host puts a clock of its own there. What a counter says changes nothing in
--   the game.
-- - A long of nanoseconds is a number. Time's are past 2^53, so what Time.nanos measures is off by up to 256 of them.
local Core = require("../arc/Core")
local Num = require("../java/Num")
local Time = require("../arc/util/Time")
local WindowedMean = require("../arc/math/WindowedMean")

local f32 = Num.f32

-- (long) of a float.
local function toLong(x: number): number
	return if x ~= x then 0 elseif x < 0 then math.ceil(x) else math.floor(x)
end

-- The frame's number. A host without Core.graphics, which Java always has, stays at 0.
local function frameId(): number
	return if Core.graphics ~= nil then Core.graphics:getFrameId() else 0
end

local meanWindow = 120
local refreshTimeMillis = 100

local Methods = {}
Methods.__index = Methods

type Fields = {
	name: string,
	ordinal: number,
	lastUpdateFrame: number,
	valueRefreshTime: number,
	refreshValue: number,
	beginTime: number,
	partValue: number,
	began: boolean,
	mean: WindowedMean.WindowedMean,
}
export type PerfCounter = typeof(setmetatable({} :: Fields, Methods))

local PerfCounter = {}

-- The time in nanoseconds that counters measure with.
PerfCounter.nanos = Time.nanos :: () -> number

local all: { PerfCounter } = {}

local function counter(name: string, ordinal: number): PerfCounter
	local self = setmetatable({
		name = name,
		ordinal = ordinal,
		lastUpdateFrame = -1,
		valueRefreshTime = 0,
		refreshValue = 0,
		beginTime = 0,
		partValue = 0,
		began = false,
		mean = WindowedMean.new(meanWindow),
	}, Methods)
	table.insert(all, self)
	return self
end

function Methods.add(self: PerfCounter, nanos: number)
	self.mean:add(f32(nanos))
	self.lastUpdateFrame = frameId()
end

function Methods.begin(self: PerfCounter)
	self.lastUpdateFrame = frameId()
	self.began = true
	self.beginTime = PerfCounter.nanos()
end

function Methods.end_(self: PerfCounter, subtract: number?)
	if not self.began then
		return
	end
	self.lastUpdateFrame = frameId()
	self.began = false
	self.mean:add(f32(PerfCounter.nanos() - self.beginTime - (subtract or 0)))
end

function Methods.checkUpdate(self: PerfCounter)
	if self.lastUpdateFrame < frameId() then
		self.mean:add(0)
	end
end

function Methods.beginPart(self: PerfCounter)
	self.began = true
	self.beginTime = PerfCounter.nanos()
end

function Methods.endPart(self: PerfCounter)
	if not self.began then
		return
	end
	self.began = false
	self.partValue += PerfCounter.nanos() - self.beginTime
end

function Methods.finishParts(self: PerfCounter)
	self.lastUpdateFrame = frameId()
	self.mean:add(f32(self.partValue))
	self.partValue = 0
end

-- Value with a periodic refresh interval applied, to prevent jittery UI.
function Methods.valueMs(self: PerfCounter): number
	if Time.timeSinceMillis(self.valueRefreshTime) > refreshTimeMillis then
		self.refreshValue = self:rawValueMs()
		self.valueRefreshTime = Time.millis()
	end
	return self.refreshValue
end

function Methods.latestValueNs(self: PerfCounter): number
	return toLong(self.mean:latest())
end

-- Raw value without a refresh interval. This will be unstable.
function Methods.rawValueMs(self: PerfCounter): number
	return f32(self.mean:rawMean() / Time.nanosPerMilli)
end

function Methods.rawValueNs(self: PerfCounter): number
	return toLong(self.mean:rawMean())
end

PerfCounter.frame = counter("frame", 0)
PerfCounter.update = counter("update", 1)
PerfCounter.other = counter("other", 2)
PerfCounter.stateUpdate = counter("stateUpdate", 3)
PerfCounter.entityMisc = counter("entityMisc", 4)
PerfCounter.entityUpdate = counter("entityUpdate", 5)
PerfCounter.buildingUpdate = counter("buildingUpdate", 6)
PerfCounter.powerUpdate = counter("powerUpdate", 7)
PerfCounter.unitUpdate = counter("unitUpdate", 8)
PerfCounter.unitPhysicsAsync = counter("unitPhysicsAsync", 9)
PerfCounter.unitPhysicsWait = counter("unitPhysicsWait", 10)
PerfCounter.bulletUpdate = counter("bulletUpdate", 11)
PerfCounter.ui = counter("ui", 12)
PerfCounter.render = counter("render", 13)

PerfCounter.all = table.freeze(all)

PerfCounter.displayedCounters = table.freeze({
	PerfCounter.powerUpdate,
	PerfCounter.buildingUpdate,
	PerfCounter.entityMisc,
	PerfCounter.bulletUpdate,
	PerfCounter.unitUpdate,
	PerfCounter.render,
	PerfCounter.ui,
	PerfCounter.stateUpdate,
	PerfCounter.other,
})

return PerfCounter
