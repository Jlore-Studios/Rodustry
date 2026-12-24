--!strict
-- Rodustry: original file (GPL-3.0).
-- What a change saves in one of the bench's worlds: this checkout and another one, in one process, tick by tick in turn, as
-- tools/bases/pair does for a base.
--
--   lune run bench/pair build/before hex [--ticks 150] [--swap 1] [--opening 1] [--as server] [--against native]
--   UNITS=500 lune run bench/pair build/before crowd      a fight of any size (bench/crowd)
--   lune run bench/pair build/before tools/bullets/heavy    any other scene by its path: large turrets, lasers and shields
--
-- `build/before` is another checkout, inside of this one (docs/lanes/costs.md). The ticks after the opening are timed, and who comes first
-- alternates. Both have to have the same hash at the end. Which one is made first matters by a percent or two: `--swap 1` makes this one
-- first. `--opening 1` times the ticks of the opening too, where ways are searched for the first time. What a player feels as a stutter
-- is in the long ticks, so those are told as well: 95 and 99 in 100 ticks are within so many ms. Everything is interpreted, as in Studio. `--as server` compiles both sides as a Roblox server does, and `--against` the other
-- side alone in another way: `. hex --as server --against none` is what native code gives (`.` is this checkout). A pulse is a fixed work timed between the ticks (bench/pulse), about 0.94 ms in Studio on
-- the PC of docs/lanes/bases.md: a tick's 16 ms are some 17 of them.
local fs = require("@lune/fs")
local process = require("@lune/process")
local loader = require("./loader")
local stats = require("./stats")

local words: { string } = {}
local options: { [string]: number } = { ticks = 150, swap = 0, opening = 0 }
-- How each side is compiled (loader).
local kinds: { [string]: loader.Kind } = { as = "none" }
do
	local i = 1
	while i <= #process.args do
		local name = string.match(process.args[i], "^%-%-(%l+)$")
		if name == nil then
			table.insert(words, process.args[i])
		else
			i += 1
			if name == "as" or name == "against" then
				local kind = process.args[i]
				assert(kind == "server" or kind == "native" or kind == "none", `--{name} takes server, native or none`)
				kinds[name] = kind :: loader.Kind
			else
				assert(options[name], `no option --{name}`)
				options[name] = assert(tonumber(process.args[i]), `--{name} takes a number`)
			end
		end
		i += 1
	end
end
local folder, scenarioName = words[1], words[2]
if folder == nil or scenarioName == nil or not fs.isDir(`{folder}/src/core`) then
	print("pair takes the folder of another checkout, inside of this one, and a scenario")
	process.exit(2)
end

type Side = {
	name: string,
	step: (tick: number) -> (),
	hash: () -> string,
	stop: () -> (),
	times: { number },
	warm: number,
}

local function make(name: string, at: string, kind: loader.Kind): Side
	local load = loader.new(kind)
	local function own(path: string): any
		return load(at .. path)
	end
	-- `crowd` is none of the bench's own, which have a baseline. Neither is one by its path.
	local path = if string.find(scenarioName, "/") then scenarioName else `bench/scenarios/{scenarioName}`
	local scenario = own(if scenarioName == "crowd" then "bench/crowd" else path)
	local world = scenario.start(scenario.seed)
	own("src/api").settleClasses()
	return {
		name = name,
		warm = scenario.warm,
		times = {},
		step = function(tick: number)
			scenario.act(world, tick)
			world:step()
		end,
		hash = function(): string
			return world:hash()
		end,
		stop = function()
			scenario.stop(world)
		end,
	}
end

local pulse: () -> number = loader.new("none")("bench/pulse")
local pulses: { number } = {}
local before: Side, now: Side
local at = if folder == "." then "" else `{folder}/`
if options.swap ~= 0 then
	now = make("now", "", kinds.as)
	before = make("before", at, kinds.against or kinds.as)
else
	before = make("before", at, kinds.against or kinds.as)
	now = make("now", "", kinds.as)
end

local ratios: { number } = {}
local first = if options.opening ~= 0 then 0 else now.warm
for tick = 1, now.warm + options.ticks do
	for turn = 0, 1 do
		local side = if (tick + turn) % 2 == 0 then before else now
		local began = os.clock()
		side.step(tick)
		if tick > first then
			table.insert(side.times, (os.clock() - began) * 1000)
		end
	end
	if tick > first then
		table.insert(ratios, now.times[#now.times] / before.times[#before.times])
		table.insert(pulses, pulse())
	end
end
for _, side in { before, now } do
	print(
		string.format(
			"%-6s mean %.2f ms, the middle tick %.2f ms, %.1f pulses, 95 in 100 within %.2f, 99 within %.2f: %s",
			side.name,
			stats.mean(side.times),
			stats.percentile(side.times, 0.5),
			stats.percentile(side.times, 0.5) / stats.percentile(pulses, 0.5),
			stats.percentile(side.times, 0.95),
			stats.percentile(side.times, 0.99),
			side.hash()
		)
	)
end
print(
	string.format(
		"now takes %.3f of the time, by the middle one of the ratios, and %.3f by the means",
		stats.percentile(ratios, 0.5),
		stats.mean(now.times) / stats.mean(before.times)
	)
)
local same = before.hash() == now.hash()
before.stop()
now.stop()
if not same then
	print("ANOTHER WORLD")
	process.exit(1)
end
