--!strict
-- Rodustry: original file (GPL-3.0).
-- WorldReloader, by WorldReloader.java: who is told that a new world is coming, and who is sent it.
local assert = require("../../assert")
local keep = require("../../keep")
local players = require("../../players")
local Groups = require("../../../src/core/gen/Groups") :: any
local Net = require("../../../src/core/net/Net") :: any
local Seq = require("../../../src/core/arc/struct/Seq") :: any
local Team = require("../../../src/core/game/Team") :: any
local Vars = require("../../../src/core/Vars") :: any
local WorldReloader = require("../../../src/core/net/WorldReloader")

local tests: { [string]: () -> () } = {}

local happened: { string } = {}

-- A game with two players that have connections, the host's own and one whose connection is gone by the end.
local function game(server: boolean): { any }
	table.clear(happened)
	Vars.init()
	Groups.init()
	local connections = {}
	Vars.net = Net.new(setmetatable({
		getConnections = function(): { any }
			return connections
		end,
	}, Net.NetProvider))
	Vars.net.serverField, Vars.net.activeField = server, server
	Vars.logic = {
		reset = function()
			table.insert(happened, "reset the game")
		end,
	}
	Vars.netServer = {
		assignTeam = function(_: any, player: any, all: any): any
			local others = {}
			for _, one in all do
				table.insert(others, one.name)
			end
			table.insert(happened, `a team for {player.name} among {table.concat(others, " ")}`)
			return Team.crux
		end,
		sendWorldAndAssets = function(_: any, player: any)
			table.insert(happened, `the world to {player.name}, admin {player.admin}, of {player.team.name}`)
		end,
	}
	local all = {}
	for i, name in { "a", "b", "host", "gone" } do
		local con = nil
		if name ~= "host" then
			con = players.connection(`1.1.1.{i}`, happened)
			con.uuid = name
			con.hasConnected = true
			table.insert(connections, con)
		end
		local player = players.player(i, name, con)
		player.team, player.admin = Team.sharded, name == "b"
		player.clearUnit = function()
			table.insert(happened, `no unit for {name}`)
		end
		player.reset = function(self: any)
			self.admin, self.team = false, Team.sharded
			table.insert(happened, `reset {name}`)
		end
		if name == "host" then
			Vars.player = player
		end
		player:add()
		table.insert(all, player)
	end
	return all
end

tests["a server tells its clients, and sends them the new world"] = function()
	local all = game(true)
	local reloader = WorldReloader.new()
	reloader:begin()
	assert.equal(happened, {
		"no unit for a",
		"no unit for b",
		"no unit for gone",
		"reset the game",
		"a gets WorldDataBegin",
		"b gets WorldDataBegin",
		"gone gets WorldDataBegin",
	})
	table.clear(happened)
	reloader:begin()
	assert.equal(happened, {})
	all[4].con = nil
	reloader:end_()
	assert.equal(happened, {
		"reset a",
		"the world to a, admin false, of sharded",
		"reset b",
		"the world to b, admin true, of sharded",
	})
end

tests["with pvp each gets a team, among those who were there"] = function()
	game(true)
	local reloader = WorldReloader.new()
	reloader:begin()
	Vars.state.rules.pvp = true
	table.clear(happened)
	reloader:end_()
	assert.equal(happened[2], "a team for a among a b gone")
	assert.equal(happened[3], "the world to a, admin false, of crux")
	assert.equal(#happened, 9)
end

tests["a game with no net only resets, and a client leaves its server"] = function()
	for _, client in { false, true } do
		game(false)
		Vars.net = {
			server = function(): boolean
				return false
			end,
			client = function(): boolean
				return client
			end,
			reset = function()
				table.insert(happened, "leave")
			end,
		}
		local reloader = WorldReloader.new()
		reloader:begin()
		reloader:begin()
		reloader:end_()
		assert.equal(happened, if client then { "leave", "reset the game" } else { "reset the game" })
	end
end

return keep({ Vars }, tests)
