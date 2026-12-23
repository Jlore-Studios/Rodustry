--!strict
-- Rodustry: original file (GPL-3.0).
-- PerfCounter (src/core/core/PerfCounter.luau) against Java's: its constants, and what they measure with a clock the
-- test moves, from data/upstream/vectors/liquids-services.json.
local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local keep = require("../../keep")
local Core = require("../../../src/core/arc/Core")
local MockGraphics = require("../../../src/core/arc/mock/MockGraphics") :: any
local Num = require("../../../src/core/java/Num")
local PerfCounter: any = require("../../../src/core/core/PerfCounter")
local Time: any = require("../../../src/core/arc/util/Time")
local WindowedMean = require("../../../src/core/arc/math/WindowedMean")

local java: any = json.decode(fs.readFile("data/upstream/vectors/liquids-services.json")).perf

local function names(list: { any }): { string }
	local out = {}
	for i, counter in list do
		out[i] = counter.name
	end
	return out
end

local function fresh()
	for _, counter in PerfCounter.all do
		counter.lastUpdateFrame, counter.valueRefreshTime, counter.refreshValue = -1, 0, 0
		counter.beginTime, counter.partValue, counter.began = 0, 0, false
		counter.mean = WindowedMean.new(PerfCounter.meanWindow)
	end
end

return keep({ Core, Time }, {
	["the counters are upstream's, in its order"] = function()
		assert.equal(names(PerfCounter.all), java.names)
		assert.equal(names(PerfCounter.displayedCounters), java.displayed)
		for i, counter in PerfCounter.all do
			assert.equal(counter.ordinal, i - 1)
			assert.equal(PerfCounter[counter.name], counter)
		end
	end,

	["a counter that has measured nothing"] = function()
		local counter = PerfCounter.ui
		assert.equal(
			{
				counter.lastUpdateFrame,
				counter.valueRefreshTime,
				counter.refreshValue,
				counter.beginTime,
				counter.partValue,
				counter.began,
				counter:rawValueNs(),
			} :: { any },
			{ -1, 0, 0, 0, 0, false, 0 } :: { any }
		)
	end,

	["they measure what Java's do"] = function()
		local now, date, frame = 1e9, 1.7e12, 0
		Core.graphics = MockGraphics.new()
		Core.graphics.getFrameId = function()
			return frame
		end
		Time.millis = function()
			return date
		end
		Time.timeSinceMillis = function(prev: number)
			return date - prev
		end
		fresh()
		PerfCounter.setClock(function()
			return now
		end)
		local ok, err = pcall(function()
			for i, step in java.steps do
				now += step[1]
				date += step[1] // 1000000
				frame = step[2]
				local counter, op = PerfCounter.all[step[3] + 1], step[4]
				if op == "add" then
					counter:add(step[5])
				elseif op == "endSubtract" then
					counter:end_(step[5])
				elseif op == "end" then
					counter:end_()
				else
					counter[op](counter)
				end
				assert.equal(counter:rawValueMs(), Num.f32(counter:rawValueMs()))
				assert.equal({
					Num.floatToIntBits(counter:valueMs()),
					counter:latestValueNs(),
					Num.floatToIntBits(counter:rawValueMs()),
					counter:rawValueNs(),
				}, { table.unpack(step, 6, 9) }, `step {i}, {op}`)
			end
		end)
		PerfCounter.setClock(nil)
		fresh()
		assert.truthy(ok, tostring(err))
	end,

	["without a clock of the host's it is the simulation's"] = function()
		local nanos = Time.nanos()
		Core.graphics = MockGraphics.new()
		fresh()
		PerfCounter.frame:begin()
		assert.equal(PerfCounter.frame.beginTime, nanos)
		PerfCounter.frame:end_()
		assert.equal(PerfCounter.frame:rawValueNs(), 0)
		fresh()
	end,
})
