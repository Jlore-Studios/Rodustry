--!strict
-- Rodustry: original file (GPL-3.0).
-- A long game in a large sector on a server, whose one player does nothing: what grows in it, for each half minute (docs/lanes/longsector.md).
--
--   lune run tools/bases/long [--minutes 7] [--every 30] [--length 3] [--as none|server|native] [--sector serpulo-27] [--rows 12]
--     [--keep build/late.campaign] [--from build/late.campaign]
--
-- For each `every` seconds of the game: ms an update on average, the middle one, that which 95 in 100 are within and the longest, over the bench's
-- fixed work too; how many buildings had an update and of which kinds; the units by team and kind; bullets, fires and puddles; how many fields of
-- ways are kept and how many tiles wait in them; the heap, and what was allocated. And the world's hash, which is the same in every run with the
-- same length and minutes, however it is compiled. `length` is how many ticks pass in an update.
--
-- --keep writes the campaign after the last of them, and --from goes on with one (start.luau), as battle and pair do too: so what is dear late in a game can
-- be asked again and again in a minute.
--
-- `lune run tools/bases/battle --units 0 --settle <ticks> --length 3 --by kind|function|wakes|nothing` looks closer at one of its minutes.
local fs = require("@lune/fs")
local process = require("@lune/process")
local loader = require("../../bench/loader")
local start = require("./start")
local stats = require("../../bench/stats")

local options: { [string]: string } = {
	minutes = "7",
	every = "30",
	length = "3",
	as = "none",
	sector = "serpulo-27",
	rows = "12",
	from = "",
	keep = "",
}
do
	local i = 1
	while i <= #process.args do
		local name = string.match(process.args[i], "^%-%-(%l+)$")
		if name == nil or options[name] == nil then
			print(`long: no option {process.args[i]}`)
			process.exit(2)
		end
		options[name :: string] = process.args[i + 1]
		i += 2
	end
end
local function number(name: string): number
	return assert(tonumber(options[name]), `--{name} takes a number`)
end
local length, rows = number("length"), number("rows")

local load = loader.new(options.as :: any)
local pulse: () -> number = loader.new("none")("bench/pulse")

-- "name count, ...", the most first.
local function list(counts: { [string]: number }, per: number, most: number): string
	local names = {}
	for name in counts do
		table.insert(names, name)
	end
	table.sort(names, function(a, b): boolean
		return if counts[a] == counts[b] then a < b else counts[a] > counts[b]
	end)
	local out = {}
	for i = 1, math.min(most, #names) do
		table.insert(out, string.format("%s %.0f", names[i], counts[names[i]] / per))
	end
	return table.concat(out, ", ")
end
local function add(counts: { [string]: number }, name: string)
	counts[name] = (counts[name] or 0) + 1
end

local host = load("tests/hostcampaign")
host.closing(function()
	local world = start(load, host, options.sector, options.from)
	local Groups, Vars = load("src/core/gen/Groups"), load("src/core/Vars")
	local Fire, Puddle = load("src/core/entities/Fire"), load("src/core/entities/Puddle")
	local builds = Groups.build
	local part = number("every") * 60 // length

	for at = 1, number("minutes") * 60 // number("every") do
		local took, pulses = {}, {}
		local awake, all, looks = {}, 0, 0
		local allocated, held = 0, gcinfo()
		for update = 1, part do
			local began = os.clock()
			world:step(length, length)
			table.insert(took, (os.clock() - began) * 1000)
			local now = gcinfo()
			allocated += math.max(now - held, 0)
			held = now
			if update % 10 == 0 then
				table.insert(pulses, pulse())
			end
			if update % math.max(part // 6, 1) == 0 then
				-- not in the time
				looks += 1
				local idle, items = builds.idle, builds.array.items
				for place = 1, builds:size() do
					if idle.untils[place] <= idle.clock then
						all += 1
						add(awake, items[place].block.name)
					end
				end
				held = gcinfo()
			end
		end
		local speed = stats.percentile(pulses, 0.5)
		local units: { [string]: number } = {}
		for _, unit in Groups.unit do
			add(units, `{unit.team.name}'s {unit.type.name}`)
		end
		local fires, puddles = 0, 0
		for _, entity in Groups.all do
			local class = getmetatable(entity)
			fires += if class == Fire then 1 else 0
			puddles += if class == Puddle then 1 else 0
		end
		local fields, waiting = 0, 0
		for _, field in Vars.pathfinder.threadList do
			fields += 1
			waiting += field.frontier.size
		end
		print(
			string.format(
				"%4.1f min %6.1f ms (%4.1f, %5.1f, %5.1f), pulses %5.1f (%.2f ms). %d of %d awake. %d units, %d bullets, %d fires, %d puddles. %d fields, %d tiles wait. %.0f MB, made %.1f MB a s",
				at * number("every") / 60,
				stats.mean(took),
				stats.percentile(took, 0.5),
				stats.percentile(took, 0.95),
				stats.percentile(took, 1),
				stats.mean(took) / speed,
				speed,
				all / looks,
				builds:size(),
				Groups.unit:size(),
				Groups.bullet:size(),
				fires,
				puddles,
				fields,
				waiting,
				gcinfo() / 1024,
				allocated / 1024 / number("every")
			)
		)
		print(`      awake: {list(awake, looks, rows)}`)
		print(`      units: {list(units, 1, 40)}`)
		print(`      {world:hash()}`)
	end
	if options.keep ~= "" then
		fs.writeFile(options.keep, buffer.tostring(world:saveCampaign()))
	end
	world:close()
end)()
