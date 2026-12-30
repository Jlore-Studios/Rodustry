--!strict
-- Rodustry: original file (GPL-3.0).
-- How long a server's other scripts wait while a world behind a menu begins, from the game's first module on (docs/API.md, "A world behind a
-- menu"), interpreted:
--
--   lune run tools/arrive/lobby            the pieces between two of Roblox's frames, the longest first
--   lune run tools/arrive/lobby 5          and each part without a place to rest that took so many ms
--   lune run tools/arrive/lobby whole      without roblox/server/Ahead
--
-- Reading and compiling a module isn't in it: Roblox does that before a place is published.
local fs = require("@lune/fs") :: any
local process = require("@lune/process") :: any
local task = require("@lune/task") :: any

local clock = require("../frame/clock")
local loader = require("../../bench/loader") :: any

local whole = process.args[1] == "whole"
local EACH = (tonumber(process.args[1]) or math.huge) / 1000

loader.outside = clock.outside
-- Lune's lets others run while it reads a file, and Roblox's require doesn't: so they are read first.
local texts: { [string]: string } = {}
local folders: { [string]: boolean } = {}
local function gather(folder: string)
	folders[folder] = true
	for _, name in fs.readDir(folder) do
		local path = `{folder}/{name}`
		if fs.isDir(path) then
			gather(path)
		elseif string.sub(name, -5) == ".luau" then
			texts[path] = fs.readFile(path)
		end
	end
end
for _, folder in { "bench", "roblox", "src", "tests" } do
	gather(folder)
end
loader.fs = {
	isFile = function(path: string): boolean
		return texts[path] ~= nil
	end,
	readFile = function(path: string): string
		return texts[path]
	end,
}
-- Who watches gets the modules unfrozen, and Threads' rest is told below.
-- The specs' Instances look for their children among the files, which on a disk takes longer than all else about a module.
local files = table.clone(fs)
function files.isFile(path: string): boolean
	return texts[path] ~= nil or clock.outside(fs.isFile, path)
end
function files.isDir(path: string): boolean
	return folders[path] == true or clock.outside(fs.isDir, path)
end
function files.readFile(path: string): string
	return texts[path] or clock.outside(fs.readFile, path)
end
local load = loader.new("none", function() end, { ["@lune/fs"] = files })
local host = load("tests/roblox/host")
function host.run(path: string, source: string, environment: { [string]: any }): any
	local names, values = {}, {}
	for name in environment do
		table.insert(names, name)
	end
	table.sort(names)
	for i, name in names do
		values[i] = environment[name]
	end
	return loader.run(`{path}.luau`, source, false, names, values)
end

local began, rested = 0, 0
-- How far the server's clock is ahead: a heartbeat of the specs' comes at once, and says that a sixtieth of a second went by.
local ahead = 0
local pieces: { { ms: number, what: string } } = {}
local stage = "loading"
local function piece()
	table.insert(pieces, { ms = (clock.now() - began) * 1000, what = stage })
end
local function begin(world: any)
	if world.os == os then
		world.os = setmetatable({}, { __index = os })
	end
	world.os.clock = function(): number
		return clock.now() + ahead
	end
	local thread = coroutine.running()
	local others = world.task.wait
	function world.task.wait(seconds: number?): number
		if coroutine.running() ~= thread then
			-- One of the server's own that waits for its next turn, which the heartbeats give it. Its part is in the piece that began it.
			return others(seconds)
		end
		piece()
		clock.outside(task.wait)
		began = clock.now()
		rested = began
		return 1 / 60
	end
end

-- The modules, before anything of the specs' asks for them.
do
	local world = host.new()
	begin(world)
	-- What a module of roblox/server asks for as it loads.
	for _, name in
		{ "RunService", "HttpService", "DataStoreService", "MessagingService", "TextService", "ServerStorage" }
	do
		world.services[name] = world.services[name] or {}
	end
	world.services.Players = world.services.Players or {}
	began, rested = clock.now(), clock.now()
	if whole then
		world.load("roblox/server")
	else
		world.load("roblox/server/Ahead").load()
		world.load("roblox/server")
	end
	stage = "starting"
end

load("tests/roblox/hosted").setup(function(it: any)
	begin(it.place.server)
	if not whole then
		-- What the specs did meanwhile is none of the server's. Without a rest the start goes on in the modules' frame.
		began, rested = clock.now(), clock.now()
	end
	local Threads = load("src/core/arc/util/Threads")
	local where = "the start"
	local function gap(to: string)
		local now = clock.now()
		if now - rested >= EACH then
			print(string.format("  %5.1f ms  from %s to %s", (now - rested) * 1000, where, to))
		end
		where, rested = to, clock.now()
	end
	local rest = Threads.rest
	Threads.rest = function(...: any)
		local at = string.gsub(debug.info(2, "s"), "^.-([%w_]+)%.luau.*$", "%1")
		gap(`{at}:{debug.info(2, "l")} {debug.info(2, "n")}`)
		rest(...)
		rested = clock.now()
	end
	it.start({ backdrop = true })
	gap("the end")
	piece()
	Threads.rest = rest
	-- The first who looks: they come in, and the world is sent to them.
	local ana, frames = it.enter("ana"), {}
	it.server:look(ana.player, "hex")
	for i = 1, 120 do
		local since = clock.now()
		ahead += 1 / 60
		it.beat(1)
		frames[i] = (clock.now() - since) * 1000
	end
	table.sort(frames, function(a, b)
		return a > b
	end)
	local ticks = it.server:status().tick
	print(
		string.format(
			"two seconds with the first who looks, %d ticks: the longest frames %.0f %.0f %.0f %.0f ms",
			ticks,
			table.unpack(frames, 1, 4)
		)
	)
end)

table.sort(pieces, function(a, b)
	return a.ms > b.ms
end)
local all, line = 0, {}
for i, one in pieces do
	all += one.ms
	if i <= 12 then
		line[i] = string.format("%.0f (%s)", one.ms, one.what)
	end
end
print(string.format("%d pieces, %.0f ms in all, the longest %s", #pieces, all, table.concat(line, " ")))
process.exit(0)
