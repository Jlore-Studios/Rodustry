--!strict
-- Rodustry: original file (GPL-3.0).
-- PerfCounter, by PerfCounter.java: what a counter measures of a clock the spec moves.
local assert = require("../../assert")
local keep = require("../../keep")
local Core = require("../../../src/core/arc/Core") :: any
local MockGraphics = require("../../../src/core/arc/mock/MockGraphics") :: any
local PerfCounter = require("../../../src/core/core/PerfCounter") :: any
local Time = require("../../../src/core/arc/util/Time") :: any
local WindowedMean = require("../../../src/core/arc/math/WindowedMean")

local tests: { [string]: () -> () } = {}

local now = 0

-- The counter `ui`, new again, with a clock at 0 and frame 0.
local function fresh(): any
	Core.graphics = MockGraphics.new()
	Core.graphics.frameId = 0
	now = 0
	PerfCounter.nanos = function(): number
		return now
	end
	local counter = PerfCounter.ui
	counter.mean = WindowedMean.new(120)
	counter.lastUpdateFrame, counter.partValue, counter.began = -1, 0, false
	counter.valueRefreshTime, counter.refreshValue = 0, 0
	return counter
end

tests["the counters are Java's, in its order"] = function()
	local names = {}
	for i, counter in PerfCounter.all do
		assert.equal(counter.ordinal, i - 1)
		assert.truthy(PerfCounter[counter.name] == counter)
		table.insert(names, counter.name)
	end
	assert.equal(
		table.concat(names, " "),
		"frame update other stateUpdate entityMisc entityUpdate buildingUpdate powerUpdate unitUpdate unitPhysicsAsync "
			.. "unitPhysicsWait bulletUpdate ui render"
	)
	names = {}
	for _, counter in PerfCounter.displayedCounters do
		table.insert(names, counter.name)
	end
	assert.equal(
		table.concat(names, " "),
		"powerUpdate buildingUpdate entityMisc bulletUpdate unitUpdate render ui stateUpdate other"
	)
end

tests["a stretch from begin to end counts once, less what is subtracted"] = function()
	local counter = fresh()
	counter:end_()
	assert.equal(counter:rawValueNs(), 0)
	counter:begin()
	now = 3000
	counter:end_()
	assert.equal(counter:latestValueNs(), 3000)
	counter:end_()
	counter:begin()
	now = 8000
	counter:end_(1000)
	assert.equal(counter:latestValueNs(), 4000)
	assert.equal(counter:rawValueNs(), 3500)
	counter:add(2000000)
	assert.equal(counter:latestValueNs(), 2000000)
end

tests["parts add up to one value"] = function()
	local counter = fresh()
	counter:endPart()
	for i = 1, 3 do
		counter:beginPart()
		now += i * 100
		counter:endPart()
		now += 5000
	end
	assert.equal(counter:rawValueNs(), 0)
	counter:finishParts()
	assert.equal(counter:latestValueNs(), 600)
	counter:finishParts()
	assert.equal(counter:latestValueNs(), 0)
	assert.equal(counter:rawValueNs(), 300)
end

tests["a frame a counter had no part in counts as nothing"] = function()
	local counter = fresh()
	counter:add(1000)
	counter:checkUpdate()
	assert.equal(counter:rawValueNs(), 1000)
	Core.graphics.frameId = 1
	counter:checkUpdate()
	assert.equal(counter:rawValueNs(), 500)
	-- begin and finishParts are parts in the frame too
	counter:begin()
	counter:checkUpdate()
	assert.equal(counter.mean.addedValues, 2)
	Core.graphics.frameId = 2
	counter:finishParts()
	counter:checkUpdate()
	assert.equal(counter.mean.addedValues, 3)
	Core.graphics.frameId = 3
	counter:begin()
	Core.graphics.frameId = 4
	counter:end_()
	counter:checkUpdate()
	assert.equal(counter.mean.addedValues, 4)
end

tests["valueMs holds a value for a tenth of a second"] = function()
	local counter = fresh()
	local millis = Time.millis()
	local at = millis
	local before = { Time.millis, Time.timeSinceMillis }
	Time.millis = function(): number
		return at
	end
	Time.timeSinceMillis = function(from: number): number
		return at - from
	end
	local ok, err = pcall(function()
		counter:add(2500000)
		assert.equal(counter:rawValueMs(), 2.5)
		assert.equal(counter:valueMs(), 2.5)
		counter:add(3500000)
		at += 100
		assert.equal(counter:valueMs(), 2.5)
		assert.equal(counter:rawValueMs(), 3)
		at += 1
		assert.equal(counter:valueMs(), 3)
	end)
	Time.millis, Time.timeSinceMillis = before[1], before[2]
	if not ok then
		error(err, 0)
	end
end

return keep({ Core, PerfCounter, PerfCounter.ui }, tests)
