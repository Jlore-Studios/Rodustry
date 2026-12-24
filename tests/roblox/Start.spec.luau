--!strict
-- Rodustry: original file (GPL-3.0).
-- A world takes seconds to make, and Roblox stops a script for good that runs some ten without a pause: the server rests as
-- it makes one, and what happens to the game meanwhile waits for the world.

local assert = require("../assert")
local Core = require("../../src/core/arc/Core")
local hosted = require("./hosted")
local keep = require("../keep")
local Threads = require("../../src/core/arc/util/Threads") :: any
local Vars = require("../../src/core/Vars") :: any

local setup = hosted.setup

-- Runs something of the place's in a thread of its own, as its script does. Returns whether it is done, and what it returned.
local function aside(run: () -> ...any): () -> (boolean, ...any)
	local out: any = nil
	local thread = coroutine.create(function()
		out = table.pack(run())
	end)
	local ok, problem = coroutine.resume(thread)
	assert.truthy(ok, tostring(problem))
	return function(): (boolean, ...any)
		if out == nil then
			return false
		end
		return true, table.unpack(out, 1, out.n)
	end
end

-- Beats until it is done, and returns how many it took.
local function count(it: hosted.Hosted, done: () -> (boolean, ...any)): number
	local beats = 0
	while not done() do
		it.beat(1)
		beats += 1
		assert.truthy(beats < 10000, "it is never done")
	end
	return beats
end

local function names(server: any): { string }
	local out = {}
	for _, player in server:players() do
		table.insert(out, player.name)
	end
	return out
end

-- The names of the events that the place hears.
local function hearing(options: any): { string }
	local heard: { string } = {}
	options.onEvent = function(event: any)
		table.insert(heard, if event.type == "world" then `world {event.round}` else event.type)
	end
	return heard
end

local function options(): any
	return { rounds = hosted.options }
end

return keep({ Core, Vars }, {
	["the server rests as it makes its first world, and then has one"] = function()
		setup(function(it)
			-- What Lune has yet to load would have the thread wait too.
			it.start(options()):stop()
		end)
		setup(function(it)
			it.look = 0.03
			local done = aside(function(): any
				return it.start(options())
			end)
			assert.equal(done(), false)
			-- Nothing is there for a client to find until the world is.
			assert.equal(#it.place.remotes.Intents.OnServerEvent.heard, 0)
			local ok = pcall(it.Server.start, options())
			assert.equal(ok, false)
			assert.truthy(count(it, done) > 10)
			it.look = 0
			-- A tick has no rests.
			Threads.rest()
			assert.equal(#it.place.remotes.Intents.OnServerEvent.heard, 1)
			it.enter("ana")
			it.beat(5)
			assert.equal(names(it.server), { "ana" })
			assert.truthy(it.server:status().tick > 0)
		end)
	end,

	["one that can't be is an error, and the place may start with another"] = function()
		setup(function(it)
			it.look = 0.03
			local bad = options()
			bad.rounds = function(): any
				local made = hosted.options()
				made.map.blocks = { { block = "no such", x = 1, y = 1 } }
				return made
			end
			local done = aside(function(): ...any
				return pcall(it.start, bad)
			end)
			count(it, done)
			local _, ok, problem = done()
			assert.equal(ok, false)
			assert.truthy(string.find(problem, "no such", 1, true), problem)
			Threads.rest()
			local again = aside(function(): any
				return it.start(options())
			end)
			count(it, again)
			assert.equal(it.server:status().number, 1)
		end)
	end,

	["who comes and who goes while the next world is made waits for it, and the game stands still"] = function()
		setup(function(it)
			local with = options()
			with.onLeave = function() end
			local heard = hearing(with)
			it.start(with)
			local ana, bo, cy = it.enter("ana"), it.enter("bo"), it.enter("cy")
			it.beat(5)
			assert.equal(#names(it.server), 3)
			table.clear(heard)
			table.clear(ana.packets)

			it.look = 0.03
			local done = aside(function(): any
				return it.server:nextRound()
			end)
			assert.equal(done(), false)
			-- Their clients know at once, and whoever comes hears that it takes a while.
			assert.equal(it.place.remotes.About:GetAttribute("Making"), true)
			local first = ana.read(ana.packets[1])
			assert.equal(first.call, "worldDataBegin")
			local status = aside(function(): any
				return it.server:status()
			end)
			-- A place writes what it gets over the save it has.
			assert.equal(it.server:save(), nil)
			local dora = it.enter("dora")
			it.leave(bo)
			cy.link:send({ type = "quit" })
			ana.link:send({ type = "clientSnapshot", x = 1 })
			it.beat(3)
			assert.equal({ done(), (status()) }, { false, false })
			assert.equal(it.server:save(), nil)
			assert.equal(heard, {})
			assert.equal(#dora.packets, 0)

			count(it, done)
			assert.equal({ done() }, { true, true })
			assert.equal(it.place.remotes.About:GetAttribute("Making"), false)
			it.look = 0
			it.beat(5)
			local _, stands = status()
			assert.equal(stands.number, 2)
			assert.equal(type(it.server:save()), "buffer")
			ana.link:send({ type = "connectConfirm" })
			dora.link:send({ type = "connectConfirm" })
			it.beat(5)
			assert.equal(names(it.server), { "dora", "ana" })
			assert.equal(heard[1], "world 2")
			assert.equal(it.warnings, {})
			assert.equal(it.server.runner.failure, nil)
		end)
	end,

	["an answer that comes meanwhile lets the player into the next world, once"] = function()
		setup(function(it)
			local with, asked, waiting = options(), 0, nil :: thread?
			with.mayEnter = function(): boolean
				asked += 1
				waiting = coroutine.running()
				coroutine.yield()
				return true
			end
			it.start(with)
			local ana = it.enter("ana")
			it.beat(2)
			for round = 2, 3 do
				it.look = 0.03
				local done = aside(function(): any
					return it.server:nextRound()
				end)
				assert.equal(done(), false)
				if round == 2 then
					coroutine.resume(waiting :: thread)
					assert.equal(it.server.game.loading ~= nil, true)
				end
				count(it, done)
				it.look = 0
				it.beat(2)
				ana.link:send({ type = "connectConfirm" })
				it.beat(2)
				assert.equal(names(it.server), { "ana" })
				assert.equal(asked, 1)
			end
			it.look = 0.03
			local bo = it.enter("bo")
			local done = aside(function(): any
				return it.server:nextRound()
			end)
			bo.link:enter({})
			count(it, done)
			it.look = 0
			it.beat(2)
			-- Once as they came, and once more as they asked again. No round after it does it anew.
			assert.equal(asked, 3)
			count(
				it,
				aside(function(): any
					return it.server:nextRound()
				end)
			)
			assert.equal(asked, 3)
			assert.equal(it.warnings, {})
		end)
	end,

	["a second round that is asked for meanwhile comes after the first"] = function()
		setup(function(it)
			local with = options()
			local heard = hearing(with)
			it.start(with)
			it.enter("ana")
			it.beat(5)
			it.look = 0.03
			local first = aside(function(): any
				return it.server:nextRound(hosted.options(), "First")
			end)
			local second = aside(function(): any
				return it.server:nextRound(hosted.options(), "Second")
			end)
			assert.equal({ first(), second() }, { false, false })
			count(it, first)
			assert.equal({ first() }, { true, true })
			assert.equal(second(), false)
			-- The clients hear of each that it takes a while.
			it.beat(3)
			assert.truthy(it.server.game.loading ~= nil)
			assert.equal(it.place.remotes.About:GetAttribute("Making"), true)
			count(it, second)
			assert.equal(it.place.remotes.About:GetAttribute("Making"), false)
			assert.equal({ second() }, { true, true })
			it.look = 0
			it.beat(3)
			local status = it.server:status()
			assert.equal({ status.number, status.map }, { 3, "Second" } :: { any })
			assert.equal({ heard[#heard - 1], heard[#heard] }, { "world 2", "world 3" })
			assert.equal(it.warnings, {})
		end)
	end,

	["after a fault of the game's there is nothing to save until the next world is whole, nor anything a stop breaks"] = function()
		for _, stops in { false, true } do
			setup(function(it)
				it.start(options())
				it.enter("ana")
				it.beat(5)
				local logic = Vars.logic
				local update = logic.update
				logic.update = function()
					error("a fault of the game's", 0)
				end
				it.look = 0.03
				it.beat(1)
				logic.update = update
				assert.truthy(it.server.game.loading ~= nil)
				assert.equal(it.server:save(), nil)
				if stops then
					local stopped = aside(function()
						it.server:stop()
					end)
					assert.equal(it.server:save(), nil)
					count(it, stopped)
					it.look = 0
					it.beat(3)
					assert.equal({ it.server:status(), it.server:save() }, {})
				else
					count(it, function(): boolean
						return it.server.game.loading == nil
					end)
					it.look = 0
					it.beat(3)
					assert.equal(it.server:status().number, 2)
					assert.equal(type(it.server:save()), "buffer")
				end
				assert.equal(#it.warnings, 1)
			end)
		end
	end,

	["if Roblox stops the script that makes the world each time, the place hears of it"] = function()
		setup(function(it)
			local with = options()
			local heard = hearing(with)
			it.start(with)
			it.enter("ana")
			it.beat(5)
			table.clear(heard)
			it.look = 0.03
			it.server.game.left = 1
			for tries = 1, 3 do
				it.beat(1)
				local making = it.server.game.loading
				assert.truthy(making ~= nil, `try {tries}`)
				assert.equal(heard, {})
				coroutine.close(making)
				assert.equal(it.server:save(), nil)
			end
			it.look = 0
			it.beat(1)
			assert.equal(heard, { "failed" })
			assert.truthy(string.find(it.server.runner.failure, "stopped", 1, true) ~= nil)
			it.beat(3)
			assert.equal(it.server:nextRound(), true)
			it.beat(1)
			assert.equal(it.server.runner.failure, nil)
			assert.truthy(it.server:status() ~= nil)
		end)
	end,

	["scripts that Roblox stops now and then, with rounds between them that go well, don't stop the game"] = function()
		setup(function(it)
			local with = options()
			local heard = hearing(with)
			it.start(with)
			it.enter("ana")
			it.beat(5)
			for time = 1, 4 do
				it.look = 0.03
				it.server.game.left = 1
				it.beat(1)
				local making = it.server.game.loading
				assert.truthy(making ~= nil, `time {time}`)
				coroutine.close(making)
				it.look = 0
				table.clear(heard)
				it.beat(5)
				assert.equal(table.find(heard, "failed"), nil, `time {time}`)
				assert.truthy(it.server:status() ~= nil)
				-- More than a minute of play.
				it.server.game.age = it.server.game.FAILED_EARLY
				it.beat(1)
			end
			assert.equal(it.server.runner.failure, nil)
		end)
	end,

	["a round that is over by itself has the next one made between the ticks"] = function()
		setup(function(it)
			local with = options()
			local heard = hearing(with)
			it.start(with)
			local ana = it.enter("ana")
			it.beat(5)
			it.server.game.left = 3
			it.look = 0.03
			it.beat(3)
			assert.equal(it.server.game.loading ~= nil, true)
			local beats = count(it, function(): boolean
				return not it.server.game.loading
			end)
			assert.truthy(beats > 5, tostring(beats))
			it.look = 0
			it.beat(2)
			ana.link:send({ type = "connectConfirm" })
			it.beat(2)
			assert.equal(it.server:status().number, 2)
			assert.equal(names(it.server), { "ana" })
			assert.truthy(table.find(heard, "world 2") ~= nil)
		end)
	end,

	["whoever stops asking for a round has it made all the same, and a stop waits for it"] = function()
		setup(function(it)
			it.start(options())
			local ana = it.enter("ana")
			it.beat(5)
			it.look = 0.03
			-- A thread that is never resumed is as one that the place cancels.
			local asking = coroutine.create(function()
				it.server:nextRound()
			end)
			coroutine.resume(asking)
			local stopped = aside(function()
				it.server:stop("Closing.")
			end)
			assert.equal((stopped()), false)
			table.clear(ana.packets)
			count(it, stopped)
			assert.equal(it.server.game.loading, nil)
			assert.equal(it.server:status(), nil)
			assert.equal(names(it.server), {})
			local reasons = {}
			for _, data in ana.packets do
				local packet = ana.read(data)
				if packet ~= nil and packet.call == "kick" then
					packet:handled()
					table.insert(reasons, packet.reason)
				end
			end
			assert.equal(reasons, { "Closing." })
			assert.equal(it.warnings, {})
		end)
	end,

	["if no world can be made any more, the place hears of it"] = function()
		setup(function(it)
			local with, broken = options(), false
			with.rounds = function(): any
				local made = hosted.options()
				-- The same table each time: the last round can't be played again either.
				if broken then
					made.map.blocks = { { block = "no such", x = 1, y = 1 } }
				end
				return made
			end
			local heard = hearing(with)
			it.start(with)
			it.enter("ana")
			it.beat(5)
			broken = true
			local last = it.server.game.given
			last.options.map.blocks = { { block = "no such", x = 1, y = 1 } }
			table.clear(heard)
			it.look = 0.03
			it.server.game.left = 1
			it.beat(1)
			-- One who goes before it is known is gone for good.
			local dora = it.enter("dora")
			it.leave(dora)
			count(it, function(): boolean
				return not it.server.game.loading
			end)
			it.look = 0
			it.beat(3)
			assert.equal(heard, { "failed" })
			assert.truthy(it.server.runner.failure ~= nil)
			assert.equal({ it.server:status(), it.server:save() }, {})
			assert.equal(names(it.server), {})
			-- Players come and go all the same.
			local ana, bo = it.server.game.seats[1].player, it.enter("bo")
			it.beat(3)
			assert.equal(it.server:setAppearance({ player = bo.player }, { skin = "x" }), false)
			assert.equal(it.server:letOut(ana, "Enough."), true)
			local cy = it.enter("cy")
			it.leave(cy)
			assert.equal(#it.server.game.seats, 2)
			-- With a world that can be, it goes on.
			broken = false
			local done = aside(function(): any
				return it.server:nextRound()
			end)
			count(it, done)
			it.beat(3)
			assert.truthy(it.server:status() ~= nil)
			assert.equal(it.server.runner.failure, nil)
			bo.link:send({ type = "connectConfirm" })
			it.beat(3)
			assert.equal(names(it.server), { "bo" })
		end)
	end,
})
