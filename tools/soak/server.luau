--!strict
-- Rodustry: original file (GPL-3.0).
-- The soak's server: roblox/server as a place starts it, on the remotes of the specs (tests/roblox/place.luau). It is loaded
-- in a set of modules of its own (bench/loader.luau), apart from the clients'. The clock and what waits for it are the soak's.
local fs = require("@lune/fs")
local roblox: any = require("@lune/roblox")
local task = require("@lune/task")

local baseparts = require("../../tests/baseparts")
local Groups = require("../../src/core/gen/Groups") :: any
local Host = require("../../src/api/Host")
local host = require("../../tests/roblox/host")
local landing = require("../bases/landing")
local KeptFiles = require("../../roblox/shared/KeptFiles")
local Log = require("../../src/core/arc/util/Log") :: any
local place = require("../../tests/roblox/place")
local Rand = require("../../src/core/arc/math/Rand") :: any
local Vars = require("../../src/core/Vars") :: any

local ASSETS = "upstream/mindustry/core/assets/"

local UNREACHED = "the data store can't be reached"

local server = {}

export type Options = {
	mode: string,
	maps: string?,
	seed: number,
	-- What every round's rules are besides.
	rules: { [string]: any }?,
	-- What Hex PvP or Tower Defense is changed by.
	config: { [string]: any }?,
	-- A campaign's sector to begin on, whatever it takes to get there, and what the campaign holds already.
	sector: any,
	planets: { string }?,
	state: buffer?,
	-- How many of a hundred unreliable events are lost, and how many ticks everything is on its way.
	loss: number,
	delay: number,
	-- What the data stores hold already, from another server, and which one this is.
	stores: { [string]: { [string]: any } }?,
	number: number?,
}

export type Machine = {
	name: string,
	player: any,
	link: any,
	-- What has come and wasn't read.
	packets: { buffer },
}

function server.start(options: Options): any
	local it = place.new()
	local world = it.server
	local rand = Rand.new(options.seed)
	-- What went wrong, each as a text: errors in threads, warnings, and what the game logged.
	local problems: { string } = {}
	local waits: { [thread]: boolean } = {}
	local sleeping: { { at: number, thread: thread } } = {}
	local wire: { { at: number, fire: any, remote: any, player: any, args: { any } } } = {}
	local events: { any } = {}

	local function go(thread: thread, ...: any)
		coroutine.resume(thread, ...)
		while coroutine.status(thread) == "suspended" and not waits[thread] do
			-- The loader yields as it reads a module that nobody has asked for yet. Roblox's require doesn't.
			task.wait()
		end
	end
	local function spawn(run: (...any) -> (), ...: any)
		local thread = coroutine.create(function(...: any)
			local ok, problem: any = xpcall(run, debug.traceback, ...)
			if not ok then
				table.insert(problems, `a thread failed: {problem}`)
			end
		end)
		go(thread, ...)
	end
	local function event(): any
		local signal = host.signal()
		function signal.fire(_self: any, ...: any)
			for _, listener in table.clone(signal.heard) do
				spawn(listener, ...)
			end
		end
		return signal
	end

	world.modules["src/api"] = nil
	world.os = setmetatable({ clock = it.clock }, { __index = os })
	world.task = {
		wait = function(seconds: number?)
			local thread = coroutine.running()
			table.insert(sleeping, { at = it.now + math.max(seconds or 0, 1 / 60), thread = thread })
			waits[thread] = true
			coroutine.yield()
		end,
		spawn = spawn,
	}
	local heartbeat = host.signal()
	world.services.RunService = { Heartbeat = heartbeat }
	world.services.ServerStorage = roblox.Instance.new("Folder")
	-- What the data stores hold. Each call takes a moment, and one in thirty fails.
	local stores: { [string]: { [string]: any } } = options.stores or {}
	local fails = Rand.new(options.seed)
	world.services.DataStoreService = {
		GetDataStore = function(_self: any, name: string): any
			local data: { [string]: any } = stores[name] or {}
			stores[name] = data
			local function moment()
				world.task.wait(fails:randomInt(40) / 60)
				if fails:randomInt(29) == 0 then
					error(UNREACHED, 0)
				end
			end
			return {
				UpdateAsync = function(_store: any, key: string, change: (any) -> any): any
					moment()
					data[key] = change(data[key]) or data[key]
					return data[key]
				end,
				GetAsync = function(_store: any, key: string): any
					moment()
					return data[key]
				end,
				SetAsync = function(_store: any, key: string, value: any)
					moment()
					data[key] = value
				end,
				RemoveAsync = function(_store: any, key: string)
					moment()
					data[key] = nil
				end,
			}
		end,
	}
	world.services.Players.PlayerRemoving = event()
	it.remotes.Intents.OnServerEvent = event()
	world.game.JobId = `soak {options.number or 1}`
	local closing: { () -> () } = {}
	function world.game.BindToClose(_game: any, run: () -> ())
		table.insert(closing, run)
	end
	local remotes: { any } = {}
	function world.makers.RemoteEvent(): any
		local remote = { OnServerEvent = event() }
		table.insert(remotes, remote)
		return remote
	end
	Log.logger = function(level: any, text: string)
		if level.name == "warn" or level.name == "err" then
			table.insert(problems, `the server's log: {text}`)
		end
	end
	for _, name in { "Events", "Packets", "Snapshots" } do
		local remote = it.remotes[name]
		local fire = remote.FireClient
		remote.FireClient = function(_remote: any, player: any, ...: any)
			if name == "Snapshots" and options.loss > 0 and rand:randomInt(99) < options.loss then
				return
			end
			local at = it.now + options.delay / 60
			table.insert(wire, { at = at, fire = fire, remote = remote, player = player, args = { ... } })
		end
	end
	world.load("roblox/server/Files").read = function(path: string): buffer?
		return if fs.isFile(ASSETS .. path)
			then buffer.fromstring(fs.readFile(ASSETS .. path))
			else baseparts.read(path)
	end

	if options.sector ~= nil then
		landing.open(world.load("src/core/ui/dialogs/PlanetDialog"))
	end

	local Server = world.load("roblox/server")
	local rounds
	if options.mode ~= "campaign" then
		local play = Server.playlist({ mode = options.mode, maps = options.maps, seed = options.seed })
		rounds = function(round: number): (any, string?)
			local made, name = play(round)
			if options.config ~= nil then
				made.config = options.config
			end
			for rule, value in options.rules or {} do
				made.rules = made.rules or {}
				made.rules[rule] = value
			end
			return made, name
		end
	end
	local started: any, wrong: any = nil, nil
	spawn(function()
		local ok, out: any = pcall(Server.start, {
			rounds = rounds,
			campaign = if options.mode == "campaign"
				then {
					planets = options.planets or { "serpulo" },
					sector = options.sector,
					state = options.state,
					seed = options.seed,
					store = Server.campaignStore("soak"),
					isOwner = function(player: any): boolean
						return player.DisplayName == "ana"
					end,
				}
				else nil,
			name = "Soak",
			most = 12,
			store = Server.dataStore(),
			isAdmin = function(player: any): boolean
				return player.DisplayName == "ana"
			end,
			onEvent = function(heard: any)
				table.insert(events, heard)
			end,
		})
		started, wrong = if ok then out else nil, if ok then nil else out
	end)

	local self: any = { place = it, problems = problems, Vars = Vars, Groups = Groups, stores = stores, spawn = spawn }

	-- A Heartbeat of so many seconds, and what came of it for the players.
	function self.beat(seconds: number)
		it.now += seconds
		for _, one in table.clone(sleeping) do
			if one.at <= it.now then
				table.remove(sleeping, table.find(sleeping, one))
				waits[one.thread] = nil
				go(one.thread)
			end
		end
		heartbeat:fire(seconds)
		for _, warned in world.warnings do
			-- Now and then a data store fails, and is tried again.
			if string.find(warned, UNREACHED, 1, true) == nil then
				table.insert(problems, `the server warns: {warned}`)
			end
		end
		table.clear(world.warnings)
		-- What the place notes for the specs would be all that grows here.
		table.clear(it.loose)
		table.clear(it.asked)
		self.deliver()
	end

	function self.deliver()
		local due, later = {}, {}
		for _, one in wire do
			table.insert(if one.at <= it.now then due else later, one)
		end
		wire = later
		for _, one in due do
			one.fire(one.remote, one.player, table.unpack(one.args))
		end
	end

	-- Its campaign comes from a store, which takes a moment.
	while started == nil do
		if wrong ~= nil then
			error(wrong, 0)
		end
		self.beat(1 / 60)
	end
	self.started = started

	-- What the world told since the last call.
	function self.heard(): { any }
		local all = events
		events = {}
		return all
	end

	function self.machine(name: string, id: number): Machine
		local machine: any = it.machine(name, nil, id)
		machine.name = name
		return machine
	end

	-- Has the machine ask for its player's files, as the client does when it starts. `got` hears of them, and of whether they
	-- are kept: this may take a while.
	function self.files(machine: Machine, got: (files: { [string]: buffer }, saving: boolean) -> ())
		spawn(function()
			local chunks: { buffer } = {}
			local count, saving = 1, false
			while #chunks < count do
				local chunk, all, held = it.functions[KeptFiles.GET].OnServerInvoke(machine.player, #chunks + 1)
				if chunk == nil then
					break
				end
				table.insert(chunks, chunk)
				count, saving = all, held
			end
			got(KeptFiles.unpack(chunks), saving)
		end)
	end

	function self.keep(machine: Machine, name: string, bytes: buffer?)
		for _, remote in remotes do
			if (remote :: any).Name == KeptFiles.KEEP then
				for _, chunk in KeptFiles.packChanges({ { name = name, bytes = bytes } }) do
					remote.OnServerEvent:fire(machine.player, chunk)
				end
			end
		end
	end

	function self.gone(machine: Machine)
		it.gone(machine.player)
		world.services.Players.PlayerRemoving:fire(machine.player)
	end

	function self.close()
		-- As Roblox closes a server, and gives it 30 seconds for it.
		local left = #closing
		for _, run in closing do
			spawn(function()
				run()
				left -= 1
			end)
		end
		for _ = 1, 30 * 15 do
			self.beat(4 / 60)
		end
		if left > 0 then
			table.insert(problems, "the server doesn't get done with closing in 30 seconds")
		end
		started:stop("The soak is over.")
		local current = Host.current()
		if current ~= nil then
			current:leave()
		end
	end
	return self
end

return server
