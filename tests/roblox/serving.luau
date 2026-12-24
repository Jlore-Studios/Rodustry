--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's server for the specs of the whole client: it plays first, since the port holds one game at a time, and
-- what it fired at a player is kept for their client (clients.luau).

local Host = require("../../src/api/Host")
local place = require("./place")
local Version = require("../../src/core/core/Version") :: any

local serving = {}

-- player: whom it was fired at.
export type Fired = { remote: string, args: { any }, player: any }

export type Served = {
	it: place.Place,
	game: any,
	-- The player who entered, and what their client has to answer the server with.
	ana: place.Machine,
	-- A tick of the server, and what it fired since the last one.
	tick: () -> { Fired },
	-- What it fired since the last tick.
	take: () -> { Fired },
}

-- Has a server play these rounds, with the players of these names as a campaign's owners. play is called once Ana has asked to enter; what it returns, this does.
-- nameStyles: the place's.
function serving.play(rounds: any, play: (served: Served) -> any, owners: { string }?, nameStyles: any?): any
	local it = place.new()
	local server = it.server
	local fired: { Fired } = {}
	for _, name in { "Events", "Packets", "Snapshots" } do
		local remote = it.remotes[name]
		local fire = remote.FireClient
		remote.FireClient = function(self: any, player: any, ...: any)
			table.insert(fired, { remote = name, args = { ... }, player = player })
			fire(self, player, ...)
		end
	end
	local game: any
	local texts = server
		.load("roblox/server/Texts")
		.new(server.load("roblox/server/TextFilter").new(), it.clock, function() end)
	local link = server.load("roblox/server/Link").new(function(player: any, intent: buffer)
		game:take(player, intent)
	end, it.clock)
	-- As its entry script does. The client names the same one.
	local version = table.clone(Version)
	Version.init(Version.RODUSTRY)
	local out
	local ok, err = xpcall(function()
		game = server.load("roblox/server/Game").new({
			link = link,
			texts = texts,
			clock = it.clock,
			rounds = rounds,
			name = "Rodustry",
			most = 30,
			deltas = true,
			nameStyles = nameStyles,
			isOwner = function(player: any): boolean
				return owners ~= nil and table.find(owners, player.DisplayName) ~= nil
			end,
		})
		local ana = it.machine("ana", "Ana")
		ana.link:enter({ color = "ff8000" })
		local function take(): { Fired }
			local all = fired
			fired = {}
			return all
		end
		out = play({
			it = it,
			game = game,
			ana = ana,
			take = take,
			tick = function(): { Fired }
				it.now += 1 / 60
				game:tick()
				local all = take()
				-- Ana's client says what came, for the snapshots to be of what has changed. All of them have to be readable.
				for _, data in ana.packets do
					assert(ana.read(data) ~= nil, "a packet that can't be read")
				end
				table.clear(ana.packets)
				ana.confirm()
				return all
			end,
		})
	end, debug.traceback)
	local current = Host.current()
	if current ~= nil then
		current:leave()
	end
	for name, value in version do
		Version[name] = value
	end
	if not ok then
		error(err, 0)
	end
	return out
end

-- Hands a client what was fired, as if in its session of that number: the server's first one, if nil.
function serving.fire(player: any, all: { Fired }, session: number?)
	for _, one in all do
		if one.remote == "Events" then
			player.remotes.Events:fire(table.unpack(one.args))
		else
			player.remotes[one.remote]:fire(session or 1, one.args[2])
		end
	end
end

-- Hands a client what was fired tick by tick, and has it show a frame for every two, as a machine does that shows 30 a
-- second.
function serving.show(player: any, frame: (count: number) -> (), ticks: { { Fired } }, session: number?)
	for i, all in ticks do
		serving.fire(player, all, session)
		if i % 2 == 0 or i == #ticks then
			frame(1)
		end
	end
end

return serving
