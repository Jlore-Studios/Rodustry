--!strict
-- Rodustry: original file (GPL-3.0).
-- Which functions a server should have as native code, when Roblox allows only so much of it (bench/README.md). On x64 Linux:
--
--   lune run bench/native-choose measure [scene ...]   what each function gains and costs (native-gain.luau), into build/worth. Four minutes
--   lune run bench/native-choose [--rows 60]           the functions by what they are worth for each byte, and what so many MB give
--   lune run bench/native-choose mark --mb 2           writes @native before those that fit into so many MB, and takes every other one away
--
-- Measure again after a mark, or after any change to src/core: the functions are known by their lines.
--
-- **Calls count too.** A call from native code to native code takes some 13 ns, any other 21 to 33: more than between two functions that are
-- both interpreted, when native code is called from outside. So what one function is worth hangs on who calls it and whom it calls, and the
-- list is made from its end: all is native at first, as it was measured, and then goes, one by one, what is missed least for its bytes.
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
	{ name = "landings", path = "tools/bases/landings", ticks = 1, weight = 0.4 },
} :: { { name: string, path: string?, ticks: number, weight: number, env: { [string]: string }? } }
-- What a call over the border takes longer than one within native code beyond what the two functions' own times have, in ns: into native
-- code, and out of it.
local INTO, OUT = 14, 6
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
	-- What is lost while the other one is interpreted and this one native, in the same unit: a call from it, and a call to it.
	callers: { [Function]: number },
	callees: { [Function]: number },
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

type Step = { one: Function, bytes: number, lost: number }

-- All functions, and the bytes of each module that aren't a function's.
local function read(): ({ Function }, { [string]: number })
	local by: { [string]: Function } = {}
	local all: { Function } = {}
	local modules: { [string]: number } = {}
	local weights = 0
	for _, scene in SCENES do
		weights += scene.weight
	end
	local function find(file: string, line: string, name: string): Function
		local key = `{file}:{line} {name}`
		local found = by[key]
		if found == nil then
			found = {
				key = key,
				file = file,
				line = tonumber(line) :: number,
				name = name,
				bytes = 0,
				gains = table.create(#SCENES, 0),
				gain = 0,
				callers = {},
				callees = {},
			}
			by[key] = found
			table.insert(all, found)
		end
		return found
	end
	for i, scene in SCENES do
		local interpreted = 0
		local inside: { [string]: number } = {}
		for _, line in string.split(fs.readFile(`{FOLDER}/{scene.name}.tsv`), "\n") do
			local words = string.split(line, "\t")
			if words[1] == "side" and words[2] == "none" then
				interpreted = tonumber(words[3]) :: number
			elseif words[1] == "module" then
				inside[words[2]] = (tonumber(words[3]) :: number) + (tonumber(words[4]) :: number)
			elseif words[1] == "function" then
				local one = find(words[2], words[3], words[4])
				local bytes = tonumber(words[7]) :: number
				inside[one.file] = (inside[one.file] or 0) - bytes
				one.bytes = math.max(one.bytes, bytes)
				local gain = ((tonumber(words[5]) :: number) - (tonumber(words[6]) :: number)) / interpreted * 100
				one.gains[i] += gain
				one.gain += gain * scene.weight / weights
			elseif words[1] == "call" then
				local from, to = find(words[2], words[3], words[4]), find(words[5], words[6], words[7])
				if from ~= to then
					-- from ns a tick to 100ths of it
					local each = (tonumber(words[8]) :: number) * 1e-4 / interpreted * scene.weight / weights
					to.callers[from] = (to.callers[from] or 0) + each
					from.callees[to] = (from.callees[to] or 0) + each
				end
			end
		end
		for file, bytes in inside do
			modules[file] = math.max(modules[file] or 0, bytes)
		end
	end
	return all, modules
end

-- The functions in the order in which they are taken away, the least missed for its bytes first, with the bytes that are left after each,
-- and all bytes and the whole gain before the first.
local function rank(): ({ Step }, number, number)
	local all, modules = read()
	local native: { [Function]: boolean } = {}
	local bytes: { [string]: number } = {}
	local whole = 0
	for _, one in all do
		if one.bytes > 0 then
			native[one] = true
			bytes[one.file] = (bytes[one.file] or modules[one.file] or 0) + one.bytes
			whole += one.gain
		end
	end
	local sum = 0
	for _, own in bytes do
		sum += round(own)
	end
	local first = sum

	-- What is lost if it goes, as things stand.
	local missed: { [Function]: number } = {}
	for one in native do
		local lost = one.gain
		for from, each in one.callers do
			lost += each * (if native[from] then OUT else -INTO)
		end
		for to, each in one.callees do
			lost += each * (if native[to] then INTO else -OUT)
		end
		missed[one] = lost
	end
	local left: { Function } = {}
	local inside: { [string]: number } = {}
	local steps: { Step } = {}
	for _, one in all do
		if native[one] == nil then
			continue
		elseif one.gain == 0 and next(one.callers) == nil and next(one.callees) == nil then
			-- It never ran. These are nine in ten, and go first.
			native[one] = nil
			local before = bytes[one.file]
			bytes[one.file] = before - one.bytes
			sum -= round(before) - round(before - one.bytes)
			table.insert(steps, { one = one, bytes = sum, lost = 0 })
		else
			table.insert(left, one)
			inside[one.file] = (inside[one.file] or 0) + 1
		end
	end
	for file, own in bytes do
		if inside[file] == nil then
			sum -= round(own)
		end
	end
	table.sort(left, function(a, b)
		return a.key < b.key
	end)

	while #left > 0 do
		local at, least = 1, math.huge
		for i, one in left do
			-- The last of a module takes its page with it.
			local value = missed[one]
				/ (one.bytes + (if inside[one.file] == 1 then PAGE / 2 + modules[one.file] else 0))
			if value < least then
				at, least = i, value
			end
		end
		local one = left[at]
		left[at] = left[#left]
		table.remove(left)
		native[one] = nil
		inside[one.file] -= 1
		local before = bytes[one.file]
		bytes[one.file] = before - one.bytes
		sum -= round(before) - (if inside[one.file] == 0 then 0 else round(before - one.bytes))
		table.insert(steps, { one = one, bytes = sum, lost = missed[one] })
		-- Each neighbor that stays native has one more over the border.
		for from, each in one.callers do
			if native[from] then
				missed[from] -= each * (INTO + OUT)
			end
		end
		for to, each in one.callees do
			if native[to] then
				missed[to] -= each * (INTO + OUT)
			end
		end
	end
	return steps, first, whole
end

local function show(rows: number)
	local steps, first, whole = rank()
	print(
		string.format(
			"Native code everywhere is %.1f MB and takes %.1f in 100 off a tick, by the scenes' weights\n",
			first / 1e6,
			whole
		)
	)
	print("  worth    bytes  sum MB  off a tick  function")
	-- From the last that went, which is worth most. Its bytes are what was there before it went.
	local gain = whole
	for _, step in steps do
		gain -= step.lost
	end
	local marks = { 0.5, 1, 1.5, 2, 2.5, 3, 4, 8 }
	local lines: { string } = {}
	local files: { [string]: boolean }, count = {}, 0
	local gains = table.create(#SCENES, 0)
	local function mark(functions: number)
		local parts: { string } = {}
		for at in SCENES do
			table.insert(parts, string.format("%8.1f", gains[at]))
		end
		return string.format(" %9d %7d %10.1f %s", functions, count, gain, table.concat(parts))
	end
	for i = #steps, 1, -1 do
		local step = steps[i]
		local bytes = if i > 1 then steps[i - 1].bytes else first
		while marks[1] ~= nil and bytes > marks[1] * 1e6 do
			table.insert(lines, string.format("%5.1f", table.remove(marks, 1) :: number) .. mark(#steps - i))
		end
		gain += step.lost
		if not files[step.one.file] then
			files[step.one.file] = true
			count += 1
		end
		for at in SCENES do
			gains[at] += step.one.gains[at]
		end
		if #steps - i < rows then
			print(
				string.format("%7.3f %8d %7.3f %11.2f  %s", step.lost, step.one.bytes, bytes / 1e6, gain, step.one.key)
			)
		end
	end
	table.insert(lines, "  all" .. mark(#steps))
	local names: { string } = {}
	for _, scene in SCENES do
		table.insert(names, string.format("%8s", string.sub(scene.name, 1, 7)))
	end
	print("\nBy scene without what calls over the border cost")
	print(`   MB functions modules off a tick {table.concat(names)}`)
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
			elseif string.match(line, "^%s*function%(") then
				-- stylua takes the attribute apart from an argument that has its line for itself.
				print(`left out, since stylua can't lay it out: {lines[at]}`)
			else
				local changed, count = string.gsub(line, "%f[%w_]function%(", "@native function(")
				if count ~= 1 then
					error(`{lines[at]} isn't on a line of its own. Was src changed since it was measured?`, 0)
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
	local steps, _, whole = rank()
	local chosen: { [string]: { [number]: string } } = {}
	local last, count = 0, 0
	for _, step in steps do
		if last > 0 then
			chosen[step.one.file] = chosen[step.one.file] or {}
			chosen[step.one.file][step.one.line] = step.one.key
			count += 1
			continue
		end
		whole -= step.lost
		if step.bytes <= megabytes * 1e6 then
			last = step.bytes
		end
	end
	each("src", function(path)
		local before = fs.readFile(path)
		local after = marked(before, chosen[path] or {})
		if after ~= before then
			fs.writeFile(path, after)
		end
	end)
	print(string.format("%d functions, %.2f MB, %.1f in 100 off a tick", count, last / 1e6, whole))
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
