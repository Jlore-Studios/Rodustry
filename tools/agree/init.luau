--!strict
-- Rodustry: original file (GPL-3.0).
-- Plays one world twice in one process, side by side: once with all that makes a server fast, and once plainly, each building, unit and bullet by its own
-- update. Every so many updates it holds all that the two have to each other (compare.luau), so the first difference names its building and its field.
--
--   lune run tools/agree map=default/fork minutes=3 length=2                 one of Mindustry's own maps
--   lune run tools/agree sector=serpulo-27 minutes=2 length=uneven           a sector, in a campaign that begins there
--   lune run tools/agree crowd=1 across=2 more=600 updates=1200              a world made at random (crowd.luau), with 600 orders at random
--   lune run tools/agree crowd=1..20 themes=flows,liquids                    twenty of them, of these themes of tools/parity/fuzz
--   lune run tools/agree fuzz=turrets2-7001 updates=300                      one of tools/parity/fuzz's worlds as it is
--
-- processors=1: world processors in each, which look at buildings, change them and set rules in the middle of an update.
-- pads=1: a sector gets landing pads around its core, and what other sectors send there.
-- revive=1: a map's ruins are the player's and work, are given a little of what they take now and then, and all of the map is open.
-- scenario=<file>: the world and the actions of a parity scenario.
-- length: ticks in an update, 1 to 4, or "uneven": another from one to the next, as on a server that is late now and then. minutes or updates: how long.
-- look: updates between two looks at everything (60). Between them the hash of both is taken every `hash` (10). after, until: looks after every update
-- from one to the other, to find the first that differs. more: orders at random, also to a map's own buildings. waves=1: waves come by the clock.
-- bursts=1: those orders come a few at a time to the same spot, one shortly after another.
-- save: both are saved after so many updates and go on from what was saved, again and again. glance: only the
-- quick one is saved, and goes on as if it hadn't been. without: what the plain one goes without, "rest,units,bullets,kept".
-- fresh=1: whom units and turrets find, and where moves end, is held to asking afresh as well.
-- eager=1: rests of the quick side end by the clock after a few ticks, and begin again when a building says once that it can.
-- net=0: the quick side goes without the net that has every rest looked at again from time to time (Idle's tidy), so a wake that somebody forgot shows
-- for good and not for a moment. For 2000 updates at most.
-- from=build/old: the plain one is another checkout (tools/before.sh) that plays as it was; what only one of them has isn't looked at. as: how both are compiled, "native" if not said, as the game is the same.
-- small=<file>: plays what shrink wrote.
-- shrink=<file>: makes the first that differs smaller, for `seconds` at most, and writes it there as JSON.
-- ignore: fields that may differ, as they are printed. quick=1 for both sides with everything, which finds what isn't the same game twice.
local fs = require("@lune/fs")
local process = require("@lune/process")
local compare = require("@self/compare")
local crowd = require("@self/crowd")
local run = require("@self/run")

local options: { [string]: string } = {
	map = "",
	sector = "",
	crowd = "",
	fuzz = "",
	small = "",
	themes = "",
	processors = "",
	pads = "",
	revive = "",
	scenario = "",
	across = "2",
	more = "0",
	bursts = "",
	mode = "survival",
	seed = "1",
	minutes = "",
	updates = "900",
	length = "1",
	look = "60",
	hash = "10",
	after = "",
	["until"] = "",
	waves = "",
	save = "0",
	glance = "0",
	without = "rest,units,bullets,kept",
	from = "",
	as = "native",
	ignore = "",
	fresh = "",
	eager = "",
	net = "1",
	quick = "",
	shrink = "",
	seconds = "240",
}
for _, arg in process.args do
	local name, value = string.match(arg, "^(%l+)=(.*)$")
	if name == nil or options[name] == nil then
		print(`agree: no option {arg}`)
		process.exit(2)
	end
	options[name :: string] = value :: string
end
local function number(name: string): number
	local value = assert(tonumber(options[name]), `{name} takes a number`)
	return value
end
local function set(text: string): { [string]: boolean }
	local out = {}
	for word in string.gmatch(text, "[^,]+") do
		out[word] = true
	end
	return out
end

local updates = if options.minutes ~= ""
	then math.floor(number("minutes") * 3600 / (if options.length == "uneven" then 1.75 else number("length")))
	else number("updates")

if options.net == "0" and updates > 2000 then
	print("agree: net=0 is for 2000 updates at most: no more of their lengths are kept")
	process.exit(2)
end

local settings: run.Settings = {
	updates = updates,
	length = if options.length == "uneven" then "uneven" else number("length"),
	look = number("look"),
	hash = number("hash"),
	after = tonumber(options.after),
	till = tonumber(options["until"]),
	save = number("save"),
	glance = number("glance"),
	more = number("more"),
	bursts = options.bursts ~= "",
	without = if options.quick ~= "" then {} else set(options.without),
	fresh = options.fresh ~= "",
	eager = options.eager ~= "",
	bare = options.net == "0",
	from = if options.from == "" then "" else `{options.from}/`,
	as = options.as,
	ignore = set(options.ignore),
	say = print,
}

local seeds = { number("seed") }
if options.crowd ~= "" then
	local first, last = string.match(options.crowd, "^(%d+)%.%.(%d+)$")
	seeds = {}
	for seed = tonumber(first or options.crowd) :: number, tonumber(last or options.crowd) :: number do
		table.insert(seeds, seed)
	end
end

local wrong = 0
for _, seed in seeds do
	local scene: any
	if options.small ~= "" then
		scene = (require("./json") :: any).decode(fs.readFile(options.small), { null = crowd.NULL })
		local orders = {}
		for _, one in scene.orders do
			orders[one.at] = orders[one.at] or {}
			table.insert(orders[one.at], one.what)
		end
		scene.orders = orders
		print(options.small)
	elseif options.fuzz ~= "" then
		local theme, own = string.match(options.fuzz, "^(.+)-(%d+)$")
		scene = crowd.make(tonumber(own) :: number, 1, nil, number("more"), updates, theme)
		print(options.fuzz)
	elseif options.scenario ~= "" then
		scene = crowd.make(seed, 1, nil, number("more"), updates, options.scenario)
		print(options.scenario)
	elseif options.crowd ~= "" then
		local themes = if options.themes == "" then nil else string.split(options.themes, ",")
		scene = crowd.make(
			seed,
			number("across"),
			themes,
			number("more"),
			updates,
			nil,
			options.processors ~= "",
			options.bursts ~= ""
		)
		print(`crowd {seed}: {scene.about}`)
	else
		local first: { any }, orders: any = {}, {}
		if options.pads ~= "" then
			first, orders = crowd.pads(seed, updates)
		end
		if options.revive ~= "" then
			table.insert(first, { ["do"] = "revived" })
			for at = 1, updates, 80 do
				orders[at] = orders[at] or {}
				table.insert(orders[at], { ["do"] = "stocked", most = 3 })
			end
		end
		scene = {
			map = if options.map == "" then nil else options.map,
			sector = if options.sector == "" then nil else options.sector,
			mode = options.mode,
			rules = if options.waves ~= "" then { waveTimer = true } else nil,
			seed = seed,
			first = first,
			orders = orders,
		}
		print(`{scene.map or scene.sector}, seed {seed}`)
	end
	local began = os.clock()
	local result = run.play(scene, settings)
	if result.at ~= nil then
		wrong += 1
		print(`  DIFFERS after update {result.at}{if result.good ~= nil then `, and not after {result.good}` else ""}:`)
		compare.print(result.compared :: any)
		if options.shrink ~= "" then
			local small, found = run.shrink(scene, settings, result, number("seconds"))
			compare.print(found.compared :: any)
			-- Orders by their update as a list, since JSON's keys are text.
			local orders = {}
			for at = 1, updates do
				for _, what in small.orders[at] or {} do
					table.insert(orders, { at = at, what = what })
				end
			end
			small.orders = orders
			fs.writeFile(options.shrink, (require("@lune/serde") :: any).encode("json", small, true))
			print(`  made smaller, in {options.shrink}`)
		end
	else
		print(string.format("  the same after %d updates, %.0f s. %s", updates, os.clock() - began, result.about))
	end
end
process.exit(if wrong > 0 then 1 else 0)
