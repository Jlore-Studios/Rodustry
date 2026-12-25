--!strict
-- Rodustry: original file (GPL-3.0).
-- What one that rested is settled for at once is what its passes come to one after another: when a timer last came round (Idle.timer), what
-- a warmup is (Idle.lerps), and in which pass a boost was over (settle). Where the ticks were alike they aren't gone through.
local Idle: any = require("../../../src/core/entities/Idle")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Num = require("../../../src/core/java/Num")
local assert = require("../../assert")

local f32, KEPT = Num.f32, Idle.KEPT

local seed = 11
local function random(): number
	seed = seed * 48271 % 2147483647
	return seed / 2147483647
end
local function pick(from: { any }): any
	return from[1 + math.floor(random() * #from)]
end

-- As after `count` passes of these deltas, with the clock at `time` before the first (Idle.begin). `back` is a pass before which it was set to 0.
local function passed(count: number, time: number, delta: (pass: number) -> number, back: number?): any
	local idle = Idle.new()
	time = f32(time)
	for pass = 1, count do
		local slot, ticks = pass % KEPT + 1, delta(pass)
		if pass == back then
			time = 0
		end
		time = f32(time + ticks)
		if idle.deltas[(pass - 1) % KEPT + 1] ~= ticks then
			idle.turned = pass
		end
		idle.deltas[slot], idle.times[slot] = ticks, time
		local whole = ticks % 1 == 0
		idle.sums[slot] = (idle.sums[(pass - 1) % KEPT + 1] or 0) + (if whole then ticks else 0)
		if not whole then
			idle.uneven = pass
		end
		idle.pass = pass
	end
	return idle
end

-- Ticks that are alike, that are not whole, and that changed on the way. The clock from 0, with a fraction, and so late that it is rounded.
local TICKS: { number } = { 1, 1, 2, 3, 0.5, f32(1.1), 0 }
local TIMES = { 0, 0, 100, 12.25, 5000.7, 8388500, 16777200, 40000000 }
local function anywhere(count: number): (any, string)
	local ticks, later, time = pick(TICKS), pick(TICKS), pick(TIMES)
	local turns = if random() < 0.4 then math.floor(random() * count) else 0
	local back = if random() < 0.1 then math.floor(random() * count) else nil
	return passed(count, time, function(pass: number): number
		return if pass <= turns then later else ticks
	end, back),
		`ticks of {ticks}, of {later} up to {turns}, the clock from {time}, back at {back}`
end

return {
	["a timer came round last when it would have, asked in each pass"] = function()
		local rounds = 0
		for _ = 1, 6000 do
			local count = 1 + math.floor(random() * 90)
			local idle, label = anywhere(count)
			local first = math.floor(random() * count)
			local ticks = pick({ 20, 30, 5, 4, f32(4 / 1.5), f32(5 / 2.5), 1, 0.3, 0 })
			local came = pick({ 0, idle.times[(first + 1) % KEPT + 1], idle.times[first % KEPT + 1] or 0 })
			came = f32(came - pick({ 0, 0, 3, 17, 0.4, -6 }))
			local want = came
			for pass = first + 1, count do
				local now = idle.times[pass % KEPT + 1]
				if f32(now - want) >= ticks or now < want then
					want = now
				end
			end
			rounds += if want ~= came then 1 else 0
			local times = { came }
			Idle.timer(idle, { timerField = { times = times } }, 0, ticks, first, count)
			assert.equal(times[1], want, `{ticks} ticks from {came}, passes {first + 1} to {count}, {label}`)
		end
		assert.truthy(rounds > 1000, `it came round {rounds} times`)
	end,

	["a timer goes pass by pass where the ticks only add up alike, or it came by a hair more than a whole one"] = function()
		-- the ticks, how long it takes, when it came last
		for i, case in
			{
				-- 2 and 2 would come to the same clock as 1 and 3
				{ deltas = { 2, 2, 1, 3 }, ticks = 4, came = 1, want = 5 },
				-- a float says that 5 less this is 5
				{ deltas = { 1, 1, 1, 1, 1 }, ticks = 5, came = f32(1e-9), want = 5 },
			}
		do
			local idle = passed(#case.deltas, 0, function(pass: number): number
				return case.deltas[pass]
			end)
			local times = { case.came }
			Idle.timer(idle, { timerField = { times = times } }, 0, case.ticks, 1, #case.deltas)
			assert.equal(times[1], case.want, `case {i}`)
		end
	end,

	["a warmup is what each pass makes of it"] = function()
		for _ = 1, 3000 do
			local count = 1 + math.floor(random() * 300)
			local idle, label = anywhere(count)
			local first = math.floor(random() * count)
			local start, to = pick({ 0, 1, f32(0.3), f32(0.9999) }), pick({ 0, 1, 1, f32(0.7) })
			local alpha = pick({ f32(0.08), f32(0.1), f32(0.02), f32(0.6) })
			local want = start
			for pass = first + 1, count do
				want = Mathf.lerp(want, to, Mathf.clamp(f32(alpha * idle.deltas[pass % KEPT + 1])))
			end
			assert.equal(
				Idle.lerps(idle, start, to, alpha, first, count),
				want,
				`{start} to {to} by {alpha}, passes {first + 1} to {count}, {label}`
			)
		end
	end,

	["a boost is over in the pass that it would be over in"] = function()
		local ended, lasted = 0, 0
		for _ = 1, 6000 do
			local count = 1 + math.floor(random() * 60)
			local idle, label = anywhere(count)
			local since = math.floor(random() * count)
			-- what a boost has counted may be ahead of what the building has done
			local counted = since + math.floor(random() * (count - since + 1))
			local left = pick({ 21, 60, 5, 1, 3, 0, -2, 12.5, f32(7.3), 9000000 })
			local parts: { string } = {}
			local build = {
				timeScale = 2.5,
				timeScaleDuration = left,
				catchUp = function(self: any, _idle: any, from: number, to: number)
					table.insert(parts, `{from} to {to} at {self.timeScale}`)
				end,
			}
			local want: { string } = {}
			local over, after = nil :: number?, left
			for pass = counted + 1, count do
				after = f32(after - idle.deltas[pass % KEPT + 1])
				over = over or if after <= 0 then pass else nil
			end
			if over == nil then
				table.insert(want, `{since} to {count} at 2.5`)
				lasted += 1
			else
				if over - 1 > since then
					table.insert(want, `{since} to {over - 1} at 2.5`)
				end
				table.insert(want, `{over - 1} to {count} at 1`)
				ended += 1
			end
			idle.since[1], idle.boosts[1], idle.pours[1], idle.flows[1] = since, counted, false, false
			Idle.settle(idle, build, 1)
			label = `{left} left after pass {counted}, passes {since + 1} to {count}, {label}`
			assert.equal(table.concat(parts, ", "), table.concat(want, ", "), label)
			assert.equal(build.timeScaleDuration, after, label)
		end
		assert.truthy(ended > 1000 and lasted > 1000, `{ended} ended, and {lasted} lasted`)
	end,
}
