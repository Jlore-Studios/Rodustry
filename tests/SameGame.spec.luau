--!strict
-- Rodustry: original file (GPL-3.0).
-- The same seed and the same orders give the same game, whatever the process did before (CLAUDE.md, rule 2; Host.reset):
-- where Java goes by identity hashes, whose order is arbitrary. A server's second game comes after a first one, and a game
-- that is played again from its orders after others.
--
-- The games are scenarios as the parity harness runs them (parity/README.md), each compared with itself.
local Obj = require("../src/core/java/Obj")
local assert = require("./assert")
local lib = require("../tools/parity/lib")

local CORES = {
	{ block = "core-shard", x = 7, y = 22 },
	{ block = "core-shard", x = 52, y = 22, team = "crux" },
}

-- Runs it once, and then `again` times, each after more objects were hashed.
local function steady(scenario: any, again: number)
	local first = lib.run("same", scenario)
	for turn = 1, again do
		for _ = 1, turn do
			Obj.identityHashCode({})
		end
		assert.equal(lib.compare(scenario, first, lib.run("same", scenario), {}), {}, `run {turn + 1}`)
	end
end

return {
	["units find the same ways to one place, which some walk to and some swim"] = function()
		steady({
			seed = 6,
			map = {
				width = 60,
				height = 44,
				floor = "stone",
				tiles = {
					{ x = 19, x2 = 20, y = 0, y2 = 43, floor = "deep-water" },
					{ x = 39, x2 = 40, y = 0, y2 = 43, floor = "deep-water" },
				},
			},
			rules = { canGameOver = false, waves = false },
			blocks = {
				CORES[1],
				CORES[2],
				{ block = "surge-wall", x = 27, y = 4 },
				{ block = "door", x = 28, y = 15 },
				{ block = "container", x = 9, y = 39 },
				{ block = "mender", x = 30, y = 30 },
				{ block = "mender", x = 14, y = 29 },
				{ block = "battery", x = 25, y = 9 },
			},
			units = {
				{ type = "bryde", x = 42, y = 6, rotation = 102, team = "crux" },
				{ type = "locus", x = 17, y = 27, rotation = 99 },
				{ type = "dagger", x = 46, y = 36, rotation = 324, team = "crux" },
				{ type = "scepter", x = 12, y = 36, rotation = 268 },
				{ type = "merui", x = 14, y = 23, rotation = 100 },
			},
			actions = {
				{ tick = 101, ["do"] = "order", units = { 1 }, moveTo = { 45, 28 } },
				{ tick = 201, ["do"] = "order", units = { 1, 4, 3 }, queue = true, moveTo = { 45, 15 } },
			},
			ticks = 300,
			sample = 25,
			metrics = { "rand", "unitList" },
		}, 9)
	end,

	["an enemy that attacks at random goes for the same things, in a game without waves"] = function()
		local units = {}
		for i = 1, 6 do
			table.insert(units, { type = "dagger", x = 40, y = 6 * i, rotation = 180, team = "crux" })
		end
		steady({
			seed = 1,
			map = { width = 60, height = 44, floor = "stone" },
			rules = { canGameOver = false, waves = false, attackMode = true, randomWaveAI = true },
			blocks = {
				CORES[1],
				CORES[2],
				{ block = "combustion-generator", x = 30, y = 4, items = { coal = 1 } },
				{ block = "graphite-press", x = 20, y = 38, items = { coal = 3 } },
				{ block = "mender", x = 34, y = 22, items = { silicon = 3 } },
				{ block = "battery", x = 24, y = 12 },
			},
			units = units,
			ticks = 200,
			sample = 20,
			metrics = { "rand", "unitList" },
		}, 4)
	end,

	["an enemy with two cores under attack at once goes to defend the same one"] = function()
		local units = {}
		for i = 0, 2 do
			table.insert(units, { type = "dagger", x = 50, y = 28 + 2 * i, team = "crux" })
		end
		for i = 0, 2 do
			table.insert(units, { type = "dagger", x = 55 + i, y = 8 })
			table.insert(units, { type = "dagger", x = 55 + i, y = 50 })
		end
		steady({
			seed = 1,
			map = { width = 80, height = 60, floor = "stone" },
			rules = {
				canGameOver = false,
				waves = true,
				waveTimer = false,
				attackMode = true,
				teams = { crux = { rtsAi = true, rtsMinSquad = 1 } },
			},
			blocks = {
				{ block = "core-shard", x = 7, y = 30 },
				{ block = "core-shard", x = 60, y = 8, team = "crux" },
				{ block = "core-shard", x = 60, y = 50, team = "crux" },
			},
			units = units,
			ticks = 400,
			sample = 20,
			metrics = { "rand", "unitList" },
		}, 3)
	end,
}
