--!strict
-- Rodustry: original file (GPL-3.0).
-- Steps of more than a tick (docs/API.md, World.step), which a server takes when it is late: what counts ticks counts all of
-- them, the rounds of Rodustry's own modes go as fast, and the same steps give the same game. That the game itself plays
-- them as Mindustry does is for parity (parity/scenarios/step-*).

local Api = require("../../src/api")
local Time = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")

local open: { any } = {}

local function closing(fn: () -> ()): () -> ()
	return function()
		local ok, err = pcall(fn :: any)
		for _, world in open do
			world:close()
		end
		table.clear(open)
		if not ok then
			error(err, 0)
		end
	end
end

local function create(options: any): any
	local world = Api.createWorld(options)
	table.insert(open, world)
	return world
end

-- A core, a drill that fills a turret by conveyor, and waves that come soon.
local function battle(): any
	return create({
		map = {
			width = 50,
			height = 50,
			ground = {
				{ x = 20, y = 20, x2 = 21, y2 = 21, overlay = "ore-copper" },
				{ x = 45, y = 5, overlay = "spawn" },
			},
			blocks = {
				{ block = "core-shard", x = 10, y = 10 },
				{ block = "mechanical-drill", x = 20, y = 20 },
				{ block = "conveyor", x = 22, y = 20 },
				{ block = "duo", x = 23, y = 20 },
			},
		},
		rules = { waveSpacing = 200, initialWaveSpacing = 30 },
		seed = 9,
	})
end

-- The ticks at which events of this type came.
local function when(events: { any }, kind: string): { number }
	local out = {}
	for _, event in events do
		if event.type == kind then
			table.insert(out, event.tick)
		end
	end
	return out
end

-- Each of these came at about the same tick with long steps as with short ones: `late` ticks later at most, or earlier.
local function near(long: { number }, short: { number }, late: number, what: string)
	assert.equal(#long, #short, what)
	for i, tick in long do
		assert.truthy(math.abs(tick - short[i]) <= late, `{what} {i}: {tick} and {short[i]}`)
	end
end

return {
	["a step is as many updates as its length makes of its ticks, and what is told counts ticks"] = closing(function()
		local world = battle()
		local updates = 0
		local function step(ticks: number?, length: number?): number
			local before = Vars.state.updateId
			world:step(ticks, length)
			updates += Vars.state.updateId - before
			return Vars.state.updateId - before
		end
		assert.equal(step(), 1)
		assert.equal(step(3), 3)
		assert.equal(world:status().tick, 4)
		assert.equal(step(4, 4), 1)
		assert.equal(world:status().tick, 8)
		-- The last takes what is left.
		assert.equal(step(10, 4), 3)
		assert.equal(world:status().tick, 18)
		assert.equal(step(0, 4), 0)
		assert.equal(step(2, 3), 1)
		assert.equal(world:status().tick, 20)
		assert.equal(world:status().waveCountdown, 10)
		assert.near(Vars.state.tick, 20, 1e-3)
		-- Then the first wave, in the step from 28 to 31.
		assert.equal(step(8), 8)
		world:events()
		world:step(3, 3)
		assert.equal(when(world:events(), "wave"), { 31 })
		-- What a player does between two steps comes in the last one's tick.
		world:join({ id = "1", name = "One" })
		assert.equal(when(world:events(), "joined"), { 31 })
	end),

	["a length that can't be is refused, and nothing runs"] = closing(function()
		local world = battle()
		for _, length in { 0, 5, 1.5, -1, "2" } :: { any } do
			assert.errors(function()
				world:step(4, length)
			end, "the length of an update")
		end
		assert.equal(world:status().tick, 0)
	end),

	["the intents and the steps, played again, give the same game, and other steps another"] = closing(function()
		-- What a host writes down: every step's arguments among the intents.
		type Entry = { step: { number }?, intent: any }
		local record: { Entry } = {}
		local world = battle()
		world:join({ id = "1", name = "One" })
		local function run(entry: Entry)
			table.insert(record, entry)
			if entry.step ~= nil then
				world:step(table.unpack(entry.step))
			else
				assert.truthy(world:apply("1", entry.intent))
			end
		end
		run({ step = { 60 } })
		run({ intent = { type = "sendChatMessage", message = "late" } })
		for i = 1, 60 do
			-- On time, then late by more and more, and on time again.
			local length = if i < 20 then 1 else i % 4 + 1
			run({ step = { length, length } })
			if i % 15 == 0 then
				run({
					intent = {
						type = "clientSnapshot",
						shooting = true,
						pointerX = 200,
						pointerY = i * 4,
						plans = { { x = 14 + i // 15, y = 14, block = "duo" } },
					},
				})
			end
		end
		run({ step = { 200, 4 } })
		run({ step = { 30 } })
		local hash, tick = world:hash(), world:status().tick
		world:close()

		local function again(change: (step: { number }) -> { number }): (string, number)
			local other = battle()
			other:join({ id = "1", name = "One" })
			for _, entry in record do
				if entry.step ~= nil then
					other:step(table.unpack(change(entry.step)))
				else
					other:apply("1", entry.intent)
				end
			end
			local got, at = other:hash(), other:status().tick
			other:close()
			return got, at
		end
		local same, at = again(function(step)
			return step
		end)
		assert.equal({ same, at }, { hash, tick } :: { any })
		-- As many ticks, one by one.
		local other, late = again(function(step)
			return { step[1] }
		end)
		assert.equal(late, tick)
		assert.truthy(other ~= hash)
	end),

	["a world doesn't know how long the last step of the one before it was"] = closing(function()
		local function played(): string
			local world = battle()
			world:step(100)
			local hash = world:hash()
			world:step(4, 4)
			assert.equal(Time.delta, 4)
			world:close()
			return hash
		end
		local first = played()
		assert.equal(played(), first)
	end),

	["Tower Defense goes as fast in long steps: its waves, its enemies' way and its rates"] = closing(function()
		local function play(length: number): ({ any }, any)
			local world = create({
				mode = "towerDefense",
				config = {
					core = "core-shard",
					-- It outlives all of them.
					coreDamage = 0.1,
					firstWave = 60,
					waveSpacing = 300,
					-- One at a time: those that walk together push each other about, once a step, as upstream's physics does.
					waves = { { unit = "dagger", begin = 0, amount = 1, max = 1 } },
				},
				maps = {
					{
						name = "Bend",
						width = 40,
						height = 30,
						floor = "stone",
						path = { { 5, 5 }, { 25, 5 }, { 25, 20 } },
						patches = {},
					},
				},
				seed = 5,
			})
			world:step(2400, length)
			local events, status = world:events(), world:status()
			assert.truthy(status.round.running)
			world:close()
			return events, status
		end
		local short, status = play(1)
		assert.truthy(#when(short, "coreReached") >= 5, "enemies get there")
		for length = 2, 4 do
			local long, after = play(length)
			assert.equal(after.tick, 2400)
			assert.equal(after.round.elapsed, status.round.elapsed)
			near(when(long, "wave"), when(short, "wave"), length, `waves at {length}`)
			-- The first starts at the same place. The spawner puts the others within some tiles of it by the game's Rand,
			-- which other steps draw from otherwise, and that is a second of their way.
			local came, had = when(long, "coreReached"), when(short, "coreReached")
			near({ came[1] }, { had[1] }, length, `the first arrival at {length}`)
			near(table.move(came, 1, 5, 1, {}), table.move(had, 1, 5, 1, {}), 65, `arrivals at {length}`)
		end
	end),

	["Hex PvP goes as fast in long steps: its timer, and who fell when"] = closing(function()
		for length = 1, 4 do
			local world = create({ mode = "hexPvp", config = { rings = 1, roundTicks = 600 }, seed = 3 })
			for _, id in { "1", "2", "3" } do
				world:join({ id = id, name = `Player {id}` })
			end
			world:step(299, length)
			assert.equal(world:status().round.left, 301)
			world:leave("2")
			world:step(301, length)
			local over: any = nil
			for _, event in world:events() do
				over = if event.type == "hexRoundOver" then event else over
			end
			assert.equal({ over.tick, over.reason, over.elapsed }, { 600, "timer", 600 } :: { any })
			assert.equal({ over.placements[3].player, over.placements[3].fell }, { "2", 299 } :: { any })
			-- The next round's ticks start over.
			world:startRound(4)
			assert.equal(when(world:events(), "roundStart"), { 0 })
			world:step(8, length)
			assert.equal(world:status().tick, 8)
			assert.equal(world:status().round.elapsed, 8)
			world:close()
		end
	end),
}
