--!strict
-- Rodustry: original file (GPL-3.0).
-- What each function gains by native code, and what that costs in bytes, in one of the bench's worlds. It runs in native-falls.cpp's host
-- (native-choose.luau, which puts several scenes together).
--
-- The world is there twice in one process: once interpreted, and once with native code everywhere. They take the same ticks in turns, and
-- the host looks at what runs, ten times a millisecond. So a function's time is there for both, over the same work, whatever the machine
-- does meanwhile. A function that the compiler puts in place of a call counts for its caller, and so does what C does for one.
--
-- It prints a line for each function, by tabs: "function", file, line, name, ms a tick interpreted, ms a tick native, bytes. Before them the
-- modules: "module", file, bytes of code with the helpers that each module has once, bytes of data. After them the
-- calls: "call", file, line and name of the caller, the same of whom it calls, and how often in a tick.
local host: any, arguments: { string } = ...
-- Microseconds between two looks.
local EVERY = 100

local loader: any
local tools: any
local function given(side: string): { [string]: any }
	return {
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
				return host.load(source, `{side}|{options.debugName}`, options.codegenEnabled, false)
			end,
		},
		["@lune/serde"] = {
			decode = function(_format: string, text: string): any
				return tools("tools/json").decode(text)
			end,
		},
	}
end
-- Each side has its own loader, since the loader takes Lune's own from its `require`.
local function make(side: string, kind: string): (path: string) -> any
	local own = given(side)
	loader = host.load(`local require = ...; {host.readFile("bench/loader.luau")}`, "bench/loader.luau", false, false)(
		function(name: string): any
			return own[name]
		end
	)
	return loader.new(kind, nil, own)
end
tools = make("tools", "none")

local path = arguments[1]
local ticks = assert(tonumber(arguments[2]), "how many ticks")
if string.find(path, "/", 1, true) == nil then
	path = `bench/scenarios/{path}`
end

type Side = { name: string, world: any, scenario: any, length: number, took: number }
local function start(name: string, kind: string): Side
	local load = make(name, kind)
	local scenario = load(path)
	local world = scenario.start(scenario.seed)
	load("src/api").settleClasses()
	return { name = name, world = world, scenario = scenario, length = scenario.length or 1, took = 0 }
end
local sides = { start("none", "none"), start("native", "native") }

local function step(side: Side, at: number)
	side.scenario.act(side.world, at)
	side.world:step(side.length, side.length)
end

local warm = sides[1].scenario.warm
for at = 1, warm do
	for _, side in sides do
		step(side, at)
	end
end
host.sample(true, EVERY)
for at = warm + 1, warm + ticks do
	for turn = 0, 1 do
		local side = sides[(at + turn) % 2 + 1]
		local began = os.clock()
		step(side, at)
		side.took += os.clock() - began
	end
end
host.sample(false)
-- Who calls whom goes by the interpreted side, in the ticks after those. It runs some twenty times slower for that.
local counted = math.max(1, ticks // 20)
host.step(function()
	for at = warm + ticks + 1, warm + ticks + counted do
		step(sides[1], at)
	end
end)
for at = warm + ticks + 1, warm + ticks + counted do
	step(sides[2], at)
end
assert(sides[1].world:hash() == sides[2].world:hash(), "the two sides played another game")

type Row =
	{ file: string, line: number, name: string, none: number, native: number, bytes: number, instructions: number }
local rows: { [string]: Row } = {}
local order: { string } = {}
local function row(file: string, name: string, line: number): Row
	local key = `{file}:{line}:{name}`
	local found = rows[key]
	if found == nil then
		found = { file = file, line = line, name = name, none = 0, native = 0, bytes = 0, instructions = 0 }
		rows[key] = found
		table.insert(order, key)
	end
	return found
end
local counts: { [string]: number } = { none = 0, native = 0 }
local function split(source: string): (string, string)
	local side, file = string.match(source, "^=?(%l+)|(.*)$")
	return side or "", file or source
end
host.samples(function(source: string, name: string, line: number, _helper: string)
	local side, file = split(source)
	if counts[side] ~= nil then
		counts[side] += 1
		(row(file, name, line) :: any)[side] += 1
	end
end)
host.sizes(function(source: string, code: number, data: number)
	local _, file = split(source)
	print(`module\t{file}\t{code}\t{data}`)
end, function(source: string, name: string, line: number, bytes: number, instructions: number)
	local _, file = split(source)
	local found = row(file, name, line)
	found.bytes += bytes
	found.instructions += instructions
end)
-- The loader puts a line of its own before a module's first, so each is one less in its file.
-- From looks to milliseconds a tick, by what each side took in all.
local each: { [string]: number } = {}
for _, side in sides do
	each[side.name] = side.took * 1000 / ticks / counts[side.name]
	print(`side\t{side.name}\t{side.took * 1000 / ticks}\t{counts[side.name]}`)
end
for _, key in order do
	local r = rows[key]
	print(
		`function\t{r.file}\t{r.line - 1}\t{r.name}\t{r.none * each.none}\t{r.native * each.native}\t{r.bytes}\t{r.instructions}`
	)
end
host.calls(
	function(
		fromFile: string,
		fromName: string,
		fromLine: number,
		file: string,
		name: string,
		line: number,
		count: number
	)
		local fromSide, from = split(fromFile)
		local side, to = split(file)
		if fromSide == "none" and side == "none" then
			print(`call\t{from}\t{fromLine - 1}\t{fromName}\t{to}\t{line - 1}\t{name}\t{count / counted}`)
		end
	end
)
