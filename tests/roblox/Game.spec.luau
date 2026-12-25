--!strict
-- Rodustry: original file (GPL-3.0).
-- The game on a Roblox server (roblox/server/Game): real worlds of the API, with players' machines at the other end of
-- the remotes, and a client of the port's that is given nothing but what a machine hears.

local Api = require("../../src/api")
local assert = require("../assert")
local ByteBuffer = require("../../src/core/java/ByteBuffer")
local Core = require("../../src/core/arc/Core") :: any
local Events = require("../../src/core/arc/Events") :: any
local EventType = require("../../src/core/game/EventType") :: any
local Frames = require("../../roblox/shared/Frames")
local games = require("./games")
local Groups = require("../../src/core/gen/Groups") :: any
local keep = require("../keep")
local Logic = require("../../src/core/core/Logic") :: any
local MockApplication = require("../../src/core/arc/mock/MockApplication") :: any
local MockSettings = require("../../src/core/arc/mock/MockSettings") :: any
local Net = require("../../src/core/net/Net") :: any
local NetClient = require("../../src/core/core/NetClient") :: any
local NetworkIO = require("../../src/core/net/NetworkIO") :: any
local PacketCodec = require("../../src/net/PacketCodec") :: any
local place = require("./place")
local Player = require("../../src/core/entities/Player") :: any
local savefiles = require("../savefiles")
local Team = require("../../src/core/game/Team") :: any
local UnitTypes = require("../../src/core/content/UnitTypes") :: any
local Universe = require("../../src/core/game/Universe") :: any
local Vars = require("../../src/core/Vars") :: any

type Setup = games.Setup

local setup, count, names = games.setup, games.count, games.names

-- What a client is told of the game.
local function seen(): any
	local units = {}
	for _, unit in Groups.unit do
		if Vars.net:client() then
			unit:snapSync()
		end
		table.insert(units, { unit.id, unit.type.name, unit.team.id, unit.x, unit.y } :: { any })
	end
	table.sort(units, function(a: any, b: any)
		return a[1] < b[1]
	end)
	local core = Team.sharded:core()
	return {
		units = units,
		core = { core.tile.x, core.tile.y, core.items:get(Vars.content:item("copper")) },
		wave = Vars.state.wave,
		width = Vars.world:width(),
		map = Vars.state.map:name(),
	}
end

local function silent(): any
	return setmetatable({}, {
		__index = function()
			return function() end
		end,
	})
end

return keep({ Core, Vars }, {
	["a player enters the world, plays, leaves it and comes back"] = function()
		setup(function(it)
			local ana = it.machine("ana", "Ana")
			-- Nothing happens while nobody is in.
			it.tick(10)
			assert.equal(it.game.world:status().tick, 0)
			-- Before they enter, a client can't do a thing.
			ana.link:send({ type = "connectConfirm" })
			ana.link:leave()
			assert.equal(names(it), {})

			ana.link:enter({ mobile = true, color = "ff0000" })
			assert.equal(it.heard(ana), { "WorldStream" })
			assert.equal(names(it), {})
			ana.link:send({ type = "connectConfirm" })
			assert.equal(names(it), { "Ana" })
			assert.equal(it.game.world:players()[1].id, tostring(ana.player.UserId))
			local player = Groups.player:index(0)
			assert.equal({ player.con.mobile, player.locale, player.admin }, { true, "en-us", false } :: { any })
			assert.equal(player.color:toString(), "ff0000ff")

			it.tick(60)
			assert.equal(it.game.world:status().tick, 60)
			local heard = it.heard(ana)
			assert.truthy(count(heard, "stateSnapshot") >= 4)
			assert.truthy(count(heard, "entitySnapshot") >= 4)
			assert.truthy(#it.place.loose >= 4)
			for _, bundle in it.place.loose do
				assert.truthy(buffer.len(bundle) <= 900)
			end

			ana.link:send({ type = "clientSnapshot", pointerX = 77 })
			assert.equal(player.mouseX, 77)
			ana.link:leave()
			assert.equal(names(it), {})
			-- Nothing waits for one who is gone.
			assert.equal(it.game.world:packets(tostring(ana.player.UserId)), {})
			it.tick(5)
			assert.equal(it.game.world:status().tick, 60)
			assert.equal(it.heard(ana), {})

			-- Back at once: what they left before doesn't take them out again.
			ana.link:enter({})
			ana.link:send({ type = "connectConfirm" })
			it.tick(1)
			assert.equal(names(it), { "Ana" })
			ana.link:enter({})
			ana.link:send({ type = "connectConfirm" })
			it.tick(1)
			assert.equal(names(it), { "Ana" })
			assert.equal(count(it.heard(ana), "WorldStream"), 2)

			-- One who leaves before their client has loaded the world is out all the same.
			ana.link:leave()
			it.place.now += 10
			ana.link:enter({})
			assert.equal(it.game.seats[1].inside, true)
			ana.link:leave()
			assert.equal(it.game.seats[1].inside, false)
			it.place.now += 10
			ana.link:enter({})
			ana.link:send({ type = "connectConfirm" })
			assert.equal(names(it), { "Ana" })

			-- And out of the place.
			it.place.server.services.Players.PlayerRemoving:fire(ana.player)
			it.game:remove(ana.player)
			assert.equal(names(it), {})
			assert.equal(#it.game.seats, 0)
			assert.equal(it.game.options.texts.writers[ana.player], nil)
			it.game:remove(ana.player)
		end)
	end,

	["everyone is told who comes and who goes, and once"] = function()
		setup(function(it)
			local function said(machine: any): { string }
				local out = {}
				for _, data in machine.packets do
					local packet = PacketCodec.read(data, true)
					if packet.call == "sendMessage" then
						packet:handled()
						-- But for what there is to do, which each world begins with (Modes.spec).
						if string.find(packet.message, "[accent]Survival.[]", 1, true) == nil then
							table.insert(out, packet.message)
						end
					end
				end
				table.clear(machine.packets)
				return out
			end
			local ana, bo = it.enter("ana", "Ana"), it.enter("bo", "Bo")
			local cy = it.enter("cy", "Cy")
			it.tick(1)
			said(ana)
			said(cy)
			assert.equal(said(bo), {
				"[accent]Ana[accent] has connected.",
				"[accent]Bo[accent] has connected.",
				"[accent]Cy[accent] has connected.",
			})
			bo.link:leave()
			assert.equal(said(ana), { "[accent]Bo[accent] has disconnected." })
			assert.equal(said(bo), {})
			bo.link:enter({})
			assert.equal(said(ana), {})
			bo.link:send({ type = "connectConfirm" })
			it.tick(1)
			assert.equal(said(ana), { "[accent]Bo[accent] has connected." })
			it.game:remove(bo.player)
			assert.equal(said(ana), { "[accent]Bo[accent] has disconnected." })

			-- A new round is no news of them, but who leaves in the middle of it is.
			it.game:begin()
			it.tick(1)
			ana.link:send({ type = "connectConfirm" })
			assert.equal(said(ana), {})
			it.game:remove(cy.player)
			assert.equal(said(ana), { "[accent]Cy[accent] has disconnected." })
			it.tick(5)
			assert.equal(said(ana), {})

			-- What Roblox's chat is for isn't offered.
			it.tick(60)
			ana.link:send({ type = "sendChatMessage", message = "/help" })
			it.tick(1)
			local help = table.concat(said(ana), "\n")
			assert.truthy(string.find(help, "/votekick", 1, true) ~= nil)
			assert.equal(string.find(help, "/t", 1, true), nil)
			assert.equal(string.find(help, "/a", 1, true), nil)
		end)
	end,

	["who isn't in the world is told what the server is, and what goes on"] = function()
		setup(function(it)
			local ana, bo = it.machine("ana"), it.machine("bo")
			local function told(machine: place.Machine): any
				local data = machine.link:about()
				local host = NetworkIO.readServerData(5, "roblox", ByteBuffer.wrap(data))
				return {
					host.name,
					host.mapname,
					host.wave,
					host.players,
					host.playerLimit,
					host.mode.name,
					host.ping,
					host.address,
				}
			end
			-- From the start, before anyone is in.
			local first = { "The place", "unknown", 1, 0, 12, "survival", 5, "roblox" } :: { any }
			assert.equal(told(bo), first)
			-- The world itself has no limit: Roblox has the place's.
			assert.equal(Vars.netServer.admins:getPlayerLimit(), 0)

			-- Once a second, whether anyone is in or not.
			Vars.state.wave = 7
			it.tick(it.Game.ABOUT_TICKS - 1)
			assert.equal(told(bo), first)
			it.tick(1)
			assert.equal(told(bo)[3], 7)
			ana.link:enter({})
			ana.link:send({ type = "connectConfirm" })
			it.tick(it.Game.ABOUT_TICKS)
			assert.equal({ told(bo)[4], told(ana)[4] }, { 1, 1 })
			-- Nothing else reached who isn't in.
			assert.equal(bo.packets, {})

			-- The next round's, at once, and its map's name, which its players' clients have too.
			it.mapName = "Ridges"
			it.options.mode = "pvp"
			table.clear(ana.packets)
			it.game:begin()
			assert.equal(told(bo), { "The place", "Ridges", 1, 0, 12, "pvp", 5, "roblox" } :: { any })
			assert.equal(Vars.state.map:name(), "Ridges")
			-- And no longer once a round has none.
			it.mapName = nil
			it.game:begin()
			assert.equal(told(bo)[2], "unknown")
			-- A game that wasn't given a name and a limit.
			it.game.options.name, it.game.options.most = nil, nil
			it.game:begin()
			assert.equal(told(bo), { "Server", "unknown", 1, 0, 0, "pvp", 5, "roblox" } :: { any })
		end)
	end,

	["the content filter goes by the planets of the round that is on"] = function()
		setup(function(it)
			-- None are named, so all are allowed.
			assert.equal(it.game:planets(), nil)
			it.options.planets = { "erekir" }
			it.game:begin()
			assert.equal(it.game:planets(), { "erekir" })
			it.options.planets = nil
			it.game:begin()
			assert.equal(it.game:planets(), nil)
		end)
	end,

	["entering costs the server much, so only so often"] = function()
		setup(function(it)
			local ana = it.machine("ana")
			for _ = 1, 10 do
				ana.link:enter({})
			end
			assert.equal(count(it.heard(ana), "WorldStream"), it.Game.ENTERS)
			-- Out of the place and in again is no way around it.
			it.game:remove(ana.player)
			ana.link:enter({})
			assert.equal(it.heard(ana), {})
			it.place.now += 10
			ana.link:enter({})
			assert.equal(it.heard(ana), { "WorldStream" })
		end)
	end,

	["who joins while others play has the world a bit with each update, and who is alone at once"] = function()
		setup(function(it)
			-- A millisecond goes by each time that somebody looks at the clock.
			local function slowly()
				it.place.now += 0.001
				return it.place.now
			end
			it.game.options.clock, it.game.options.deltas = slowly, true
			it.enter("ana")
			assert.equal(#it.game.packs, 0)
			it.tick(5)
			local ben = it.machine("ben")
			ben.link:enter({})
			local other = it.machine("cleo")
			other.link:enter({})
			assert.equal(#it.game.packs, 2)
			local ticks, first = 0, nil
			while #other.packets == 0 do
				ticks += 1
				local before = it.game.world:status().tick
				it.tick(1)
				-- The game doesn't wait for it, and nothing overtakes it.
				assert.equal(it.game.world:status().tick, before + 1)
				first = first or if #ben.packets > 0 then ticks else nil
				assert.truthy(ticks < 500)
			end
			assert.truthy(first ~= nil and first > 3 and ticks > first + 3, `{first} and {ticks}`)
			assert.equal(ben.read(ben.packets[1]).kind.name, "WorldStream")
			assert.equal(other.read(other.packets[1]).kind.name, "WorldStream")
			assert.equal(#it.game.packs, 0)
			ben.link:send({ type = "connectConfirm" })
			assert.equal(names(it), { "ana", "ben" })
		end)
	end,

	["a small world is there at once, also while others play"] = function()
		setup(function(it)
			it.game.options.deltas = true
			it.enter("ana")
			it.tick(5)
			local ben = it.machine("ben")
			ben.link:enter({})
			assert.equal({ #ben.packets, #it.game.packs }, { 1, 0 })
			assert.equal(ben.read(ben.packets[1]).kind.name, "WorldStream")
		end)
	end,

	["a new round's world comes in place of one that isn't packed yet"] = function()
		setup(function(it)
			local clock = it.game.options.clock
			it.game.options.deltas = true
			it.enter("ana")
			it.tick(5)
			it.game.options.clock = function(): number
				it.place.now += 0.001
				return it.place.now
			end
			local ben = it.machine("ben")
			ben.link:enter({})
			assert.equal(#it.game.packs, 1)
			it.game.options.clock = clock
			it.game:begin()
			assert.equal(#it.game.packs, 0)
			it.tick(2)
			local worlds = 0
			for _, data in ben.packets do
				local packet = ben.read(data)
				worlds += if packet ~= nil and packet.kind ~= nil and packet.kind.name == "WorldStream" then 1 else 0
			end
			assert.equal(worlds, 1)
			ben.link:send({ type = "connectConfirm" })
			assert.truthy(table.find(names(it), "ben") ~= nil)
		end)
	end,

	["those who come while the game stands still wait no longer than a second for each other"] = function()
		setup(function(it)
			local got = {}
			for i = 1, 7 do
				local machine = it.machine(`p{i}`)
				machine.link:enter({})
				got[i] = #machine.packets
			end
			assert.equal(got, { 1, 1, 1, 1, 1, 0, 0 })
			it.place.now += 1
			local late = it.machine("late")
			late.link:enter({})
			assert.equal(#late.packets, 1)
			it.tick(2)
			assert.equal(#it.game.world:players(), 0)
			for _, seat in it.game.seats do
				assert.equal({ seat.inside, seat.waiting }, { true, false })
			end
		end)
	end,

	["what makes no sense does nothing"] = function()
		setup(function(it)
			local ana = it.enter("ana")
			local Plain = it.place.server.load("roblox/shared/Plain")
			it.heard(ana)
			for _, value in
				{
					5,
					"enter",
					{},
					{ type = 5 },
					{ type = "enter" },
					{ type = "enter", session = "1" },
					{ type = "nothing" },
					{ type = "tileTap" },
					{ type = "clientSnapshot", plans = 5 },
					{ type = "sendChatMessage" },
				} :: { any }
			do
				it.game:take(ana.player, Plain.encode(value))
			end
			it.game:take(ana.player, buffer.fromstring("noise"))
			assert.equal(it.heard(ana), {})
			assert.equal(names(it), { "ana" })
			-- A color and a phone that are neither.
			local bo = it.machine("bo")
			it.game:take(bo.player, Plain.encode({ type = "enter", session = 0, color = "red", mobile = 5 }))
			assert.equal(it.game.seats[2].inside, true)
			assert.equal(it.place.server.warnings, {})
		end)
	end,

	["a client that has the names of the content isn't sent them, whatever others say they have"] = function()
		setup(function(it)
			it.game.options.deltas = true
			local Plain = it.place.server.load("roblox/shared/Plain")
			local reader = Api.packetReader()
			local function enters(name: string, has: any): number
				local one = it.machine(name)
				it.game:take(one.player, Plain.encode({ type = "enter", session = 0, names = has }))
				-- (No more than so many a second.)
				it.place.now += 1
				local packet = reader:read(one.packets[1])
				assert.equal({ packet.kind.name, packet.inflated }, { "WorldStream", true } :: { any })
				return buffer.len(one.packets[1])
			end
			local all = enters("ana")
			assert.truthy(enters("bo", reader.names) < all - 3500)
			for i, has in { 5, "", "9:9", string.rep("9", 5000), { reader.names } } :: { any } do
				assert.truthy(enters(`cy{i}`, has) >= all - 50, i)
			end
			assert.equal(it.place.server.warnings, {})
		end)
	end,

	["one machine fills nobody else's connection, and holds nobody up"] = function()
		setup(function(it)
			it.options.map.blocks = {
				{ block = "core-shard", x = 10, y = 10 },
				{ block = "sorter", x = 14, y = 10 },
				{ block = "micro-processor", x = 16, y = 10 },
			}
			it.game:begin()
			local ana, bo = it.enter("ana"), it.enter("bo")
			it.tick(1)
			local ids = {}
			for i = 1, 1000 do
				ids[i] = UnitTypes.dagger:spawn(Team.sharded, 200 + i % 10, 200).id
			end
			it.tick(1)
			it.heard(bo)
			-- How many bytes that must arrive another player gets, while this one sends all that the link takes.
			local function heard(seconds: number, intent: any): number
				local bytes = 0
				for _ = 1, seconds * 60 do
					for _ = 1, 4 do
						ana.link:send(intent)
					end
					it.tick(1)
					for _, data in bo.packets do
						local id = buffer.readu8(data, 0)
						local packet = PacketCodec.read(data, true)
						bytes += if packet.call == "entitySnapshot" or id == 255 then 0 else buffer.len(data)
					end
					table.clear(bo.packets)
				end
				return bytes
			end
			local Game = it.Game
			for _, intent in
				{
					{ type = "commandUnits", unitIds = ids, posTarget = { x = 100, y = 100 } },
					{ type = "setUnitStance", unitIds = ids, stance = "holdfire" },
					{ type = "pingLocation", x = 100, y = 100, text = string.rep("x", 30000) },
				} :: { any }
			do
				it.place.now += 60
				local most = Game.ACT_BYTES + 4 * Game.ACT_BYTES_PER_SECOND
				local got = heard(4, intent)
				-- State snapshots and the like are besides.
				assert.truthy(got < most + 4000, `{intent.type}: {got} bytes`)
			end

			-- What they do besides goes on, and their movement isn't counted.
			assert.equal(names(it), { "ana", "bo" })
			ana.link:send({ type = "clientSnapshot", pointerX = 33 })
			assert.equal(Groups.player:index(0).mouseX, 33)

			-- A client that shows a building as set hears that it isn't.
			-- The link's own count of intents is used up by now, and full again after a second.
			it.place.now += 1
			it.game.acts:drain(ana.player.UserId, 100000, it.place.now)
			ana.link:send({ type = "clientSnapshot", pointerX = 44 })
			ana.link:send({ type = "clientPlanSnapshot", groupId = 7, plans = { { x = 20, y = 20, block = "duo" } } })
			assert.equal({ Groups.player:index(0).mouseX, Groups.player:index(0).lastPreviewPlanGroup }, { 44, 7 })
			it.heard(ana)
			ana.link:send({ type = "tileConfig", build = { x = 14, y = 10 }, value = { item = "copper" } })
			it.tick(1)
			assert.truthy(count(it.heard(ana), "blockSnapshot") >= 1)
			assert.equal(Vars.world:build(14, 10).sortItem, nil)
			it.place.now += 60
			ana.link:send({ type = "tileConfig", build = { x = 14, y = 10 }, value = { item = "copper" } })
			assert.equal(Vars.world:build(14, 10).sortItem.name, "copper")
		end)
	end,

	["a machine that asks for a building again and again gets it only so often"] = function()
		setup(function(it)
			it.options.map.blocks = {
				{ block = "core-shard", x = 10, y = 10 },
				{ block = "sorter", x = 14, y = 10 },
			}
			it.game:begin()
			local ana, bo = it.enter("ana"), it.enter("bo")
			it.tick(1)
			it.heard(ana)
			it.heard(bo)
			local Game = it.Game
			local function got(intent: any): number
				for _ = 1, 100 do
					ana.link:send(intent)
				end
				it.tick(1)
				return count(it.heard(ana), "blockSnapshot")
			end
			local asks = { type = "requestBlockSnapshot", pos = { x = 14, y = 10 } }
			-- The world sends some by itself.
			assert.truthy(got(asks) <= Game.LOOKS + 2)
			-- Nor by what isn't taken, whose answer is the same.
			it.place.now += 1
			it.game.acts:drain(ana.player.UserId, 100000, it.place.now)
			local config = { type = "tileConfig", build = { x = 14, y = 10 }, value = { item = "copper" } }
			assert.truthy(got(config) <= Game.LOOKS_PER_SECOND + 2)
			-- Another player's asks are their own.
			bo.link:send(asks)
			it.tick(1)
			assert.truthy(count(it.heard(bo), "blockSnapshot") >= 1)
		end)
	end,

	["a machine that asks for all belts again and again is shown so many, and one that asks as a client does all"] = function()
		setup(function(it)
			local blocks: { any } = { { block = "core-shard", x = 10, y = 10 } }
			local places: { number } = {}
			for i = 0, 63 do
				local x, y = 14 + i % 8, 10 + i // 8
				table.insert(blocks, { block = "router", x = x, y = y })
				table.insert(places, y * 32768 + x)
			end
			it.options.map.blocks = blocks
			it.game:begin()
			local ana, bo = it.enter("ana"), it.enter("bo")
			it.tick(1)
			it.heard(ana)
			it.heard(bo)
			local Game = it.Game
			local asks = { type = "showBuildings", places = places }
			for _ = 1, 100 do
				ana.link:send(asks)
			end
			it.tick(1)
			-- The world sends none by itself: it has no turret.
			assert.equal(count(it.heard(ana), "blockSnapshot"), Game.SHOWS // 64)
			-- Another player's are their own, and five rounds a second are no more than there may be.
			for _ = 1, 25 do
				it.place.now += 0.2
				bo.link:send(asks)
				it.tick(1)
				assert.equal(count(it.heard(bo), "blockSnapshot"), 1)
			end
		end)
	end,

	["two players who are shown by one name are told apart"] = function()
		setup(function(it)
			local first, second = it.enter("ana_1", "Ana"), it.enter("ana_2", "Ana")
			it.enter("cy", "")
			it.enter("dee", "\255")
			it.enter("Boss")
			it.tick(1)
			assert.equal(names(it), { "Ana", "@ana_2", "cy", "dee", "Boss" })
			assert.equal(it.game.world:players()[5].admin, true)
			-- The second hears nothing of its first try.
			assert.equal(it.heard(second)[1], "WorldStream")
			assert.equal(count(it.heard(first), "kick"), 0)
		end)
	end,

	["one who is kicked hears why, is out, and may not be back at once"] = function()
		setup(function(it)
			local ana, bo = it.enter("ana"), it.enter("bo")
			it.tick(1)
			it.heard(ana)
			local KickReason = (require("../../src/core/net/Packets") :: any).KickReason
			Groups.player:index(0):kick(KickReason.kick)
			it.tick(2)
			assert.equal(count(it.heard(ana), "kick"), 1)
			assert.equal(names(it), { "bo" })
			assert.equal({ it.game.seats[1].inside, it.game.seats[2].inside }, { false, true })
			assert.equal(it.events[#it.events].type, "left")
			ana.link:enter({})
			assert.equal(it.heard(ana), { "kick" })
			assert.equal(it.game.seats[1].inside, false)
			-- The last one out stops the world, but hears why first.
			it.heard(bo)
			Groups.player:index(0):kick("enough", 0)
			it.tick(5)
			assert.equal(count(it.heard(bo), "kick"), 1)
			local tick = it.game.world:status().tick
			it.tick(5)
			assert.equal(it.game.world:status().tick, tick)
		end)
	end,

	["who is kicked or banned stays out in the next round too, as long as was said"] = function()
		setup(function(it)
			local ana, bo, boss = it.enter("ana"), it.enter("bo"), it.enter("Boss")
			it.tick(1)
			local KickReason = (require("../../src/core/net/Packets") :: any).KickReason
			Groups.player:index(0):kick(KickReason.vote, 60 * 60 * 1000)
			-- As the button of the list of players does.
			boss.link:send({ type = "adminRequest", other = Groups.player:index(1).id, action = "ban" })
			it.tick(1)
			assert.equal(names(it), { "Boss" })
			-- They still try, once in a while.
			local function tries(machine: any): boolean
				it.place.now += 60
				machine.link:enter({})
				machine.link:send({ type = "connectConfirm" })
				return table.find(names(it), machine.player.Name) ~= nil
			end
			it.game:begin()
			assert.truthy(not tries(ana) and not tries(bo) and tries(boss))
			it.place.now += 1800
			it.game:begin()
			assert.truthy(not tries(ana) and not tries(bo))
			it.place.now += 1800
			it.game:begin()
			assert.truthy(tries(ana) and not tries(bo))
		end)
	end,

	["who is kicked from a world that then stands still may be back in time"] = function()
		setup(function(it)
			local ana = it.enter("ana")
			it.tick(1)
			Groups.player:index(0):kick("enough", 30000)
			it.tick(2)
			assert.equal(names(it), {})
			ana.link:enter({})
			assert.equal(it.game.seats[1].inside, false)
			it.tick(29 * 60)
			ana.link:enter({})
			assert.equal(it.game.seats[1].inside, false)
			it.tick(60)
			ana.link:enter({})
			assert.equal(it.game.seats[1].inside, true)
		end)
	end,

	["the place's owner says who is an admin"] = function()
		setup(function(it)
			local Admins = it.place.server.load("roblox/server/Admins")
			local isAdmin = Admins.of("12, 34,")
			assert.equal(
				{ isAdmin({ UserId = 12 }), isAdmin({ UserId = 34 }), isAdmin({ UserId = 3 }) },
				{ true, true, false }
			)
			assert.equal(Admins.of("")({ UserId = 12 }), false)
			assert.equal(Admins.of(nil)({ UserId = 12 }), false)
			assert.equal(Admins.of(12)({ UserId = 12 }), true)
			assert.errors(function()
				Admins.of("12, ana")
			end, "RodustryAdmins")
		end)
	end,

	["a player's texts reach the world filtered, and what isn't taken is put right"] = function()
		setup(function(it)
			local ana = it.enter("ana")
			it.tick(1)
			it.heard(ana)
			local message = Vars.world:tile(14, 10).build
			ana.link:send({ type = "tileConfig", build = { x = 14, y = 10 }, value = "a bad sign" })
			assert.equal(message.message:toString(), "a ### sign")
			assert.equal(ana.events, {})
			it.heard(ana)
			ana.link:send({ type = "tileConfig", build = { x = 14, y = 10 }, value = "another" })
			assert.equal(message.message:toString(), "a ### sign")
			assert.equal(ana.events, { { "textRefused", "soon" } })
			-- Their own machine has it as they wrote it until the server says what is there.
			it.tick(1)
			assert.equal(count(it.heard(ana), "blockSnapshot"), 1)
			ana.link:send({ type = "sendChatMessage", message = "hello" })
			assert.equal(ana.events[2], { "textRefused", "chat" })
			it.tick(60)
			assert.equal(count(it.heard(ana), "sendMessage"), 0)
			-- A command works, and answers the one who gave it.
			ana.link:send({ type = "sendChatMessage", message = "/help" })
			it.tick(1)
			assert.equal(count(it.heard(ana), "sendMessage"), 1)
		end)
	end,

	["a text that was filtered once its round was over isn't for the next"] = function()
		setup(function(it)
			local waiting: thread
			local ana = it.enter("ana")
			it.tick(1)
			it.game.options.texts.filter.hook = function(text: string): string
				waiting = coroutine.running()
				coroutine.yield()
				return text
			end
			local applied = 0
			local function write()
				coroutine.wrap(function()
					ana.link:send({ type = "tileConfig", build = { x = 14, y = 10 }, value = `sign {applied}` })
				end)()
			end
			-- What the message says once the filter has answered, a tick after the player's client is back: without a unit
			-- they couldn't write on it.
			local function answered(): string
				it.tick(2)
				assert.equal(coroutine.resume(waiting), true)
				return Vars.world:tile(14, 10).build.message:toString()
			end
			write()
			it.game:begin()
			ana.link:send({ type = "connectConfirm" })
			assert.equal(answered(), "")
			-- Nor for the player once they left and came back.
			it.place.now += 60
			applied += 1
			write()
			ana.link:enter({})
			ana.link:send({ type = "connectConfirm" })
			assert.equal(answered(), "")
			-- When nothing changed meanwhile, it is taken.
			it.place.now += 60
			applied += 1
			write()
			assert.equal(answered(), "sign 2")
			-- One who has left can't write, and hears nothing of a text that isn't taken.
			it.place.now += 60
			applied += 1
			write()
			ana.link:leave()
			it.tick(2)
			-- In place of the world, one that keeps what it is asked to do.
			local did, world = {}, it.game.world
			it.game.world = {
				apply = function(_world: any, _id: string, intent: any)
					table.insert(did, intent)
				end,
			}
			assert.equal(coroutine.resume(waiting), true)
			table.clear(ana.events)
			it.game:refuse(ana.player, "chat", { type = "tileConfig", build = { x = 14, y = 10 } })
			it.game.world = world
			assert.equal(did, {})
			assert.equal(ana.events, {})
		end)
	end,

	["a round ends, and the next begins with the same players"] = function()
		setup(function(it)
			local ana, bo = it.enter("ana", "Ana"), it.enter("bo")
			local cy = it.enter("cy")
			cy.link:leave()
			it.tick(5)
			for _, machine in { ana, bo, cy } do
				it.heard(machine)
			end
			Team.sharded:core():killed()
			local before = it.game.world
			it.tick(120)
			local heard = it.heard(ana)
			assert.equal(count(heard, "updateGameOver"), 1)
			assert.equal(count(heard, "infoMessage"), 1)
			assert.equal(it.events[#it.events].type, "roundOver")
			-- By the way that loses nothing.
			for _, bundle in it.place.loose do
				for _, data in Frames.open(bundle) do
					local call = PacketCodec.read(data, true).call
					assert.truthy(call ~= "updateGameOver" and call ~= "infoMessage")
				end
			end
			-- It shows a while longer. The ticks until its end are counted from the event.
			assert.truthy(rawequal(it.game.world, before))
			local over = it.events[#it.events].tick
			local ran = before:status().tick
			it.tick(it.Game.EXTRA_TICKS - (ran - over) - 1)
			assert.truthy(rawequal(it.game.world, before))
			it.heard(ana)
			it.heard(bo)
			it.tick(1)
			assert.truthy(before:isClosed())
			assert.equal(it.game.round, 2)
			assert.equal(it.options.seed, 2)
			assert.equal(it.heard(ana), { "worldDataBegin" })
			assert.equal(it.heard(bo), { "worldDataBegin" })
			-- They get the world one by one, a tick for each, and until all have it it is still.
			it.tick(1)
			assert.equal(it.heard(ana), { "WorldStream" })
			assert.equal(it.heard(bo), {})
			it.tick(1)
			assert.equal(it.heard(ana), {})
			assert.equal(it.heard(bo), { "WorldStream" })
			assert.equal(it.game.world:status().tick, 0)
			assert.equal(it.heard(cy), {})
			it.tick(1)
			assert.equal(it.game.world:status().tick, 1)
			-- They play again once their clients have loaded it, and the clock starts anew.
			it.tick(3)
			assert.equal(names(it), {})
			ana.link:send({ type = "connectConfirm" })
			bo.link:send({ type = "connectConfirm" })
			assert.equal(names(it), { "Ana", "bo" })
			it.tick(it.Game.EXTRA_TICKS + 5)
			assert.equal(it.game.round, 2)
		end)
	end,

	["who comes when the round is over is told that the next begins soon"] = function()
		setup(function(it)
			it.enter("ana")
			it.tick(5)
			Team.sharded:core():killed()
			it.tick(1 + 60 * 5)
			local bo = it.enter("bo")
			it.tick(1)
			local texts = {}
			for _, data in bo.packets do
				local packet = PacketCodec.read(data, true)
				if packet.call == "infoMessage" then
					packet:handled()
					table.insert(texts, packet.message)
				end
			end
			assert.equal(texts, { "This game is over.\nNew game begins in 7 seconds." })
		end)
	end,

	["who leaves or comes back before the new round has let them in is taken at their word"] = function()
		setup(function(it)
			local ana, bo, cy, di = it.enter("ana"), it.enter("bo"), it.enter("cy"), it.enter("di")
			it.tick(1)
			it.game:begin()
			for _, machine in { ana, bo, cy, di } do
				it.heard(machine)
			end
			-- What they still send of the old round is for no world.
			di.link:send({ type = "connectConfirm" })
			ana.link:leave()
			it.game:remove(bo.player)
			cy.link:enter({})
			assert.equal(it.heard(cy), { "WorldStream" })
			it.tick(1)
			assert.equal(it.heard(di), { "WorldStream" })
			assert.equal(it.game.world:status().tick, 0)
			it.tick(1)
			assert.equal(it.game.world:status().tick, 1)
			for _, machine in { ana, bo, cy } do
				assert.equal(count(it.heard(machine), "WorldStream"), 0)
			end
			cy.link:send({ type = "connectConfirm" })
			di.link:send({ type = "connectConfirm" })
			assert.equal(names(it), { "cy", "di" })
			-- When all have left, nobody is waited for.
			it.game:begin()
			cy.link:leave()
			di.link:leave()
			it.tick(3)
			assert.equal(it.game.world:status().tick, 0)
		end)
	end,

	["in a large battle the snapshots come less often, and a player gets no more bytes than Roblox carries"] = function()
		setup(function(it)
			local ana = it.enter("ana")
			-- The snapshots that came in five seconds, and the bytes of all that may be lost.
			local function five(): (number, number)
				it.heard(ana)
				table.clear(it.place.loose)
				it.tick(60 * 5)
				local bytes = 0
				for _, bundle in it.place.loose do
					bytes += buffer.len(bundle)
				end
				return count(it.heard(ana), "stateSnapshot"), bytes / 5
			end
			local usual, few = five()
			assert.truthy(usual >= 24 and usual <= 26, tostring(usual))
			assert.truthy(few < 5000, tostring(few))

			local units = {}
			local function spawn(more: number)
				Vars.state.rules.disableUnitCap = true
				for _ = 1, more do
					local x, y = 100 + #units % 20 * 10, 150 + #units // 20 * 8
					local unit = Vars.content:unit("dagger"):create(Team.sharded)
					unit:set(x, y)
					unit:add()
					table.insert(units, unit)
				end
			end
			spawn(150)
			five()
			local slower, many = five()
			assert.truthy(slower >= 10 and slower <= 15, tostring(slower))
			assert.truthy(many > 30000 and many < 42000, tostring(many))

			-- Once a second at least.
			spawn(400)
			five()
			local slowest = five()
			assert.truthy(slowest >= 4 and slowest <= 5, tostring(slowest))

			-- It is over at once.
			for _, unit in units do
				unit:remove()
			end
			it.tick(60 * 2)
			assert.equal(five(), usual)

			-- Another round begins as the first did.
			spawn(400)
			five()
			it.game:begin()
			it.tick(1)
			ana.link:send({ type = "connectConfirm" })
			assert.equal(five(), usual)
		end)
	end,

	["the winner of a pvp round is told"] = function()
		setup(function(it)
			it.options.mode = "pvp"
			table.insert(it.options.map.blocks, { block = "core-shard", x = 40, y = 30, team = "crux" })
			it.game:begin()
			local ana = it.enter("ana")
			it.enter("bo")
			it.tick(5)
			table.clear(ana.packets)
			Team.crux:core():killed()
			it.tick(60)
			local told: { any } = {}
			for _, data in ana.packets do
				local packet = PacketCodec.read(data, true)
				if packet.call == "infoMessage" or packet.call == "updateGameOver" then
					packet:handled()
					table.insert(told, packet.message or packet.winner.name)
				end
			end
			assert.equal(#told, 2)
			assert.truthy(string.find(told[1], "sharded", 1, true) ~= nil, told[1])
			assert.truthy(string.find(told[1], "victorious", 1, true) ~= nil, told[1])
			assert.truthy(string.find(told[1], "in 12 seconds", 1, true) ~= nil, told[1])
			assert.equal(told[2], "sharded")
		end)
	end,

	["a world that fails is given up for a new one, but not for ever"] = function()
		setup(function(it)
			local ana = it.enter("ana")
			it.tick(1)
			local function breakDown()
				Core.app:post(function()
					error("a broken block")
				end)
			end
			local warnings = it.place.server.warnings
			breakDown()
			it.tick(1)
			assert.equal(it.game.round, 2)
			assert.equal(#warnings, 1)
			assert.truthy(string.find(warnings[1], "a broken block", 1, true) ~= nil)
			-- A tick to let them in again, here and below.
			it.tick(1)
			ana.link:send({ type = "connectConfirm" })
			it.tick(1)
			assert.equal(names(it), { "ana" })
			breakDown()
			it.tick(1)
			assert.equal(it.game.round, 3)
			it.tick(1)
			-- One that ran well for a while starts the count again.
			it.game.age = it.Game.FAILED_EARLY
			breakDown()
			it.tick(1)
			assert.equal(it.game.round, 4)
			it.tick(1)
			breakDown()
			it.tick(1)
			assert.equal(it.game.round, 5)
			it.tick(1)
			-- To the tick.
			it.game.age = it.Game.FAILED_EARLY - 1
			breakDown()
			assert.errors(function()
				it.tick(1)
			end, "a broken block")
			assert.equal(it.game.round, 5)
		end)
	end,

	["a client has the server's game from what the remotes bring, in the next round too"] = function()
		-- What the machine heard up to each of a few moments, and the server's game then.
		local moments: { { packets: { buffer }, game: any } } = {}
		setup(function(it)
			local ana = it.machine("ana")
			local function note()
				table.insert(moments, { packets = table.clone(ana.packets), game = seen() })
				table.clear(ana.packets)
			end
			local function play()
				ana.link:send({ type = "connectConfirm" })
				for i = 1, 3 do
					Team.sharded:core().items:add(Vars.content:item("copper"), i * 7)
					Vars.content:unit("flare"):spawn(Team.sharded, 100 + i * 8, 100)
					local before = Vars.netServer.snapshotSyncTime
					repeat
						it.tick(1)
					until Vars.netServer.snapshotSyncTime ~= before
					note()
				end
			end
			ana.link:enter({})
			note()
			play()
			it.options.map.width = 64
			it.mapName = "Ridges"
			it.game:begin()
			it.tick(1)
			note()
			play()
		end)

		local client = savefiles.inGame({
			client = function()
				local confirmed, posted = 0, {}
				Core.app = MockApplication.new()
				Core.app.post = function(_: any, later: () -> ())
					table.insert(posted, later)
				end
				Core.settings = MockSettings.new()
				Vars.universe = Universe.new()
				local provider: any = setmetatable({}, Net.NetProvider)
				function provider.sendClient(_: any, packet: any)
					confirmed += if packet.call == "connectConfirm" then 1 else 0
				end
				function provider.disconnectClient() end
				Vars.net = Net.new(provider)
				Vars.ui = setmetatable({ loadfrag = silent(), join = silent(), chatfrag = silent() }, {
					__index = function()
						return function() end
					end,
				})
				-- Between two rounds the client's own logic empties its game.
				Vars.logic = setmetatable({}, { __index = Logic })
				Vars.netClient = NetClient.new()
				Vars.player = Player.create()
				Vars.player.name = "ana"
				Vars.net:setClientConnected()
				Vars.netClient:beginConnecting()
				local loads = 0
				Events.on(EventType.WorldLoadEvent, function()
					loads += 1
				end)
				for i, moment in moments do
					for _, data in moment.packets do
						Vars.net:handleClientReceived(PacketCodec.read(data, true))
						local all = posted
						posted = {}
						for _, later in all do
							later()
						end
					end
					assert.equal(seen(), moment.game, `moment {i}`)
				end
				assert.equal({ loads, confirmed }, { 2, 2 })
				Vars.net:disconnect()
			end,
		})
		client.client()
	end,
})
