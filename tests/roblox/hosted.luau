--!strict
-- Rodustry: original file (GPL-3.0).
-- A place of someone's own under Lune, for the specs: its server (roblox/server) as that place's script starts it, with the
-- machines of its players. The clock and the Heartbeat are the test's, and what waits for time is resumed by it.

local host = require("./host")
local place = require("./place")
local roblox: any = require("@lune/roblox")
local Host = require("../../src/api/Host")
local Time = require("../../src/core/arc/util/Time") :: any
local Version = require("../../src/core/core/Version") :: any

local hosted = {}

export type Hosted = {
	place: place.Place,
	Server: any,
	-- What start() returned.
	server: any,
	-- A data store: what is in it, by key.
	data: { [string]: any },
	-- What the server left for the place's shutdown.
	closing: { () -> () },
	warnings: { string },
	-- How many seconds pass each time the server looks at the clock. None, unless a test says so.
	look: number,
	start: (options: any) -> any,
	-- A machine whose client has entered, and is in the world.
	enter: (name: string, id: number?) -> place.Machine,
	-- So many Heartbeats of a sixtieth of a second.
	beat: (count: number) -> (),
	-- One who leaves the place.
	leave: (machine: place.Machine) -> (),
}

-- A small world with a core.
function hosted.options(): any
	return {
		map = { width = 50, height = 40, blocks = { { block = "core-shard", x = 10, y = 10 } } },
		seed = 3,
	}
end

-- Runs body with a place whose server hasn't started, and ends whatever it started.
function hosted.setup(body: (it: Hosted) -> ())
	local it: any = { place = place.new(), data = {}, closing = {} }
	local world = it.place.server
	it.warnings = world.warnings
	local heartbeat = host.signal()
	world.services.RunService = { Heartbeat = heartbeat }
	world.services.ServerStorage = roblox.Instance.new("Folder")
	world.services.DataStoreService = {
		GetDataStore = function(_self: any, name: string): any
			it.dataName = name
			return {
				UpdateAsync = function(_store: any, key: string, change: (any) -> any): any
					it.data[key] = change(it.data[key]) or it.data[key]
					return it.data[key]
				end,
				GetAsync = function(_store: any, key: string): any
					return it.data[key]
				end,
				SetAsync = function(_store: any, key: string, value: any)
					it.data[key] = value
				end,
				RemoveAsync = function(_store: any, key: string)
					it.data[key] = nil
				end,
			}
		end,
	}
	-- Another id each time, in the form of Roblox's.
	local ids = 0
	world.services.HttpService = {
		GenerateGUID = function(_self: any, braces: boolean): string
			ids += 1
			local id = string.format("04AEBFEA-87FC-480F-A98B-%012X", ids)
			return if braces == false then id else `\{{id}\}`
		end,
	}
	-- How long each look at the clock takes, for work that rests by it.
	it.look = 0
	local function clock(): number
		it.place.now += it.look
		return it.place.clock()
	end
	world.os = setmetatable({ clock = clock }, { __index = os })
	world.game.JobId = "this server"
	function world.game.BindToClose(_self: any, close: () -> ())
		table.insert(it.closing, close)
	end
	local sleeping: { { at: number, thread: thread } } = {}
	function world.task.wait(seconds: number?)
		table.insert(sleeping, { at = it.place.now + (seconds or 0), thread = coroutine.running() })
		coroutine.yield()
	end
	it.keeping = host.signal()
	function world.makers.RemoteEvent(): any
		return host.attributed({ OnServerEvent = it.keeping })
	end
	it.Server = world.load("roblox/server")
	function it.start(options: any): any
		it.server = it.Server.start(options)
		return it.server
	end
	function it.enter(name: string, id: number?): place.Machine
		local machine = it.place.machine(name, nil, id)
		machine.link:enter({})
		machine.link:send({ type = "connectConfirm" })
		return machine
	end
	function it.beat(count: number)
		for _ = 1, count do
			it.place.now += 1 / 60
			for _, one in table.clone(sleeping) do
				if one.at <= it.place.now then
					table.remove(sleeping, table.find(sleeping, one))
					if coroutine.status(one.thread) ~= "dead" then
						assert(coroutine.resume(one.thread))
					end
				end
			end
			-- An event has a thread of its own, which may wait.
			assert(coroutine.resume(coroutine.create(function()
				heartbeat:fire(1 / 60)
			end)))
		end
	end
	function it.leave(machine: place.Machine)
		-- Whoever listens has a thread of their own, which may wait.
		for _, listener in table.clone(world.services.Players.PlayerRemoving.heard) do
			assert(coroutine.resume(coroutine.create(listener), machine.player))
		end
	end
	local setMillis, moved = Time.setMillis, 0
	function Time.setMillis(millis: number)
		moved += millis - Time.millis()
		setMillis(millis)
	end
	local version = table.clone(Version)
	local ok, err = xpcall(body, debug.traceback, it)
	local current = Host.current()
	if current ~= nil then
		current:leave()
	end
	for name, value in version do
		Version[name] = value
	end
	Time.setMillis = setMillis
	if moved ~= 0 then
		setMillis(Time.millis() - moved)
	end
	if not ok then
		error(err, 0)
	end
end

return hosted
