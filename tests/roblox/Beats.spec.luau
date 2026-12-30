--!strict
-- Rodustry: original file (GPL-3.0).
-- When a server runs its ticks (roblox/server/Beats): one at a time while it keeps up, and even longer updates while it doesn't. Roblox
-- doesn't say when the next Heartbeat comes after a long one. So a slow server is played both ways: it comes at once ("late"), or when it
-- would have without it ("on the clock").

local assert = require("../assert")
local host = require("./host")

local TICK = 1 / 60
-- What Roblox does besides in each Heartbeat, in seconds.
local BESIDES = 0.0004

type Ran = { at: number, ticks: number }
type Way = "late" | "on the clock"

-- A runner on a machine of its own, where a step takes cost(ticks) seconds and spare(ticks) more that may wait. play(seconds) runs it on.
local function machine(way: Way, cost: (at: number) -> number, spare: ((at: number) -> number)?, besides: number?): any
	local world = host.new()
	local heartbeat: any
	world.services.RunService = {
		Heartbeat = {
			Connect = function(_self: any, fn: any): any
				heartbeat = fn
				return { Disconnect = function() end }
			end,
		},
	}
	local now, begun = 0, 0
	local ran: { Ran } = {}
	-- How often updates got another length.
	local changes = 0
	local runner = world.load("roblox/server/Runner").new(
		function(ticks: number): number?
			table.insert(ran, { at = now, ticks = ticks })
			now += cost(now)
			local waits = if spare == nil then nil else spare(now)
			now += waits or 0
			return waits
		end,
		nil,
		function(): number
			return now
		end
	)
	runner:start()
	local function play(seconds: number): { Ran }
		table.clear(ran)
		local till = now + seconds
		while now < till do
			local ended = now + (besides or BESIDES)
			if way == "late" then
				now = math.max(begun + TICK, ended)
			else
				now = math.max((begun // TICK + 1) * TICK + 1e-7, ended)
			end
			local passed, length = now - begun, runner.beats.length
			begun = now
			heartbeat(passed)
			if runner.beats.length ~= length then
				changes += 1
			end
		end
		return table.clone(ran)
	end
	return {
		runner = runner,
		play = play,
		changes = function(): number
			return changes
		end,
	}
end

-- How many updates and ticks a second, and in ms the least and the most from one to the next, and how far those are from the mean on average.
local function rate(ran: { Ran }): { updates: number, ticks: number, least: number, most: number, off: number }
	local ticks, least, most, off = 0, math.huge, 0, 0
	local took = ran[#ran].at - ran[1].at
	local mean = took / (#ran - 1)
	for i = 2, #ran do
		local gap = ran[i].at - ran[i - 1].at
		ticks += ran[i].ticks
		least, most = math.min(least, gap), math.max(most, gap)
		off += math.abs(gap - mean)
	end
	return {
		updates = (#ran - 1) / took,
		ticks = ticks / took,
		least = least * 1000,
		most = most * 1000,
		off = off / (#ran - 1) * 1000,
	}
end

-- So many milliseconds, a tenth more or less, and a fifth more in every sixth, which has a snapshot.
local function about(ms: number): (at: number) -> number
	local n = 0
	return function(): number
		n += 1
		return ms / 1000 * (0.9 + 0.2 * (n * 7 % 11) / 10 + (if n % 6 == 0 then 0.2 else 0))
	end
end

local WAYS: { Way } = { "late", "on the clock" }

local function near(got: number, want: number, by: number, what: string)
	assert.truthy(math.abs(got - want) <= by, `{what}: {got}, not {want}`)
end

return {
	["one that keeps up runs a tick at a time, whatever a single one takes"] = function()
		for _, way in WAYS do
			local n = 0
			local it = machine(way, function(): number
				n += 1
				-- One a second takes 60 ms, and one in ten seconds 300.
				return if n % 600 == 0 then 0.3 elseif n % 60 == 0 then 0.06 else 0.0125
			end)
			it.play(120)
			assert.equal(it.changes(), 0, way)
			assert.equal(it.runner.beats.length, 1)
			-- Nearly all of a tick, and 100 ms in one of thirty.
			it = machine(way, function(): number
				n += 1
				return if n % 30 == 0 then 0.1 else 0.0138
			end)
			it.play(30)
			assert.equal(it.changes(), 0, way)
		end
	end,

	["one that needs 20 ms for a tick has 30 updates of two, and as many ticks a second as ever"] = function()
		for _, way in WAYS do
			local it = machine(way, about(20))
			it.play(3)
			assert.equal(it.runner.beats.length, 2, way)
			local got = rate(it.play(60))
			near(got.ticks, 60, 0.1, way)
			assert.equal(it.changes(), 1)
			assert.equal(it.runner.step.dropped, 0)
			if way == "on the clock" then
				near(got.updates, 30, 0.1, way)
				near(got.off, 0, 0.1, way)
			else
				-- Here every other Heartbeat comes a little later than two ticks, so now and then one has three.
				near(got.updates, 26.5, 1, way)
				assert.truthy(got.off < 3, tostring(got.off))
			end
			assert.truthy(got.least > 27 and got.most < 45, `{way}: {got.least} to {got.most}`)
		end
	end,

	["the slower it is the longer they are, and only what is past four ticks is dropped"] = function()
		for ms, length in { [28] = 2, [40] = 3, [55] = 3, [90] = 3 } do
			for _, way in WAYS do
				local it = machine(way, about(ms))
				it.play(8)
				assert.equal(it.runner.beats.length, length, `{ms} ms, {way}`)
				local got = rate(it.play(30))
				if ms == 90 then
					assert.truthy(it.runner.step.dropped > 0)
				else
					near(got.ticks, 60, 0.5, `{ms} ms, {way}`)
					-- Of 55 ms, one in six takes 70 and more, which is over four ticks.
					assert.truthy(
						it.runner.step.dropped <= (if ms == 55 then 12 else 0),
						tostring(it.runner.step.dropped)
					)
				end
			end
		end
	end,

	["it goes back to a tick at a time once there is room for some seconds, and stays there"] = function()
		for _, way in WAYS do
			local ms = 0.022
			local it = machine(way, function(): number
				return ms
			end)
			it.play(20)
			assert.equal(it.runner.beats.length, 2)
			-- For a second less isn't enough.
			ms = 0.009
			it.play(1)
			ms = 0.022
			it.play(5)
			assert.equal(it.changes(), 1, way)
			ms = 0.009
			it.play(4)
			assert.equal(it.runner.beats.length, 1, way)
			local got = rate(it.play(60))
			near(got.updates, 60, 0.1, way)
			assert.equal(it.changes(), 2)
		end
	end,

	["a server at the edge doesn't go to and fro: where shorter ones were wrong the next try comes after twice the time"] = function()
		for _, way in WAYS do
			-- An update of two ticks takes 12 ms, and other scripts have 7 in each Heartbeat, so that one of a tick doesn't fit. It looks as if it would.
			local it: any
			it = machine(way, function(): number
				return if it.runner.beats.length == 1 then 0.0138 else 0.012
			end, nil, 0.007)
			it.play(120)
			-- Tried after 2 seconds, and after 4, 8, 16, 32 and 64.
			assert.truthy(it.changes() >= 5 and it.changes() <= 13, `{way}: {it.changes()}`)
			local before = it.changes()
			it.play(120)
			assert.truthy(it.changes() - before <= 4, `{way}: {it.changes() - before}`)
		end
	end,

	["a fight whose ticks take now more and now less has one length"] = function()
		for _, way in WAYS do
			local it = machine(way, function(at: number): number
				-- 15 to 27 ms, and up and down in half a minute.
				return 0.021 + 0.006 * math.sin(at / 5)
			end)
			it.play(300)
			assert.equal(it.changes(), 1, way)
			near(rate(it.play(60)).ticks, 60, 0.2, way)
		end
	end,

	["Heartbeats that are late for something else leave the updates as they are"] = function()
		for _, way in WAYS do
			local it = machine(way, about(3), nil, 0.021)
			it.play(30)
			assert.equal(it.changes(), 0, way)
		end
	end,

	["what may wait doesn't make a server slow"] = function()
		for _, way in WAYS do
			-- A save beside the game (Game.later) takes all that is left of a tick, and more.
			local it = machine(way, about(9), function(): number
				return 0.009
			end)
			it.play(30)
			assert.equal(it.changes(), 0, way)
		end
	end,

	["a server that stood still for seconds takes four ticks and goes on as before"] = function()
		for _, way in WAYS do
			local stop = 0
			local it = machine(way, function(): number
				local took = 0.02 + stop
				stop = 0
				return took
			end)
			it.play(10)
			stop = 3
			local most = 0
			for _, one in it.play(10) do
				most = math.max(most, one.ticks)
			end
			assert.equal({ most, it.changes() }, { 4, 1 })
			assert.truthy(it.runner.step.dropped > 170)
			assert.equal(it.runner.beats.length, 2)
		end
	end,
}
