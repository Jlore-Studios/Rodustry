--!strict
-- Rodustry: original file (GPL-3.0).
-- What the native code of a server's tick does. It runs in a host of its own (native-falls.cpp) and not in Lune, which can't tell:
--
--   sh bench/native-falls.sh hex [ticks]                where native code leaves for the interpreter, by function and line
--   sh bench/native-falls.sh hex [ticks] time           where the time goes: native code, the interpreter, or a helper of the VM's
--   sh bench/native-falls.sh hex [ticks] time Duct,LegsComp   and what these modules take for each 100 of all the others
--   UNITS=400 sh bench/native-falls.sh crowd 60 spent                everything interpreted: each function's own time, and with what it calls
--   UNITS=400 sh bench/native-falls.sh crowd 60 spent MechComp.update,Weapon.update     the same of what these call
--
--   GROUPS='sent=NetServer.sync,Connections.send;legs=LegsComp.update' ... spent      and what groups of them take together, the outermost of a stack
--
-- The last three put no clock into the game, unlike the profile (Profiler), which takes a small function for three times what it is. They look
-- at the stack of calls five times a millisecond. Run nothing else meanwhile. A scene may be a path, as tools/bullets/heavy.
--
-- A native function stands on guesses: that `a + b` adds numbers, that `t.x` is a table's field. Where one is wrong it leaves, and
-- the interpreter does the rest of that call, loops included. That is an exit, and nothing else tells of it. There should be next to none.
-- A fallback is milder: one operation is done the long way, by some 30 ns, as when a field is the class's and not the object's, or when two
-- tables are compared.
--
-- To judge a directive, hold the last form's number before it to the one after. Both are of one process, so what makes a whole
-- process faster or slower, up to 6 in 100 with native code, isn't in it.
local host: any, arguments: { string } = ...
local ROWS = 40
local spent = arguments[3] == "spent"

local loader: any
local load: (path: string) -> any
local given: { [string]: any } = {
	["@lune/fs"] = { readFile = host.readFile, isFile = host.isFile, isDir = host.isDir },
	["@lune/process"] = {
		args = {},
		cwd = ".",
		env = setmetatable({}, {
			__index = function(_, name: string): string?
				return host.env(name)
			end,
		}),
	},
	["@lune/luau"] = {
		-- The host compiles as it loads.
		compile = function(source: string): string
			return source
		end,
		load = function(source: string, options: any): any
			return host.load(source, options.debugName, options.codegenEnabled, arguments[3] ~= "time")
		end,
	},
	["@lune/serde"] = {
		decode = function(_format: string, text: string): any
			return load("tools/json").decode(text)
		end,
	},
}
loader = host.load(`local require = ...; {host.readFile("bench/loader.luau")}`, "bench/loader.luau", false, false)(
	function(name: string): any
		return given[name]
	end
)
load = loader.new(if spent then "none" else "server", nil, given)

local scene: string = arguments[1]
local scenario = load(
	if scene == "crowd" then "bench/crowd" elseif string.find(scene, "/") then scene else `bench/scenarios/{scene}`
)
local ticks = tonumber(arguments[2]) or 60
local world = scenario.start(scenario.seed)
load("src/api").settleClasses()

local function play(from: number, to: number)
	for tick = from, to do
		scenario.act(world, tick)
		world:step()
	end
end

-- The keys of a table of numbers, the largest first.
local function sorted(of: { [string]: number }): { string }
	local keys: { string } = {}
	for key in of do
		table.insert(keys, key)
	end
	table.sort(keys, function(a, b): boolean
		return if of[a] ~= of[b] then of[a] > of[b] else a < b
	end)
	return keys
end

-- A module's name from the port's root.
local function short(file: string): string
	return (string.gsub(string.gsub(file, "^=", ""), "^src/core/", ""))
end

local function printTimes()
	host.sample(true)
	local began = os.clock()
	play(scenario.warm + 1, scenario.warm + ticks)
	local took = (os.clock() - began) / ticks * 1000
	host.sample(false)

	local kinds: { [string]: number }, functions: { [string]: number } = {}, {}
	local modules: { [string]: number }, interpreted: { [string]: number } = {}, {}
	local count = 0
	host.samples(function(file: string, name: string, line: number, helper: string)
		count += 1
		local module = short(file)
		-- The interpreter's loop is the one function of the VM's that nothing exports, so it has the name of what is before it.
		local kind = if helper == "" then "native code" elseif helper == "main" then "the interpreter" else helper
		kinds[kind] = (kinds[kind] or 0) + 1
		modules[module] = (modules[module] or 0) + 1
		local key = `{module}:{line} {name}`
		functions[key] = (functions[key] or 0) + 1
		if kind == "the interpreter" then
			interpreted[module] = (interpreted[module] or 0) + 1
		end
	end)
	print(string.format("%s: %.2f ms a tick, %d samples. %s", arguments[1], took, count, world:hash()))
	local asked = arguments[4]
	if asked ~= nil then
		local these = 0
		for _, name in string.split(asked, ",") do
			for module, hits in modules do
				if string.match(module, "([^/]+)%.luau$") == name then
					these += hits
				end
			end
		end
		print(string.format("these take %.2f for each 100 of all the others", these / (count - these) * 100))
		return
	end
	for _, part in
		{
			{ title = "By what ran", of = kinds },
			{ title = "By module", of = modules },
			{ title = "By function", of = functions },
			{ title = "The interpreter's part, by module", of = interpreted },
		}
	do
		print(`\n{part.title}, in 100 of the time:`)
		for i, key in sorted(part.of) do
			if i > ROWS then
				break
			end
			print(string.format("%6.1f  %s", part.of[key] / count * 100, key))
		end
	end
end

-- "=src/core/entities/comp/MechComp.luau:46 update" as "MechComp.update:46"
local function plain(name: string): string
	local file, line, own = string.match(name, "([^/]+)%.luau:(%d+) (.*)$")
	return if file ~= nil then `{file}.{own}:{line}` else name
end

local function printSpent()
	host.sample(true, true)
	local began = os.clock()
	play(scenario.warm + 1, scenario.warm + ticks)
	local took = (os.clock() - began) / ticks * 1000
	host.sample(false)

	local under: { [string]: boolean } = {}
	for _, name in string.split(arguments[4] or "", ",") do
		under[name] = true
	end
	local count, own: { [string]: number }, whole: { [string]: number } = 0, {}, {}
	local plains: { [string]: string } = {}
	local all = 0
	local groups: { [string]: string }, grouped: { [string]: number } = {}, {}
	for _, group in string.split(host.env("GROUPS") or "", ";") do
		local title, names = string.match(group, "^(.-)=(.*)$")
		if title ~= nil and names ~= nil then
			grouped[title] = 0
			for _, name in string.split(names, ",") do
				groups[name] = title
			end
		end
	end
	host.stacks(function(text: string)
		all += 1
		local names = string.split(text, "\n")
		local last = #names
		if next(groups) ~= nil then
			for i = last, 1, -1 do
				plains[names[i]] = plains[names[i]] or plain(names[i])
				local title = groups[(string.gsub(plains[names[i]], ":%d+$", ""))]
				if title ~= nil then
					grouped[title] += 1
					break
				end
			end
		end
		if arguments[4] ~= nil then
			last = 0
			for i, name in names do
				plains[name] = plains[name] or plain(name)
				if under[(string.gsub(plains[name], ":%d+$", ""))] then
					last = i
					break
				end
			end
			if last == 0 then
				return
			end
		end
		count += 1
		local seen: { [string]: boolean } = {}
		for i = 1, last do
			local name = plains[names[i]] or plain(names[i])
			plains[names[i]] = name
			if i == 1 then
				own[name] = (own[name] or 0) + 1
			end
			if not seen[name] then
				seen[name] = true
				whole[name] = (whole[name] or 0) + 1
			end
		end
	end)
	print(
		string.format(
			"%s: %.2f ms a tick, %d samples, %.2f ms of it here. %s",
			scene,
			took,
			all,
			took * count / all,
			world:hash()
		)
	)
	for _, title in sorted(grouped) do
		print(string.format("%8.3f  %5.1f in 100  %s", took * grouped[title] / all, grouped[title] / all * 100, title))
	end
	for _, part in { { title = "with what it calls", of = whole }, { title = "its own", of = own } } do
		print(`\n{part.title}, ms a tick:`)
		for i, key in sorted(part.of) do
			if i > (tonumber(host.env("ROWS")) or 70) then
				break
			end
			print(string.format("%8.3f  %s", took * part.of[key] / all, key))
		end
	end
end

type Row = { name: string, exits: number, falls: number, blocks: number, lines: { [string]: number } }

local function printFalls()
	-- By file and line
	local rows: { [string]: Row } = {}
	local function count(sign: number)
		host.counts(function(kind: number, file: string, name: string, defined: number, line: number, hits: number)
			local key = `{short(file)}:{defined} {name}`
			local row: Row = rows[key]
			if row == nil then
				row = { name = key, exits = 0, falls = 0, blocks = 0, lines = {} }
				rows[key] = row
			end
			local each = hits * sign / ticks
			-- Luau's CodeGenCounter
			if kind == 1 then
				row.blocks += each
			elseif kind == 2 then
				row.falls += each
				row.lines[tostring(line)] = (row.lines[tostring(line)] or 0) + each
			elseif kind == 3 then
				row.exits += each
				row.lines[`exit {line}`] = (row.lines[`exit {line}`] or 0) + each
			end
		end)
	end
	count(-1)
	play(scenario.warm + 1, scenario.warm + ticks)
	count(1)

	local exits: { [string]: number }, falls: { [string]: number } = {}, {}
	local allExits, allFalls, allBlocks = 0, 0, 0
	for key, row in rows do
		allExits += row.exits
		allFalls += row.falls
		allBlocks += row.blocks
		exits[key] = if row.exits >= 0.5 then row.exits else nil
		falls[key] = if row.falls >= 0.5 then row.falls else nil
	end
	print(
		string.format(
			"%s, a tick: %.0f blocks of code, %.0f fallbacks, %.0f exits. %s",
			arguments[1],
			allBlocks,
			allFalls,
			allExits,
			world:hash()
		)
	)
	for title, of in { ["By exits"] = exits, ["By fallbacks"] = falls } do
		print(`\n{title}, a tick:\n   exits   falls   blocks`)
		for i, key in sorted(of) do
			if i > ROWS then
				break
			end
			local row = rows[key]
			local told: { string } = {}
			for j, line in sorted(row.lines) do
				if j <= 6 and row.lines[line] >= 0.5 then
					table.insert(told, string.format("%s: %.0f", line, row.lines[line]))
				end
			end
			print(
				string.format(
					"%8.0f %7.0f %8.0f  %s (%s)",
					row.exits,
					row.falls,
					row.blocks,
					row.name,
					table.concat(told, ", ")
				)
			)
		end
	end
end

play(1, scenario.warm)
if arguments[3] == "time" then
	printTimes()
elseif spent then
	printSpent()
else
	printFalls()
end
