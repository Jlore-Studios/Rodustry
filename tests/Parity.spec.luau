--!strict
-- Rodustry: original file (GPL-3.0).
-- The parity harness (tools/parity, parity/README.md): its comparison on made-up digests, and every committed
-- scenario run in the port against the digest real Mindustry wrote (parity/expected/). CI's parity job regenerates
-- parity/expected/ from Java and fails if it changed.
--
-- The scenarios run in a process of their own, since a game takes over the port's globals (Vars, Events, the content),
-- which the specs beside this one set up for themselves.

local fs = require("@lune/fs")
local process = require("@lune/process")
local Vars = require("../src/core/Vars")
local assert = require("./assert")
local coverage = require("../tools/parity/coverage")
local digest = require("../tools/parity/digest")
local json = require("../tools/json")
local lib = require("../tools/parity/lib")

local SCENARIO: lib.Scenario = {
	map = { width = 8, height = 8, floor = "stone" },
	rules = { waves = true, canGameOver = false },
	ticks = 2,
	sample = 1,
	metrics = { "wave", "wavetime" },
}

local function wavetimeDigest(wavetimes: { number }): lib.Digest
	local samples = {}
	for i, w in wavetimes do
		table.insert(samples, { tick = i - 1, wave = 1, wavetime = w })
	end
	return { scenario = "s", samples = samples }
end

local function names(dir: string, suffix: string): { string }
	local out = {}
	for _, file in fs.readDir(dir) do
		local name = string.match(file, "^(.+)" .. suffix .. "$")
		if name then
			table.insert(out, name)
		end
	end
	table.sort(out)
	return out
end

return {
	["compare passes equal digests and digests within tolerance"] = function()
		local java = wavetimeDigest({ 240, 239, 238 })
		assert.equal(lib.compare(SCENARIO, java, wavetimeDigest({ 240, 239, 238 }), {}), {})
		assert.equal(
			lib.compare(SCENARIO, java, wavetimeDigest({ 240, 239.0005, 238 }), { wavetime = { abs = 0.001 } }),
			{}
		)
	end,

	["compare names each difference"] = function()
		local java = wavetimeDigest({ 240, 239, 238 })
		local problems =
			lib.compare(SCENARIO, java, wavetimeDigest({ 240, 239.5, 238 }), { wavetime = { abs = 0.001 } })
		assert.equal(problems, { "tick 1: wavetime is 239 in Java, 239.5 in Luau" })
		problems = lib.compare(SCENARIO, java, wavetimeDigest({ 240, 239 }), {})
		assert.equal(problems, { "Java has 3 samples, Luau 2" })
	end,

	["a scenario's own tolerance overrides the file's"] = function()
		local scenario = table.clone(SCENARIO)
		scenario.tolerances = { wavetime = { abs = 1 } }
		local problems =
			lib.compare(scenario, wavetimeDigest({ 240 }), wavetimeDigest({ 240.5 }), { wavetime = { abs = 0 } })
		assert.equal(problems, {})
	end,

	["a relative tolerance grows with Java's value, whatever its sign"] = function()
		local tolerances = { wavetime = { abs = 0.5, rel = 0.01 } }
		local java = wavetimeDigest({ 200, -200, 0 })
		assert.equal(lib.compare(SCENARIO, java, wavetimeDigest({ 202.4, -202.4, 0.4 }), tolerances), {})
		assert.equal(lib.compare(SCENARIO, java, wavetimeDigest({ 202.6, -197.4, 0.6 }), tolerances), {
			"tick 0: wavetime is 200 in Java, 202.6 in Luau",
			"tick 1: wavetime is -200 in Java, -197.4 in Luau",
			"tick 2: wavetime is 0 in Java, 0.6 in Luau",
		})
	end,
	["compare goes into records, by place, with each metric's tolerance"] = function()
		local scenario = table.clone(SCENARIO)
		scenario.metrics = { "builds" }
		local function builds(records: { any }): lib.Digest
			return { scenario = "s", samples = { { tick = 0, builds = records } } }
		end
		local java = builds({
			{ at = "1,1", health = 40, items = { copper = 2 }, ids = { "copper", digest.NULL } },
			{ at = "2,1", health = 40, items = {} },
		})
		local tolerances = { builds = { abs = 0.01 }, ["builds.items"] = { abs = 0 } }
		local near = builds({
			{ at = "1,1", health = 40.001, items = { copper = 2 }, ids = { "copper" } },
			{ at = "2,1", health = 40, items = {} },
		})
		assert.equal(lib.compare(scenario, java, near, tolerances), {})
		local far = builds({
			{ at = "2,1", health = 41, items = { lead = 1 } },
			{ at = "3,1", health = 40 },
		})
		assert.equal(lib.compare(scenario, java, far, tolerances), {
			'tick 0: builds at 1,1: {at: "1,1", health: 40, ids: ["copper", null], items: {copper: 2}} in Java, not in Luau',
			"tick 0: builds at 2,1.health is 40 in Java, 41 in Luau",
			"tick 0: builds at 2,1.items.lead is null in Java, 1 in Luau",
			'tick 0: builds at 3,1: {at: "3,1", health: 40} in Luau, not in Java',
		})
		-- An item count a hundredth off is still wrong.
		local item = builds({
			{ at = "1,1", health = 40, items = { copper = 2.005 }, ids = { "copper" } },
			{ at = "2,1", health = 40, items = {} },
		})
		assert.equal(#lib.compare(scenario, java, item, tolerances), 1)
	end,

	["a scenario with something misspelled is refused, by name"] = function()
		local function refuses(change: { [string]: any }, why: string)
			local scenario = table.clone(SCENARIO) :: any
			for key, value in change do
				scenario[key] = value
			end
			assert.errors(function()
				lib.validate("s", scenario)
			end, why)
		end
		refuses({ metrics = { "waves" } }, [[unknown metric "waves"]])
		refuses({ action = {} }, [[unknown key "action"]])
		refuses({ map = { width = 8, height = 8, floor = "stone", blocks = {} } }, [[unknown map key "blocks"]])
		refuses({ map = { file = "default/fork", width = 8 } }, [[unknown map key "width"]])
		refuses({ map = { file = "default/fork" }, blocks = {} }, "a map's file brings its own blocks")
		refuses({ ticks = 0 }, "must be positive")
		refuses({ blocks = { { block = "duo", x = 1, y = 1, amo = {} } } }, [[unknown key "amo" in blocks]])
		refuses({ actions = { { tick = 1, ["do"] = "kill", x = 1, y = 1, block = "air" } } }, [[in a "kill" action]])
		refuses({ actions = { { tick = 1, ["do"] = "explode" } } }, [[no action "explode"]])
	end,

	["what the port can't run is a failure that names it, and pending only while it fails"] = function()
		local scenario = table.clone(SCENARIO)
		scenario.rules = { noSuchRule = 10 }
		assert.errors(function()
			lib.run("s", scenario)
		end, [[rule "noSuchRule" is not ported yet]])
		scenario.rules = { waves = 1 }
		assert.errors(function()
			lib.run("s", scenario)
		end, [[rule "waves" is a boolean, not a number]])

		-- The first wave waits twice the wave spacing, two minutes.
		local java = wavetimeDigest({ 14400, 14399, 14398 })
		assert.equal(lib.judge("s", SCENARIO, java, {}), { status = "ok", problems = {} })
		assert.equal(lib.judge("s", scenario, java, {}).status, "fail")
		scenario.pending = "a rule no one has written"
		local verdict = lib.judge("s", scenario, java, {})
		assert.equal(verdict.status, "pending")
		assert.truthy(string.find(verdict.problems[1], [[rule "waves"]], 1, true), verdict.problems[1])
		scenario.rules = SCENARIO.rules
		assert.equal(lib.judge("s", scenario, java, {}).status, "stale")
		assert.equal(lib.judge("s", SCENARIO, nil, {}).status, "fail")
		scenario.ticks = 0
		assert.equal(
			lib.judge("s", scenario, java, {}).status,
			"fail",
			"pending doesn't cover a scenario that is wrong"
		)
	end,

	["a scenario covers the blocks it probes and the AI that drives its units, where they change"] = function()
		local function build(name: string, health: number): any
			return { at = `{name},1`, block = name, health = health }
		end
		local function sample(tick: number, health: number, x: number): any
			return {
				tick = tick,
				builds = { build("duo", health), build("hail", health), build("wall", 5), build("lamp", tick) },
				unitList = { { ai = "CommandAI/MinerAI", x = x }, { ai = "GroundAI", x = 0 } },
			}
		end
		local classes =
			{ duo = "ItemTurret", hail = "ItemTurret", wall = "Wall", lamp = "LightBlock", ["arc"] = "PowerTurret" }
		local function report(samples: { any }, probe: any): any
			return coverage.report({ s = { scenario = { probe = probe }, java = { samples = samples } } }, classes)
		end
		local probe = { duo = {}, wall = {} }
		local moved = report({ sample(0, 9, 0), sample(1, 8, 1), sample(2, 7, 2) }, probe)
		assert.equal(moved.blocks, { ItemTurret = { "s" }, Wall = {}, PowerTurret = {} })
		assert.equal(moved.ai.MinerAI, { "s" })
		assert.equal(moved.ai.CommandAI, { "s" })
		assert.equal(moved.ai.GroundAI, {})
		assert.equal(coverage.missing(moved.blocks), { "PowerTurret", "Wall" })
		-- The first sample is before the first tick, so a change from it says nothing.
		local still = report({ sample(0, 9, 0), sample(1, 8, 1), sample(1, 8, 1) }, probe)
		assert.equal(still.blocks.ItemTurret, {})
		assert.equal(still.ai.MinerAI, {})
		-- Not probed, so not covered.
		assert.equal(
			report({ sample(0, 9, 0), sample(1, 8, 1), sample(2, 7, 2) }, { hail = {} }).blocks.ItemTurret,
			{ "s" }
		)
		assert.equal(report({ sample(0, 9, 0), sample(1, 8, 1), sample(2, 7, 2) }, {}).blocks.ItemTurret, {})
	end,

	["a run leaves no world behind, however it ends"] = function()
		local before = Vars.world
		lib.run("s", SCENARIO)
		assert.truthy(rawequal(Vars.world, before), "after a run")
		local broken: any = table.clone(SCENARIO)
		broken.rules = { noSuchRule = 1 }
		assert.errors(function()
			lib.run("s", broken)
		end, "noSuchRule")
		assert.truthy(rawequal(Vars.world, before), "after a run that errors")
	end,

	["a game starts afresh, whatever the one before it left behind"] = function()
		local blocks: { any } = {
			{ block = "core-shard", x = 40, y = 40 },
			{ block = "power-source", x = 6, y = 4 },
			{ block = "copper-wall", x = 9, y = 4, health = 10 },
			{ block = "copper-wall", x = 7, x2 = 13, y = 11, y2 = 17, team = "crux" },
			{ block = "copper-wall", x = 20, x2 = 35, y = 5, y2 = 20, team = "crux" },
		}
		for _, x in { 3, 6, 12 } do
			table.insert(blocks, { block = "regen-projector", x = x, y = 7, liquids = { hydrogen = 10 } })
		end
		local scenario: any = {
			map = { width = 48, height = 48, floor = "stone" },
			rules = { waves = false, canGameOver = false },
			blocks = blocks,
			actions = {
				{ tick = 1, ["do"] = "config", x = 6, y = 4, config = { points = { { -3, 3 }, { 0, 3 }, { 6, 3 } } } },
				-- what this one hits, and in which order, is told by what is to be rebuilt
				{ tick = 5, ["do"] = "areaDamage", team = "sharded", x = 10, y = 14, radius = 7, amount = 9000 },
				-- and this one hits more tiles than the map of them had room for
				{ tick = 8, ["do"] = "areaDamage", team = "sharded", x = 28, y = 12, radius = 12, amount = 9000 },
			},
			ticks = 12,
			sample = 1,
			metrics = { "builds", "plans", "rand" },
		}
		local first = lib.run("s", scenario)
		local samples = first.samples :: { any }
		assert.truthy(#samples[7].plans.crux >= 40, "the first blast takes walls down")
		assert.truthy(#samples[13].plans.crux >= 80, "and the second many more")
		assert.equal(lib.run("s", scenario), first)
	end,

	["every block class and AI type has a scenario that moves it"] = function()
		local digests = {}
		for _, name in names("parity/scenarios", "%.json") do
			digests[name] = {
				scenario = json.decode(fs.readFile(`parity/scenarios/{name}.json`)),
				java = json.decode(fs.readFile(`parity/expected/{name}.json`)),
			}
		end
		local report = coverage.report(digests, coverage.classes())
		assert.equal(coverage.missing(report.blocks), {})
		assert.equal(coverage.missing(report.ai), {})
	end,

	["every scenario has Java's digest, and the port agrees with it or is still pending"] = function()
		assert.equal(
			names("parity/expected", "%.json"),
			names("parity/scenarios", "%.json"),
			"parity/expected matches parity/scenarios"
		)
		local run = process.exec("lune", { "run", "tools/parity", "check" })
		assert.truthy(run.ok, `parity check:\n{run.stdout}{run.stderr}`)
	end,

	-- What the made-up worlds do is where a building that rests (docs/lanes/bases.md) might miss something. They agree with
	-- Java above, where buildings rest, and must with every building updated in every tick.
	["the made-up worlds agree with no building at rest too"] = function()
		local run = process.exec("lune", { "run", "tools/parity", "awake", "made-up-*", "teams-*" })
		assert.truthy(run.ok, `parity awake:\n{run.stdout}{run.stderr}`)
	end,
}
