--!strict
-- Rodustry: original file (GPL-3.0).
-- Players in the API's worlds: who is let in and on what team, what they may ask, and that nothing they ask can break
-- the world or reach what it hands out.

local Api = require("../../src/api")
local CallData = require("../../src/core/gen/CallData")
local Core = require("../../src/core/arc/Core")
local Groups: any = require("../../src/core/gen/Groups")
local Point2: any = require("../../src/core/arc/math/geom/Point2")
local Rand = require("../../src/core/arc/math/Rand")
local Team: any = require("../../src/core/game/Team")
local Teams: any = require("../../src/core/game/Teams")
local UnitTypes: any = require("../../src/core/content/UnitTypes")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local keep = require("../keep")

local open: { any } = {}

-- A world with sharded's core at 10,10, crux's far off, and what else is given. Its players have a tick to appear.
local function create(options: { [string]: any }?): any
	local given = options or {}
	local blocks = {
		{ block = "core-shard", x = 10, y = 10 },
		{ block = "core-shard", x = 40, y = 40, team = "crux" },
	}
	for _, block in given.blocks or {} do
		table.insert(blocks, block)
	end
	local world = Api.createWorld({
		map = { width = 50, height = 50, blocks = blocks },
		mode = given.mode,
		rules = given.rules,
		seed = given.seed,
	})
	table.insert(open, world)
	return world
end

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

local function unitOf(world: any, id: string): any
	for _, player in world:players() do
		if player.id == id then
			return Groups.unit:getByID(player.unit)
		end
	end
	return nil
end

local function withAna(options: { [string]: any }?): (any, any)
	local world = create(options)
	assert.equal({ world:join({ id = "a", name = "Ana" }) }, { true })
	world:step(1)
	return world, unitOf(world, "a")
end

local function takes(world: any, intent: any, player: string?)
	assert.equal({ world:apply(player or "a", intent) }, { true })
end

local function refuses(world: any, intent: any, reason: string, player: string?)
	assert.equal({ world:apply(player or "a", intent) }, { false, reason } :: { any })
end

return keep({ Core, Vars }, {
	["a player joins, has a unit at the core, and leaves with it"] = closing(function()
		local world = create()
		assert.equal(world:players(), {})
		assert.equal({ world:join({ id = "a", name = "Ana", color = "ff8000" }) }, { true })
		world:step(1)
		local players = world:players()
		assert.truthy(table.isfrozen(players) and table.isfrozen(players[1]))
		local ana = players[1]
		assert.equal({ ana.id, ana.name, ana.team, ana.admin }, { "a", "Ana", "sharded", false } :: { any })
		local unit = unitOf(world, "a")
		assert.equal(unit.type, UnitTypes.alpha)
		assert.equal(unit:getPlayer().color:toString(), "ff8000ff")
		assert.equal(world:status().units, 1)

		world:leave("a")
		world:leave("a")
		world:step(1)
		assert.equal({ world:players(), world:status().units }, { {}, 0 } :: { any })
		assert.equal(world:events(), {
			{ type = "joined", tick = 0, player = "a", team = "sharded" },
			{ type = "left", tick = 1, player = "a", reason = "left" },
		})
		refuses(world, { type = "unitClear" }, "no such player")
		assert.equal({ world:join({ id = "a", name = "Ana" }) }, { true })
	end),

	["who can't join is told why"] = closing(function()
		local world = create()
		assert.equal({ world:join({ id = "a", name = "Ana" }) }, { true })
		assert.equal({ world:join({ id = "a", name = "Bo" }) }, { false, "idInUse" } :: { any })
		assert.equal({ world:join({ id = "b", name = "ana" }) }, { false, "nameInUse" } :: { any })
		assert.equal({ world:join({ id = "b", name = "  " }) }, { false, "nameEmpty" } :: { any })
		assert.equal(#world:players(), 1)
		assert.equal({ world:join({ id = "b", name = "Bo", admin = true }) }, { true })
		assert.truthy(world:players()[2].admin)

		assert.errors(function()
			world:join({ id = "c", name = "Cy", team = "nobody" })
		end, 'no team "nobody"')
		assert.errors(function()
			world:join({ id = "c", name = "Cy", color = "red" })
		end, "rrggbb")
		assert.errors(function()
			world:join({ id = "", name = "Cy" })
		end, "id is a text")
		assert.errors(function()
			world:join({ id = "c", name = "Cy", skin = "x" })
		end, 'has no "skin"')
		assert.equal(#world:players(), 2)
	end),

	["a pvp world shares its players out and waits for a second team"] = closing(function()
		local world = create({ mode = "pvp" })
		world:step(3)
		assert.truthy(world:status().paused)
		world:join({ id = "a", name = "Ana" })
		world:step(3)
		assert.truthy(world:status().paused)
		world:join({ id = "b", name = "Bo" })
		world:step(3)
		assert.truthy(not world:status().paused)
		local players = world:players()
		assert.truthy(players[1].team ~= players[2].team)
		-- The host may choose. A derelict player watches.
		world:join({ id = "c", name = "Cy", team = players[1].team })
		world:join({ id = "d", name = "Di", team = "derelict" })
		world:step(120)
		players = world:players()
		assert.equal(players[3].team, players[1].team)
		assert.equal({ players[4].team, players[4].unit }, { "derelict", nil } :: { any })
		refuses(world, { type = "dropItem", angle = 0 }, "the player has no unit", "d")
	end),

	["a player flies no faster than their unit"] = closing(function()
		local world, unit = withAna()
		local x, y = unit.x, unit.y
		for _ = 1, 30 do
			takes(world, { type = "clientSnapshot", x = unit.x + 1, y = unit.y, xVelocity = 1 })
			world:step(1)
		end
		assert.truthy(unit.x > x + 20 and math.abs(unit.y - y) < 1)
		x = unit.x
		takes(world, { type = "clientSnapshot", x = x + 300, y = unit.y })
		assert.truthy(unit.x > x and unit.x < x + 20)
		-- An old unit's place isn't the new one's.
		takes(world, { type = "clientSnapshot", shooting = true, pointerX = 200, pointerY = 100 })
		assert.truthy(unit.isShooting)
		takes(world, { type = "clientSnapshot" })
		assert.truthy(not unit.isShooting)
	end),

	["a player builds, configures, rotates and breaks"] = closing(function()
		local world = withAna({ rules = { infiniteResources = true, enemyCoreBuildRadius = 80 } })
		local plans = {
			{ x = 15, y = 10, block = "sorter", config = { item = "sand" } },
			{ x = 16, y = 10, block = "conveyor", rotation = 1 },
		}
		for _ = 1, 40 do
			takes(world, { type = "clientSnapshot", plans = plans })
			world:step(5)
		end
		local sorter, conveyor = Vars.world:build(15, 10), Vars.world:build(16, 10)
		assert.equal({ sorter.block.name, sorter:config().name }, { "sorter", "sand" })
		assert.equal({ conveyor.block.name, conveyor.rotation }, { "conveyor", 1 } :: { any })

		takes(world, { type = "tileConfig", build = { x = 15, y = 10 }, value = { item = "copper" } })
		assert.equal(sorter:config().name, "copper")
		takes(world, { type = "tileConfig", build = { x = 15, y = 10 } })
		assert.equal(sorter:config(), nil)
		takes(world, { type = "rotateBlock", build = { x = 16, y = 10 }, direction = true })
		assert.equal(conveyor.rotation, 2)
		refuses(
			world,
			{ type = "rotateBlock", build = { x = 40, y = 40 }, direction = true },
			"Player cannot rotate a block."
		)

		for _ = 1, 20 do
			takes(world, { type = "clientSnapshot", plans = { { x = 16, y = 10, breaking = true } } })
			world:step(5)
		end
		assert.equal(Vars.world:build(16, 10), nil)
	end),

	["a player takes items, puts them in, and drops them"] = closing(function()
		local world, unit = withAna({
			blocks = { { block = "duo", x = 14, y = 10 }, { block = "router", x = 45, y = 10 } },
			rules = { loadout = { copper = 100 } },
		})
		Team.sharded:core().items:add(Vars.content:item("copper"), 100)
		takes(world, { type = "requestItem", build = { x = 10, y = 10 }, item = "copper", amount = 30 })
		world:step(60)
		assert.equal({ unit:item().name, unit.stack.amount }, { "copper", 30 } :: { any })
		takes(world, { type = "transferInventory", build = { x = 14, y = 10 } })
		assert.truthy(unit.stack.amount > 0 and unit.stack.amount < 30)
		takes(world, { type = "dropItem", angle = 90 })
		refuses(world, { type = "dropItem", angle = 90 }, "Player cannot drop an item.")

		local far = { x = 40, y = 40 }
		refuses(
			world,
			{ type = "requestItem", build = far, item = "copper", amount = 1 },
			"the player can't take this from here"
		)
		refuses(world, { type = "transferInventory", build = far }, "the player can't put anything in here")
		refuses(world, { type = "requestItem", build = { x = 30, y = 30 } }, "build: no building is there")
	end),

	["a player commands their team's units, and controls one"] = closing(function()
		local world, alpha = withAna()
		local mine = UnitTypes.dagger:spawn(Team.sharded, 100, 100)
		local theirs = UnitTypes.dagger:spawn(Team.crux, 200, 200)
		world:step(1)
		local ids = { mine.id, theirs.id }
		takes(world, { type = "commandUnits", unitIds = ids, posTarget = { x = 150, y = 100 } })
		assert.equal(mine.controller.targetPos.x, 150)
		assert.equal(mine.lastCommanded ~= nil, true)
		assert.equal(theirs.lastCommanded, nil)
		takes(world, { type = "commandUnits", unitIds = ids, unitTarget = theirs.id })
		assert.equal(mine.controller.attackTarget, theirs)
		takes(world, { type = "setUnitStance", unitIds = ids, stance = "stop" })
		assert.equal(mine.controller.attackTarget, nil)
		takes(world, { type = "setUnitCommand", unitIds = ids, command = "move" })
		refuses(
			world,
			{ type = "commandUnits", unitIds = ids },
			"commandUnits has a buildTarget, a unitTarget or a posTarget"
		)
		takes(world, { type = "commandBuilding", buildings = { { x = 10, y = 10 } }, target = { x = 1, y = 1 } })

		refuses(world, { type = "unitControl", unit = theirs.id }, "Player attempted to control invalid unit.")
		takes(world, { type = "unitControl", unit = mine.id })
		assert.equal(world:players()[1].unit, mine.id)
		world:step(1)
		assert.truthy(not alpha:isAdded())
		refuses(world, { type = "requestDropPayload", x = 0, y = 0 }, "the player's unit can't carry any")
		takes(world, { type = "buildingControlSelect", build = { x = 10, y = 10 } })
		world:step(1)
		assert.equal(unitOf(world, "a").type, UnitTypes.alpha)
		takes(world, { type = "unitClear" })
	end),

	["a player controls a turret, which is told by its place"] = closing(function()
		local world = withAna({ blocks = { { block = "duo", x = 20, y = 20 }, { block = "sorter", x = 22, y = 20 } } })
		local duo = Vars.world:build(20, 20)
		refuses(world, { type = "unitControl", unit = { x = 22, y = 20 } }, "unit: no unit is in this block")
		refuses(world, { type = "unitControl", unit = { x = 30, y = 20 } }, "unit: no building is there")
		takes(world, { type = "unitControl", unit = { x = 20, y = 20 } })
		world:step(1)
		assert.truthy(duo:isControlled())
		assert.equal(Groups.player:index(0).unit, duo:unit())
		takes(world, { type = "unitClear" })
		world:step(1)
		assert.truthy(not duo:isControlled())
	end),

	["a unit that can carry picks up and puts down"] = closing(function()
		local world = withAna({ blocks = { { block = "copper-wall", x = 20, y = 20 } } })
		local mega = UnitTypes.mega:spawn(Team.sharded, 160, 160)
		world:step(1)
		takes(world, { type = "unitControl", unit = mega.id })
		refuses(world, { type = "requestDropPayload", x = 160, y = 160 }, "the player's unit carries nothing")
		refuses(
			world,
			{ type = "requestBuildPayload", build = { x = 40, y = 40 } },
			"the player's unit can't pick this up"
		)
		takes(world, { type = "requestBuildPayload", build = { x = 20, y = 20 } })
		assert.equal(Vars.world:build(20, 20), nil)
		takes(world, { type = "requestDropPayload", x = mega.x, y = mega.y })
		local dagger = UnitTypes.dagger:spawn(Team.sharded, mega.x, mega.y)
		world:step(1)
		takes(world, { type = "requestUnitPayload", target = dagger.id })
		assert.truthy(not dagger:isAdded())
	end),

	["chat is told, and who floods it is out"] = closing(function()
		local world = withAna()
		refuses(world, { type = "sendChatMessage", message = "hi" }, "the player has only just joined")
		world:step(60)
		world:events()
		takes(world, { type = "sendChatMessage", message = "hello\nthere" })
		assert.equal(world:events(), { { type = "chat", tick = 61, player = "a", text = "hellothere" } } :: { any })
		refuses(
			world,
			{ type = "sendChatMessage", message = string.rep("x", 151) },
			"Player has sent a message above the text limit."
		)
		local taken, reason
		for i = 1, 100 do
			taken, reason = world:apply("a", { type = "sendChatMessage", message = `{i}` })
			if not taken then
				break
			end
		end
		assert.equal({ taken, reason }, { false, "kicked: kick" } :: { any })
		-- They are gone with the next frame.
		world:step(1)
		assert.equal(world:players(), {})
		local events = world:events()
		assert.equal(events[#events], { type = "left", tick = 61, player = "a", reason = "kick" })
		assert.equal({ world:join({ id = "a", name = "Ana" }) }, { false, "recentKick" } :: { any })
	end),

	["an admin has the game's own tools, and nobody else"] = closing(function()
		local world = create()
		for _, one in { { "a", "Ana", true }, { "b", "Bo", true }, { "c", "Cy", false } } :: { { any } } do
			world:join({ id = one[1], name = one[2], admin = one[3], client = one[1] == "a" })
		end
		world:apply("a", { type = "connectConfirm" })
		world:step(1)
		local ids: { [string]: number } = {}
		for _, player in Groups.player do
			ids[player.name] = player.id
		end
		local function asks(other: string, action: any, params: any): any
			return { type = "adminRequest", other = ids[other], action = action, params = params }
		end
		refuses(world, asks("Ana", "kick"), "the player is no admin", "c")
		refuses(world, asks("Bo", "kick"), "the other is an admin too")
		refuses(world, asks("Cy", "explode"), 'action is "kick", "ban", "trace", "wave" or "switchTeam"')
		refuses(world, asks("Cy", "switchTeam"), 'params is for "switchTeam", the team')
		refuses(world, asks("Cy", "kick", "crux"), 'params is for "switchTeam", the team')
		refuses(world, asks("Cy", "switchTeam", "nobody"), "params is the name of a team")
		refuses(world, { type = "adminRequest", other = 1e6, action = "kick" }, "other: no player has this id")
		assert.equal(#world:players(), 3)

		takes(world, asks("Cy", "switchTeam", "crux"))
		assert.equal(world:players()[3].team, "crux")
		local wave = world:status().wave
		takes(world, asks("Ana", "wave"))
		world:step(2)
		assert.equal(world:status().wave, wave + 1)
		world:packets("a")
		takes(world, asks("Cy", "trace"))
		assert.equal(Api.readPacket(world:packets("a")[1].data).call, "traceInfo")
		takes(world, asks("Cy", "ban"))
		world:step(1)
		assert.equal(#world:players(), 2)
		assert.equal({ world:join({ id = "c", name = "Cy" }) }, { false, "banned" } :: { any })
	end),

	["a menu that the server built is answered"] = closing(function()
		local world = withAna()
		local Menus = require("../../src/core/ui/Menus") :: any
		local heard: any
		local id = Menus.registerMenuBuilder(function(_player: any, result: any)
			heard = result
		end)
		local function answers(results: any): any
			return { type = "menuBuilderChoose", menuId = id, results = results }
		end
		local values = { { id = "name", value = "héllo" }, { id = "size", value = 0.1 }, { id = "on", value = true } }
		takes(world, answers({ token = { 1, 4294967295 }, result = "ok", values = values }))
		assert.equal({ heard.tokenHi, heard.tokenLo, heard:is("ok") }, { 1, 4294967295, true } :: { any })
		assert.equal({ heard:getString("name"), heard:getBool("on") }, { "héllo", true } :: { any })
		assert.equal(heard:getFloat("size"), 0.10000000149011612)
		takes(world, answers({}))
		assert.truthy(heard:wasCancelled() and heard.values.size == 0)
		heard = nil
		local long = string.rep("é", 1000)
		for _, bad in
			{
				{ nil, "results is a table" },
				{ { token = { 1 } }, "results.token is two numbers" },
				{ { token = { 1, -1 } }, "results.token[2] is a whole number from 0 to 2^32 - 1" },
				{ { result = string.rep("x", 501) }, "results.result is a text of up to 500 letters" },
				{ { values = { { id = "a" } } }, "results.values[1].value is a text, a number, true or false" },
				{ { values = { { value = 1 } } }, "results.values[1].id is a text" },
				{
					{ values = { { id = "a", value = long .. "x" } } },
					"results.values[1].value is a text of up to 1000 letters",
				},
				{ { values = table.create(6, { id = "a", value = long }) }, "results has more than 6000 letters" },
				{ { values = table.create(501, { id = "a", value = 1 }) }, "results.values is a list of up to 500" },
			} :: { { any } }
		do
			refuses(world, answers(bad[1]), bad[2])
		end
		assert.equal(heard, nil)
		Menus.menuBuilderListeners:pop()
	end),

	["taps, pings and deleted plans"] = closing(function()
		local world = withAna()
		takes(world, { type = "tileTap", tile = { x = 1, y = 2 } })
		refuses(world, { type = "tileTap", tile = { x = 50, y = 2 } }, "tile is off the map")
		takes(world, { type = "pingLocation", x = 5, y = 6 })
		takes(world, { type = "pingLocation", x = 5, y = 6, text = "here" })
		takes(world, { type = "deletePlans", positions = { { x = 1, y = 2 } } })
	end),

	["a unit that a command names again and again is commanded once"] = closing(function()
		local world = withAna()
		local ids = {}
		for i = 1, 2 do
			ids[i] = UnitTypes.dagger:spawn(Team.sharded, 200 + 20 * i, 200).id
		end
		world:step(1)
		local many = {}
		for i = 1, 1000 do
			many[i] = ids[1 + i % 2]
		end
		takes(world, { type = "commandUnits", unitIds = many, posTarget = { x = 300, y = 200 } })
		local group = Groups.unit:getByID(ids[1]).controller.group
		assert.equal(group.units.size, 2)
		assert.truthy(rawequal(Groups.unit:getByID(ids[2]).controller.group, group))
		-- One alone, however often, is no group.
		takes(world, { type = "commandUnits", unitIds = { ids[1], ids[1] }, posTarget = { x = 250, y = 200 } })
		assert.equal(Groups.unit:getByID(ids[1]).controller.group, nil)
		takes(world, { type = "setUnitCommand", unitIds = many, command = "move" })
		takes(world, { type = "setUnitStance", unitIds = many, stance = "holdfire" })
	end),

	["deleting many of many plans takes one look at each"] = closing(function()
		local world = withAna()
		local plans = Team.sharded:data().plans
		for i = 0, 999 do
			plans:addLast(Teams.BlockPlan.new(i % 40, i // 40, 0, Vars.content:block("router"), nil))
		end
		local positions = {}
		for i = 0, 999 do
			positions[i + 1] = { x = i % 40, y = 1 + i // 40 }
		end
		local looks = 0
		local x = Point2.x
		function Point2.x(pos: number): number
			looks += 1
			return x(pos)
		end
		local ok, taken = pcall(function(): boolean
			return (world:apply("a", { type = "deletePlans", positions = positions }))
		end)
		Point2.x = x
		assert.equal({ ok, taken }, { true, true })
		assert.truthy(looks <= 2000, tostring(looks))
		-- The first row is what is left.
		assert.equal(plans.size, 40)
		for _, plan in plans do
			assert.equal(plan.y, 0)
		end
	end),

	["a player shows their team what they plan to build"] = closing(function()
		local world = withAna()
		local player = Groups.player:index(0)
		local function shows(groupId: number, plans: any)
			return { world:apply("a", { type = "clientPlanSnapshot", groupId = groupId, plans = plans }) } :: { any }
		end
		local router = { x = 20, y = 10, block = "router" }
		local sorter = { x = 21, y = 10, block = "sorter", rotation = 0, config = { item = "copper" } }
		assert.equal(shows(0, { router }), { true })
		assert.equal(shows(0, { sorter }), { true })
		world:step(7)
		local plans = player:getPreviewPlans()
		assert.equal({ plans.size, plans:get(0).block.name, plans:get(1).x }, { 2, "router", 21 } :: { any })
		assert.truthy(rawequal(plans:get(1).config, Vars.content:item("copper")))
		-- Nobody builds them.
		assert.equal(player.unit.plans.size, 0)
		assert.equal(shows(1, nil), { true })
		world:step(7)
		assert.equal(player:getPreviewPlans().size, 0)

		local text = { x = 20, y = 10, block = "message", config = "words" }
		assert.equal(shows(2, { text }), { false, "plans[1].config is a number, true, false or content" })
		local code = { x = 20, y = 10, block = "micro-processor", config = { bytes = buffer.create(3) } }
		assert.equal(shows(2, { router, code }), { false, "plans[2].config is a number, true, false or content" })
		assert.equal(shows(2, { { x = 20, y = 10, breaking = true } }), { false, "plans[1] is no block to build" })
		assert.truthy(not shows(2, table.create(76, router))[1])
		assert.equal(shows(2, table.create(75, router)), { true })
	end),

	["an intent that isn't right is refused and changes nothing"] = closing(function()
		local world, unit = withAna({ blocks = { { block = "sorter", x = 14, y = 10 } } })
		local before = world:hash()
		for _, bad in
			{
				{ nil, "an intent's type is one of those in docs/API.md" },
				{ "unitClear", "an intent's type is one of those in docs/API.md" },
				{ {}, "an intent's type is one of those in docs/API.md" },
				{ { type = "setPlayerTeamEditor" }, "an intent's type is one of those in docs/API.md" },
				{ { type = "kick", reason = "x" }, "an intent's type is one of those in docs/API.md" },
				{ { type = "unitClear", player = "b" }, "unitClear has a field it can't have" },
				{ { type = "clientSnapshot", snapshotID = 9 }, "clientSnapshot has a field it can't have" },
				{ { type = "clientSnapshot", x = 0 / 0 }, "x is a number" },
				{ { type = "clientSnapshot", x = math.huge }, "x is a number" },
				{ { type = "clientSnapshot", x = 1e39 }, "x is a number" },
				{ { type = "clientSnapshot", shooting = 1 }, "shooting is true or false" },
				{ { type = "clientSnapshot", plans = table.create(21, {}) }, "plans is a list of up to 20" },
				{ { type = "clientSnapshot", plans = { { x = 1, y = 1 } } }, "plans[1].block is the name of a block" },
				{
					{ type = "clientSnapshot", plans = { { x = 1, y = 99, block = "duo" } } },
					"plans[1] is off the map",
				},
				{
					{ type = "clientSnapshot", plans = { { x = 1, y = 1, block = "duo", rotation = 4 } } },
					"plans[1].rotation is 0 to 3",
				},
				{ { type = "sendChatMessage", message = "\255" }, "message is a text" },
				{ { type = "unitControl", unit = 1.5 }, "unit is a whole number" },
				{ { type = "unitControl", unit = 123456 }, "unit: no unit has this id" },
				{ { type = "setUnitCommand", unitIds = table.create(1001, 1) }, "unitIds is a list of up to 1000" },
				{ { type = "tileConfig", build = { x = 14, y = 10 }, value = 1.5 }, "value is a whole number" },
				{ { type = "tileConfig", build = { x = 14, y = 10 }, value = {} }, "value is one thing" },
				{
					{ type = "tileConfig", build = { x = 14, y = 10 }, value = { item = "sand", block = "duo" } },
					"value is one thing",
				},
				{
					{ type = "tileConfig", build = { x = 14, y = 10 }, value = { item = "duo" } },
					"value.item is the name of an item",
				},
				{
					{ type = "tileConfig", build = { x = 14, y = 10 }, value = { bytes = buffer.create(40001) } },
					"value.bytes is a buffer of up to 40000 bytes",
				},
			} :: { any }
		do
			refuses(world, bad[1], bad[2])
		end
		assert.equal(world:hash(), before)
		assert.truthy(unit:isValid())
	end),

	["no rubbish in any field breaks a world"] = closing(function()
		local world =
			withAna({ blocks = { { block = "micro-processor", x = 14, y = 10 }, { block = "duo", x = 6, y = 10 } } })
		local mega = UnitTypes.mega:spawn(Team.sharded, 100, 100)
		UnitTypes.dagger:spawn(Team.sharded, 100, 100)
		world:step(60)
		takes(world, { type = "unitControl", unit = mega.id })
		local rand = Rand.new(7)
		local values: { any } = {
			0 / 0,
			-0.0,
			1e300,
			2 ^ 31,
			-1,
			0,
			1,
			14,
			10,
			true,
			false,
			"",
			"duo",
			"copper",
			"move",
			"\0",
			"\240",
			string.rep("é", 200),
			{},
			{ {} },
			{ x = 14, y = 10 },
			{ x = 6, y = 10 },
			{ x = 10, y = 10 },
			{ x = -1, y = 0 },
			{ x = 1.5, y = {} },
			{ item = "copper" },
			{ block = "duo" },
			{ points = { { x = 1, y = 1 } } },
			{ points = {} },
			{ bytes = buffer.create(0) },
			{ bytes = buffer.create(300) },
			{ { x = 14, y = 10, block = "duo" } },
			{ { x = 14, y = 10, breaking = true } },
			{ 1, 2, 3 },
			buffer.create(4),
			print,
		}
		for _, unit in Groups.unit do
			table.insert(values, unit.id)
			table.insert(values, { unit.id })
		end
		local units, tiles = { 1 }, { { x = 14, y = 10 }, { x = 6, y = 10 }, { x = 10, y = 10 }, { x = 40, y = 40 } }
		for _, unit in Groups.unit do
			table.insert(units, unit.id)
		end
		-- What gets past the reading more often, by the parameter's type.
		local likely: { [string]: { any } } = {
			Block = { "duo", "router" },
			Building = tiles,
			Item = { "copper", "sand" },
			Object = { "duo", { item = "sand" }, { point = { x = 6, y = 10 } }, { bytes = buffer.create(9) }, 5, true },
			["Queue<BuildPlan>"] = { { { x = 20, y = 10, block = "duo" } }, { { x = 6, y = 10, breaking = true } } },
			String = { "a", "/t hi", "/votekick a", "/vote y", "/sync", "/help 9" },
			Tile = tiles,
			Unit = units,
			UnitCommand = { "move", "rebuild", "mine" },
			UnitStance = { "stop", "shoot", "holdfire" },
			Vec2 = tiles,
			boolean = { true, false },
			float = { 0, 1, -50, 100, 3e38, 80.5 },
			int = { 0, 1, -1, 30, 2147483647, -2147483648 },
			["int[]"] = { units, tiles, {} },
		}
		local types: { string } = {}
		for name, overloads in CallData do
			if overloads[1].allows ~= "client" then
				table.insert(types, name)
			end
		end
		table.sort(types)
		-- What a client's transport knows, which an intent hasn't.
		local theirs = { player = true, snapshotID = true, unitID = true, dead = true, finalBatch = true }
		local taken: { [string]: boolean }, failed, joined = {}, {}, 0
		local id = "a"
		for _ = 1, 60 do
			-- Whoever plays now has the carrier again, if they may.
			world:apply(id, { type = "unitControl", unit = mega.id })
			for _, name in types do
				local intent: { [string]: any } = { type = name }
				for _, param in CallData[name][1].params do
					local field = string.match(param, "%S+$") :: string
					if not theirs[field] and rand:random(9) > 0 then
						local fitting = likely[string.match(param, "^%S+") :: string]
						local from = if fitting ~= nil and rand:random(9) > 0 then fitting else values
						intent[field] = from[1 + rand:randomInt(#from - 1)]
					end
				end
				local ok, reason = world:apply(id, intent)
				if ok then
					taken[name] = true
				elseif reason == "the game failed to do this" then
					table.insert(failed, name)
				elseif string.find(reason, "kicked", 1, true) then
					-- Whoever floods the chat stays out for a while.
					world:step(1)
					joined += 1
					id = `a{joined}`
					assert.truthy(world:join({ id = id, name = id }))
				end
			end
			world:step(40)
		end
		assert.equal(failed, {})
		-- Many kinds of intent got as far as the game (the tests above do every one), and no call that isn't an intent.
		local done = 0
		for _ in taken do
			done += 1
		end
		assert.truthy(done >= 15, `{done} kinds`)
		for _, name in
			{
				"adminRequest",
				"clientLogicDataReliable",
				"clientLogicDataUnreliable",
				"connectConfirm",
				"ping",
				"requestAssets",
				"requestDebugStatus",
				"requestWorld",
				"serverBinaryPacketReliable",
				"serverBinaryPacketUnreliable",
				"serverPacketReliable",
				"serverPacketUnreliable",
				"setPlayerTeamEditor",
			}
		do
			assert.truthy(not taken[name], name)
		end
	end),

	["the same seed and the same intents give the same game"] = closing(function()
		local function run(seed: number, flies: number): { string }
			local world = create({
				seed = seed,
				rules = { infiniteResources = true, enemyCoreBuildRadius = 80, waveSpacing = 200 },
			})
			local hashes: { string } = {}
			world:join({ id = "a", name = "Ana" })
			for i = 1, 60 do
				if i == 20 then
					world:join({ id = "b", name = "Bo" })
				elseif i == 50 then
					world:leave("b")
				end
				local unit = unitOf(world, "a")
				world:apply("a", {
					type = "clientSnapshot",
					x = unit and unit.x + flies,
					shooting = i % 3 == 0,
					pointerX = 200,
					pointerY = i * 4,
					plans = { { x = 14 + i // 10, y = 12, block = "duo" } },
				})
				world:step(5)
				if i % 15 == 0 then
					table.insert(hashes, world:hash())
				end
			end
			world:close()
			return hashes
		end
		local first = run(5, 1)
		run(6, 2)
		assert.equal(run(5, 1), first)
		assert.truthy(run(5, 2)[1] ~= first[1])
	end),
})
