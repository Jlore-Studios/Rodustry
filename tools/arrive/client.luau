--!strict
-- Rodustry: original file (GPL-3.0).
-- The time from a client's first line of code until its player can play, step by step (docs/lanes/arrive.md): run.sh starts it.
--
-- It is tools/play's client, interpreted as a player's computer runs it (tools/frame/side.luau), with a clock of its own, `os.clock` for all
-- of it. That runs while a script of the place begins or a frame runs, and stands meanwhile: as Lune reads and compiles modules, which Roblox does before
-- a place is published, and while the server is asked.
--
-- BY=function has the functions that took the most in each step (ROWS of them), which makes it all slower. FOLDER=build/before/ is another checkout's.
-- What Roblox does itself, decoding images above all, is not in it.
--
-- EACH=5 has each module and each function that took so many ms, in the order that they began, and where one of Roblox's frames ended.
-- MARKS=1 has the steps that the client itself says (roblox/shared/Marks), and those of its server.
--
-- RATE=60 counts the time on the screen as a screen has it that shows so many pictures a second: each frame lasts a whole number of them. RATE=15 is
-- about what Roblox gives a window that isn't in front. The client's own clock goes on then while a frame of its waits for the screen, as a real one's does.
-- Without RATE a frame lasts as long as it takes, and the client sees nothing of a wait.
-- RESTS=before gives each frame of the start as much of it as before Breaks.COVERED, to compare.
-- SPEED=0.5 is a computer half as fast as this one: a frame's work goes by the clock (Launcher), so it has more frames then.
local fs = require("@lune/fs") :: any
local luau = require("@lune/luau") :: any
local process = require("@lune/process") :: any

local checkout = require("../frame/checkout")
local frameClock = require("../frame/clock")
local loader = require("../../bench/loader") :: any
local Profiler = require("../../bench/Profiler")
local side = require("../frame/side")
local standins = require("../frame/standins")

local FOLDER = process.env.FOLDER or ""
local byFunction = process.env.BY == "function"
-- From how many seconds on each piece is told, or nil.
local EACH: number? = if process.env.EACH ~= nil then assert(tonumber(process.env.EACH)) / 1000 else nil
local SPEED = tonumber(process.env.SPEED) or 1
local ROWS = tonumber(process.env.ROWS) or 30
-- What Roblox itself takes of a frame, and what one lasts at least, in seconds.
local ROBLOX, SCREEN = 0.008, 1 / 60
local RATE = tonumber(process.env.RATE)

-- What the steps are made of, in the order that they are printed.
local STAGES = {
	"Files.new",
	"Interface.prepare",
	"Launcher.setup",
	"ContentLoader.createBaseContent",
	"ContentLoader.loadColors",
	"ContentLoader.init",
	"ContentLoader.load",
	"Planet.load",
	"BaseRegistry.load",
	"Maps.load",
	"Schematics.loadSync",
	"Fonts.loadFonts",
	"UI.loadSync",
	"UI.init",
	"MenuFragment.build",
	"MenuRenderer.new",
	"PlanetDialog.new",
	"SettingsMenuDialog.new",
	"EffectsDialog.setup",
	"Api.settleClasses",
	"LoadRenderer.draw",
	"NetworkIO.loadWorld",
	"WorldPack.unpack",
	"SaveVersion.readMap",
	"SaveVersion.readTiles",
	"SaveFileReader.readChunkReads",
	"World.endMapLoad",
	"World.addDarkness",
	"BuildingComp.updateProximity",
	"BlockIndexer.process",
	"Pathfinder.packTiles",
	"FloorRenderer.reload",
	"BlockRenderer.reload",
	"BlockRenderer.updateDarkness",
	"MinimapRenderer.updateAll",
	"FogControl.pushFog",
	"PlacementFragment.rebuild",
	"BlockRenderer.processBlocks",
	"FloorBaker.bake",
	"WorldView.show",
	"Screen.frame",
}
local stages: { [string]: boolean }? = nil
if not byFunction and EACH == nil then
	stages = {}
	for _, name in STAGES do
		(stages :: any)[name] = true
	end
end

local clock = os.clock
-- What the clock doesn't count, and what the modules' own code took since somebody asked.
local without, ran = 0, 0
local function now(): number
	return (clock() - without) / SPEED
end

-- With EACH, what took that long: when it began and ended, and how much of it was its own and not another's of these.
type Piece = { name: string, began: number, ended: number, took: number }
local pieces: { Piece } = {}
local function piece(name: string, began: number, took: number)
	if EACH ~= nil and took >= EACH then
		table.insert(pieces, { name = name, began = began, ended = now(), took = took })
	end
end

-- What is Roblox's to do: decoding a page of sprites, writing into an image.
local outside = frameClock.outside
function frameClock.outside(run: (...any) -> ...any, ...: any): ...any
	local began, out = clock(), without
	local answers = table.pack(outside(run, ...))
	without = out + (clock() - began)
	return table.unpack(answers, 1, answers.n)
end

-- How long the screen was waited for (RATE).
local rested = 0
local function seen(): number
	return now() + rested
end
local own = setmetatable({ clock = seen }, { __index = os })
local function screened(took: number): number
	return if RATE ~= nil then math.ceil((took + ROBLOX) * RATE - 1e-6) / RATE else math.max(SCREEN, took + ROBLOX)
end
local modules, unpacking = 0, 0
-- What the modules took that the one which runs has required.
local nested = 0

-- As the loader's, with this clock, and without what it takes to find a module and to compile it.
function loader.run(file: string, text: string, native: boolean, names: { string }, values: { any }): any
	local newNames, newValues = table.clone(names), table.clone(values)
	for i, name in names do
		if name == "require" then
			local find = values[i]
			newValues[i] = function(what: any): any
				local began, out, before = clock(), without, ran
				ran = 0
				local value = find(what)
				without = out + (clock() - began) - ran
				ran = before
				return value
			end
		end
	end
	if table.find(names, "os") == nil then
		table.insert(newNames, "os")
		newValues[#newNames] = own
	end
	local source = `{if native then "--!native\n" else "--!strict\n"}local {table.concat(newNames, ", ")} = ...; {text}`
	local code = luau.compile(source, { optimizationLevel = 2, debugLevel = 1 })
	modules += 1
	local began, out, before, others = clock(), without, now(), nested
	nested = 0
	local chunk: any = luau.load(code, { debugName = file, codegenEnabled = native })
	unpacking += clock() - began
	local value = chunk(table.unpack(newValues, 1, #newNames))
	local took = (clock() - began) - (without - out)
	ran += took
	-- Without the modules that it requires.
	piece(`{file}, its own code`, before, (took - nested) / SPEED)
	nested = others + took
	return value
end

-- All the code there is, read at once: Lune's own functions let a frame wait in the middle of a require.
local texts: { [string]: string } = {}
local folders: { [string]: boolean } = {}
local function gather(folder: string)
	folders[folder] = true
	for _, name in fs.readDir(folder) do
		local path = `{folder}/{name}`
		if string.sub(name, -5) == ".luau" then
			texts[path] = fs.readFile(path)
		elseif fs.isDir(path) then
			gather(path)
		end
	end
end
for _, folder in { "bench", "roblox", "src", "tests", "tools" } do
	gather(FOLDER .. folder)
end
local given: { [string]: any } = if FOLDER == "" then {} else checkout(FOLDER, process.args)
local lunes = given["@lune/fs"] or fs
local files = table.clone(lunes)
function files.isFile(path: string): boolean
	if string.sub(path, -5) == ".luau" and folders[string.match(FOLDER .. path, "^(.*)/") or ""] then
		return texts[FOLDER .. path] ~= nil
	end
	return lunes.isFile(path)
end
function files.isDir(path: string): boolean
	return folders[FOLDER .. path] or lunes.isDir(path)
end
function files.readFile(path: string): string
	return texts[FOLDER .. path] or lunes.readFile(path)
end
given["@lune/fs"] = files
-- The loader's own paths have the folder.
loader.fs = {
	isFile = function(path: string): boolean
		return texts[path] ~= nil
	end,
	readFile = function(path: string): string
		return texts[path] or error(`no {path}`)
	end,
}

local profiler = Profiler.new()
profiler.clock = now
if EACH ~= nil then
	profiler.heard = function(row: any, started: number, took: number)
		piece(row.name, started, took)
	end
end
local client = side((process.env.KIND or "none") :: any, FOLDER, given, function(file: string, module: any)
	profiler:watch(file, module, stages)
end, standins.tell)
local meter = client.meter

type Phase = { name: string, frames: { number }, modules: number, asked: number, loaded: number, unpacking: number }
local phase: Phase? = nil
local total, shown = 0, 0
-- How often the client asked the server for a file and waited.
local asked, loaded, waiting = 0, 0, false

local function finish()
	local one = phase
	if one == nil then
		return
	end
	phase = nil
	profiler:stop()
	local sum, screen, longest = 0, 0, table.clone(one.frames)
	for _, took in one.frames do
		sum += took
		screen += screened(took)
	end
	total += sum
	shown += screen
	table.sort(longest, function(a, b): boolean
		return a > b
	end)
	local most = {}
	for i = 1, math.min(6, #longest) do
		most[i] = string.format("%.0f", longest[i] * 1000)
	end
	print(
		string.format(
			"%-30s %7.0f ms of script, %7.0f on the screen in %3d frames, %3d modules (%.0f ms to unpack), %d files asked for (%.0f kB), the longest %s",
			one.name,
			sum * 1000,
			screen * 1000,
			#one.frames,
			modules - one.modules,
			(unpacking - one.unpacking) * 1000,
			asked - one.asked,
			(loaded - one.loaded) / 1000,
			table.concat(most, " ")
		)
	)
	if EACH ~= nil then
		table.sort(pieces, function(a, b): boolean
			return if a.began ~= b.began then a.began < b.began else a.ended > b.ended
		end)
		local within: { Piece } = {}
		for _, each in pieces do
			while #within > 0 and within[#within].ended <= each.began do
				table.remove(within)
			end
			print(string.format("   %7.1f  %s%s", each.took * 1000, string.rep("  ", #within), each.name))
			if each.ended > each.began then
				table.insert(within, each)
			end
		end
		table.clear(pieces)
	elseif not byFunction then
		for _, stage in STAGES do
			for _, row in profiler.rows do
				if row.name == stage and row.total > 0.02 then
					print(string.format("   %-34s %6.0f ms, %d calls", stage, row.total * 1000, row.calls))
				end
			end
		end
	else
		for _, by in { "total", "own" } do
			print(`   by {by}: own, total, calls`)
			for _, row in profiler:top(by :: any, ROWS) do
				print(string.format("   %8.1f %8.1f %8d  %s", row.own * 1000, row.total * 1000, row.calls, row.name))
			end
		end
	end
end

-- A step begins, and the one before it ends.
function meter.step(name: string?)
	finish()
	if name ~= nil then
		phase = { name = name, frames = {}, modules = modules, asked = asked, loaded = loaded, unpacking = unpacking }
		profiler:start()
	else
		print(string.format("%-30s %7.0f ms of script, %7.0f on the screen", "all of it", total * 1000, shown * 1000))
	end
end

-- When the frame that runs began. Between two frames the clock stands.
local since, stood = 0, clock()
function meter.frame()
	local at = now()
	-- A script that waits beside the game has none of Roblox's frames for itself: what it took is part of the next one.
	if at - since < 0.001 then
		return
	end
	-- What Lune takes to read them has frames of its own.
	if phase ~= nil and not waiting then
		table.insert(phase.frames, at - since)
		if EACH ~= nil then
			table.insert(pieces, { name = "---- a frame ends", began = at, ended = at, took = at - since })
		end
	end
	if RATE ~= nil and not waiting then
		rested += screened(at - since) - (at - since)
	end
	since = at
end

local marks: any = nil
local clients = client.load("tests/roblox/clients")
local entry = clients.entry
function clients.entry(player: any): (any, any)
	local remote = player.world.replicated.RodustryFiles
	local invoke = remote.InvokeServer
	function remote.InvokeServer(self: any, path: any): any
		-- The clock stands while the server answers.
		local began = clock()
		waiting = true
		local answer = invoke(self, path)
		without += clock() - began
		waiting = false
		asked += 1
		for _, one in if type(answer) == "table" then answer else { answer } do
			loaded += buffer.len(one)
		end
		if process.env.SAY ~= nil then
			print("   asks for", path)
		end
		return answer
	end
	if RATE ~= nil then
		-- tools/play has loaded some of the client before, with this table.
		player.world.os.clock = seen
	end
	function player.world.services.ReplicatedStorage.GetAttribute(_self: any, name: string): any
		return if name == "RodustryRests" then process.env.RESTS else nil
	end
	meter.step("the scripts begin")
	since = now()
	-- tools/play has its own once the entry script is through.
	player.world.task.wait = function(): number
		meter.frame()
		return SCREEN
	end
	local rendered, hidden = entry(player)
	meter.frame()
	meter.step("the loading screen")
	stood = clock()
	-- What runs beside the game's frames (Breaks.beside) goes on in each of Roblox's.
	local besides: { thread } = {}
	local function goOn(thread: thread)
		local ok, fault = coroutine.resume(thread)
		if not ok then
			error(debug.traceback(thread, tostring(fault)), 0)
		elseif coroutine.status(thread) == "dead" then
			table.remove(besides, table.find(besides, thread) :: number)
		end
	end
	local patched = false
	local function patch()
		patched = true
		local tasks = player.world.task
		local spawnNow, waitNow = tasks.spawn, tasks.wait
		function tasks.spawn(run: any, ...: any): any
			if debug.info(2, "n") ~= "beside" then
				return spawnNow(run, ...)
			end
			local thread = coroutine.create(run)
			table.insert(besides, thread)
			goOn(thread)
			return thread
		end
		function tasks.wait(...: any): any
			if table.find(besides, coroutine.running()) == nil then
				return waitNow(...)
			end
			coroutine.yield()
			return SCREEN
		end
	end
	local Vars, up = player.world.load("src/core/Vars"), false
	marks = player.world.load("roblox/shared/Marks")
	return {
		fire = function(seconds: number)
			without += clock() - stood
			since = now()
			if not patched then
				-- After tools/play has put its own there.
				patch()
			end
			for _, thread in table.clone(besides) do
				goOn(thread)
			end
			rendered.fire(seconds)
			if not up and Vars.clientLoaded then
				up = true
				meter.step("the menu comes up")
			end
			stood = clock()
		end,
	},
		hidden
end
client.start()
if process.env.MARKS ~= nil and marks ~= nil then
	for _, line in marks.lines() do
		print(line)
	end
end
