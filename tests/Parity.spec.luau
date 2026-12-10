--!strict
-- Rodustry: original file (GPL-3.0).
-- The parity harness (tools/parity, parity/README.md): its comparison on made-up digests, and every committed
-- scenario run in the port against the digest real Mindustry wrote (parity/expected/). CI's parity job regenerates
-- parity/expected/ from Java and fails if it changed.

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local assert = require("./assert")
local lib = require("../tools/parity/lib")

local SCENARIO: lib.Scenario = {
	map = { width = 8, height = 8, floor = "stone" },
	rules = { waves = true, canGameOver = false },
	ticks = 2,
	sample = 1,
	metrics = { "wave", "wavetime" },
}

local function digest(wavetimes: { number }): lib.Digest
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
		local java = digest({ 240, 239, 238 })
		assert.equal(lib.compare(SCENARIO, java, digest({ 240, 239, 238 }), {}), {})
		assert.equal(lib.compare(SCENARIO, java, digest({ 240, 239.0005, 238 }), { wavetime = { abs = 0.001 } }), {})
	end,

	["compare names each difference"] = function()
		local java = digest({ 240, 239, 238 })
		local problems = lib.compare(SCENARIO, java, digest({ 240, 239.5, 238 }), { wavetime = { abs = 0.001 } })
		assert.equal(problems, { "tick 1: wavetime is 239 in Java, 239.5 in Luau" })
		problems = lib.compare(SCENARIO, java, digest({ 240, 239 }), {})
		assert.equal(problems, { "Java has 3 samples, Luau 2" })
	end,

	["a scenario's own tolerance overrides the file's"] = function()
		local scenario = table.clone(SCENARIO)
		scenario.tolerances = { wavetime = { abs = 1 } }
		local problems = lib.compare(scenario, digest({ 240 }), digest({ 240.5 }), { wavetime = { abs = 0 } })
		assert.equal(problems, {})
	end,

	["the port refuses what it can't run yet, by name"] = function()
		local scenario = table.clone(SCENARIO)
		scenario.metrics = { "units" }
		assert.errors(function()
			lib.run("s", scenario)
		end, "entity groups")
		scenario = table.clone(SCENARIO)
		scenario.rules = { unitCap = 10 }
		assert.errors(function()
			lib.run("s", scenario)
		end, [[rule "unitCap" is not ported yet]])
		scenario = table.clone(SCENARIO)
		scenario.map = { width = 8, height = 8, floor = "stone", blocks = {} } :: any
		assert.errors(function()
			lib.run("s", scenario)
		end, "no world")
	end,

	["every scenario has Java's digest, and the port agrees with it"] = function()
		local scenarios = names("parity/scenarios", "%.json")
		assert.equal(names("parity/expected", "%.json"), scenarios, "parity/expected matches parity/scenarios")
		local tolerances = serde.decode("json", fs.readFile("parity/tolerances.json")).metrics
		for _, name in scenarios do
			local scenario = serde.decode("json", fs.readFile(`parity/scenarios/{name}.json`))
			local java = serde.decode("json", fs.readFile(`parity/expected/{name}.json`))
			assert.none(lib.compare(scenario, java, lib.run(name, scenario), tolerances), `parity: {name}`)
		end
	end,
}
