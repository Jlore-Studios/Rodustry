--!strict
-- Rodustry: original file (GPL-3.0).
-- Counts the roundings of the modules that bench/loader loads after install(), Num.f32's and those of a module's own f32, and the calls
-- of the rest of Num.
local loader = require("../../bench/loader")
local luau = require("@lune/luau")

local count = {}

local on = false
-- By the source and line that asked, and by whether it called Num's or its own.
local calls: { [string]: number } = {}
local own: { [string]: number } = {}
local places: { [string]: { [number]: string } } = {}

-- `level` is how far up the function that asked is.
local function note(where: { [string]: number })
	local source, line = debug.info(4, "sl")
	local lines = places[source]
	if lines == nil then
		lines = {}
		places[source] = lines
	end
	local place = lines[line]
	if place == nil then
		place = `{source}:{line}`
		lines[line] = place
	end
	where[place] = (where[place] or 0) + 1
end

local function noteCall()
	if on then
		note(calls)
	end
end

local function noteOwn()
	if on then
		note(own)
	end
end

-- The rest of Num, by its functions' names and by who asks.
local others: { [string]: { [string]: number } } = {}
local function noteOther(name: string)
	if on then
		local by = others[name]
		if by == nil then
			by = {}
			others[name] = by
		end
		note(by)
	end
end

local OTHERS = { "idiv", "imod", "int32", "toInt", "min", "max", "roundLong" }
local ONE = "return vector%.create%((%w+), 0%)%.x"

function count.install()
	loader.run = function(file: string, text: string, _native: boolean, names: { string }, values: { any }): any
		local which = if string.find(file, "java/Num.luau", 1, true) then "ROUNDCALL" else "ROUNDOWN"
		text = string.gsub(text, ONE, `{which}() return vector.create(%1, 0).x`)
		if which == "ROUNDCALL" then
			for _, name in OTHERS do
				text = string.gsub(text, `(function Num%.{name}%b(): number)`, `%1 ROUNDOTHER("{name}") `)
			end
		end
		local all = { table.unpack(names) }
		table.insert(all, "ROUNDCALL")
		table.insert(all, "ROUNDOWN")
		table.insert(all, "ROUNDOTHER")
		local given = { table.unpack(values, 1, #names) }
		given[#names + 1], given[#names + 2], given[#names + 3] = noteCall, noteOwn, noteOther
		local source = `--!strict\nlocal {table.concat(all, ", ")} = ...; {text}`
		-- level 1 puts no function in another's place
		local chunk: any = luau.load(
			luau.compile(source, { optimizationLevel = 1, debugLevel = 1 }),
			{ debugName = file, codegenEnabled = false }
		)
		return chunk(table.unpack(given, 1, #all))
	end
end

function count.start()
	table.clear(calls)
	table.clear(own)
	table.clear(others)
	on = true
end

function count.stop()
	on = false
end

function count.print(updates: number, rows: number, by: string)
	local all: { [string]: { number } } = {}
	local sums = { 0, 0 }
	for i, where in { calls, own } do
		for place, times in where do
			local key = place
			if by == "file" then
				key = string.match(place, "([^:]*):%d+$") or place
			end
			all[key] = all[key] or { 0, 0 }
			all[key][i] += times
			sums[i] += times
		end
	end
	local order: { string } = {}
	for key in all do
		table.insert(order, key)
	end
	table.sort(order, function(a, b)
		local x, y = all[a][1] + all[a][2], all[b][1] + all[b][2]
		return x > y or (x == y and a < b)
	end)
	print(
		string.format(
			"an update has %.0f roundings: %.0f calls of Num.f32, %.0f of a module's own f32",
			(sums[1] + sums[2]) / updates,
			sums[1] / updates,
			sums[2] / updates
		)
	)
	-- what ways.luau has for one on the container that this was written on
	print(string.format("at 32 and 13 ns that is %.2f ms", (sums[1] * 32 + sums[2] * 13) / updates / 1e6))
	for i = 1, math.min(rows, #order) do
		local row = all[order[i]]
		print(string.format("%8.1f %8.1f  %s", row[1] / updates, row[2] / updates, order[i]))
	end
	for _, name in OTHERS do
		local rest: { { place: string, times: number } } = {}
		local sum = 0
		for place, times in others[name] or {} do
			sum += times
			table.insert(rest, { place = place, times = times })
		end
		table.sort(rest, function(a, b)
			return a.times > b.times or (a.times == b.times and a.place < b.place)
		end)
		print(string.format("Num.%s %.0f calls", name, sum / updates))
		for i = 1, math.min(6, #rest) do
			print(string.format("%17.1f  %s", rest[i].times / updates, rest[i].place))
		end
	end
end

-- For tools/frame/meter, in place of a profiler: counts the frames that it measures.
function count.asProfiler(meter: any): any
	local frames, frame = 0, meter.frame
	meter.frame = function(seconds: number)
		frames += 1
		frame(seconds)
	end
	return {
		rows = {},
		start = function()
			frames = 0
			count.start()
		end,
		stop = function()
			count.stop()
			count.print(frames, 60, "file")
		end,
	}
end

return count
