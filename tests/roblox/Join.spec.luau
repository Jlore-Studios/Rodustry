--!strict
-- Rodustry: original file (GPL-3.0).
-- A player joins the server's world from the main menu: the whole client (clients.luau), given what the demo place's
-- server sent another machine (place.luau). Both are the port, which holds one game at a time, so the server plays first.

local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local Host = require("../../src/api/Host")
local keep = require("../keep")
local place = require("./place")
local rounds = require("../../roblox/server/Rounds")
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any

type Fired = { remote: string, args: { any } }

-- What the server fires at a player who enters, in each of so many ticks, and what it says of itself then.
local function serve(ticks: number): ({ { Fired } }, any)
	local it = place.new()
	local server = it.server
	local fired: { Fired } = {}
	for _, name in { "Events", "Packets", "Snapshots" } do
		local remote = it.remotes[name]
		local fire = remote.FireClient
		remote.FireClient = function(self: any, player: any, ...: any)
			table.insert(fired, { remote = name, args = { ... } })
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
	game = server.load("roblox/server/Game").new({ link = link, texts = texts, clock = it.clock, rounds = rounds })
	local by: { { Fired } } = {}
	local ok, err = xpcall(function()
		local ana = it.machine("ana", "Ana")
		ana.link:enter({ color = "ff8000" })
		by[1] = fired
		fired = {}
		ana.link:send({ type = "connectConfirm" })
		for i = 1, ticks do
			it.now += 1 / 60
			game:tick()
			by[i + 1] = fired
			fired = {}
		end
	end, debug.traceback)
	local tile = Team.sharded:core().tile
	local state = { width = Vars.world:width(), height = Vars.world:height(), x = tile.x, y = tile.y }
	local current = Host.current()
	if current ~= nil then
		current:leave()
	end
	if not ok then
		error(err, 0)
	end
	return by, state
end

local tests = {}

tests["from the menu into the server's world, and out again"] = function()
	local by, state = serve(90)
	clients.playing(false, function(shown: clients.Shown)
		local player = shown.player
		local function fire(all: { Fired })
			for _, one in all do
				player.remotes[one.remote]:fire(table.unpack(one.args))
			end
		end
		shown.load()
		shown.frame(30)
		assert.equal(Vars.player.name, "Ana")
		assert.equal(#player.sent, 0)

		shown.click("Play")
		shown.click("JoinGame")
		assert.equal(Vars.ui.join:isShown(), true)
		assert.truthy(shown.reads("Rodustry"))
		shown.click("Map:Unknown")
		assert.equal(#player.sent, 1)
		assert.equal(player.sent[1].type, "enter")
		assert.equal(Vars.net:client(), true)

		fire(by[1])
		shown.frame(5)
		assert.equal(player.sent[2], { type = "connectConfirm" })
		assert.equal(Vars.state:isGame(), true)
		assert.equal(Vars.ui.join:isShown(), false)
		assert.equal({ Vars.world:width(), Vars.world:height() }, { state.width, state.height })
		for i = 2, #by do
			fire(by[i])
			shown.frame(1)
		end
		assert.equal(Vars.player.unit.type.name, "alpha")
		assert.equal({ Vars.player:core().tile.x, Vars.player:core().tile.y }, { state.x, state.y })
		assert.truthy(Groups.unit:size() > 0)
	end)()
end

return keep({ Core, Vars, FileSystem }, tests)
