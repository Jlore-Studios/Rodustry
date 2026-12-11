--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.util.Interval (src/core/arc/util/Interval.luau): scripts of gets, checks, resets and clears as game time moves
-- (backwards too), against Java's (the interval list of data/upstream/vectors/util.json). "@new" makes an Interval and
-- "@time" sets Time.time; reset is recorded with the timer's getTime after it, clear with the times after it.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local calls = require("../../../calls")
local json = require("../../../../tools/json")
local Interval = require("../../../../src/core/arc/util/Interval")
local Time = require("../../../../src/core/arc/util/Time")

local vectors = json.decode(fs.readFile("data/upstream/vectors/util.json"))

local current = Interval.new()
local module = {
	get = function(a: number, b: number?): boolean
		return current:get(a, b)
	end,
	check = function(id: number, time: number): boolean
		return current:check(id, time)
	end,
	reset = function(id: number, time: number): number
		current:reset(id, time)
		return current:getTime(id)
	end,
	getTime = function(id: number): number
		return current:getTime(id)
	end,
	clear = function(): { number }
		current:clear()
		return current:getTimes()
	end,
	getTimes = function(): { number }
		return table.clone(current:getTimes())
	end,
}

return {
	["timers go off as Java's do"] = function()
		local saved = Time.time
		local failures, covered = calls.replay(module, vectors.interval, {
			hooks = {
				["@new"] = function(capacity: number)
					current = Interval.new(capacity)
				end,
				["@time"] = function(time: number)
					Time.time = time
				end,
			},
		})
		Time.time = saved
		assert.equal(#failures, 0, calls.summary(failures))
		for name in module do
			assert.truthy(covered[name], name)
		end
	end,

	["one timer by default, and Java's message past the last"] = function()
		local saved = Time.time
		Time.time = 0
		local interval = Interval.new()
		assert.equal(#interval:getTimes(), 1)
		assert.errors(function()
			interval:get(1, 5)
		end, "Out of bounds! Max timer size is 1!")
		-- A negative id passes get's check and fails on the array, as Java's does; reset, which has no check, too.
		assert.errors(function()
			interval:get(-1, 5)
		end, "Index -1 out of bounds for length 1")
		assert.errors(function()
			interval:reset(-1, 5)
		end, "Index -1 out of bounds for length 1")
		assert.equal(#interval:getTimes(), 1)
		Time.time = saved
	end,
}
