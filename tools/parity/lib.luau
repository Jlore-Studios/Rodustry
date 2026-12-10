--!strict
-- Rodustry: original file (GPL-3.0).
-- The Luau side of the parity harness (docs/PLAN.md, M2; parity/README.md): runs a scenario in the port and compares
-- its digest with the one real Mindustry wrote (tools/parity/ParityRun.java). Pure, so tests/Parity.spec.luau runs it.
--
-- The port runs a scenario the way ParityRun does: once, the launch (Vars.init() and one Logic); then for each
-- scenario logic.reset(), game time 0, a delta of 1, the scenario's rules, the map, logic.play(), and `ticks` updates,
-- with a digest at tick 0 and every `sample` ticks. A scenario that needs something the port doesn't have yet (a
-- metric, a rule, a map feature) is an error naming it, never a silent pass.
local Logic = require("../../src/core/core/Logic")
local Rules = require("../../src/core/game/Rules")
local Time = require("../../src/core/arc/util/Time")
local Vars = require("../../src/core/Vars")

local lib = {}

export type Scenario = {
	about: string?,
	map: { width: number, height: number, floor: string },
	rules: { [string]: any }?,
	ticks: number,
	sample: number,
	metrics: { string },
	tolerances: { [string]: Tolerance }?,
}

export type Tolerance = { abs: number?, rel: number? }

export type Sample = { [string]: any }

export type Digest = { scenario: string, samples: { Sample } }

-- What each metric reads in the port. ParityRun.METRICS has the same names; one the port can't read yet is listed
-- in NOT_YET with what it waits for.
local METRICS: { [string]: () -> any } = {
	wave = function()
		return Vars.state.wave
	end,
	wavetime = function()
		return Vars.state.wavetime
	end,
	enemies = function()
		return Vars.state.enemies
	end,
	updateId = function()
		return Vars.state.updateId
	end,
	gameOver = function()
		return Vars.state.gameOver
	end,
	time = function()
		return Time.time
	end,
}

local NOT_YET: { [string]: string } = {
	units = "the entity groups (M9)",
	buildings = "the entity groups (M4)",
	bullets = "the entity groups (M8)",
}

local MAP_KEYS = { width = true, height = true, floor = true }

local logic: Logic.Logic? = nil

-- ParityRun.launch(): once per process.
local function launch(): Logic.Logic
	if logic == nil then
		Vars.init()
		logic = Logic.new()
	end
	return logic :: Logic.Logic
end

-- Checks that the port can run `scenario`; errors naming the first thing it can't.
function lib.validate(name: string, scenario: Scenario)
	if type(scenario.map) ~= "table" or type(scenario.ticks) ~= "number" or type(scenario.sample) ~= "number" then
		error(`{name}: needs map, ticks and sample`, 0)
	end
	if scenario.ticks <= 0 or scenario.sample <= 0 then
		error(`{name}: ticks and sample must be positive`, 0)
	end
	for key in scenario.map do
		if not MAP_KEYS[key] then
			error(`{name}: the map's "{key}" is not supported yet: the port has no world (M4)`, 0)
		end
	end
	for _, metric in scenario.metrics do
		if NOT_YET[metric] then
			error(`{name}: metric "{metric}" needs {NOT_YET[metric]}`, 0)
		elseif not METRICS[metric] then
			error(`{name}: unknown metric "{metric}"`, 0)
		end
	end
	local defaults = Rules.new() :: any
	for key, value in scenario.rules or {} do
		if defaults[key] == nil then
			error(`{name}: rule "{key}" is not ported yet (src/core/game/Rules.luau)`, 0)
		elseif type(defaults[key]) ~= type(value) then
			error(`{name}: rule "{key}" is a {type(defaults[key])}, not a {type(value)}`, 0)
		end
	end
end

local function sample(tick: number, metrics: { string }): Sample
	local out: Sample = { tick = tick }
	for _, metric in metrics do
		out[metric] = METRICS[metric]()
	end
	return out
end

-- Runs `scenario` in the port and returns its digest.
function lib.run(name: string, scenario: Scenario): Digest
	lib.validate(name, scenario)
	local current = launch()

	current:reset()
	-- Each scenario starts at game time 0, whatever ran before it.
	Time.setInternalTime(0)
	Time.setDeltaProvider(function()
		return 1
	end)

	local rules = Rules.new() :: any
	for key, value in scenario.rules or {} do
		rules[key] = value
	end
	Vars.state.rules = rules

	-- Not yet ported: the world. A generated map of one floor has no tiles the ported loop reads.

	current:play()

	local samples = { sample(0, scenario.metrics) }
	for tick = 1, scenario.ticks do
		current:update()
		if tick % scenario.sample == 0 then
			table.insert(samples, sample(tick, scenario.metrics))
		end
	end
	return { scenario = name, samples = samples }
end

local function within(java: number, luau: number, tolerance: Tolerance?): boolean
	local abs = if tolerance and tolerance.abs then tolerance.abs else 0
	local rel = if tolerance and tolerance.rel then tolerance.rel else 0
	return math.abs(luau - java) <= abs + rel * math.abs(java)
end

-- The differences between Java's digest and the port's for `scenario`, at most `limit` (default 20). Empty when they
-- agree within the tolerances: `tolerances` from parity/tolerances.json, overridden by the scenario's own.
function lib.compare(
	scenario: Scenario,
	java: Digest,
	luau: Digest,
	tolerances: { [string]: Tolerance },
	limit: number?
): { string }
	local problems: { string } = {}
	local max = limit or 20
	local function problem(text: string)
		if #problems < max then
			table.insert(problems, text)
		end
	end

	if #java.samples ~= #luau.samples then
		problem(`Java has {#java.samples} samples, Luau {#luau.samples}`)
	end
	for i = 1, math.min(#java.samples, #luau.samples) do
		local j, l = java.samples[i], luau.samples[i]
		if j.tick ~= l.tick then
			problem(`sample {i}: Java is at tick {j.tick}, Luau at tick {l.tick}`)
			continue
		end
		for _, metric in scenario.metrics do
			local jv, lv = j[metric], l[metric]
			local tolerance = (scenario.tolerances and scenario.tolerances[metric]) or tolerances[metric]
			local same
			if type(jv) == "number" and type(lv) == "number" then
				same = within(jv, lv, tolerance)
			else
				same = jv == lv
			end
			if not same then
				problem(`tick {j.tick}: {metric} is {tostring(jv)} in Java, {tostring(lv)} in Luau`)
			end
		end
	end
	return problems
end

return lib
