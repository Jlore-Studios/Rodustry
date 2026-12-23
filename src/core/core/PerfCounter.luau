--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/core/PerfCounter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an enum whose constants hold state is a table of objects; a host may give it a real clock.

-- Simple per-frame time counter.
--
-- The translation:
-- - A constant is an object, PerfCounter.frame, with its name and ordinal. PerfCounter.all has them in order.
-- - end() is end_(subtract?), and render the constant is PerfCounter.render.
-- - Time.nanos() is the simulation's, which stands still within a frame, so it can't measure one (the pure layers have no
--   clock). A host that wants real times gives setClock its own: a function that returns nanoseconds.
-- - Logic and PhysicsProcess don't time themselves (their headers say so), so their counters stay at 0.
local Core = require("../arc/Core")
local Num = require("../java/Num")
local Time = require("../arc/util/Time")
local WindowedMean = require("../arc/math/WindowedMean")

local f32 = Num.f32

local PerfCounter = {}
PerfCounter.__index = PerfCounter

export type PerfCounter = any

PerfCounter.meanWindow = 120
PerfCounter.refreshTimeMillis = 100

local nanos: () -> number = Time.nanos

-- Sets what the counters measure with: nil is Time.nanos. Not upstream's.
function PerfCounter.setClock(clock: (() -> number)?)
	nanos = clock or Time.nanos
end

local all: { PerfCounter } = {}

for i, name in
	{
		"frame",
		"update",
		"other",
		"stateUpdate",
		"entityMisc",
		"entityUpdate",
		"buildingUpdate",
		"powerUpdate",
		"unitUpdate",
		"unitPhysicsAsync",
		"unitPhysicsWait",
		"bulletUpdate",
		"ui",
		"render",
	}
do
	local counter = setmetatable({
		name = name,
		ordinal = i - 1,
		lastUpdateFrame = -1,
		valueRefreshTime = 0,
		refreshValue = 0,
		beginTime = 0,
		partValue = 0,
		began = false,
		mean = WindowedMean.new(PerfCounter.meanWindow),
	}, PerfCounter)
	table.insert(all, counter);
	(PerfCounter :: any)[name] = counter
end

PerfCounter.all = all

local constants: any = PerfCounter
PerfCounter.displayedCounters = {
	constants.powerUpdate,
	constants.buildingUpdate,
	constants.entityMisc,
	constants.bulletUpdate,
	constants.unitUpdate,
	constants.render,
	constants.ui,
	constants.stateUpdate,
	constants.other,
}

-- The mean takes floats: a long becomes one.
local function addMean(self: PerfCounter, value: number)
	self.mean:add(f32(value))
end

function PerfCounter.add(self: PerfCounter, nanosTaken: number)
	addMean(self, nanosTaken)
	self.lastUpdateFrame = Core.graphics:getFrameId()
end

function PerfCounter.begin(self: PerfCounter)
	self.lastUpdateFrame = Core.graphics:getFrameId()
	self.began = true
	self.beginTime = nanos()
end

function PerfCounter.end_(self: PerfCounter, subtract: number?)
	if not self.began then
		return
	end
	self.lastUpdateFrame = Core.graphics:getFrameId()
	self.began = false
	addMean(self, nanos() - self.beginTime - (subtract or 0))
end

function PerfCounter.checkUpdate(self: PerfCounter)
	if self.lastUpdateFrame < Core.graphics:getFrameId() then
		addMean(self, 0)
	end
end

function PerfCounter.beginPart(self: PerfCounter)
	self.began = true
	self.beginTime = nanos()
end

function PerfCounter.endPart(self: PerfCounter)
	if not self.began then
		return
	end
	self.began = false
	self.partValue += nanos() - self.beginTime
end

function PerfCounter.finishParts(self: PerfCounter)
	self.lastUpdateFrame = Core.graphics:getFrameId()
	addMean(self, self.partValue)
	self.partValue = 0
end

-- Value with a periodic refresh interval applied, to prevent jittery UI.
function PerfCounter.valueMs(self: PerfCounter): number
	if Time.timeSinceMillis(self.valueRefreshTime) > PerfCounter.refreshTimeMillis then
		self.refreshValue = self:rawValueMs()
		self.valueRefreshTime = Time.millis()
	end
	return self.refreshValue
end

-- Java's cast to a long.
local function toLong(x: number): number
	return if x < 0 then math.ceil(x) + 0 else math.floor(x)
end

function PerfCounter.latestValueNs(self: PerfCounter): number
	return toLong(self.mean:latest())
end

-- Raw value without a refresh interval. This will be unstable.
function PerfCounter.rawValueMs(self: PerfCounter): number
	return f32(self.mean:rawMean() / Time.nanosPerMilli)
end

function PerfCounter.rawValueNs(self: PerfCounter): number
	return toLong(self.mean:rawMean())
end

return PerfCounter :: any
