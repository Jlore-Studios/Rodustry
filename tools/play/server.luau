--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's server for tools/play (run.sh starts it): `lune run tools/play/server <port>`. Environment: MODE and
-- MAPS say what it plays, as ServerStorage's attributes do in the place (roblox/server/Playlist), and ADMINS who may use
-- the game's admin tools, names with commas between them. MODE=campaign is a campaign (docs/API.md, "The campaign") on the
-- planets that PLANETS names, or "serpulo", and OWNERS are whose it is.
--
-- It stands still but for what it is asked. Its clients go in step: a tick comes once each has asked for it. What they
-- ask, with the player's name in the header "player":
--
--   POST /hello  a player comes into the place. Answers with their UserId, the same each time they come.
--   POST /ready  their client has loaded, and from here on the ticks wait for them too.
--   POST /await  answers once the player named in the body is ready.
--   POST /       what the client has, as Plain has it: { sent = the intents, done = what its script answered }. The
--                server ticks, and answers with what it fired at the player, what it says of itself, and for the first
--                player the others' answers ("done"), for the others what their script is ("run").
--   POST /run    { to = name, code = Luau }: for that player's client to run.
--   POST /bye    a player leaves the place.
--   POST /eval   Luau, which it runs with Vars, Call, Groups, Team, place and game (roblox/server/Game) at hand, and
--                module(path) as client.luau has it. Answers with what that returns. What it puts in the table `kept` is
--                there for the next one.
local fs = require("@lune/fs")
local luau = require("@lune/luau") :: any
local net = require("@lune/net") :: any
local process = require("@lune/process") :: any
local task = require("@lune/task")

local Call = require("../../src/core/gen/Call") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local place = require("../../tests/roblox/place")
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any
local Version = require("../../src/core/core/Version") :: any

local ASSETS = "upstream/mindustry/core/assets/"

type Seat = {
	player: any,
	-- Whether the ticks wait for them, and the thread that does the same for theirs.
	ready: boolean,
	waiting: thread?,
	fired: { any },
	run: { any },
	-- Who waits for them to be ready.
	awaited: { thread },
}

local it = place.new()
local server = it.server
local Plain = server.load("roblox/shared/Plain")
local seats: { [string]: Seat } = {}
local ids: { [string]: number } = {}
local lastId = 6
local done: { any } = {}

for _, name in { "Events", "Packets", "Snapshots" } do
	it.remotes[name].FireClient = function(_remote: any, player: any, ...: any)
		local seat = seats[player.DisplayName]
		if seat ~= nil then
			table.insert(seat.fired, { remote = name, args = { ... } })
		end
	end
end

local game_: any
local texts = server
	.load("roblox/server/Texts")
	.new(server.load("roblox/server/TextFilter").new(), it.clock, function(...: any)
		game_:refuse(...)
	end)
local link = server.load("roblox/server/Link").new(function(player: any, intent: buffer)
	game_:take(player, intent)
end, it.clock)
Version.init(Version.RODUSTRY)
local admins = string.split(process.env.ADMINS or "", ",")
local read = function(path: string): buffer?
	return if fs.isFile(ASSETS .. path) then buffer.fromstring(fs.readFile(ASSETS .. path)) else nil
end
require("../../src/core/java/FileSystem").current.resource = read
local rounds: any
if process.env.MODE == "campaign" then
	local planets = string.split(process.env.PLANETS or "serpulo", ",")
	rounds = function(): any
		return { campaign = {}, planets = planets, seed = 1 }
	end
	-- The place's own server has nobody own a campaign yet, so the world does it here.
	local owners, api = string.split(process.env.OWNERS or "", ","), server.modules["src/api"]
	local create = api.createWorld
	function api.createWorld(options: any): any
		local world = create(options)
		local shown: any = {}
		function shown.join(_: any, who: any): (boolean, string?)
			who.owner = table.find(owners, who.name) ~= nil
			return world:join(who)
		end
		return setmetatable(shown, {
			__index = function(_: any, name: string): any
				return function(_: any, ...: any): ...any
					return world[name](world, ...)
				end
			end,
		})
	end
else
	rounds =
		server.load("roblox/server/Playlist").new({ mode = process.env.MODE, maps = process.env.MAPS, read = read })
end
game_ = server.load("roblox/server/Game").new({
	link = link,
	texts = texts,
	clock = it.clock,
	rounds = rounds,
	name = "Rodustry",
	most = 12,
	isAdmin = function(player: any): boolean
		return table.find(admins, player.DisplayName) ~= nil
	end,
})

local environment = {
	Vars = Vars,
	Call = Call,
	Groups = Groups,
	Team = Team,
	place = it,
	game = game_,
	kept = {},
	module = function(path: string): any
		return (require :: any)(`../../src/core/{path}`)
	end,
}

local function evaluate(code: string): string
	local run = luau.load(code, { environment = environment })
	return tostring((run()))
end

-- Ticks if every client has asked for it, and answers them.
local function tick()
	local asked: { [string]: thread } = {}
	for name, seat in seats do
		if seat.ready and seat.waiting == nil then
			return
		elseif seat.waiting ~= nil then
			asked[name] = seat.waiting :: thread
		end
	end
	if next(asked) == nil then
		return
	end
	it.now += 1 / 60
	local ok, problem = xpcall(game_.tick, debug.traceback, game_)
	for name, thread in asked do
		seats[name].waiting = nil
		task.spawn(thread, if ok then nil else problem)
	end
end

local asks: { [string]: (name: string, body: string) -> string? } = {}

asks["/hello"] = function(name, _body)
	if ids[name] == nil then
		lastId += 1
		ids[name] = lastId
	end
	seats[name] = {
		player = { UserId = ids[name], Name = string.lower(name), DisplayName = name, LocaleId = "en-us" },
		ready = false,
		waiting = nil,
		fired = {},
		run = {},
		awaited = {},
	}
	return tostring(ids[name])
end

asks["/ready"] = function(name, _body)
	seats[name].ready = true
	for _, thread in seats[name].awaited do
		task.spawn(thread)
	end
	return nil
end

asks["/await"] = function(_name, body)
	local seat = seats[body]
	while seat == nil do
		task.wait(0.1)
		seat = seats[body]
	end
	if not seat.ready then
		table.insert(seat.awaited, coroutine.running())
		coroutine.yield()
	end
	return nil
end

asks["/"] = function(name, body)
	local seat = seats[name]
	local said = Plain.decode(buffer.fromstring(body))
	for _, intent in said.sent do
		it.remotes.Intents.OnServerEvent:fire(seat.player, intent)
	end
	for _, one in said.done do
		table.insert(done, one)
	end
	seat.waiting = coroutine.running()
	task.defer(tick)
	local problem = coroutine.yield()
	if problem ~= nil then
		error(problem, 0)
	end
	local answer: any = { about = it.remotes.About.Value, fired = seat.fired, run = seat.run, done = {} }
	seat.fired, seat.run = {}, {}
	if seat.player.UserId == 7 then
		answer.done = done
		done = {}
	end
	return buffer.tostring(Plain.encode(answer))
end

asks["/run"] = function(_name, body)
	local what = Plain.decode(buffer.fromstring(body))
	table.insert(assert(seats[what.to], `{what.to} isn't here`).run, what)
	return nil
end

asks["/bye"] = function(name, _body)
	local seat = seats[name]
	if seat ~= nil then
		seats[name] = nil
		game_:remove(seat.player)
		tick()
	end
	return nil
end

asks["/eval"] = function(_name, body)
	return evaluate(body)
end

net.serve(assert(tonumber(process.args[1]), "a port"), function(request: any): any
	local ok, out = xpcall(asks[request.path], debug.traceback :: any, request.headers.player, request.body)
	return { status = if ok then 200 else 500, body = tostring(out or "") }
end)
print("ready")
