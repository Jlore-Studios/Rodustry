--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's server for tools/play (run.sh starts it), roblox/server as a place starts it, but for the players' files,
-- which it doesn't keep: `lune run tools/play/server <port>`. Environment: MODE and MAPS say what it plays, as
-- ServerStorage's attributes do in the place (roblox/server/Playlist), and ADMINS who may use
-- the game's admin tools, names with commas between them. MODE=campaign is a campaign (docs/API.md, "The campaign") on the
-- planets that PLANETS names, or "serpulo", and OWNERS are whose it is. SECTOR=serpulo-27 has it begin there, whatever is
-- researched (tools/bases/landing.luau). MODE=factory is the base of bench/scenarios/factory.luau, with all that it makes, and MODE=crowd the
-- fight of bench/crowd.luau, as large as its environment says. STATE=file is a campaign to go on with, as keep(file) in
-- /eval has written it.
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
--   POST /eval   Luau, which it runs with Vars, Call, Groups, Team, place, started (what Server.start returned), game
--                (roblox/server/Game) and scene (the bench's world, if MODE is one) at hand, and
--                module(path) as client.luau has it. Answers with what that returns. What it puts in the table `kept` is
--                there for the next one.
local fs = require("@lune/fs")
local luau = require("@lune/luau") :: any
local net = require("@lune/net") :: any
local process = require("@lune/process") :: any
local roblox: any = require("@lune/roblox")
local task = require("@lune/task")

local Call = require("../../src/core/gen/Call") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local host = require("../../tests/roblox/host")
local landing = require("../bases/landing")
local place = require("../../tests/roblox/place")
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any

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

local heartbeat = host.signal()
server.services.RunService = { Heartbeat = heartbeat }
server.services.ServerStorage = roblox.Instance.new("Folder")
-- Asked for as the server loads, and used by nothing: the place keeps no files.
server.services.DataStoreService = {}
if process.env.MARKS ~= nil then
	-- What its start takes, by the real clock.
	server.os = os
	server.load("roblox/shared/Marks")
end
server.os = setmetatable({ clock = it.clock }, { __index = os })
server.date = (tonumber(process.env.DATE) or os.time()) * 1000
-- What waits is the loop that saves the players' files, which has none here.
server.task.wait = coroutine.yield
function server.game.BindToClose() end
function server.makers.RemoteEvent(): any
	return { OnServerEvent = host.signal() }
end
local admins = string.split(process.env.ADMINS or "", ",")
local read = function(path: string): buffer?
	return if fs.isFile(ASSETS .. path) then buffer.fromstring(fs.readFile(ASSETS .. path)) else nil
end
server.load("roblox/server/Files").read = read
local owners = string.split(process.env.OWNERS or "", ",")
local campaign = process.env.MODE == "campaign"
-- A world behind a menu, whose rounds are the server's own.
local shows = process.env.MODE == "show"
-- One of the bench's worlds, by MODE.
local scene: any = if process.env.MODE == "factory"
	then require("../../bench/scenarios/factory") :: any
	elseif process.env.MODE == "crowd" then require("../../bench/crowd") :: any
	else nil
if process.env.SECTOR ~= nil then
	landing.open(require("../../src/core/ui/dialogs/PlanetDialog") :: any)
end
local Server = server.load("roblox/server")
local started = Server.start({
	backdrop = shows,
	rounds = if campaign or shows
		then nil
		elseif scene ~= nil then function(): (any, string?)
			return scene.draw(scene.seed), process.env.MODE
		end
		else Server.playlist({ mode = process.env.MODE, maps = process.env.MAPS }),
	campaign = if campaign
		then {
			planets = string.split(process.env.PLANETS or "serpulo", ","),
			sector = if process.env.SECTOR ~= nil then landing.sector(process.env.SECTOR) else nil,
			state = if process.env.STATE ~= nil then buffer.fromstring(fs.readFile(process.env.STATE)) else nil,
			isOwner = function(player: any): boolean
				return table.find(owners, player.DisplayName) ~= nil
			end,
		}
		else nil,
	name = "Rodustry",
	most = 12,
	isAdmin = function(player: any): boolean
		return table.find(admins, player.DisplayName) ~= nil
	end,
})
if process.env.MARKS ~= nil then
	for _, line in server.load("roblox/shared/Marks").lines() do
		print(line)
	end
end
local game_ = started.game
if scene ~= nil then
	scene.fill(scene.seed)
end
local ticks = 0

local environment = {
	Vars = Vars,
	Call = Call,
	Groups = Groups,
	Team = Team,
	place = it,
	started = started,
	game = game_,
	scene = scene,
	-- The place's word on where a player looks: Server.look.
	look = function(name: string, view: string, seen: string?): boolean
		return started:look(seats[name].player, view, seen)
	end,
	views = function(): string
		return it.said.views
	end,
	kept = {},
	keep = function(path: string)
		fs.writeFile(path, buffer.tostring(started:saveCampaign()))
	end,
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
	-- Whoever asked hears of what went wrong here, or would wait for ever.
	local ok, fault = pcall(function()
		if scene ~= nil then
			ticks += 1
			scene.act(nil, ticks)
		end
		heartbeat:fire(1 / 60)
	end)
	local problem = if ok then started.runner.failure else tostring(fault)
	for name, thread in asked do
		seats[name].waiting = nil
		task.spawn(thread, problem)
	end
end

local asks: { [string]: (name: string, body: string) -> string? } = {}

asks["/hello"] = function(name, _body)
	if ids[name] == nil then
		lastId += 1
		ids[name] = lastId
	end
	seats[name] = {
		player = host.attributed({
			UserId = ids[name],
			Name = string.lower(name),
			DisplayName = name,
			LocaleId = "en-us",
		}),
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
	local answer: any = {
		about = it.remotes.About.Value,
		interval = it.remotes.About:GetAttribute("Interval"),
		fired = seat.fired,
		run = seat.run,
		done = {},
	}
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
		server.services.Players.PlayerRemoving:fire(seat.player)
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
