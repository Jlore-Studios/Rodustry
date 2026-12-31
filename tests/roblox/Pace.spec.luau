--!strict
-- Rodustry: original file (GPL-3.0).
-- When the work of a frame is done (roblox/client/Pace, Breaks.slice): the game's frame in slices beside Roblox's, with a clock that
-- goes as the test has it.
local Core = require("../../src/core/arc/Core") :: any
local Threads = require("../../src/core/arc/util/Threads")
local Vars = require("../../src/core/Vars") :: any
local assert = require("../assert")
local host = require("./host")
local keep = require("../keep")
local players = require("./players")

local FRAME = 1 / 60

type Played = {
	Pace: any,
	Breaks: any,
	pace: any,
	-- What was run, and how long each of the game's frames had to pass.
	runs: { number },
	-- How long each frame of the screen's was in its script, and what happened in it.
	frames: { number },
	said: { string },
	step: (seconds: number?) -> (),
	-- So much time goes by in the script.
	work: (seconds: number) -> (),
	run: () -> (),
	-- From here on no fault is caught.
	uncaught: () -> (),
}

-- A pace whose game does what `run` does, by a clock that goes on by work() alone.
local function played(): Played
	local world = host.new()
	local clock = 0
	world.os = {
		clock = function(): number
			return clock
		end,
	}
	local catches = true
	world.xpcall = function(run: (...any) -> ...any, handler: any, ...: any): (boolean, ...any)
		if catches then
			return xpcall(run, handler, ...)
		end
		return true, run(...)
	end
	local Pace, Breaks = world.load("roblox/client/Pace"), world.load("roblox/client/Breaks")
	local self: any = { Pace = Pace, Breaks = Breaks, runs = {}, frames = {}, said = {} }
	self.run = function() end
	function self.uncaught()
		catches = false
	end
	function self.work(seconds: number)
		clock += seconds
	end
	self.pace = Pace.new(function(seconds: number)
		table.insert(self.runs, seconds)
		self.run()
	end, function(_seconds: number, _at: number)
		table.insert(self.said, "|")
	end)
	function self.step(seconds: number?)
		local began = clock
		self.pace:step(seconds or FRAME)
		table.insert(self.frames, clock - began)
	end
	return self
end

-- So many pieces of work, each so long, and between them a place to wait.
local function pieces(it: Played, count: number, each: number): () -> ()
	return function()
		for _ = 1, count do
			it.Breaks.slice()
			it.work(each)
		end
	end
end

local function sum(values: { number }): number
	local out = 0
	for _, value in values do
		out += value
	end
	return out
end

local tests: { [string]: () -> () } = {
	["a short frame is done in Roblox's own, and is given its time"] = function()
		local it = played()
		it.run = pieces(it, 10, 0.0003)
		for _ = 1, 20 do
			it.step()
		end
		assert.equal(#it.runs, 20)
		for i, seconds in it.runs do
			assert.near(seconds, FRAME, 1e-12)
			assert.near(it.frames[i], 0.003, 1e-9)
		end
	end,

	["a long one takes a budget of each, and the clock of the game goes by the real time"] = function()
		local it = played()
		it.run = pieces(it, 60, 0.0003)
		for _ = 1, 300 do
			it.step()
		end
		-- 18 ms of work, 6 in each.
		for i, seconds in it.frames do
			assert.truthy(seconds < 0.0064, `{i}: {seconds}`)
		end
		-- As many as 6 ms in each have room for, or 6.3: a slice ends after the piece that it is over in.
		assert.near(#it.runs, 102.5, 2.5)
		assert.near(sum(it.runs), 300 * FRAME, 0.05)
		assert.equal(#it.said, 300)
	end,

	["what nobody waits for has smaller slices, and what comes after it whole ones again"] = function()
		local it = played()
		local small, whole = pieces(it, 26, 0.0003), pieces(it, 16, 0.0003)
		it.run = function()
			it.Breaks.small(small, 0.004)
			whole()
		end
		for _ = 1, 100 do
			it.step()
		end
		-- 7.8 ms in slices of 4, and 4.8 more in whole ones.
		local longest, few = 0, 0
		for _, seconds in it.frames do
			longest = math.max(longest, seconds)
			few += if seconds > 0.0038 and seconds < 0.0045 then 1 else 0
		end
		assert.truthy(longest > 0.0058 and longest < 0.0064, tostring(longest))
		assert.truthy(few >= 30, `{few} frames of 4 ms`)
		-- One that fails leaves nothing of it.
		it.run = function()
			local ok = pcall(it.Breaks.small, function()
				error("broken")
			end, 0.004)
			assert.equal(ok, false)
			whole()
			whole()
		end
		local from = #it.frames
		for _ = 1, 40 do
			it.step()
		end
		few = 0
		for i = from + 10, #it.frames do
			few += if it.frames[i] > 0.0058 then 1 else 0
		end
		assert.truthy(few >= 15, `{few} whole ones`)
	end,

	["what is long waits for a slice with room for it"] = function()
		local it = played()
		it.run = function()
			for _ = 1, 14 do
				it.Breaks.slice()
				it.work(0.0003)
			end
			it.Breaks.slice("long")
			it.work(0.005)
			it.Breaks.slice()
			it.work(0.0003)
		end
		for _ = 1, 60 do
			it.step()
		end
		-- 4.2 ms and then 5: not in the same one, once it is known how long that takes.
		for i = 20, 60 do
			assert.truthy(it.frames[i] < 0.0065, `{i}: {it.frames[i]}`)
		end
		-- One that no slice has room for is done all the same.
		it.run = function()
			it.Breaks.slice()
			it.work(0.0003)
			it.Breaks.slice("longest")
			it.work(0.03)
		end
		local before = #it.runs
		for _ = 1, 60 do
			it.step(1 / 30)
		end
		assert.truthy(#it.runs - before >= 29, tostring(#it.runs - before))
	end,

	["on a very slow phone the game's frames keep up: each is whole, and none waits for ever"] = function()
		local it = played()
		-- 80 ms of work, and Roblox's own frame takes 25 besides.
		it.run = pieces(it, 100, 0.0008)
		local seconds, longest, since = FRAME, 0, 0
		for i = 1, 400 do
			local before = #it.runs
			it.step(seconds)
			seconds = it.frames[i] + 0.025
			since = if #it.runs > before then 0 else since + 1
			if i > 60 then
				longest = math.max(longest, since)
			end
		end
		-- Now and then it tries whether three do, and that is all.
		assert.truthy(longest <= 2, tostring(longest))
		assert.truthy(#it.runs > 320, tostring(#it.runs))
	end,

	["it finds its pace again after a world has loaded, though two slices would be no better than one"] = function()
		local it = played()
		it.run = pieces(it, 60, 0.0003)
		-- The screen shows a picture every 60th of a second, or misses it: 9 ms of script and 8 of Roblox's own do.
		local at = 0
		local function screen()
			it.step((math.ceil((at + 0.008) * 60 - 1e-6)) / 60)
			at = it.frames[#it.frames]
		end
		for _ = 1, 3 do
			for _ = 1, 20 do
				at = 0.2
				screen()
			end
			for _ = 1, 300 do
				screen()
			end
			for i = #it.frames - 50, #it.frames do
				assert.truthy(it.frames[i] < 0.0085, tostring(it.frames[i]))
			end
		end
	end,

	["as soon as the game's frames cost less it takes more of Roblox's again, however often that failed before"] = function()
		local it = played()
		local at = 0
		local function screen()
			it.step((math.ceil((at + 0.008) * 60 - 1e-6)) / 60)
			at = it.frames[#it.frames]
		end
		-- The first seconds in a large base.
		it.run = pieces(it, 100, 0.0005)
		for _ = 1, 400 do
			screen()
		end
		assert.truthy(at > 0.02, tostring(at))
		it.run = pieces(it, 60, 0.0003)
		local slow = 0
		for _ = 1, 120 do
			screen()
			slow += if at > 0.0085 then 1 else 0
		end
		assert.truthy(slow <= 12, tostring(slow))
	end,

	["if there is time for three of Roblox's and no more, it takes three"] = function()
		local it = played()
		-- 30 ms of work: 6 a frame would be five.
		it.run = pieces(it, 100, 0.0003)
		for _ = 1, 1200 do
			it.step()
		end
		local gaps: { [number]: number } = {}
		for i = 200, #it.runs do
			local span = math.round(it.runs[i] / FRAME)
			gaps[span] = (gaps[span] or 0) + 1
		end
		assert.truthy((gaps[3] or 0) > 0.8 * (#it.runs - 200), `{gaps[3]} of {#it.runs - 200}`)
		assert.near(sum(it.runs), 1200 * FRAME, 0.1)
	end,

	["a slow client has three slices for as long as the game's clock can keep up"] = function()
		local it = played()
		-- 45 ms of work, and 6 of Roblox's own in each frame: three of 15 are 63 ms, and the clock can pass 66.
		it.run = pieces(it, 150, 0.0003)
		local seconds, time = FRAME, 0
		for i = 1, 1000 do
			it.step(seconds)
			seconds = it.frames[i] + 0.006
			time += seconds
		end
		local long = 0
		for i = 101, 1000 do
			long += if it.frames[i] > 0.0165 then 1 else 0
		end
		assert.truthy(long <= 45, tostring(long))
		assert.near(sum(it.runs), time, 0.1)
	end,

	["with more time in each a slow client's game loses none, and its frames and a press come as soon"] = function()
		-- 110 ms of work, and 8 of Roblox's own in each frame.
		local function run(longest: number?): (number, number, number)
			local it = played()
			it.run = pieces(it, 220, 0.0005)
			it.pace.longest = longest or it.pace.longest
			local seconds, time, waited, heard = FRAME, 0, 0, 0
			for i = 1, 1200 do
				if i % 40 == 0 then
					it.pace:hurry()
					heard += 1
				end
				if it.pace.hurries ~= nil then
					waited += seconds
				end
				it.step(seconds)
				seconds = it.frames[i] + 0.008
				time += seconds
			end
			local lost = 0
			for _, one in it.runs do
				lost += math.max(0, one - it.pace.longest)
			end
			return time / 1200, lost / time, waited / heard
		end
		local short, lostShort, pressShort = run()
		local long, lostLong, pressLong = run(16 / 60)
		assert.truthy(lostShort > 0.3, tostring(lostShort))
		assert.truthy(lostLong < 0.01, tostring(lostLong))
		assert.near(long, short, 0.002)
		assert.near(pressLong, pressShort, 0.01)
	end,

	["in a long frame a press shows in half of the time if the interface goes first in it, as Launcher has it"] = function()
		-- In frames of the screen, on average, with so much of the game's own in each of its frames and 3 ms of the interface.
		local function shows(own: number, first: boolean): number
			local it = played()
			local shown = false
			it.run = function()
				local heard = it.pace.hurries == "heard"
				if not (first and heard) then
					pieces(it, own / 0.0005, 0.0005)()
				end
				pieces(it, 6, 0.0005)()
				shown = shown or heard
				if first and heard then
					pieces(it, own / 0.0005, 0.0005)()
				end
			end
			for _ = 1, 100 do
				it.step()
			end
			local total = 0
			for i = 1, 100 do
				it.pace:hurry()
				shown = false
				repeat
					it.step()
					total += 1
				until shown
				for _ = 1, 7 + i % 5 do
					it.step()
				end
			end
			return total / 100
		end
		for _, own in { 0.010, 0.020, 0.030 } do
			local last, first = shows(own, false), shows(own, true)
			assert.truthy(first < last * 0.55, `{own}: {first} for {last}`)
		end
	end,

	["a frame that is late has the next one make up for it, and a long halt is one long frame"] = function()
		local it = played()
		it.run = pieces(it, 60, 0.0003)
		for _ = 1, 30 do
			it.step()
		end
		it.step(0.1)
		for _ = 1, 12 do
			it.step()
		end
		assert.truthy(math.max(table.unpack(it.runs)) <= it.Pace.LONGEST + 1e-9)
		assert.near(sum(it.runs), 42 * FRAME + 0.1, 0.05)
		-- A window that nobody saw for ten seconds.
		it.step(10)
		for _ = 1, 6 do
			it.step()
		end
		assert.truthy(math.max(table.unpack(it.runs)) > 9.9)
	end,

	["what waits for something of Roblox's goes on by itself, and no other frame begins meanwhile"] = function()
		local it = played()
		local waiting: thread? = nil
		it.run = function()
			it.work(0.001)
			waiting = coroutine.running()
			coroutine.yield()
			waiting = nil
			it.Breaks.slice()
		end
		for _ = 1, 10 do
			it.step()
		end
		assert.equal(#it.runs, 1)
		-- The screen goes on.
		assert.equal(#it.said, 10)
		assert.truthy(coroutine.resume(waiting :: thread))
		it.run = function() end
		it.step()
		assert.equal(#it.runs, 2)
		-- That time isn't the game's.
		assert.near(it.runs[2], FRAME, 1e-9)
	end,

	["whole frames run in the thread that asks for them, and it can change between two"] = function()
		local it = played()
		local thread: thread? = nil
		it.run = function()
			thread = coroutine.running()
			it.Breaks.slice()
			it.work(1)
			it.Breaks.slice()
		end
		it.Pace.BUDGET = math.huge
		it.step()
		assert.equal({ thread == coroutine.running(), #it.runs }, { true, 1 } :: any)
		it.Pace.BUDGET = 0.006
		it.step()
		assert.equal(thread == coroutine.running(), false)
	end,

	["a frame that is under way as slices are turned off is finished, and the next one is whole"] = function()
		local it = played()
		local done = 0
		it.run = function()
			pieces(it, 10, 0.002)()
			done += 1
		end
		it.step()
		assert.equal({ #it.runs, done }, { 1, 0 })
		it.Pace.BUDGET = math.huge
		it.step()
		assert.equal({ #it.runs, done }, { 2, 2 })
		for _ = 1, 5 do
			it.step()
		end
		assert.equal({ #it.runs, done }, { 7, 7 })
		-- No time is lost by it, and slices can be turned on again.
		assert.near(sum(it.runs), 7 * FRAME, 1e-9)
		it.Pace.BUDGET = 0.006
		it.step()
		assert.equal({ #it.runs, done }, { 8, 7 })
		for _ = 1, 20 do
			it.step()
		end
		assert.truthy(done >= 11, tostring(done))
	end,

	["after a fault that nobody caught the next frame begins, in slices and whole"] = function()
		for _, budget in { 0.006, math.huge } do
			local it = played()
			it.Pace.BUDGET = budget
			it.run = function()
				it.Breaks.slice()
				it.work(0.007)
				it.Breaks.slice()
				if #it.runs == 1 then
					error("no more")
				end
			end
			local faults = 0
			for _ = 1, 10 do
				local ok, fault = pcall(it.step)
				if not ok then
					faults += 1
					assert.truthy(string.find(tostring(fault), "no more", 1, true) ~= nil, tostring(fault))
				end
			end
			assert.equal(faults, 1)
			assert.truthy(#it.runs >= 5, tostring(#it.runs))
		end
	end,

	["a frame that Roblox ended, as one of many seconds, is followed by the next one, in slices and whole"] = function()
		for _, budget in { 0.006, math.huge } do
			local it = played()
			it.Pace.BUDGET = budget
			local ended = 0
			it.pace.died = function()
				ended += 1
			end
			it.run = function()
				it.Breaks.slice()
				it.work(0.007)
				it.Breaks.slice()
				if #it.runs == 1 then
					it.work(27.8)
					error("Script timeout: exhausted allowed execution time")
				end
			end
			-- Nothing in the thread catches that one: it goes on until the thread is over.
			it.uncaught()
			local faults = 0
			for _ = 1, 10 do
				-- As RenderStepped does it: each time in a thread.
				if not coroutine.resume(coroutine.create(it.step)) then
					faults += 1
				end
			end
			assert.equal({ faults, ended }, { 1, 1 })
			assert.truthy(#it.runs >= 5, tostring(#it.runs))
		end
	end,

	["a frame that had no time left to see to its own fault is seen to before the next one, once"] = function()
		for _, budget in { 0.006, math.huge } do
			local it = played()
			it.Pace.BUDGET = budget
			local ended = {}
			it.pace.died = function()
				table.insert(ended, #it.runs)
			end
			it.run = function()
				it.work(0.002)
				if #it.runs == 2 then
					-- As in Studio: the timeout is caught, and comes again at once in what catches it.
					error("Script timeout: exhausted allowed execution time")
				end
			end
			local faults = 0
			for _ = 1, 10 do
				if not coroutine.resume(coroutine.create(it.step)) then
					faults += 1
				end
			end
			assert.equal({ faults, #ended, ended[1] }, { 1, 1, 2 })
			assert.truthy(#it.runs >= 5, tostring(#it.runs))
		end
	end,

	["work beside the frames that Roblox ended is followed by the next"] = function()
		local world = host.new()
		local waits: { thread } = {}
		world.task = {
			wait = function()
				table.insert(waits, coroutine.running())
				coroutine.yield()
			end,
			spawn = function(run: () -> ())
				coroutine.resume(coroutine.create(run))
			end,
		}
		world.xpcall = function(run: (...any) -> ...any, _: any, ...: any): (boolean, ...any)
			return true, run(...)
		end
		local Breaks = world.load("roblox/client/Breaks")
		local done = 0
		local function goOn()
			for _ = 1, 5 do
				local all = waits
				waits = {}
				for _, thread in all do
					coroutine.resume(thread)
				end
			end
		end
		Breaks.beside(function()
			error("Script timeout: exhausted allowed execution time")
		end)
		goOn()
		Breaks.beside(function()
			done += 1
		end)
		goOn()
		assert.equal(done, 1)
	end,

	["if each frame has a piece that no slice has room for, it is whole in the end"] = function()
		local it = played()
		it.run = function()
			for _ = 1, 4 do
				it.Breaks.slice()
				it.work(0.004)
			end
			it.Breaks.slice()
			it.work(0.07)
		end
		for _ = 1, 100 do
			it.step(math.max(FRAME, (it.frames[#it.frames] or 0) + 0.01))
		end
		local runs = #it.runs
		for _ = 1, 100 do
			it.step(math.max(FRAME, it.frames[#it.frames] + 0.01))
		end
		assert.truthy(#it.runs - runs > 90, tostring(#it.runs - runs))
	end,

	["a fault in the game's frame says where it was, and what the client does with it is as before"] = function()
		local player = players.setup()
		local world = player.world
		local files =
			world.load("roblox/client/host/HostFiles").new(nil, world.load("roblox/client/Files").new().resource)
		local app = world.load("roblox/client/host/HostApplication").new(player.parent, player.assets, files)
		local Breaks = world.load("roblox/client/Breaks")
		world.load("roblox/client/Pace").BUDGET = 1e-9
		local recovered, seen, fails = 0, 0, true
		app.recover = function()
			recovered += 1
		end
		app.between = function()
			seen += 1
		end
		app:addListener({
			update = function()
				Breaks.slice()
				Breaks.slice()
				if fails then
					error("a wrong turn")
				end
			end,
		})
		for _ = 1, 30 do
			app:step(FRAME, true)
		end
		assert.equal(#world.warnings, 1)
		assert.truthy(string.find(world.warnings[1], "a wrong turn", 1, true) ~= nil)
		assert.truthy(recovered >= 5 and recovered < 30, tostring(recovered))
		assert.equal({ seen, app.failures }, { 30, recovered })
		fails = false
		for _ = 1, 10 do
			app:step(FRAME, true)
		end
		assert.equal(app.failures, 0)
		-- A player is told of the screen's frames, not of the game's.
		for _ = 1, 125 do
			app:step(FRAME, true)
		end
		assert.near(app.graphics:getFramesPerSecond(), 60, 1)
		Threads.setRest(nil)
		Threads.setSlice(nil)
		Threads.setBeside(nil)
	end,

	["an event means what the player saw as it came, and each is heard once"] = function()
		local player = players.setup()
		local world = player.world
		local input = world.load("roblox/client/host/HostInput").new(player.parent)
		local eye: any, through = nil, {}
		input.sees = function(): any
			return eye
		end
		input.through = function(seen: any, event: () -> ())
			table.insert(through, seen)
			event()
		end
		local heard: { string } = {}
		local function push(name: string)
			input:push(function()
				table.insert(heard, name)
				if name == "opens" then
					-- What it brings about belongs to the next frame.
					push("later")
				end
			end)
		end
		push("a")
		eye = { x = 1 }
		push("opens")
		eye = nil
		push("b")
		input:process()
		assert.equal({ heard, through }, { { "a", "opens", "b" }, { { x = 1 } } } :: any)
		input:process()
		assert.equal(heard, { "a", "opens", "b", "later" })
		input:process()
		assert.equal(#heard, 4)
	end,
}

return keep({ Core, Vars }, tests)
