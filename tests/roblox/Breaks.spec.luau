--!strict
-- Rodustry: original file (GPL-3.0).
-- What runs beside the game's frames (Breaks.beside): that it has a part of the time and not of each frame, so that it is done as soon where
-- frames are long, that no frame gets much longer for it, and that what is worth most comes first.
local assert = require("../assert")
local host = require("./host")

type Rig = {
	Breaks: any,
	work: (seconds: number) -> (),
	run: (length: number, most: number) -> (number, number, number),
	next: () -> (),
}

-- A player whose clock goes on by work(), and by run(), which has frames so long until nothing is left to do: how many there were, how long
-- that took, and how much longer the longest frame was for it.
local function player(): Rig
	local world = host.new()
	local clock = 0
	world.os = {
		clock = function(): number
			return clock
		end,
	}
	local waiting: { thread } = {}
	world.task.wait = function(): number
		local since = clock
		table.insert(waiting, coroutine.running())
		coroutine.yield()
		return clock - since
	end
	world.task.spawn = function(what: () -> ())
		assert.truthy(coroutine.resume(coroutine.create(what)))
	end
	return {
		Breaks = world.load("roblox/client/Breaks"),
		work = function(seconds: number)
			clock += seconds
		end,
		-- Who waits goes on.
		next = function()
			local now = waiting
			waiting = {}
			for _, thread in now do
				assert.truthy(coroutine.resume(thread))
			end
		end,
		run = function(length: number, most: number): (number, number, number)
			local frames, since, longest = 0, clock, 0
			while #waiting > 0 do
				frames += 1
				assert.truthy(frames <= most, "it ends")
				clock += length
				local now, began = waiting, clock
				waiting = {}
				for _, thread in now do
					assert.truthy(coroutine.resume(thread))
				end
				longest = math.max(longest, clock - began)
			end
			return frames, clock - since, longest
		end,
	}
end

-- So much work in pieces of a fifth of a millisecond.
local function pieces(it: Rig, seconds: number): () -> ()
	return function()
		for _ = 1, math.round(seconds / 0.0002) do
			it.work(0.0002)
			it.Breaks.rest()
		end
	end
end

return {
	["while something loads a frame has a third of what else is long enough for a rest"] = function()
		-- How long a frame of the game's own is until it rests.
		local function longest(loads: boolean, long: boolean?): number
			local it = player()
			local rested = 0
			it.Breaks.begin()
			it.Breaks.loads(loads)
			local thread = coroutine.create(function()
				while true do
					it.work(0.001)
					rested += 0.001
					it.Breaks.rest(long)
				end
			end)
			assert.truthy(coroutine.resume(thread))
			return rested
		end
		local loading, playing = longest(true), longest(false)
		assert.truthy(loading > 0.015 and loading < 0.02, `{loading}`)
		assert.truthy(playing > 0.049 and playing < 0.053, `{playing}`)
		-- Before something long that can't wait, a frame that has done a quarter of that ends.
		local before = longest(true, true)
		assert.truthy(before > 0.004 and before < 0.0065, `{before}`)
		-- Where somebody plays, that would take a frame from them each time.
		assert.equal(longest(false, true), playing)
	end,

	["under a loading screen a frame does as much as fits before the next one"] = function()
		-- Of a second of work in pieces of 0.5 ms, on a screen with so many pictures a second and a Roblox that takes so long of each: how long it takes,
		-- how many frames that is, and how many of those are longer than COVERED, or than Roblox has them come anyway.
		local function loads(rate: number, roblox: number, covered: boolean): (number, number, number)
			local it = player()
			if not covered then
				it.Breaks.COVERED = 0
			end
			it.Breaks.begin()
			it.Breaks.loads(true)
			local at, frames, late = 0, 0, 0
			local usual = math.max(1 / 30, math.ceil((0.0185 + roblox) * rate) / rate)
			local thread = coroutine.create(function()
				for _ = 1, 2000 do
					it.work(0.0005)
					at += 0.0005
					it.Breaks.rest()
				end
			end)
			local seconds = 0
			while coroutine.status(thread) ~= "dead" do
				local before = at
				if frames == 0 then
					assert.truthy(coroutine.resume(thread))
				else
					it.next()
				end
				local worked = at - before
				local whole = math.ceil((worked + roblox) * rate - 1e-6) / rate
				it.work(whole - worked)
				frames += 1
				seconds += whole
				late += if whole > usual + 1e-6 then 1 else 0
			end
			return seconds, frames, late
		end
		-- 18 ms of each 33 before.
		local before, now, _, late = loads(60, 0.008, false), loads(60, 0.008, true)
		assert.truthy(before > 1.75 and before < 1.85, `{before}`)
		assert.truthy(now < 1.65, `{now}`)
		assert.truthy(late <= 5, `{late} long ones`)
		-- A window that isn't in front.
		before = loads(15, 0.008, false)
		now, _, late = loads(15, 0.008, true)
		assert.truthy(before > 3.5, `{before}`)
		assert.truthy(now < 1.7, `{now}`)
		assert.truthy(late <= 2, `{late} long ones`)
		-- Where Roblox itself is slow, frames get no longer.
		before = loads(60, 0.025, false)
		now, _, late = loads(60, 0.025, true)
		assert.truthy(now < before, `{now} for {before}`)
		assert.truthy(late <= 5, `{late} long ones`)
	end,

	["before there is any screen a frame has as much as Roblox took of the last one"] = function()
		-- How much each of 12 frames does, of which Roblox takes so long for itself: the most, and the last.
		local function works(roblox: number, prepare: (Breaks: any) -> ()): (number, number)
			local it = player()
			prepare(it.Breaks)
			it.Breaks.begin()
			local worked, longest = 0, 0
			local thread = coroutine.create(function()
				while true do
					it.work(0.001)
					worked += 0.001
					it.Breaks.rest()
				end
			end)
			assert.truthy(coroutine.resume(thread))
			for _ = 1, 12 do
				it.work(roblox)
				worked = 0
				it.next()
				longest = math.max(longest, worked)
			end
			return longest, worked
		end
		local function hidden(Breaks: any)
			Breaks.loads(true, true)
		end
		local most, last = works(0.23, hidden)
		assert.near(last, 0.12, 0.0015)
		assert.truthy(most < 0.1215, `{most}`)
		_, last = works(0.07, hidden)
		assert.near(last, 0.07, 0.0015)
		-- Where frames are short they stay so.
		most = works(0.008, hidden)
		assert.truthy(most < 0.031, `{most}`)
		-- The loading screen moves.
		most = works(0.23, function(Breaks: any)
			Breaks.loads(true)
		end)
		assert.truthy(most < 0.056, `{most}`)
		-- Behind a place's own menu, which somebody uses.
		local function behind(Breaks: any)
			Breaks.LOADING, Breaks.COVERED = 0.008, 0
			Breaks.loads(true)
		end
		most = works(0.008, behind)
		assert.near(most, 0.008, 0.0015)
		_, last = works(0.23, behind)
		assert.near(last, 0.03, 0.0015)
		-- To compare.
		most = works(0.23, function(Breaks: any)
			Breaks.asBefore()
			Breaks.loads(true, true)
		end)
		assert.near(most, 0.018, 0.0015)
	end,

	["once the loading screen goes, frames are short again"] = function()
		local it = player()
		it.Breaks.begin()
		it.Breaks.loads(true)
		local worked = 0
		local thread = coroutine.create(function()
			while true do
				it.work(0.0005)
				worked += 0.0005
				it.Breaks.rest()
			end
		end)
		assert.truthy(coroutine.resume(thread))
		local function frame(): number
			it.work(1 / 15 - worked)
			worked = 0
			it.next()
			return worked
		end
		for _ = 1, 10 do
			frame()
		end
		local covered = frame()
		assert.truthy(covered > 0.045 and covered <= it.Breaks.FILLS + 0.001, `{covered}`)
		it.Breaks.opens()
		local shown = frame()
		assert.near(shown, it.Breaks.LOADING, 0.001)
	end,

	["it takes as long at 8 frames a second as at 60, and no frame is a fifth longer for it"] = function()
		local took = {}
		for _, length in { 1 / 60, 1 / 20, 1 / 8 } do
			local it = player()
			it.Breaks.beside(pieces(it, 0.3), 0.001)
			local _, seconds, longest = it.run(length, 1000)
			assert.truthy(longest <= math.max(length * 0.2, 0.0012), `{longest} in {length}`)
			table.insert(took, seconds)
		end
		for _, seconds in took do
			assert.truthy(seconds > 1.5 and seconds < 3, tostring(seconds))
		end
	end,

	["what is worth much is done in about half the time, and no frame is more than two fifths longer for it"] = function()
		local took = {}
		for _, worth in { 100, 10000 } do
			for _, length in { 1 / 60, 1 / 20, 1 / 8 } do
				local it = player()
				it.Breaks.beside(pieces(it, 0.3), 0.001, function(): number
					return worth
				end)
				-- One that isn't worth much has no more than ever after it.
				it.Breaks.beside(pieces(it, 0.0002), 0.001)
				local _, seconds, longest = it.run(length, 1000)
				assert.truthy(longest <= math.max(length * 0.4, 0.0012), `{longest} in {length}`)
				table.insert(took, seconds)
			end
		end
		for i = 1, 3 do
			assert.truthy(took[i + 3] < took[i] * 0.55, `{took[i + 3]} for {took[i]}`)
		end
	end,

	["the work after one that is worth much has the usual part"] = function()
		local it = player()
		local worth = 10000
		it.Breaks.beside(
			function()
				it.work(0.001)
				worth = 1
			end,
			0.001,
			function(): number
				return worth
			end
		)
		it.Breaks.beside(pieces(it, 0.1), 0.001, function(): number
			return worth / 2
		end)
		local _, _, longest = it.run(1 / 10, 1000)
		assert.truthy(longest <= 0.1 * it.Breaks.PART + 0.0013, tostring(longest))
	end,

	["without a part of the time it has its seconds of each frame, and a long frame gives it no more than some"] = function()
		local it = player()
		it.Breaks.PART = 0
		it.Breaks.beside(pieces(it, 0.1), 0.001)
		local frames = it.run(1 / 8, 1000)
		assert.truthy(frames > 80 and frames <= 101, tostring(frames))
		it = player()
		it.Breaks.beside(pieces(it, 0.1), 0.001)
		local _, _, longest = it.run(3, 1000)
		assert.truthy(longest <= it.Breaks.MOST + 0.0003, tostring(longest))
	end,

	["what is worth most is next, by what it is worth then, and what says nothing comes before"] = function()
		local it = player()
		local done: { string }, worth = {}, { a = 1, b = 5, c = 3 }
		for _, name in { "a", "b", "c" } do
			it.Breaks.beside(
				function()
					table.insert(done, name)
					it.work(1)
					-- By now there are more of them in the picture.
					worth.a = 4
				end,
				0.001,
				function(): number
					return (worth :: any)[name]
				end
			)
		end
		it.Breaks.beside(function()
			table.insert(done, "first")
		end)
		it.run(1 / 60, 10)
		assert.equal(done, { "first", "b", "a", "c" })
	end,

	["short works share a frame"] = function()
		local it = player()
		for _ = 1, 20 do
			it.Breaks.beside(function()
				it.work(0.0001)
			end)
		end
		assert.equal((it.run(1 / 60, 30)), 1)
	end,
}
