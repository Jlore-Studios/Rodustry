--!strict
-- Rodustry: original file (GPL-3.0).
-- Rodustry's own modes on the Roblox server: what its players are told of a round, how one round follows another, and the
-- votes of Tower Defense, over the remotes (roblox/server/Modes and Game).

local assert = require("../assert")
local games = require("./games")
local Events = require("../../src/core/arc/Events") :: any
local EventType = require("../../src/core/game/EventType") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local NetClient = require("../../src/core/core/NetClient") :: any
local NameStyles = require("../../src/net/NameStyles")
local PacketCodec = require("../../src/net/PacketCodec") :: any
local place = require("./place")
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any

local setup, count, names = games.setup, games.count, games.names

-- What a machine was told in words since the last time: the texts of these packets, in order, but for who came and
-- went, and the goal that each round begins with, which has a test of its own. How the round stands is the mission of its rules.
local WORDS = { infoMessage = true, infoToast = true, sendMessage = true, setRule = true }

-- The text that a client's rules have once it has handled the packet.
local function missionOf(packet: any): string
	local rules = Vars.state.rules
	local was = rules.mission
	NetClient.setRule(packet.rule, packet.jsonData)
	local mission = rules.mission
	rules.mission = was
	return mission
end

local GOAL = "^%[accent%][%w ]+%.%[%] "

local function told(machine: place.Machine, call: string?): { string }
	local out = {}
	for _, data in machine.packets do
		local packet = PacketCodec.read(data, true)
		if WORDS[packet.call] and (call == nil or call == "goal" or packet.call == call) then
			packet:handled()
			if packet.call == "setRule" then
				assert.equal(packet.rule, "mission")
				table.insert(out, missionOf(packet))
				continue
			end
			local goal = packet.call == "sendMessage" and string.match(packet.message, GOAL) ~= nil
			if string.match(packet.message, " has d?i?s?connected%.$") == nil and goal == (call == "goal") then
				table.insert(out, packet.message)
			end
		end
	end
	table.clear(machine.packets)
	return out
end

local function play(it: games.Setup, options: { [string]: any })
	it.options = options
	it.game:begin()
end

local function confirm(machine: place.Machine)
	machine.link:send({ type = "connectConfirm" })
end

local function playerOf(machine: place.Machine): any
	return Groups.player:find(function(player: any): boolean
		return player:uuid() == tostring(machine.player.UserId)
	end)
end

-- The hex that a team holds.
local function hexOf(it: games.Setup, team: string): number
	for i, hex in it.game.world:hexes() do
		if hex.team == team then
			return i
		end
	end
	error(`{team} has no hex`)
end

return {
	["whoever enters a round is told what there is to do in it"] = function()
		setup(function(it)
			local map = it.options.map
			for _, one in
				{
					{ { mode = "hexPvp", config = { rings = 1 } }, "Hex PvP." },
					{ { mode = "towerDefense" }, "Tower Defense." },
					{ { map = map }, "Survival." },
					{ { map = map, mode = "sandbox" }, "Sandbox." },
				} :: { { any } }
			do
				play(it, one[1])
				local ana = it.enter(`ana{one[2]}`)
				it.tick(30)
				-- In the middle of it too.
				local bo = it.enter(`bo{one[2]}`)
				it.tick(1)
				for _, machine in { ana, bo } do
					local goals = told(machine, "goal")
					assert.equal(#goals, 1)
					assert.equal(string.find(goals[1], `[accent]{one[2]}[] `, 1, true), 1)
				end
				it.game:remove(ana.player)
				it.game:remove(bo.player)
			end
		end)
	end,

	["Hex PvP: each has a hex, and sees the time and their hexes"] = function()
		setup(function(it)
			play(it, { mode = "hexPvp", config = { rings = 1 } })
			assert.equal(it.game:planets(), { "serpulo" })
			local ana, bo = it.enter("ana"), it.enter("bo")
			it.tick(59)
			local first, second = playerOf(ana).team, playerOf(bo).team
			assert.truthy(first ~= second and first ~= Team.derelict and second ~= Team.derelict)
			assert.equal(told(ana), { "[accent]A hex is yours.[]" })
			it.tick(1)
			assert.equal(told(ana), { "44:59 left\nYour hexes: [accent]1[]" })
			it.tick(59)
			assert.equal(told(ana), {})
			it.tick(1)
			assert.equal(told(ana), { "44:58 left\nYour hexes: [accent]1[]" })

			local function take(from: any, by: any)
				local core = from:core()
				core.lastDamage = by
				core:kill()
				it.tick(1)
			end
			-- Ana takes a free hex, Bo takes one of hers, and she takes both of his.
			told(bo)
			take(Team.blue, first)
			assert.equal(told(ana, "infoToast"), { "[accent]A hex is yours.[]" })
			assert.equal(told(bo), {})
			take(first, second)
			assert.equal(told(ana), { "[scarlet]You lost a hex.[]" })
			assert.equal(told(bo), { "[accent]A hex is yours.[]" })
			take(second, first)
			assert.equal(told(bo), { "[scarlet]You lost a hex.[]" })
			take(second, first)
			assert.equal(told(ana, "infoToast"), { "[accent]A hex is yours.[]", "[accent]A hex is yours.[]" })
			assert.equal(told(bo), {
				"[scarlet]You are out.[] You watch until the next round.",
				"[accent]The round is over.[] One player is left.\n"
					.. "[accent]1.[] ana: 3 hexes\n[accent]2.[] bo: [lightgray]out at 0:03[]\n"
					.. "New game begins in 12 seconds.",
			})
		end)
	end,

	["Hex PvP: who finds no hex free watches, and has one in the next round"] = function()
		setup(function(it)
			play(it, { mode = "hexPvp", config = { rings = 0, roundTicks = 200 } })
			local ana, bo = it.enter("ana"), it.enter("bo")
			it.tick(60)
			assert.equal(playerOf(bo).team, Team.derelict)
			assert.equal(told(bo), { "0:03 left\n[lightgray]You are watching. The next round has a place for you.[]" })
			told(ana)
			it.tick(140)
			assert.equal(told(bo, "infoMessage"), {
				"[accent]The round is over.[] The time is up.\n[accent]1.[] ana: 1 hex\nNew game begins in 12 seconds.",
			})
			it.tick(60)
			assert.equal(told(bo), { "The round is over\n" })
			assert.equal(it.game.round, 2)
			it.tick(it.Game.EXTRA_TICKS - 61)
			assert.equal(it.game.round, 2)

			-- The next round has another map, and lets them in one after another.
			it.options.config.rings = 1
			local seed = Vars.state.rules
			it.tick(1)
			assert.equal(it.game.round, 3)
			assert.truthy(Vars.state.rules ~= seed)
			assert.equal(it.game.world:status().round.number, 1)
			it.tick(2)
			assert.equal(count(it.heard(bo), "WorldStream"), 1)
			confirm(ana)
			confirm(bo)
			it.tick(1)
			assert.equal(names(it), { "ana", "bo" })
			assert.truthy(hexOf(it, playerOf(bo).team.name) ~= hexOf(it, playerOf(ana).team.name))
		end)
	end,

	["who enters looks at their hex or core, or without one at another's, and not at the map's empty corner"] = function()
		setup(function(it)
			local first = it.options
			play(it, { mode = "hexPvp", config = { rings = 1 } })
			local function looks(machine: place.Machine): { { number } }
				local out = {}
				for _, data in machine.packets do
					local packet = PacketCodec.read(data, true)
					if packet.call == "setCameraPosition" then
						packet:handled()
						table.insert(out, { packet.x, packet.y })
					end
				end
				table.clear(machine.packets)
				return out
			end
			local ana, bo = it.enter("ana"), it.enter("bo")
			local cy = it.enter("cy")
			it.tick(5)
			for _, machine in { ana, bo, cy } do
				local hex = it.game.world:hexes()[hexOf(it, playerOf(machine).team.name)]
				assert.equal(looks(machine), { { hex.x * 8, hex.y * 8 } })
			end
			-- Whoever has the first hex takes the second's, and has the most. The second leaves and is back.
			local all = { ana, bo, cy }
			table.sort(all, function(a: place.Machine, b: place.Machine): boolean
				return hexOf(it, playerOf(a).team.name) < hexOf(it, playerOf(b).team.name)
			end)
			local leader, second = playerOf(all[1]).team, all[2]
			local core = playerOf(second).team:core()
			core.lastDamage = leader
			core:kill()
			it.tick(5)
			second.link:leave()
			looks(second)
			second.link:enter({})
			confirm(second)
			it.tick(5)
			local own = it.game.world:hexes()[hexOf(it, leader.name)]
			assert.equal(looks(second), { { own.x * 8, own.y * 8 } })
			-- Tower Defense gives them their team as late as Hex PvP does.
			play(it, { mode = "towerDefense" })
			local dan = it.enter("dan")
			it.tick(5)
			local base = playerOf(dan).team:core()
			assert.equal(looks(dan), { { base.x, base.y } })
			-- Elsewhere their client knows.
			play(it, first)
			local eve = it.enter("eve")
			it.tick(5)
			assert.truthy(playerOf(eve).team:core() ~= nil)
			assert.equal(looks(eve), {})
		end)
	end,

	["Hex PvP: when everyone has left, a new round waits for the first to come"] = function()
		setup(function(it)
			play(it, { mode = "hexPvp", config = { rings = 1 } })
			local ana = it.enter("ana")
			it.tick(30)
			ana.link:leave()
			local over = it.events[#it.events - 1]
			assert.equal({ over.type, over.reason, it.events[#it.events].type }, { "hexRoundOver", "empty", "left" })
			assert.equal(it.game.round, 2)
			it.tick(1)
			assert.equal(it.game.round, 3)
			it.tick(100)
			assert.equal({ it.game.round, it.game.world:status().tick }, { 3, 0 })
			it.place.now += 20
			ana.link:enter({})
			confirm(ana)
			it.tick(1)
			assert.truthy(playerOf(ana).team ~= Team.derelict)
		end)
	end,

	["Hex PvP: a long list of places is cut short"] = function()
		setup(function(it)
			local Modes = it.place.server.load("roblox/server/Modes")
			local places = {}
			for i = 1, 12 do
				places[i] = { place = i, name = `p{i}`, hexes = 13 - i }
			end
			local text = Modes.over({ type = "hexRoundOver", reason = "timer", placements = places })
			local lines = string.split(text, "\n")
			assert.equal(
				{ #lines, lines[11], lines[12] },
				{
					12,
					"[accent]10.[] p10: 3 hexes",
					"[lightgray]and 2 more[]",
				} :: { any }
			)
			places[12], places[11] = nil, nil
			text = Modes.over({ type = "hexRoundOver", reason = "timer", placements = places })
			assert.equal(#string.split(text, "\n"), 11)
			assert.equal(Modes.over({ type = "roundOver" }), nil)
		end)
	end,

	["Tower Defense: a vote opens another player's building, by a command"] = function()
		setup(function(it)
			play(it, { mode = "towerDefense" })
			local ana, bo, cy = it.enter("ana"), it.enter("bo"), it.enter("cy")
			it.tick(60)
			assert.equal(it.game:planets(), { "serpulo" })
			-- The waves are the game's own to show.
			assert.equal(told(bo), {})
			local core = Team.sharded:core().tile
			local tile = Vars.world:tile(core.x + 6, core.y)
			tile:setNet(Vars.content:block("router"), Team.sharded, 0)
			Events.fire(EventType.BlockBuildBeginEvent.new(tile, Team.sharded, playerOf(ana).unit, false))
			local function say(machine: place.Machine, command: string): { string }
				told(machine)
				it.tick(1)
				machine.link:send({ type = "sendChatMessage", message = command })
				it.tick(1)
				return told(machine, "sendMessage")
			end
			local function point(machine: place.Machine, x: number, y: number)
				local player = playerOf(machine)
				player.mouseX, player.mouseY = x, y
			end
			local at = `{tile.x}, {tile.y}`

			assert.equal(say(bo, "/break y"), { "[scarlet]There is no vote you can take part in." })
			assert.equal(say(bo, "/break 5"), { "[scarlet]Vote either 'y' (yes) or 'n' (no)." })
			point(bo, -30, 8)
			assert.equal(say(bo, "/break"), { "[scarlet]Tile is off the map." })
			point(bo, 8, Vars.world:height() * 8)
			assert.equal(say(bo, "/break"), { "[scarlet]Tile is off the map." })
			point(bo, tile.x * 8 + 24, tile.y * 8 + 24)
			assert.equal(say(bo, "/break"), { "[scarlet]No building is there." })
			point(ana, tile.x * 8, tile.y * 8)
			assert.equal(say(ana, "/break"), {
				"[scarlet]You may take it down without a vote.",
			})

			-- Anywhere on it.
			told(cy)
			point(bo, tile.x * 8 + 3.9, tile.y * 8 - 3.9)
			local called = `[accent]bo[] wants to take down the building at {at}, which another player built. `
				.. "It takes 2 votes: [accent]/break y[] or [accent]/break n[]."
			assert.equal(say(bo, "/break"), { called })
			-- And sees where, as the ping of who asks.
			local pings = {}
			for _, data in cy.packets do
				local packet = PacketCodec.read(data, true)
				if packet.call == "pingLocation" then
					packet:handled()
					table.insert(pings, { packet.player.name, packet.x, packet.y, packet.text } :: { any })
				end
			end
			assert.equal(pings, { { "bo", tile.x * 8, tile.y * 8, "/break" } })
			assert.equal(told(cy, "sendMessage"), { called })
			assert.equal(say(ana, "/break N"), {})
			local passed = `The vote passed: anyone may take down the building at {at}.`
			assert.equal(say(cy, "/break y"), { passed })
			assert.equal(told(bo, "sendMessage"), { passed })
			assert.equal(say(cy, "/help 2")[1] ~= nil, true)

			-- The next one doesn't pass, and who called it has left.
			local other = Vars.world:tile(core.x + 8, core.y)
			other:setNet(Vars.content:block("router"), Team.sharded, 0)
			Events.fire(EventType.BlockBuildBeginEvent.new(other, Team.sharded, playerOf(ana).unit, false))
			point(bo, other.x * 8, other.y * 8)
			say(bo, "/break")
			say(ana, "/break n")
			assert.equal(say(cy, "/break n"), {
				`The vote failed: the building at {other.x}, {other.y} stays its builder's.`,
			})
			local Modes = it.place.server.load("roblox/server/Modes")
			local styled = Modes.chat(
				{ type = "breakVote", player = "5", x = 1, y = 2, needed = 3 },
				{ { id = "5", name = "Ana" } },
				function(id: string, name: string): string
					return `<{id} {name}>`
				end
			)
			assert.truthy(string.find(styled, "[accent]<5 Ana>[] wants", 1, true), styled)
			local text = Modes.chat({ type = "breakVote", player = "gone", x = 1, y = 2, needed = 3 }, {})
			assert.equal(string.sub(text, 1, 28), "[accent]someone who left[] w")
		end)
	end,

	["Tower Defense: on a phone the command is about the building tapped last"] = function()
		setup(function(it)
			play(it, { mode = "towerDefense" })
			local ana, bo = it.enter("ana"), it.machine("bo")
			bo.link:enter({ mobile = true })
			confirm(bo)
			it.tick(60)
			local core = Team.sharded:core().tile
			local tile = Vars.world:tile(core.x + 6, core.y)
			tile:setNet(Vars.content:block("router"), Team.sharded, 0)
			Events.fire(EventType.BlockBuildBeginEvent.new(tile, Team.sharded, playerOf(ana).unit, false))
			local function ask(machine: place.Machine): { string }
				told(machine)
				machine.link:send({ type = "sendChatMessage", message = "/break" })
				it.tick(1)
				return told(machine, "sendMessage")
			end
			local function tap(machine: place.Machine, x: number, y: number)
				machine.link:send({ type = "tileTap", tile = { x = x, y = y } })
				it.tick(1)
				-- Then their finger, which is what the pointer is, goes to the chat's button.
				local player = playerOf(machine)
				player.mouseX, player.mouseY = tile.x * 8 - 56, tile.y * 8 - 16
			end

			assert.equal(ask(bo), { "[scarlet]Tap the building first." })
			tap(bo, tile.x + 3, tile.y + 3)
			assert.equal(ask(bo), { "[scarlet]No building is there." })
			tap(bo, tile.x, tile.y)
			-- What others tap is theirs, and a mouse still points.
			tap(ana, tile.x + 3, tile.y + 3)
			assert.equal(ask(ana), { "[scarlet]No building is there." })
			playerOf(ana).mouseX, playerOf(ana).mouseY = tile.x * 8, tile.y * 8
			assert.equal(ask(ana), { "[scarlet]You may take it down without a vote." })
			assert.equal(ask(bo), {
				`[accent]bo[] wants to take down the building at {tile.x}, {tile.y}, which another player built. `
					.. "It takes 2 votes: [accent]/break y[] or [accent]/break n[].",
			})

			-- The next world knows nothing of it.
			play(it, { mode = "towerDefense" })
			bo.link:enter({ mobile = true })
			confirm(bo)
			it.tick(60)
			assert.equal(ask(bo), { "[scarlet]Tap the building first." })
		end)
	end,

	["Tower Defense: nobody calls votes again and again"] = function()
		setup(function(it)
			play(it, { mode = "towerDefense" })
			local ana, bo = it.enter("ana"), it.enter("bo")
			it.tick(60)
			local core = Team.sharded:core().tile
			local tile = Vars.world:tile(core.x + 6, core.y)
			tile:setNet(Vars.content:block("router"), Team.sharded, 0)
			Events.fire(EventType.BlockBuildBeginEvent.new(tile, Team.sharded, playerOf(ana).unit, false))
			local player = playerOf(bo)
			player.mouseX, player.mouseY = tile.x * 8, tile.y * 8
			told(ana)
			-- By the command and without it.
			for i = 1, 20 do
				if i % 2 == 0 then
					bo.link:send({ type = "sendChatMessage", message = "/break" })
				else
					bo.link:send({ type = "breakVote", tile = { x = tile.x, y = tile.y } })
				end
				bo.link:send({ type = "castBreakVote", yes = false })
				it.tick(1)
			end
			-- Each is called, and has failed.
			assert.equal(#told(ana, "sendMessage"), 2 * it.Game.VOTES)
			told(bo)
			bo.link:send({ type = "sendChatMessage", message = "/break" })
			it.tick(1)
			assert.equal(told(bo, "sendMessage"), { "[scarlet]You have called enough votes for now." })
			-- Another player's are their own, and there are more after a while. Who calls it has their name's style.
			it.place.now += 61
			it.game.options.nameStyles = NameStyles.check({ gold = { colors = { "ffd700" } } })
			it.game:setAppearance({ player = bo.player }, { nameStyle = "gold" })
			bo.link:send({ type = "sendChatMessage", message = "/break" })
			it.tick(1)
			local calls = told(ana, "sendMessage")
			assert.equal(#calls, 1)
			assert.equal(string.sub(calls[1], 1, 36), "[accent][#ffd700]bo[][] wants to tak")
		end)
	end,

	["Tower Defense: the core falls, and the next map comes"] = function()
		setup(function(it)
			play(it, { mode = "towerDefense", round = "Spiral" })
			local ana = it.enter("ana")
			it.tick(90)
			told(ana)
			Team.sharded:core():kill()
			it.tick(2)
			assert.equal(told(ana), {
				"[scarlet]The core has fallen.[]\nYou held off 0 waves on Spiral, for 0:02.\nNew game begins in 12 seconds.",
			})
			it.options.round = "Longshore"
			it.tick(it.Game.EXTRA_TICKS)
			assert.equal(it.game.world:status().round.map, "Longshore")
			local Modes = it.place.server.load("roblox/server/Modes")
			local text = Modes.over({ type = "towerRoundOver", waves = 1, map = "Spiral", elapsed = 7201 })
			assert.equal(text, "[scarlet]The core has fallen.[]\nYou held off 1 wave on Spiral, for 2:01.")
			text = Modes.over({ type = "towerRoundOver", waves = 0, map = "Spiral", elapsed = 0 })
			assert.equal(text, "[scarlet]The core has fallen.[]\nYou held off 0 waves on Spiral, for 0:00.")
		end)
	end,

	["a mode of upstream's has no line of its own, nor the command"] = function()
		setup(function(it)
			local ana = it.enter("ana")
			it.tick(120)
			assert.equal(told(ana), {})
			ana.link:send({ type = "sendChatMessage", message = "/break" })
			it.tick(1)
			assert.truthy(string.find(told(ana)[1], "Unknown command", 1, true) ~= nil)
		end)
	end,
}
