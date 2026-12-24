--!strict
-- Rodustry: original file (GPL-3.0).
-- What a player waits for, from the client's first script to the world on the screen: enter.sh starts it, `lune run
-- tools/frame/enter <folder> <server's port> <script>`. It is tools/play's client, interpreted as a PC and an iPhone run it (KIND=server
-- for Android), with a clock around each part of the start, and none of its frames has a break, as if Roblox drew nothing meanwhile.
--
-- Out of the clock are what Roblox has done before or does elsewhere (compiling, decoding its images) and the answers of the server.
-- Those are counted instead: each ask for a file is a way there and back, and the bytes come at 50 KB a second.
--
-- BY=function has a clock around every function there is (bench/Profiler), and prints where each part's time went, ROWS lines of it. The
-- clocks take longer than the game: it says where to look, and not how long it is.
local fs = require("@lune/fs") :: any
local net = require("@lune/net") :: any
local process = require("@lune/process") :: any

local loader = require("../../bench/loader")
local Profiler = require("../../bench/Profiler")
local side = require("./side")
local standins = require("./standins")

local folder, port, script = table.unpack(process.args :: { string })

-- Seconds of a way there and back, and bytes a second (docs/lanes/network.md).
local WAY, LINE = 0.1, 50000

local profiler = if process.env.BY == "function" then Profiler.new("time") else nil

local apart, last, compiled = 0, 0, 0
local asks: { { path: string, size: number } } = {}

-- Runs something with the clock stopped.
local function aside(run: (...any) -> ...any): (...any) -> ...any
	return function(...: any): ...any
		local began, before = os.clock(), loader.compiling
		local out = table.pack(run(...))
		apart += os.clock() - began - (loader.compiling - before)
		return table.unpack(out, 1, out.n)
	end
end

local function mark(name: string?)
	local now = os.clock()
	if name ~= nil then
		local took = now - last - apart - (loader.compiling - compiled)
		local size = 0
		for _, ask in asks do
			size += ask.size
		end
		local waits = #asks * WAY + size / LINE
		print(string.format("%s|%.0f|%d|%d|%.1f", name, took * 1000, #asks, size, waits))
		if process.env.ASKS ~= nil then
			for _, ask in asks do
				print(string.format("  %8d %s", ask.size, ask.path))
			end
		end
	end
	if profiler ~= nil then
		if name ~= nil then
			profiler:stop()
			for _, by in { "own", "total" } do
				print(string.format("  by %s: %6s %9s %9s", by, "own", "total", "calls"))
				for _, row in profiler:top(by :: any, tonumber(process.env.ROWS) or 40) do
					print(string.format("  %8.1f %9.1f %9d  %s", row.own * 1000, row.total * 1000, row.calls, row.name))
				end
			end
		end
		profiler:start()
	end
	table.clear(asks)
	last, apart, compiled = now, 0, loader.compiling
end

local function sizeOf(answer: any): number
	if type(answer) == "buffer" then
		return buffer.len(answer)
	end
	local size = 0
	if type(answer) == "table" then
		for _, one in answer do
			size += sizeOf(one)
		end
	end
	return size
end

local load: (path: string) -> any
-- Every frame of the game, whatever part of the start it is.
local function frames(rendered: any)
	local fire = rendered.fire
	local stage = 1
	function rendered.fire(...: any)
		fire(...)
		local Vars = load("src/core/Vars")
		if stage == 1 and Vars.clientLoaded then
			mark("loading, up to the main menu")
			stage = 2
		elseif stage == 2 and Vars.net:active() then
			mark("the menu, until the player joins")
			stage = 3
		elseif stage == 3 and Vars.state:isGame() and not Vars.ui.loadfrag:shown() then
			mark("joining, up to the world on the screen")
			stage = 4
		end
	end
end

local files = table.clone(fs)
for _, does in { "readFile", "isFile", "isDir", "readDir", "metadata" } do
	files[does] = function(path: string): any
		return fs[does](if fs.isFile(folder .. path) or fs.isDir(folder .. path) then folder .. path else path)
	end
end
local web = table.clone(net)
web.request = aside(net.request)
local shell = { args = { port, script }, env = process.env, exit = process.exit, cwd = process.cwd }
local given = { ["@lune/fs"] = files, ["@lune/net"] = web, ["@lune/process"] = shell }

local client = side(
	(process.env.KIND or "none") :: loader.Kind,
	folder,
	given,
	function(file: string, module: any)
		if profiler ~= nil then
			profiler:watch(file, module, nil)
		end
	end,
	standins.tell,
	true,
	function(clients)
		local entry = clients.entry
		function clients.entry(player: any): ...any
			local world = player.world
			local remote = world.replicated.RodustryFiles
			local invoke = aside(remote.InvokeServer)
			-- An answer that is made of others is one.
			local within = false
			function remote.InvokeServer(self: any, path: string): any
				if within then
					return invoke(self, path)
				end
				within = true
				local answer = invoke(self, path)
				within = false
				table.insert(asks, { path = path, size = sizeOf(answer) })
				return answer
			end
			local service = world.services.AssetService
			service.CreateEditableImageAsync = aside(service.CreateEditableImageAsync)
			mark(nil)
			local out = table.pack(entry(player))
			mark("the client's modules and its entry script")
			frames(out[1])
			return table.unpack(out, 1, out.n)
		end
	end
)
load = client.load
client.start()
