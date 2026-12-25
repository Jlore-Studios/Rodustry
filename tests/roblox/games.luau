--!strict
-- Rodustry: original file (GPL-3.0).
-- The server's game (roblox/server/Game) for the specs, with its link and its texts, and the machines of its players.

local PacketCodec = require("../../src/net/PacketCodec") :: any
local place = require("./place")
local Time = require("../../src/core/arc/util/Time") :: any

local games = {}

export type Setup = {
	place: place.Place,
	game: any,
	Game: any,
	link: any,
	events: { any },
	-- What each round's world is made of, for the test to change.
	options: { [string]: any },
	-- What its map is called, if anything.
	mapName: string?,
	machine: (name: string, shown: string?, id: number?) -> place.Machine,
	-- A machine whose client has entered, and is in the world.
	enter: (name: string, shown: string?) -> place.Machine,
	-- The names of the packets a machine has heard since the last time.
	heard: (machine: place.Machine) -> { string },
	tick: (count: number) -> (),
}

-- Runs body with a game whose rounds are `options`, and ends it. more gives other options of the game's own.
function games.setup(body: (it: Setup) -> (), more: ((it: Setup) -> { [string]: any })?)
	local it: any = { place = place.new(), events = {} }
	it.options = {
		map = {
			width = 50,
			height = 40,
			blocks = {
				{ block = "core-shard", x = 10, y = 10 },
				{ block = "message", x = 14, y = 10 },
				{ block = "micro-processor", x = 16, y = 10 },
			},
		},
		seed = 3,
	}
	local server = it.place.server
	it.Game = server.load("roblox/server/Game")
	local texts = server
		.load("roblox/server/Texts")
		.new(server.load("roblox/server/TextFilter").new(), it.place.clock, function(...: any)
			it.game:refuse(...)
		end)
	it.link = server.load("roblox/server/Link").new(function(player: any, intent: buffer)
		it.game:take(player, intent)
	end, it.place.clock)
	function it.machine(name: string, shown: string?, id: number?): place.Machine
		return it.place.machine(name, shown, id)
	end
	function it.enter(name: string, shown: string?): place.Machine
		local machine = it.place.machine(name, shown)
		machine.link:enter({})
		machine.link:send({ type = "connectConfirm" })
		return machine
	end
	function it.heard(machine: place.Machine): { string }
		local out = {}
		for i, data in machine.packets do
			local packet = PacketCodec.read(data, true)
			out[i] = packet.call or packet.kind.name
		end
		table.clear(machine.packets)
		return out
	end
	function it.tick(count: number)
		for _ = 1, count do
			it.place.now += 1 / 60
			it.game:tick()
		end
	end
	-- The game sets the date, which is every world's.
	local setMillis, moved = Time.setMillis, 0
	function Time.setMillis(millis: number)
		moved += millis - Time.millis()
		setMillis(millis)
	end
	local ok, err = xpcall(function()
		local options: any = {
			link = it.link,
			texts = texts,
			clock = it.place.clock,
			rounds = function(round: number): (any, string?)
				it.options.seed = round
				return it.options, it.mapName
			end,
			name = "The place",
			most = 12,
			isAdmin = function(player: any): boolean
				return player.Name == "Boss"
			end,
			onEvent = function(event: any)
				table.insert(it.events, event)
			end,
		}
		for name, value in if more ~= nil then more(it) else {} do
			options[name] = value
		end
		it.game = it.Game.new(options)
		body(it)
	end, debug.traceback)
	if it.game ~= nil then
		it.game.world:close()
	end
	Time.setMillis = setMillis
	if moved ~= 0 then
		setMillis(Time.millis() - moved)
	end
	if not ok then
		error(err, 0)
	end
end

-- How many of these names are this one.
function games.count(names: { string }, name: string): number
	local n = 0
	for _, one in names do
		n += if one == name then 1 else 0
	end
	return n
end

-- The names of those in the world.
function games.names(it: Setup): { string }
	local out = {}
	for i, player in it.game.world:players() do
		out[i] = player.name
	end
	return out
end

return games
