--!strict
-- Rodustry: original file (GPL-3.0).
-- The benchmarks (bench/): the loader compiles and resolves modules as Roblox does, the numbers are right, and a scenario
-- plays the same every time. The worlds' hashes themselves are the bench's to hold (bench/baseline.json): a change of what
-- the game does changes them.
local fs = require("@lune/fs")

local Api = require("../src/api")
local assert = require("./assert")
local clients = require("../bench/clients")
local Core = require("../src/core/arc/Core")
local json = require("../tools/json")
local keep = require("./keep")
local loader = require("../bench/loader")
local Profiler = require("../bench/Profiler")
local stats = require("../bench/stats")
local tower = require("../bench/scenarios/tower")
local Vars = require("../src/core/Vars")

local function run(changes: { [string]: any }): stats.Run
	local out: any = {
		mean = 10,
		p95 = 20,
		worst = 30,
		over = 0,
		opening = 0,
		memory = 100,
		start = 1,
		buildings = 1,
		units = 1,
		hash = "a",
		speed = 50,
	}
	for field, value in changes do
		out[field] = value
	end
	return out
end

return keep({ Core, Vars }, {
	["a mean, a percentile and the share over the budget"] = function()
		local values = { 5, 1, 20, 4, 10 }
		assert.equal(stats.mean(values), 8)
		assert.equal(stats.percentile(values, 0.5), 5)
		assert.equal(stats.percentile(values, 0.8), 10)
		assert.equal(stats.percentile(values, 0.95), 20)
		assert.equal(stats.percentile(values, 1), 20)
		assert.equal(stats.over(values), 0.2)
		assert.equal(values, { 5, 1, 20, 4, 10 }, "the order stays")
	end,

	["of several runs, the one in the middle"] = function()
		local runs = { run({ mean = 9 }), run({ mean = 3 }), run({ mean = 5 }) }
		assert.equal(stats.median(runs).mean, 5)
		table.remove(runs, 1)
		assert.equal(stats.median(runs).mean, 3)
	end,

	["of the same ticks run twice, what each took at least"] = function()
		assert.equal(stats.least({ 5, 1, 20 }, { 4, 2, 20 }), { 4, 1, 20 })
	end,

	["a run fails on another world and on twice the time, by the machine's speed"] = function()
		local baseline = run({})
		assert.equal(stats.problem(run({ mean = 20 }), baseline), nil)
		assert.equal(stats.problem(run({ mean = 21 }), baseline), "takes 2.10 times as long as the baseline")
		assert.equal(stats.problem(run({ mean = 21, speed = 100 }), baseline), nil, "a machine half as fast")
		assert.equal(
			stats.problem(run({ hash = "b" }), baseline),
			"ended in the world b, not the baseline's a: the game plays another way"
		)
		assert.equal(stats.problem(run({}), nil), "has no baseline: lune run bench save")
	end,

	["the loader gives each module once, by any path, and init.luau its folder's parent"] = function()
		local load = loader.new("server")
		local Mathf = load("src/core/arc/math/Mathf")
		assert.truthy(Mathf ~= require("../src/core/arc/math/Mathf"), "its own copy")
		assert.truthy(Mathf == load("src/core/../core/arc/math/Mathf"), "the same module")
		assert.equal(Mathf.sinDeg(90), 1)
		assert.equal(load("src/api").upstream.MINDUSTRY_TAG, "v160.8")
		assert.errors(function()
			load("src/core/Nothing")
		end, "could not resolve child component")
	end,

	["the profiler counts calls and splits time between caller and callee"] = function()
		local profiler = Profiler.new()
		local module: any = { double = nil }
		function module.inner(x: number): (number, nil, number)
			return x, nil, x * 2
		end
		function module.outer(x: number): number
			local a, _, b = module.inner(x)
			return a + b
		end
		function module.fails()
			error("no")
		end
		profiler:watch("a/Module.luau", module)
		assert.equal(module.outer(1), 3)
		profiler:start()
		assert.equal(module.outer(2), 6)
		assert.equal(module.outer(3), 9)
		assert.equal({ module.inner(4) }, { 4, nil, 8 })
		pcall(module.fails)
		assert.equal(module.outer(5), 15)
		profiler:stop()
		module.outer(1)
		local calls: { [string]: number } = {}
		for _, row in profiler:top("total", 10) do
			calls[row.name] = row.calls
			assert.truthy(row.own <= row.total, `{row.name}'s own time is part of its total`)
		end
		assert.equal(calls, { ["Module.inner"] = 4, ["Module.outer"] = 3, ["Module.fails"] = 0 })
	end,

	["what a module keeps of another's functions has the same clock as they do"] = function()
		local profiler = Profiler.new()
		-- As QuadTree.sized.hitbox is HitboxComp.hitbox, and EntityCollisions.asksTeams another.
		local keeps: any = { kept = { hitbox = nil }, asks = nil, frozen = table.freeze({ hitbox = print }) }
		profiler:watch("a/Keeps.luau", keeps)
		local module: any = {}
		function module.hitbox() end
		keeps.kept.hitbox, keeps.asks = module.hitbox, module.hitbox
		profiler:watch("a/Module.luau", module)
		assert.truthy(keeps.kept.hitbox ~= module.hitbox, "it took the one without")
		profiler:start()
		profiler:stop()
		assert.truthy(keeps.kept.hitbox == module.hitbox, "in a table of the module")
		assert.truthy(keeps.asks == module.hitbox, "and in the module")
	end,

	["the wave of tower defense plays the same twice"] = function()
		local hashes = {}
		for i = 1, 2 do
			local world = tower.start(tower.seed)
			for tick = 1, 40 do
				tower.act(world, tick)
				world:step()
			end
			assert.truthy(world:status().units >= 40, "the wave is there")
			assert.truthy(tower.standing() > 400, "and so are the turrets")
			hashes[i] = world:hash()
			tower.stop(world)
		end
		assert.equal(hashes[1], hashes[2])
	end,

	["clients join late and are sent the same bytes twice"] = function()
		local results = {}
		for i = 1, 2 do
			local world = tower.start(tower.seed)
			local result = clients.measure(world, Api.readPacket, tower.act, 1)
			tower.stop(world)
			assert.equal(#result.joins, clients.COUNT)
			assert.truthy(result.world > 1000, "the world went over the wire")
			assert.equal(result.sync, 0, "nothing watched it")
			local sum = 0
			for _, sent in result.sent do
				sum += sent.bytes
			end
			assert.equal(sum, result.bytes)
			assert.equal(result.sent[1].name, "entitySnapshot")
			results[i] = { world = result.world, sent = result.sent }
		end
		assert.equal(results[1], results[2])
	end,

	["every scenario has a baseline"] = function()
		local baseline = json.decode(fs.readFile("bench/baseline.json"))
		for _, file in fs.readDir("bench/scenarios") do
			local name = string.match(file, "^(.+)%.luau$") :: string
			assert.truthy(baseline[name] ~= nil and baseline[name].hash ~= nil, `{name} has none: lune run bench save`)
		end
	end,
})
