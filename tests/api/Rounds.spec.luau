--!strict
-- Rodustry: original file (GPL-3.0).
-- Rodustry's own modes as presets of the public API: their rounds, what is told of them, their votes, and that they are
-- the same for the same seed. What the modes do is in tests/core/modes.

local Api = require("../../src/api")
local ByteArrayOutputStream = require("../../src/core/java/ByteArrayOutputStream") :: any
local Core: any = require("../../src/core/arc/Core")
local NetworkIO = require("../../src/core/net/NetworkIO") :: any
local Team: any = require("../../src/core/game/Team")
local UnitTypes: any = require("../../src/core/content/UnitTypes")
local Vars: any = require("../../src/core/Vars")
local Groups: any = require("../../src/core/gen/Groups")
local assert = require("../assert")
local keep = require("../keep")

local open: { any } = {}

local function closing(fn: () -> ()): () -> ()
	return function()
		local ok, err = pcall(fn :: any)
		for _, world in open do
			world:close()
		end
		table.clear(open)
		if not ok then
			error(err, 0)
		end
	end
end

local function hexes(changes: { [string]: any }?): any
	local options: { [string]: any } = { mode = "hexPvp", config = { rings = 1 }, seed = 3 }
	for name, value in changes or {} :: { [string]: any } do
		options[name] = value
	end
	local world = Api.createWorld(options :: any)
	table.insert(open, world)
	return world
end

local function field(name: string): any
	return { name = name, width = 40, height = 30, floor = "stone", path = { { 5, 5 }, { 20, 5 } }, patches = {} }
end

local function towers(changes: { [string]: any }?, seed: number?): any
	local config: { [string]: any } = { firstWave = 1000000, core = "core-shard" }
	for name, value in changes or {} :: { [string]: any } do
		config[name] = value
	end
	local world = Api.createWorld({
		mode = "towerDefense",
		config = config,
		maps = { field("Field"), field("Meadow") },
		seed = seed,
	})
	table.insert(open, world)
	return world
end

-- The events of one type, all others dropped.
local function only(events: { any }, type_: string): { any }
	local out = {}
	for _, event in events do
		if event.type == type_ then
			table.insert(out, event)
		end
	end
	return out
end

local function refused(message: string, fn: () -> ())
	local ok, err: any = pcall(fn)
	assert.equal({ ok, err }, { false, message } :: { any })
end

-- The team of a player, by id.
local function teamOf(world: any, id: string): any
	for _, player in world:players() do
		if player.id == id then
			for _, team in Vars.state.teams:getActive() do
				if team.team.name == player.team then
					return team.team
				end
			end
		end
	end
	return error(`no team of {id}'s`)
end

-- Has a player's team take the core of another's.
local function take(world: any, by: string, from: string)
	local core = teamOf(world, from):core()
	core.iframes = 0
	core:damageTeam(teamOf(world, by), core.health + 1)
end

-- What a player builds or takes down, for this many ticks.
local function builds(world: any, id: string, plan: any, ticks: number)
	for _ = 1, ticks // 5 do
		assert.equal({ world:apply(id, { type = "clientSnapshot", plans = { plan }, building = true }) }, { true })
		world:step(5)
	end
end

return keep({ Core, Vars }, {
	["hexPvp gives each player a hex, and tells who holds which"] = closing(function()
		local world = hexes()
		assert.equal(world:status().round, {
			mode = "hexPvp",
			number = 1,
			running = true,
			elapsed = 0,
			left = 45 * 60 * 60,
		})
		local first = world:events()
		assert.equal(#first, 1)
		assert.equal(
			{ first[1].type, first[1].round, first[1].mode, first[1].tick },
			{ "roundStart", 1, "hexPvp", 0 } :: { any }
		)
		assert.equal(#world:hexes(), 7)
		for _, hex in world:hexes() do
			assert.equal(hex.team, world:hexes()[1].team, "nobody's")
			assert.equal(Vars.world:build(hex.x, hex.y).block.name, "core-shard")
		end

		world:join({ id = "a", name = "Ana" })
		world:join({ id = "b", name = "Bo" })
		world:step(5)
		local events = world:events()
		local joined, captured = only(events, "joined"), only(events, "hexCaptured")
		assert.equal({ #joined, #captured, #events }, { 2, 2, 4 })
		for i, id in { "a", "b" } do
			local player = world:players()[i]
			assert.equal({ player.id, player.team, player.unit ~= nil }, { id, joined[i].team, true } :: { any })
			assert.equal(captured[i].to, player.team)
			assert.equal(world:hexes()[captured[i].hex + 1].team, player.team)
		end
		local round = world:status().round
		assert.equal({ round.elapsed, round.left }, { 5, 45 * 60 * 60 - 5 })
		for _, value in { world:status(), round, world:hexes(), world:hexes()[1], events, events[1] } :: { any } do
			assert.truthy(table.isfrozen(value))
		end
	end),

	["a round ends with everyone's place, and the next has everyone back"] = closing(function()
		local world = hexes()
		for _, id in { "a", "b", "c" } do
			world:join({ id = id, name = string.upper(id) })
		end
		world:step(5)
		world:events()
		local teams = {}
		for i, player in world:players() do
			teams[i] = player.team
		end
		world:leave("c")
		world:step(3)
		take(world, "a", "b")
		world:step(2)
		local events = world:events()
		assert.equal(only(events, "teamOut"), {})
		local out = only(events, "playerOut")
		assert.equal({ out[1].player, out[1].team, out[1].hexes }, { "c", teams[3], 1 } :: { any })
		assert.equal({ out[2].player, out[2].team, out[2].hexes }, { "b", teams[2], 0 } :: { any })
		local over = only(events, "hexRoundOver")
		assert.equal(#over, 1)
		assert.equal({ over[1].round, over[1].reason }, { 1, "lastPlayer" } :: { any })
		assert.equal(
			over[1].placements,
			{
				{ player = "a", name = "A", team = teams[1], place = 1, hexes = 2 },
				{ player = "b", name = "B", team = teams[2], place = 2, hexes = 0, fell = 8 },
				{ player = "c", name = "C", team = teams[3], place = 3, hexes = 0, fell = 5 },
			} :: { any }
		)
		assert.truthy(table.isfrozen(over[1].placements) and table.isfrozen(over[1].placements[1]))
		assert.equal({ world:status().round.running, world:status().gameOver }, { false, false })

		world:startRound(-7)
		local start = world:events()[1]
		assert.equal({ start.type, start.round, start.seed }, { "roundStart", 2, -7 } :: { any })
		world:step(90)
		assert.equal(#world:players(), 2)
		for _, player in world:players() do
			assert.truthy(player.team ~= "derelict" and player.unit ~= nil, player.id)
		end
		assert.equal({ world:status().round.number, world:status().round.running }, { 2, true } :: { any })
	end),

	["the timer ends a round, and the best share a place"] = closing(function()
		local world = hexes({ config = { rings = 1, roundTicks = 30 } })
		world:join({ id = "a", name = "A" })
		world:join({ id = "b", name = "B" })
		world:step(29)
		assert.equal(only(world:events(), "hexRoundOver"), {})
		world:step(1)
		local over = only(world:events(), "hexRoundOver")[1]
		assert.equal({ over.reason, over.elapsed, over.tick }, { "timer", 30, 30 } :: { any })
		assert.equal({ over.placements[1].place, over.placements[2].place }, { 1, 1 })
		assert.equal(world:status().round.left, 0)
	end),

	["who has a client is sent each round's world, and is back once it has loaded"] = closing(function()
		local world = hexes()
		local function names(id: string): { string }
			local out = {}
			for _, one in world:packets(id) do
				local packet = Api.readPacket(one.data)
				local name = packet.call or packet.kind.name
				if name == "WorldStream" or name == "worldDataBegin" then
					table.insert(out, name)
				end
			end
			return out
		end
		-- Bo is still loading the first world as the second round starts.
		world:join({ id = "a", name = "Ana", client = true })
		world:apply("a", { type = "connectConfirm" })
		world:join({ id = "b", name = "Bo", client = true })
		world:step(5)
		assert.equal({ names("a"), names("b") }, { { "WorldStream" }, { "WorldStream" } })

		world:startRound()
		assert.equal(world:players(), {})
		assert.equal(names("a"), { "worldDataBegin", "WorldStream" })
		assert.equal(names("b"), { "worldDataBegin", "WorldStream" })
		assert.equal(
			{ world:apply("a", { type = "unitClear" }) },
			{ false, "the player's client is still loading the world" } :: { any }
		)
		world:events()
		assert.equal({ world:apply("a", { type = "connectConfirm" }) }, { true })
		assert.equal({ world:apply("b", { type = "connectConfirm" }) }, { true })
		world:step(5)
		local joined = only(world:events(), "joined")
		assert.equal({ #joined, joined[1].player }, { 1, "b" } :: { any }, "Ana never left")
		local players = world:players()
		assert.equal(#players, 2)
		for _, player in players do
			assert.truthy(player.team ~= "derelict", player.id)
		end
	end),

	["everyone's world of the next round is written once, and each has what would be written for them alone"] = closing(
		function()
			local reader = Api.packetReader()
			local written, times = NetworkIO.writeWorld, 0
			local function alone(id: string): string
				local bytes = ByteArrayOutputStream.new()
				written(Vars.net.provider:find(id).player, bytes)
				return buffer.tostring(bytes:toByteArray())
			end
			local function got(world: any, id: string): string?
				local last: string? = nil
				for _, one in world:packets(id) do
					local packet = reader:read(one.data)
					if packet.kind ~= nil and packet.kind.name == "WorldStream" then
						last = buffer.tostring(packet.stream:readAllBytes())
					end
				end
				return last
			end
			local function join(world: any, id: string, name: string)
				local options = { id = id, name = name, client = true, deltas = true, names = reader.names }
				assert.equal({ world:join(options) }, { true })
			end
			local people = { { "a", "Ana" }, { "b", "Bo, who has a longer name" }, { "c", "C" }, { "d", "Dora" } }
			local function each(world: any, writes: number, what: string)
				assert.equal(times, writes, what)
				for _, one in people do
					local stream = got(world, one[1])
					assert.truthy(stream ~= nil and stream == alone(one[1]), `{what}: the world of {one[2]}`)
				end
			end
			NetworkIO.writeWorld = function(...: any)
				times += 1
				return written(...)
			end
			local ok, err = pcall(function()
				local world = hexes()
				for _, one in people do
					join(world, one[1], one[2])
				end
				for i = 1, 3 do
					world:apply(people[i][1], { type = "connectConfirm" })
				end
				world:step(5)
				-- Dora is still loading the first world.
				times = 0
				world:startRound()
				each(world, 2, "a round")

				-- What comes after it is written as the world is then.
				for _, one in people do
					world:apply(one[1], { type = "connectConfirm" })
				end
				world:step(3)
				Vars.world:tile(60, 74):setBlock(Vars.content:block("copper-wall"), Team.derelict)
				times = 0
				for _, id in { "a", "b" } do
					Vars.netServer:sendWorldData(Vars.net.provider:find(id).player)
					assert.truthy(got(world, id) == alone(id), "a world that is asked for again")
				end
				join(world, "e", "Eve")
				assert.truthy(got(world, "e") == alone("e"), "a late player's world")
				assert.equal(times, 3)

				-- Nor is one kept from a round that couldn't start.
				assert.errors(function()
					world:startRound("no seed")
				end, "seed")
				Vars.world:tile(61, 74):setBlock(Vars.content:block("copper-wall"), Team.derelict)
				Vars.netServer:sendWorldData(Vars.net.provider:find("a").player)
				assert.truthy(got(world, "a") == alone("a"), "a world after a round that didn't start")
				world:close()

				-- With fog each team is sent the units that it sees.
				world = hexes({ rules = { fog = true } })
				for _, one in people do
					join(world, one[1], one[2])
					world:apply(one[1], { type = "connectConfirm" })
				end
				world:step(3)
				times = 0
				world:startRound()
				each(world, 4, "a round with fog")

				-- One who watches everything has no fog, and shares nothing with who has.
				for _, one in people do
					world:apply(one[1], { type = "connectConfirm" })
				end
				assert.equal({
					world:join({
						id = "w",
						name = "W",
						client = true,
						deltas = true,
						names = reader.names,
						watches = { everything = true },
					}),
				}, { true })
				world:apply("w", { type = "connectConfirm" })
				-- Until their units are there.
				world:step(60)
				local provider = Vars.net.provider
				for _, one in people do
					world:packets(one[1])
				end
				world:packets("w")
				provider:together(function()
					for _, id in { "w", "a", "b" } do
						Vars.netServer:sendWorldData(provider:find(id).player)
					end
				end)
				local whole = ""
				provider:unveiled(function()
					whole = alone("w")
				end)
				assert.truthy(got(world, "w") == whole, "the world of one who watches everything")
				local seen = { a = alone("a"), b = alone("b") }
				local hidden = 0
				for _, unit in Groups.unit do
					hidden += if unit:inFogTo(provider:find("a").player.team) then 1 else 0
				end
				assert.truthy(hidden > 0, "there is a unit that Ana can't see")
				for id, own in seen do
					assert.truthy(got(world, id) == own, `the world of {id}, after one who watches everything`)
				end
			end)
			NetworkIO.writeWorld = written
			assert.equal({ ok, err }, { true } :: { any })
		end
	),

	["towerDefense tells what gets through and what the core's fall ends, and goes on to the next map"] = closing(
		function()
			local world = towers({ firstWave = 10, waveSpacing = 200, coreDamage = 60 })
			world:join({ id = "a", name = "Ana" })
			local round = world:status().round
			assert.equal(round, {
				mode = "towerDefense",
				number = 1,
				running = true,
				elapsed = 0,
				map = "Field",
				cleared = 0,
			})
			assert.equal(world:players()[1].team, "sharded")
			assert.equal(world:hexes(), {})
			local events: { any } = {}
			repeat
				world:step(10)
				for _, event in world:events() do
					table.insert(events, event)
				end
				assert.truthy(world:status().tick < 20000, "the core falls")
			until #only(events, "towerRoundOver") > 0
			local reached = only(events, "coreReached")
			assert.truthy(#reached > 1)
			assert.equal({ reached[1].unitType, reached[1].damage }, { "dagger", 8 * 60 } :: { any })
			assert.truthy(#only(events, "wave") > 0)
			local over = only(events, "towerRoundOver")[1]
			assert.equal({ over.round, over.map, over.players }, { 1, "Field", { "a" } } :: { any })
			assert.equal(over.waves, world:status().round.cleared)
			assert.equal(over.elapsed, over.tick)

			world:startRound()
			assert.equal(world:status().round.map, "Meadow")
			world:startRound("Meadow")
			assert.equal({ world:status().round.map, world:status().round.number }, { "Meadow", 3 } :: { any })
			world:step(70)
			assert.truthy(world:players()[1].unit ~= nil)
		end
	),

	["only a block's builder takes it down, until a vote says otherwise"] = closing(function()
		local world = towers()
		for _, id in { "a", "b" } do
			world:join({ id = id, name = id })
		end
		world:step(5)
		builds(world, "a", { x = 15, y = 9, block = "copper-wall" }, 300)
		assert.equal(Vars.world:build(15, 9).block.name, "copper-wall")
		builds(world, "b", { x = 15, y = 9, breaking = true }, 200)
		assert.truthy(Vars.world:build(15, 9) ~= nil)
		world:events()

		local at = { x = 15, y = 9 }
		assert.equal(
			{ world:apply("a", { type = "breakVote", tile = at }) },
			{ false, "the player may take it down without a vote" } :: { any }
		)
		assert.equal(
			{ world:apply("a", { type = "castBreakVote", yes = true }) },
			{ false, "there is no vote the player can take part in" } :: { any }
		)
		assert.equal(
			{ world:apply("b", { type = "breakVote", tile = { x = 30, y = 20 } }) },
			{ false, "no building is there" } :: { any }
		)
		assert.equal(
			{ world:apply("b", { type = "breakVote", tile = { x = 40, y = 9 } }) },
			{ false, "tile is off the map" } :: { any }
		)
		assert.equal({ world:apply("b", { type = "breakVote", tile = at }) }, { true })
		assert.equal(
			{ world:apply("b", { type = "breakVote", tile = at }) },
			{ false, "another vote is on" } :: { any }
		)
		assert.equal(
			{ world:apply("a", { type = "castBreakVote", yes = 1 }) },
			{ false, "yes is true or false" } :: { any }
		)
		assert.equal({ world:apply("a", { type = "castBreakVote", yes = true }) }, { true })
		local events = world:events()
		assert.equal(
			{ events[1].type, events[1].player, events[1].x, events[1].y, events[1].needed },
			{ "breakVote", "b", 15, 9, 2 } :: { any }
		)
		assert.equal({ events[2].type, events[2].passed }, { "breakVoteOver", true } :: { any })
		builds(world, "b", { x = 15, y = 9, breaking = true }, 200)
		assert.equal(Vars.world:build(15, 9), nil)
	end),

	["what a player has in line doesn't take down what another built there first"] = closing(function()
		local world = towers()
		for _, id in { "a", "b" } do
			world:join({ id = id, name = id })
		end
		world:step(5)
		-- Three presses first, and then turrets, while nothing is there: Bo says nothing more after that.
		local plans: { any } = {}
		for i = 1, 3 do
			plans[i] = { x = 20 + 3 * i, y = 12, block = "graphite-press" }
		end
		-- One where Ana will build, one that only has a corner there, and one right beside it.
		table.insert(plans, { x = 15, y = 9, block = "hail" })
		table.insert(plans, { x = 14, y = 8, block = "salvo" })
		table.insert(plans, { x = 16, y = 9, block = "hail" })
		assert.equal({ world:apply("b", { type = "clientSnapshot", plans = plans, building = true }) }, { true })
		-- What a salvo costs, that it isn't for want of it that none is built.
		for _, item in Vars.content:items() do
			Team.sharded:core().items:set(item, 1000)
		end
		builds(world, "a", { x = 15, y = 9, block = "duo" }, 100)
		assert.equal(Vars.world:build(15, 9).block.name, "duo")
		assert.truthy(Vars.world:build(16, 9) == nil)
		world:step(900)
		assert.equal({
			Vars.world:build(15, 9).block.name,
			Vars.world:build(16, 9).block.name,
			Vars.world:build(23, 12).block.name,
		}, { "duo", "hail", "graphite-press" })
	end),

	["no unit picks up what another built"] = closing(function()
		local world = towers()
		for _, id in { "a", "b" } do
			world:join({ id = id, name = id })
		end
		world:step(5)
		builds(world, "a", { x = 15, y = 9, block = "duo" }, 100)
		local mega = UnitTypes.mega:spawn(Team.sharded, 15 * 8, 9 * 8 + 40)
		world:step(2)
		assert.equal(
			{ world:apply("b", { type = "setUnitCommand", unitIds = { mega.id }, command = "loadBlocks" }) },
			{ false, "Player cannot command units." } :: { any }
		)
		-- Any other command is theirs to give, and a place of its own.
		assert.equal(
			{ world:apply("b", { type = "setUnitCommand", unitIds = { mega.id }, command = "move" }) },
			{ true }
		)
		world:apply("b", { type = "commandUnits", unitIds = { mega.id }, posTarget = { x = 15 * 8, y = 9 * 8 } })
		world:step(200)
		assert.equal(Vars.world:build(15, 9).block.name, "duo")
		-- Nor what a factory tells its units, or a processor.
		Vars.world:tile(25, 12):setBlock(Vars.content:block("air-factory"), Team.sharded, 0)
		assert.equal({
			world:apply("b", { type = "tileConfig", build = { x = 25, y = 12 }, value = { command = "loadBlocks" } }),
		}, { false, "Player cannot configure a tile." } :: { any })
		assert.equal(Vars.state.rules.logicUnitControl, false)
	end),

	["a reactor that explodes takes nobody's blocks along"] = closing(function()
		local world = towers()
		world:step(5)
		local function put(name: string, x: number, y: number): any
			Vars.world:tile(x, y):setNet(Vars.content:block(name), Team.sharded, 0)
			return Vars.world:build(x, y)
		end
		local duo, reactor = put("duo", 20, 9), put("thorium-reactor", 18, 9)
		reactor.items:set(Vars.content:item("thorium"), 30)
		local ticks = 0
		while reactor:isValid() and ticks < 600 do
			world:step(1)
			ticks += 1
		end
		assert.equal(reactor:isValid(), false)
		world:step(60)
		assert.equal({ duo:isValid(), duo.health == duo.maxHealth }, { true, true })
	end),

	["a world without votes says so"] = closing(function()
		local world = hexes()
		world:join({ id = "a", name = "A" })
		assert.equal(
			{ world:apply("a", { type = "castBreakVote", yes = true }) },
			{ false, "this world has no votes" } :: { any }
		)
	end),

	["the same seed gives the same rounds, and another one others"] = closing(function()
		local function played(seed: number): { string }
			local world = hexes({ seed = seed })
			local hashes = { world:hash() }
			world:join({ id = "a", name = "A" })
			world:join({ id = "b", name = "B" })
			world:step(20)
			table.insert(hashes, world:hash())
			world:startRound()
			world:step(20)
			table.insert(hashes, world:hash())
			world:close()

			world = towers({ firstWave = 10 }, seed)
			world:join({ id = "a", name = "A" })
			world:step(200)
			table.insert(hashes, world:hash())
			world:close()
			return hashes
		end
		local first = played(3)
		assert.equal(played(3), first)
		local other = played(4)
		for i = 1, 3 do
			assert.truthy(other[i] ~= first[i], `hash {i}`)
		end
	end),

	["a show plays by itself, says where to look, and has nobody in it"] = closing(function()
		local function after(seed: number): string
			local world = Api.createWorld({ mode = "show", seed = seed } :: any)
			table.insert(open, world)
			local round = world:status().round
			assert.equal({ round.mode, round.number, round.running }, { "show", 1, true } :: any)
			local names = {}
			for i, view in world:views() do
				names[i] = view.name
				assert.truthy(view.x - view.width / 2 > 0 and view.y - view.height / 2 > 0, view.name)
			end
			assert.equal(names, { "campaign", "survival", "hex", "towers" })
			world:step(120)
			assert.equal(world:hexes(), {})
			local hash = world:hash()
			world:close()
			table.clear(open)
			return hash
		end
		local first = after(5)
		assert.equal(after(5), first)
		assert.truthy(after(6) ~= first, "another seed is the same show")
		assert.equal(towers():views(), {})
	end),

	["the hash sees what the mode keeps"] = closing(function()
		local world = towers()
		world:join({ id = "a", name = "A" })
		world:join({ id = "b", name = "B" })
		world:step(5)
		builds(world, "a", { x = 15, y = 9, block = "copper-wall" }, 300)
		local before = world:hash()
		local seen = { [before] = true }
		local function changed(what: string)
			local hash = world:hash()
			assert.truthy(not seen[hash], what)
			seen[hash] = true
		end
		world:apply("b", { type = "breakVote", tile = { x = 15, y = 9 } })
		changed("a vote")
		world:apply("a", { type = "castBreakVote", yes = false })
		assert.equal(world:hash(), before, "a vote that failed changes nothing")
		world:apply("b", { type = "breakVote", tile = { x = 15, y = 9 } })
		world:apply("a", { type = "castBreakVote", yes = true })
		changed("a building that is open to all")
	end),

	["the rules option comes after the mode's, in every round"] = closing(function()
		local world = hexes({ rules = { unitDamageMultiplier = 3, polygonCoreProtection = false } })
		for _ = 1, 2 do
			local rules = Vars.state.rules
			assert.equal(
				{ rules.unitDamageMultiplier, rules.polygonCoreProtection, rules.pvp },
				{ 3, false, true } :: { any }
			)
			world:startRound()
		end
	end),

	["an option that can't be is refused, by name, and leaves no world"] = closing(function()
		local cases: { { any } } = {
			{ { mode = "hexPvp", map = {} }, `"hexPvp" has no map option: see config` },
			{ { mode = "towerDefense", planets = {} }, `"towerDefense" has no planets option: see config` },
			{ { mode = "hexPvp", maps = {} }, `"hexPvp" makes its own maps` },
			{ { mode = "hexPvp", config = 1 }, "config is a table" },
			{ { mode = "hexPvp", config = { ring = 1 } }, `config has no "ring"` },
			{ { mode = "hexPvp", config = { rings = "1" } }, "rings in config is a number, not 1" },
			{ { mode = "hexPvp", config = { rings = -1 } }, "rings in config is a number from 0, not -1" },
			{
				{ mode = "hexPvp", config = { rings = 1.5 } },
				"rings in config is a whole number from 0 to 20, not 1.5",
			},
			{
				{ mode = "hexPvp", config = { rings = 12 } },
				"the hexes make a map of 1117 tiles a side, and 800 is the most",
			},
			{
				{ mode = "hexPvp", round = "x" },
				"a round's seed is a whole number from -2147483648 to 2147483647, not x",
			},
			{ { mode = "hexPvp", rules = { nope = 1 } }, `no rule "nope" that can be set here` },
			{ { mode = "towerDefense", round = "x" }, `no map "x"` },
			{ { mode = "towerDefense", maps = {} }, "maps is a list of one map or more" },
			{ { mode = "towerDefense", maps = { field("A"), field("A") } }, `two maps are called "A"` },
			{ { mode = "sandbox", config = {} }, `config is for "hexPvp", "towerDefense" and "show"` },
			{ { mode = "show", maps = { field("A") } }, `"show" makes its own map` },
			{ { mode = "show", config = { nonsense = 1 } }, `config has no "nonsense"` },
			{ { mode = "hexpvp" }, `no mode "hexpvp"` },
		}
		local bad = field("A")
		bad.path = { { 5, 5 } }
		table.insert(cases, { { mode = "towerDefense", maps = { bad } }, "A's path has two corners or more" })
		local off = field("A")
		off.path = { { 5, 5 }, { 39, 5 } }
		table.insert(cases, {
			{ mode = "towerDefense", maps = { off } },
			"the x of corner 2 of A's path is a whole number from 1 to 38, not 39",
		})
		for _, case in cases do
			refused(`World: {case[2]}`, function()
				Api.createWorld(case[1])
			end)
		end

		local world = hexes()
		refused(`World: "hexPvp" gives out the teams`, function()
			world:join({ id = "a", name = "A", team = "crux" })
		end)
		world:close()
		local plain = Api.createWorld({ map = { width = 20, height = 20 } })
		table.insert(open, plain)
		assert.equal(plain:status().round, nil)
		refused("World: this world's mode has no rounds", function()
			plain:startRound()
		end)
	end),
})
