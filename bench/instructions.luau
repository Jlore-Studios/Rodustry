--!strict
-- Rodustry: original file (GPL-3.0).
-- What the interpreter does in a server's update. It runs in a host of its own (instructions.cpp), whose Luau counts:
--
--   sh bench/instructions.sh fight [ticks]                 how many of each instruction an update has, and the reads of fields that go the long way
--   sh bench/instructions.sh fight [ticks] time            where the time goes, by instruction and by line. Run nothing else meanwhile
--   sh bench/instructions.sh fight [ticks] plain           what an update takes with nobody looking
--   ONLY=GETIMPORT sh bench/instructions.sh fight 40 time    the lines of one instruction alone
--   CALLED=Seq sh bench/instructions.sh fight              who calls the functions of a module
--   sh bench/instructions.sh serpulo-27 [ticks]            a campaign's sector, as tools/bases has it
--   sh bench/instructions.sh tools/bases/late [ticks]      any other scene by its path
--
-- The counts are the same in each run. The times are samples, two in a millisecond, which cost an update a tenth: go by the shares. An instruction
-- is given the wait for memory that isn't near, too, so one that reads along a large array between other work is dearer than by itself.
--
-- **The long way.** An instruction that reads a field remembers the slot where it was last. If it is there again, the read is some 7 ns. If
-- not, an object with a class is searched: itself, its class, and so on up. "own": it was in the object, in another slot, as when objects of
-- several kinds come by. "own, large": in one with over 256 slots, of which an instruction can remember 256. "up 2": in its class's parent.
-- "nil after 4": nowhere, and all four were searched.
local host: any, arguments: { string } = ...
local ROWS = tonumber(host.env("ROWS")) or 45

local loader: any
local load: (path: string) -> any
local given: { [string]: any } = {
	["@lune/fs"] = {
		readFile = host.readFile,
		isFile = host.isFile,
		isDir = host.isDir,
	},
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
			return host.load(source, options.debugName)
		end,
	},
	["@lune/serde"] = {
		decode = function(_format: string, text: string): any
			return load("tools/json").decode(text)
		end,
	},
}
loader = host.load(`local require = ...; {host.readFile("bench/loader.luau")}`, "bench/loader.luau")(
	function(name: string): any
		return given[name]
	end
)
load = loader.new("none", nil, given)

local scene: string = arguments[1]
local ticks = tonumber(arguments[2]) or 40
local timed = arguments[3] == "time"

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

local function add(to: { [string]: number }, key: string, by: number)
	to[key] = (to[key] or 0) + by
end

local function report(took: number)
	local by: { [string]: number }, lines: { [string]: number } = {}, {}
	local all = 0
	local only = host.env("ONLY")
	local function see(op: string, place: string, times: number)
		all += times
		add(by, op, times)
		if only == nil or only == op then
			local file, name, line = string.match(place, "^([^\t]*)\t([^\t]*)\t(.*)$")
			add(lines, `{string.gsub(file or place, "^=?src/core/", "")}:{line} {name}`, times)
		end
	end
	if timed then
		host.samples(see)
	else
		host.counts(see)
	end
	print(string.format("%s: %.2f ms an update", scene, took))
	local each = if timed then took / all else 1 / ticks
	print(if timed then "ms an update, by instruction:" else string.format("%.0f instructions an update:", all / ticks))
	for i, key in sorted(by) do
		if i <= ROWS then
			print(string.format("%10.3f %5.1f%%  %s", by[key] * each, by[key] / all * 100, key))
		end
	end
	print("by line:")
	for i, key in sorted(lines) do
		if i <= ROWS then
			print(string.format("%10.3f  %s", lines[key] * each, key))
		end
	end
	if not timed then
		local function short(place: string): string
			local file, name, line = string.match(place, "^([^\t]*)\t([^\t]*)\t(.*)$")
			return if file ~= nil then `{string.gsub(file, "^=?src/core/", "")}:{line} {name}` else place
		end
		-- With CALLED=lazy, who calls the functions of a module of that name.
		local called, pattern = {} :: { [string]: number }, host.env("CALLED")
		host.calls(function(callee: string, from: string, times: number)
			if pattern == nil then
				add(called, short(callee), times)
			elseif string.find(callee, `/{pattern}%.luau`) then
				add(called, `{short(callee)} from {short(from)}`, times)
			end
		end)
		print("calls, an update:")
		for i, key in sorted(called) do
			if i <= ROWS then
				print(string.format("%10.1f  %s", called[key] / ticks, key))
			end
		end
		local hows: { [string]: number }, fields: { [string]: number }, sites: { [string]: number } = {}, {}, {}
		host.longs(function(op: string, place: string, times: number, what: string)
			local field, how = string.match(what, "^([^\t]*)\t(.*)$")
			local file, _, line = string.match(place, "^([^\t]*)\t([^\t]*)\t(.*)$")
			add(hows, `{op} {how}`, times)
			add(fields, `{how}: {field}`, times)
			add(sites, `{string.gsub(file or place, "^=?src/core/", "")}:{line} {field}, {how}`, times)
		end)
		for _, part in
			{
				{ title = "read the long way", of = hows },
				{ title = "by field", of = fields },
				{ title = "by line", of = sites },
			}
		do
			print(`{part.title}, an update:`)
			for i, key in sorted(part.of) do
				if i <= ROWS then
					print(string.format("%10.1f  %s", part.of[key] / ticks, key))
				end
			end
		end
	end
end

local function measure(step: (tick: number) -> (), from: number)
	if timed then
		host.sample(true)
	elseif arguments[3] ~= "plain" then
		host.count(true)
	end
	local began = os.clock()
	for tick = from + 1, from + ticks do
		step(tick)
	end
	local took = (os.clock() - began) / ticks * 1000
	host.sample(false)
	host.count(false)
	if arguments[3] == "plain" then
		print(string.format("%s: %.2f ms an update, with nobody looking", scene, took))
	else
		report(took)
	end
end

if string.find(scene, "^%l+%-%d+$") then
	local campaign = load("tests/hostcampaign")
	campaign.closing(function()
		local world = load("tools/bases/start")(load, campaign, scene)
		for _ = 1, 200 do
			world:step(1, 1)
		end
		measure(function()
			world:step(1, 1)
		end, 0)
	end)()
else
	local scenario = load(
		if scene == "crowd" then "bench/crowd" elseif string.find(scene, "/") then scene else `bench/scenarios/{scene}`
	)
	local world = scenario.start(scenario.seed)
	load("src/api").settleClasses()
	local function step(tick: number)
		scenario.act(world, tick)
		world:step()
	end
	for tick = 1, scenario.warm do
		step(tick)
	end
	measure(step, scenario.warm)
	print(world:hash())
end
