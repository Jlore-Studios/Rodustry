--!strict
-- Rodustry: original file (GPL-3.0).
-- The appearances of units, buildings and players (docs/API.md, "Appearance"): what a host may give, who is told and when,
-- that they go with what they are of, and that the game is the same with them.
local Api = require("../../src/api")
local Appearance = require("../../src/net/Appearance")
local Core: any = require("../../src/core/arc/Core")
local Events = require("../../src/core/arc/Events")
local EventType = require("../../src/core/game/EventType")
local Groups: any = require("../../src/core/gen/Groups")
local Team: any = require("../../src/core/game/Team")
local PacketCodec = require("../../src/net/PacketCodec")
local Vars: any = require("../../src/core/Vars")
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

local function create(): any
	local world = Api.createWorld({
		map = {
			width = 60,
			height = 50,
			blocks = {
				{ block = "core-shard", x = 10, y = 10 },
				{ block = "core-shard", x = 50, y = 40, team = "crux" },
				{ block = "copper-wall-large", x = 20, y = 10 },
				{ block = "router", x = 16, y = 10 },
			},
		},
		rules = { waveTimer = false },
		seed = 3,
	})
	table.insert(open, world)
	return world
end

-- What the texts sent to a player since the last call say: by what it is of, and how many there were.
local function told(world: any, id: string): ({ [string]: any }, number)
	local out, n = {}, 0
	for _, one in world:packets(id) do
		local packet = PacketCodec.read(one.data, true) :: any
		if packet.call == "clientPacketReliable" then
			packet:handled()
			assert.equal(packet.type, Appearance.TYPE)
			assert.equal(one.reliable, true)
			n += 1
			for line in string.gmatch(packet.contents, "[^\n]+") do
				local of, skin, style = string.match(line, "^(.-)\t(.-)\t(.*)$")
				out[of :: string] = `{skin},{style}`
			end
		end
	end
	return out, n
end

local function enter(world: any, id: string)
	world:join({ id = id, name = id, client = true })
	world:apply(id, { type = "connectConfirm" })
end

return keep({ Core, Vars }, {
	["what is given is read back, and taken away"] = closing(function()
		local world = create()
		local unit = Vars.content:unit("dagger"):spawn(Team.sharded, 120, 200)
		world:join({ id = "a", name = "Ana" })
		for _, target in { { unit = unit.id }, { building = { x = 16, y = 10 } }, { player = "a" } } :: { any } do
			assert.equal(world:appearance(target), nil)
			assert.equal({ world:setAppearance(target, { skin = "gold" }) }, { true })
			assert.equal(world:appearance(target), { skin = "gold" })
			assert.truthy(table.isfrozen(world:appearance(target)))
			-- All of it is given at once.
			assert.equal({ world:setAppearance(target, { nameStyle = "royal" }) }, { true })
			assert.equal(world:appearance(target), { nameStyle = "royal" })
			assert.equal({ world:setAppearance(target, {}) }, { true })
			assert.equal(world:appearance(target), nil)
		end
		-- A building is the same on each of its tiles.
		local wall = Vars.world:build(20, 10)
		assert.equal(Vars.world:build(21, 11), wall)
		world:setAppearance({ building = { x = 21, y = 11 } }, { skin = "gold" })
		assert.equal(world:appearance({ building = { x = 20, y = 10 } }), { skin = "gold" })
	end),

	["what isn't there has none, and what isn't an id is an error"] = closing(function()
		local world = create()
		local gold = { skin = "gold" }
		assert.equal({ world:setAppearance({ unit = 123456 }, gold) }, { false, "no unit has this id" } :: { any })
		assert.equal(
			{ world:setAppearance({ building = { x = 30, y = 30 } }, gold) },
			{ false, "no building is there" } :: { any }
		)
		assert.equal(
			{ world:setAppearance({ building = { x = 400, y = 1 } }, gold) },
			{ false, "no building is there" } :: { any }
		)
		assert.equal({ world:setAppearance({ player = "x" }, gold) }, { false, "no player has this id" } :: { any })
		assert.equal(world:appearance({ player = "x" }), nil)
		local target = { building = { x = 16, y = 10 } }
		for _, id in { "", "a b", "a\tb", "a\nb", "a@b", string.rep("a", 65), 5, true, "\195\169" } :: { any } do
			assert.errors(function()
				world:setAppearance(target, { skin = id })
			end, "skin is an id")
			assert.errors(function()
				world:setAppearance(target, { nameStyle = id })
			end, "nameStyle is an id")
		end
		assert.equal({ world:setAppearance(target, { skin = string.rep("a", 64) }) }, { true })
		assert.errors(function()
			world:setAppearance(target, { color = "red" })
		end, "color")
		assert.errors(function()
			world:setAppearance(target, nil)
		end, "an appearance is a table")
		for _, wrong in
			{
				{},
				{ unit = 1, player = "a" },
				{ unit = -1 },
				{ unit = "1" },
				{ player = 5 },
				{ building = { x = 1 } },
				{ tile = 1 },
			} :: { any }
		do
			assert.errors(function()
				world:setAppearance(wrong, gold)
			end, "")
		end
	end),

	["a client is told all of it once it is in, and then what changes"] = closing(function()
		local world = create()
		local unit = Vars.content:unit("dagger"):spawn(Team.sharded, 120, 200)
		enter(world, "none")
		-- A world without any sends nothing of it.
		world:step(5)
		assert.equal(select(2, told(world, "none")), 0)

		world:setAppearance({ unit = unit.id }, { skin = "gold", nameStyle = "royal" })
		world:setAppearance({ building = { x = 16, y = 10 } }, { skin = "wood" })
		world:setAppearance({ player = "none" }, { nameStyle = "red" })
		local id = Groups.player:index(0).id
		local all = { [`U {unit.id}`] = "gold,royal", ["B 16 10"] = "wood,", [`P {id}`] = ",red" }
		assert.equal({ told(world, "none") }, { all, 3 } :: { any })

		world:join({ id = "late", name = "late", client = true })
		world:setAppearance({ building = { x = 20, y = 10 } }, { skin = "stone" })
		all["B 20 10"] = "stone,"
		assert.equal(select(2, told(world, "late")), 0)
		world:apply("late", { type = "connectConfirm" })
		assert.equal({ told(world, "late") }, { all, 1 } :: { any })

		-- The same again is no news.
		told(world, "none")
		world:setAppearance({ building = { x = 20, y = 10 } }, { skin = "stone" })
		world:step(5)
		assert.equal(select(2, told(world, "late")), 0)
		assert.equal(select(2, told(world, "none")), 0)
		world:setAppearance({ building = { x = 20, y = 10 } }, {})
		assert.equal(told(world, "late"), { ["B 20 10"] = "," })
	end),

	["a player's title goes with their looks"] = closing(function()
		local world = create()
		enter(world, "a")
		local ana = { player = "a" }
		assert.equal({ world:setAppearance(ana, { title = "Two words" }) }, { true })
		assert.equal(world:appearance(ana), { title = "Two words" })
		local id = Groups.player:index(0).id
		assert.equal(told(world, "a"), { [`P {id}`] = ",\tTwo words" })
		-- Another one alone is news, and the same again isn't.
		world:setAppearance(ana, { title = "VIP", nameStyle = "gold" })
		world:setAppearance(ana, { title = "VIP", nameStyle = "gold" })
		world:setAppearance(ana, { title = "[x]", nameStyle = "gold" })
		assert.equal({ told(world, "a") }, { { [`P {id}`] = ",gold\t[x]" }, 2 } :: { any })
		enter(world, "b")
		assert.equal(told(world, "b"), { [`P {id}`] = ",gold\t[x]" })
		world:setAppearance(ana, { nameStyle = "gold" })
		assert.equal(told(world, "b"), { [`P {id}`] = ",gold" })

		-- What the clients read of it.
		local looks: any = {}
		Appearance.read(Appearance.write({ { of = "P 1", look = { title = "a b" } } })[1], looks)
		assert.equal(looks, { ["P 1"] = { title = "a b" } })
		Appearance.read("P 1\tskin\tstyle\nP 2\t\t\tVIP", looks)
		assert.equal(looks, { ["P 1"] = { skin = "skin", nameStyle = "style" }, ["P 2"] = { title = "VIP" } })

		assert.errors(function()
			world:setAppearance(ana, { title = "a word that is too long" })
		end, "title is a text of 1 to 16 letters")
		assert.errors(function()
			world:setAppearance({ building = { x = 16, y = 10 } }, { title = "VIP" })
		end, "only a player has a title")
		assert.equal(world:appearance(ana), { nameStyle = "gold" })
	end),

	["it goes with what it is of"] = closing(function()
		local world = create()
		local unit = Vars.content:unit("dagger"):spawn(Team.sharded, 120, 200)
		local router = { building = { x = 16, y = 10 } }
		enter(world, "b")
		enter(world, "a")
		world:setAppearance({ unit = unit.id }, { skin = "gold" })
		world:setAppearance(router, { skin = "wood" })
		world:setAppearance({ player = "a" }, { skin = "red" })
		world:step(1)
		told(world, "b")
		unit:remove()
		Vars.world:tile(16, 10):setNet(Vars.content:block("sorter"), Team.sharded, 0)
		-- At once, and what came in its place can have its own before the next step.
		assert.equal(world:appearance({ unit = unit.id }), nil)
		assert.equal(world:appearance(router), nil)
		world:step(1)
		assert.equal(told(world, "b"), { [`U {unit.id}`] = ",", ["B 16 10"] = "," })
		world:setAppearance(router, { skin = "wood" })
		Vars.world:tile(16, 10):setNet(Vars.content:block("router"), Team.sharded, 0)
		world:setAppearance(router, { skin = "stone" })
		world:step(1)
		assert.equal(world:appearance(router), { skin = "stone" })
		assert.equal(told(world, "b"), { ["B 16 10"] = "stone," })

		-- A player who comes back is another one, also between two steps.
		world:leave("a")
		world:join({ id = "a", name = "a" })
		assert.equal(world:appearance({ player = "a" }), nil)
		world:step(1)
		assert.equal(world:appearance({ player = "a" }), nil)
		assert.equal(select(2, told(world, "b")), 0)
	end),

	["what a player makes looks as they say, and a team's own things as it says"] = closing(function()
		local world = create()
		enter(world, "ana")
		enter(world, "ben")
		world:step(2)
		local units: { [string]: any } = {}
		for _, player in Groups.player do
			units[player.con.uuid] = player.unit
		end
		local function build(name: string, x: number, y: number, by: string?): any
			local tile = Vars.world:tile(x, y)
			tile:setNet(Vars.content:block(name), Team.sharded, 0)
			Events.fire(
				EventType.BlockBuildEndEvent.new(tile, if by ~= nil then units[by] else nil, Team.sharded, false, nil)
			)
			return tile.build
		end
		local function made(factory: any): any
			local unit = Vars.content:unit("dagger"):create(Team.sharded)
			unit:set(150, 200)
			Events.fire(EventType.UnitCreateEvent.new(unit, factory))
			return unit
		end
		build("duo", 30, 10, "ana")
		build("router", 32, 10, "ana")
		build("duo", 34, 10, "ben")
		build("duo", 36, 10)
		local factory = build("ground-factory", 30, 20, "ana")
		local first = made(factory)
		first:add()
		told(world, "ben")

		-- What is there already, and what comes.
		assert.equal({ world:setAppearance({ player = "ana" }, { turrets = "lava", units = "moss" }) }, { true })
		assert.equal(told(world, "ben"), { [`U {first.id}`] = "moss,", ["B 30 10"] = "lava," })
		assert.equal(world:appearance({ player = "ana" }), { turrets = "lava", units = "moss" })
		assert.equal(world:appearance({ building = { x = 30, y = 10 } }), { skin = "lava" })
		assert.equal(world:appearance({ building = { x = 34, y = 10 } }), nil)
		build("duo", 38, 10, "ana")
		assert.equal(told(world, "ben"), { ["B 38 10"] = "lava," })
		local second = made(factory)
		world:step(1)
		assert.equal(select(2, told(world, "ben")), 0)
		second:add()
		world:step(1)
		assert.equal(told(world, "ben"), { [`U {second.id}`] = "moss," })

		-- A team's are those that nobody here made. Nobody made what their core gave them.
		assert.equal({ world:setAppearance({ team = "sharded" }, { turrets = "ice", units = "gold" }) }, { true })
		assert.equal(world:appearance({ team = "sharded" }), { turrets = "ice", units = "gold" })
		assert.equal(world:appearance({ team = "crux" }), nil)
		assert.equal(told(world, "ben"), { ["B 36 10"] = "ice," })
		local spawned = Vars.content:unit("dagger"):spawn(Team.sharded, 120, 200)
		world:setAppearance({ team = "sharded" }, { units = "gold" })
		assert.equal(told(world, "ben"), { ["B 36 10"] = ",", [`U {spawned.id}`] = "gold," })

		-- What the host says of one thing counts, until it takes that back.
		local spot = { building = { x = 30, y = 10 } }
		world:setAppearance(spot, { skin = "own" })
		assert.equal(told(world, "ben"), { ["B 30 10"] = "own," })
		world:setAppearance({ player = "ana" }, { turrets = "sand", units = "moss", nameStyle = "red" })
		local id = units.ana:getPlayer().id
		assert.equal(told(world, "ben"), { ["B 38 10"] = "sand,", [`P {id}`] = ",red" })
		world:setAppearance(spot, {})
		assert.equal(told(world, "ben"), { ["B 30 10"] = "sand," })

		-- One who comes later hears all of it.
		enter(world, "late")
		assert.equal(told(world, "late"), {
			["B 30 10"] = "sand,",
			["B 38 10"] = "sand,",
			[`U {first.id}`] = "moss,",
			[`U {second.id}`] = "moss,",
			[`U {spawned.id}`] = "gold,",
			[`P {id}`] = ",red",
		})

		-- It stays as they leave, and goes with what it is of. Another player's turret on its tile is plain.
		world:leave("ana")
		world:step(1)
		told(world, "ben")
		assert.equal(world:appearance(spot), { skin = "sand" })
		build("duo", 30, 10, "ben")
		assert.equal(told(world, "ben"), { ["B 30 10"] = "," })
		first:remove()
		Vars.world:tile(38, 10):setNet(Vars.content:block("router"), Team.sharded, 0)
		world:step(1)
		assert.equal(told(world, "ben"), { [`U {first.id}`] = ",", ["B 38 10"] = "," })

		-- The team's go on in a world that was loaded, where nobody is known to have made anything.
		for _, wrong in
			{
				{ { team = "sharded" }, { skin = "gold" }, "a team has units and turrets alone" },
				{ { team = "nobody" }, {}, 'no team "nobody"' },
				{ { building = { x = 16, y = 10 } }, { units = "gold" }, "only a player and a team" },
				{ { player = "ben" }, { turrets = "a b" }, "turrets is an id" },
			} :: { any }
		do
			assert.errors(function()
				world:setAppearance(wrong[1], wrong[2])
			end, wrong[3])
		end
	end),

	["a save's things have their team's skins"] = closing(function()
		local world = create()
		Vars.world:tile(30, 10):setNet(Vars.content:block("duo"), Team.sharded, 0)
		local saved = world:save()
		world:close()
		world = Api.loadWorld(saved, { seed = 3 })
		table.insert(open, world)
		assert.equal({ world:setAppearance({ team = "sharded" }, { turrets = "ice" }) }, { true })
		assert.equal(world:appearance({ building = { x = 30, y = 10 } }), { skin = "ice" })
		world:step(1)
		assert.equal(world:appearance({ building = { x = 30, y = 10 } }), { skin = "ice" })
	end),

	["the game is the same with them"] = closing(function()
		local hashes = {}
		for run = 1, 2 do
			local world = create()
			local dagger = Vars.content:unit("dagger")
			local unit = dagger:spawn(Team.sharded, 300, 250)
			dagger:spawn(Team.crux, 330, 250)
			world:join({ id = "a", name = "a" })
			if run == 2 then
				world:setAppearance({ unit = unit.id }, { skin = "gold", nameStyle = "royal" })
				world:setAppearance({ building = { x = 16, y = 10 } }, { skin = "wood" })
				world:setAppearance({ player = "a" }, { skin = "red", units = "gold", turrets = "gold" })
				world:setAppearance({ team = "crux" }, { units = "gold", turrets = "gold" })
				local hash = world:hash()
				world:setAppearance({ player = "a" }, {})
				assert.equal(world:hash(), hash)
			end
			world:step(300)
			hashes[run] = world:hash()
			world:close()
			table.clear(open)
		end
		assert.equal(hashes[1], hashes[2])
	end),

	["many go out in packets that a text can hold"] = function()
		local all = {}
		for i = 1, 2000 do
			all[i] = { of = `U {i}`, look = { skin = string.rep("s", 64), nameStyle = `n{i}` } }
		end
		local texts = Appearance.write(all)
		assert.truthy(#texts > 1)
		local looks = {}
		for _, text in texts do
			assert.truthy(#text < 65535)
			Appearance.read(text, looks)
		end
		for _, told_ in all do
			assert.equal(looks[told_.of], told_.look)
		end
		assert.equal(Appearance.write({}), {})
		-- What another server sends can be anything.
		Appearance.read("X 1\ta\tb\nU\n\nU 1\ta\nU 1 \t\t", looks)
		assert.equal(looks["X 1"], nil)
	end,
})
