--!strict
-- Rodustry: original file (GPL-3.0).
-- A unit that is inside a building when the building's team loses it: it comes out and dies (Teams.destroyPayload), and is on no client
-- afterwards. Java's server tells its clients only of the first, so there it stands on their screens until the next world.
-- It comes out only if its team may have one more. That goes by the team's cores, so with the last of them gone it stays inside and is
-- gone with the building's payload, unless the rules give a cap of their own or none is asked of the team, as of the waves'.
local Api = require("../../src/api")
local Call: any = require("../../src/core/gen/Call")
local Core: any = require("../../src/core/arc/Core")
local Groups: any = require("../../src/core/gen/Groups")
local Team: any = require("../../src/core/game/Team")
local Units: any = require("../../src/core/entities/Units")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local gameclient = require("../gameclient")
local keep = require("../keep")

local CLIENTS = { "a", "b" }

-- The units that there are, but for those of the cores, as "team type".
local function units(): { string }
	local out = {}
	for _, unit in Groups.unit do
		if not unit.spawnedByCore then
			table.insert(out, `{unit.team.name} {unit.type.name}`)
		end
	end
	table.sort(out)
	return out
end

-- What an update sent, as it goes out: what must arrive first.
local function sorted(sent: { any }): { any }
	local out = {}
	for _, reliable in { true, false } do
		for _, one in sent do
			if one.reliable == reliable then
				table.insert(out, one)
			end
		end
	end
	return out
end

type Game = {
	world: any,
	-- What each client is sent, update by update, in the order in which it is made.
	sent: { [string]: { { any } } },
	step: (ticks: number) -> (),
}

type Result = { server: { string }, inside: { string }, came: number, hash: string, sent: { [string]: { { any } } } }

-- Plays a game with two clients. `holds` gives the buildings that hold a unit each, and `falls` takes them from their team. With `java` the
-- units that come out die as in Java, untold.
local function play(options: any, holds: (game: Game) -> { any }, falls: (game: Game) -> (), java: boolean): Result
	local world: any = Api.createWorld(options)
	local result: any = { sent = { a = {}, b = {} } }
	local ok, err = pcall(function()
		local function take()
			for _, id in CLIENTS do
				table.insert(result.sent[id], world:packets(id))
			end
		end
		local game: Game = {
			world = world,
			sent = result.sent,
			step = function(ticks: number)
				for _ = 1, ticks do
					world:step(1)
					take()
				end
			end,
		}
		for _, id in CLIENTS do
			world:join({ id = id, name = id, client = true, deltas = true })
		end
		take()
		for _, id in CLIENTS do
			world:apply(id, { type = "connectConfirm" })
		end
		game.step(2)

		local builds = holds(game)
		game.step(20)
		result.inside = {}
		for _, build in builds do
			local payload = build:getPayload()
			assert.truthy(payload ~= nil and payload.unit ~= nil, "a unit is inside")
			table.insert(result.inside, payload.unit.type.name)
		end
		assert.equal(units(), {}, "and nowhere else")

		local death, notify = Call.unitDeath, Units.notifyUnitSpawn
		if java then
			Call.unitDeath = function(id: number)
				Groups.unit:getByID(id):killed()
			end
		end
		result.came = 0
		Units.notifyUnitSpawn = function(unit: any)
			result.came += 1
			notify(unit)
		end
		local fell, why = pcall(function()
			falls(game)
			game.step(1)
		end)
		Call.unitDeath, Units.notifyUnitSpawn = death, notify
		assert.truthy(fell, why)
		for i, build in builds do
			assert.truthy(build:getPayload() == nil, `building {i} holds none`)
		end
		-- One that flies falls to the ground first.
		game.step(400)
		result.server = units()
		result.hash = world:hash()
	end)
	world:close()
	assert.truthy(ok, err)
	return result
end

-- What units a client has in the end.
local function has(updates: { { any } }, order: ({ any }) -> { any }): { string }
	local reader = Api.packetReader()
	local moments: { any }, found = {}, {} :: { string }
	for _, sent in updates do
		table.insert(moments, { sent = order(sent) })
	end
	moments[#moments].look = function()
		found = units()
	end
	gameclient.play(moments, function() end, function(data: buffer): any
		return reader:read(data)
	end)
	return found
end

local function asMade(sent: { any }): { any }
	return sent
end

-- A unit of this type goes into a payload conveyor of this team there, as one does that walks onto it.
local function hold(team: any, x: number, y: number, name: string): any
	Vars.world:tile(x, y):setNet(Vars.content:block("payload-conveyor"), team, 0)
	local build = Vars.world:build(x, y)
	Call.unitEnteredPayload(Vars.content:unit(name):spawn(team, build.x, build.y), build)
	return build
end

-- Plays it, of which so many units come out: no client has one in the end, and the server's world is the one of Java's method, whose clients
-- have each that was on the ground.
local function check(options: () -> any, came: number, holds: (Game) -> { any }, falls: (Game) -> ())
	local ours = play(options(), holds, falls, false)
	assert.equal(ours.inside, { "dagger", "flare" })
	assert.equal(ours.came, came, "come out")
	assert.equal(ours.server, {}, "on the server")
	for _, id in CLIENTS do
		assert.equal(has(ours.sent[id], sorted), {}, `on {id}'s client`)
		assert.equal(has(ours.sent[id], asMade), {}, `on {id}'s client, as it was made`)
	end

	local java = play(options(), holds, falls, true)
	assert.equal({ java.came, java.hash } :: { any }, { came, ours.hash } :: { any }, "the server's world is Java's")
	for _, id in CLIENTS do
		assert.equal(#has(java.sent[id], sorted), if came > 0 then 1 else 0, `on {id}'s client of Java's`)
	end
end

local function hexes(): any
	return { mode = "hexPvp", config = { rings = 1 }, seed = 3 }
end

-- The team of a player, by id.
local function teamOf(world: any, id: string): any
	for _, player in world:players() do
		if player.id == id then
			for _, team in Team.all do
				if team.name == player.team then
					return team
				end
			end
		end
	end
	return error(`no team of {id}'s`)
end

-- Has a team take the hex of a core.
local function take(core: any, by: any)
	core.iframes = 0
	core:damageTeam(by, core.health + 1)
end

-- A unit on the ground and one that flies, each in a building beside this core.
local function beside(core: any): { any }
	return {
		hold(core.team, core.tile.x + 5, core.tile.y, "dagger"),
		hold(core.team, core.tile.x - 5, core.tile.y, "flare"),
	}
end

return keep({ Core, Vars }, {
	["a hex that changes hands"] = function()
		local second: any
		check(hexes, 2, function(game: Game): { any }
			local team, other = teamOf(game.world, "a"), teamOf(game.world, "b")
			-- One more hex, so that the player stays in the round.
			for _, build in Groups.build do
				if build.block.name == team:core().block.name and build.team ~= team and build.team ~= other then
					second = build.tile
					take(build, team)
					break
				end
			end
			game.step(2)
			return beside(second.build)
		end, function(game: Game)
			take(second.build, teamOf(game.world, "b"))
		end)
	end,

	["a player's last hex, with which their team falls"] = function()
		check(hexes, 0, function(game: Game): { any }
			return beside(teamOf(game.world, "a"):core())
		end, function(game: Game)
			take(teamOf(game.world, "a"):core(), teamOf(game.world, "b"))
		end)
	end,

	["the same where the rules let every team have units"] = function()
		check(hexes, 2, function(game: Game): { any }
			Vars.state.rules.unitCap = 20
			return beside(teamOf(game.world, "a"):core())
		end, function(game: Game)
			take(teamOf(game.world, "a"):core(), teamOf(game.world, "b"))
		end)
	end,

	["a team that falls with its last core"] = function()
		check(
			function(): any
				return {
					map = {
						width = 60,
						height = 40,
						blocks = {
							{ block = "core-shard", x = 10, y = 10, team = "sharded" },
							{ block = "core-shard", x = 45, y = 30, team = "crux" },
							{ block = "core-shard", x = 10, y = 30, team = "green" },
						},
					},
					mode = "pvp",
					-- Both players may be in one team, and the game goes on.
					rules = { pvpAutoPause = false, unitCap = 20 },
					seed = 1,
				}
			end,
			2,
			function(): { any }
				return beside(Team.green:core())
			end,
			function()
				Team.green:core():kill()
			end
		)
	end,
})
