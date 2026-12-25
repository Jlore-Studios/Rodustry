--!strict
-- Rodustry: original file (GPL-3.0).
-- Which functions a server should have as native code, when Roblox allows only so much of it (bench/README.md). On x64 Linux:
--
--   lune run bench/native-choose measure [scene ...]   what each function gains and costs (native-gain.luau), into build/worth. Four minutes
--   lune run bench/native-choose [--rows 60]           the functions by their gain for each byte, and how much of the whole so many MB have
--   lune run bench/native-choose mark --mb 2           writes @native before those that fit into so many MB, and takes every other one away
--
-- Measure again after a mark, or after any change to src/core: the functions are known by their lines.
--
-- A module with native code has it in pages of its own, so the first function of one costs what is left of its last page besides,
-- half a page on average, and the helpers that Luau puts in each. So the list is by the function's gain, but the sum has these in it.
local fs = require("@lune/fs")
local process = require("@lune/process") :: any

local FOLDER = "build/worth"
-- How much each scene counts, and for how many ticks it is measured. First the four that a server's 60 ticks are about, then what a
-- place sees now and then. Percents of each scene's own tick are added up, so a scene doesn't count more because it is slow.
local SCENES = {
	{ name = "tower40", ticks = 240, weight = 1 },
	{ name = "hex15", ticks = 240, weight = 1 },
	{ name = "fight", ticks = 180, weight = 1 },
	{ name = "sector27", path = "tools/bases/scenario", ticks = 100, weight = 1 },
	{ name = "serpulo", ticks = 100, weight = 0.5 },
	{ name = "logic", ticks = 120, weight = 0.25 },
	{ name = "ducts", ticks = 150, weight = 0.25 },
	{ name = "works", ticks = 100, weight = 0.25 },
	{ name = "factory", ticks = 150, weight = 0.25 },
	{
		name = "tanks",
		path = "bench/crowd",
		ticks = 100,
		weight = 0.25,
		env = { UNITS = "84", KINDS = "stell,locus,precept,merui,elude" },
	},
	{ name = "joining", path = "bench/joining", ticks = 20, weight = 0.15 },
	{ name = "landings", path = "tools/bases/landings", ticks = 1, weight = 0.1 },
} :: { { name: string, path: string?, ticks: number, weight: number, env: { [string]: string }? } }
-- Less than this in 100 of a tick, over all scenes, is within what the measure is off by, and no function is marked for it.
local LEAST = 0.004
local PAGE = 4096

type Function = {
	key: string,
	file: string,
	line: number,
	name: string,
	bytes: number,
	-- in 100 of each scene's interpreted tick
	gains: { number },
	gain: number,
}

local function round(bytes: number): number
	return math.ceil(bytes / PAGE) * PAGE
end

local function run(program: string, words: { string }, env: { [string]: string }?): any
	return process.exec(program, words, { env = env })
end

local function measure(names: { string })
	-- It builds the host, if there is none, and says no word.
	local built = run("sh", { "bench/native-falls.sh", "build" })
	if not built.ok then
		error(built.stderr, 0)
	end
	if not fs.isDir(FOLDER) then
		fs.writeDir(FOLDER)
	end
	for _, scene in SCENES do
		if #names > 0 and table.find(names, scene.name) == nil then
			continue
		end
		local env = table.clone(scene.env or {})
		env.PATH = process.env.PATH
		local result = run("build/luau/native-falls", { "gain", scene.path or scene.name, tostring(scene.ticks) }, env)
		if not result.ok then
			error(`{scene.name}: {result.stderr}{string.sub(result.stdout, 1, 400)}`, 0)
		end
		fs.writeFile(`{FOLDER}/{scene.name}.tsv`, result.stdout)
		local took: { [string]: string } = {}
		for side, ms in string.gmatch(result.stdout, "side\t(%l+)\t([%d%.]+)") do
			took[side :: string] = ms :: string
		end
		print(
			string.format(
				"%-9s %8.2f ms interpreted, %8.2f native",
				scene.name,
				tonumber(took.none) :: number,
				tonumber(took.native) :: number
			)
		)
	end
end

-- All functions with native code, the most gain for each byte first, and the bytes of each module that aren't a function's.
local function read(): ({ Function }, { [string]: number }, number)
	local by: { [string]: Function } = {}
	local all: { Function } = {}
	local modules: { [string]: number } = {}
	local weights = 0
	for i, scene in SCENES do
		weights += scene.weight
		local interpreted = 0
		local inside: { [string]: number } = {}
		for _, line in string.split(fs.readFile(`{FOLDER}/{scene.name}.tsv`), "\n") do
			local words = string.split(line, "\t")
			if words[1] == "side" and words[2] == "none" then
				interpreted = tonumber(words[3]) :: number
			elseif words[1] == "module" then
				inside[words[2]] = (tonumber(words[3]) :: number) + (tonumber(words[4]) :: number)
			elseif words[1] == "function" then
				local file, at, name = words[2], tonumber(words[3]) :: number, words[4]
				local bytes = tonumber(words[7]) :: number
				inside[file] = (inside[file] or 0) - bytes
				local key = `{file}:{at} {name}`
				local found = by[key]
				if found == nil then
					found = {
						key = key,
						file = file,
						line = at,
						name = name,
						bytes = bytes,
						gains = table.create(#SCENES, 0),
						gain = 0,
					}
					by[key] = found
					table.insert(all, found)
				end
				found.bytes = math.max(found.bytes, bytes)
				found.gains[i] += ((tonumber(words[5]) :: number) - (tonumber(words[6]) :: number)) / interpreted * 100
			end
		end
		for file, bytes in inside do
			modules[file] = math.max(modules[file] or 0, bytes)
		end
	end
	local whole = 0
	local out: { Function } = {}
	for _, each in all do
		for i, scene in SCENES do
			each.gain += each.gains[i] * scene.weight / weights
		end
		whole += each.gain
		if each.bytes > 0 and each.gain >= LEAST then
			table.insert(out, each)
		end
	end
	table.sort(out, function(a, b)
		local left, right = a.gain / a.bytes, b.gain / b.bytes
		return if left ~= right then left > right else a.key < b.key
	end)
	return out, modules, whole
end

-- Goes down the list and calls `each` with the bytes that all have so far, pages and helpers with them.
local function walk(list: { Function }, modules: { [string]: number }, each: (Function, number) -> boolean)
	local bytes: { [string]: number } = {}
	local sum = 0
	for _, one in list do
		local before = bytes[one.file]
		local after = (before or modules[one.file] or 0) + one.bytes
		local more = round(after) - round(before or 0)
		if each(one, sum + more) then
			sum += more
			bytes[one.file] = after
		end
	end
end

local function show(rows: number)
	local list, modules, whole = read()
	print(string.format("%d functions gain %.1f in 100 of a tick, by the scenes' weights\n", #list, whole))
	print("  gain    bytes  sum MB  sum of gains  function")
	local gain, i = 0, 0
	local marks = { 0.5, 1, 1.5, 2, 3, 4, 8 }
	local lines: { string } = {}
	local gains = table.create(#SCENES, 0)
	local files: { [string]: boolean }, count = {}, 0
	local function mark(size: number)
		local parts: { string } = {}
		for at in SCENES do
			table.insert(parts, string.format("%8.1f", gains[at]))
		end
		table.insert(lines, string.format("%5.1f %9d %7d %6.1f %s", size, i, count, gain, table.concat(parts)))
	end
	walk(list, modules, function(one, sum)
		while marks[1] ~= nil and sum > marks[1] * 1e6 do
			mark(table.remove(marks, 1) :: number)
		end
		i += 1
		gain += one.gain
		if not files[one.file] then
			files[one.file] = true
			count += 1
		end
		for at in SCENES do
			gains[at] += one.gains[at]
		end
		if i <= rows then
			print(string.format("%6.2f %8d %7.3f %13.2f  %s", one.gain, one.bytes, sum / 1e6, gain, one.key))
		end
		return true
	end)
	mark(math.huge)
	local names: { string } = {}
	for _, scene in SCENES do
		table.insert(names, string.format("%8s", string.sub(scene.name, 1, 7)))
	end
	print(`\n   MB functions modules   gain {table.concat(names)}`)
	print(table.concat(lines, "\n"))
end

-- The text of a module with @native before the functions that begin on these lines, and nowhere else.
local function marked(text: string, lines: { [number]: string }): string
	local out: { string } = {}
	for at, line in string.split(text, "\n") do
		if at <= 5 and string.match(line, "^%-%-!native%s*$") or string.match(line, "^%s*@native$") then
			continue
		end
		line = string.gsub(line, "@native function", "function")
		if lines[at] ~= nil then
			local indent = string.match(line, "^(%s*)function[%s]") or string.match(line, "^(%s*)local function[%s]")
			if indent ~= nil then
				table.insert(out, `{indent}@native`)
			else
				local changed, count = string.gsub(line, "%f[%w_]function%(", "@native function(")
				if count ~= 1 then
					print(`left out, for its line: {lines[at]}`)
				else
					line = changed
				end
			end
		end
		table.insert(out, line)
	end
	return table.concat(out, "\n")
end

local function each(folder: string, call: (path: string) -> ())
	for _, name in fs.readDir(folder) do
		local path = `{folder}/{name}`
		if fs.isDir(path) then
			each(path, call)
		elseif string.match(name, "%.luau$") then
			call(path)
		end
	end
end

local function mark(megabytes: number)
	local list, modules = read()
	local chosen: { [string]: { [number]: string } } = {}
	local last, gain, count = 0, 0, 0
	walk(list, modules, function(one, sum)
		if sum > megabytes * 1e6 then
			return false
		end
		last = sum
		gain += one.gain
		count += 1
		chosen[one.file] = chosen[one.file] or {}
		chosen[one.file][one.line] = one.key
		return true
	end)
	each("src", function(path)
		local before = fs.readFile(path)
		local after = marked(before, chosen[path] or {})
		if after ~= before then
			fs.writeFile(path, after)
		end
	end)
	print(string.format("%d functions, %.2f MB, %.1f in 100 of a tick", count, last / 1e6, gain))
end

local words = process.args
if words[1] == "measure" then
	measure(table.move(words, 2, #words, 1, {}))
elseif words[1] == "mark" and words[2] == "--mb" and tonumber(words[3]) ~= nil then
	mark(tonumber(words[3]) :: number)
elseif words[1] == nil or words[1] == "--rows" then
	show(tonumber(words[2]) or 60)
else
	print("native-choose: measure [scene ...], mark --mb <number>, or --rows <number>")
	process.exit(2)
end
