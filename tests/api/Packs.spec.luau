--!strict
-- Rodustry: original file (GPL-3.0).
-- Content packs of the API: what is in one is in its world, with the filter of planets, for its clients too, and gone
-- after it. What the content parser and the patcher make of the data is held to Java in tests/core/mod.
local Api = require("../../src/api")
local Blocks = require("../../src/core/content/Blocks") :: any
local ByteArrayInputStream = require("../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../src/core/java/ByteArrayOutputStream")
local ContentType = require("../../src/core/ctype/ContentType") :: any
local Core = require("../../src/core/arc/Core")
local DataInputStream = require("../../src/core/java/DataInputStream") :: any
local DataOutputStream = require("../../src/core/java/DataOutputStream") :: any
local Effect = require("../../src/core/entities/Effect") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local Host = require("../../src/api/Host")
local Items = require("../../src/core/content/Items") :: any
local Log = require("../../src/core/arc/util/Log")
local NetClient = require("../../src/core/core/NetClient") :: any
local NetworkIO = require("../../src/core/net/NetworkIO")
local PackSprites = require("../../src/view/PackSprites")
local Packs = require("../../src/api/Packs")
local Player = require("../../src/core/entities/Player") :: any
local Reads = require("../../src/core/arc/util/io/Reads") :: any
local SaveVersion = require("../../src/core/io/SaveVersion") :: any
local Seq = require("../../src/core/arc/struct/Seq") :: any
local SoundAsset = require("../../src/core/mod/data/SoundAsset")
local Sprites = require("../../src/view/Sprites")
local TypeIO = require("../../src/core/io/TypeIO") :: any
local Vars = require("../../src/core/Vars") :: any
local Writes = require("../../src/core/arc/util/io/Writes") :: any
local assert = require("../assert")
local keep = require("../keep")

-- An item, a wall and a turret of it, a unit, ground, and a change to the game's own duo.
local TIN = [[{
	"name": "tin",
	"content": [
		{"type": "item", "name": "tin", "data": {"color": "aabbcc", "hardness": 2, "cost": 0.75}},
		{"type": "block", "name": "tin-wall", "data": {"type": "Wall", "health": 700, "size": 2, "category": "defense", "requirements": ["tin/6"]}},
		{"type": "block", "name": "slinger", "data": {"type": "ItemTurret", "range": 200, "reload": 10, "requirements": ["tin/5", "copper/10"], "category": "turret",
			"ammoTypes": {"tin": {"speed": 4, "damage": 11, "lifetime": 60}}}},
		{"type": "unit", "name": "gnat", "data": {"type": "flying", "health": 33, "speed": 3, "flying": true}},
		{"type": "block", "name": "slate", "data": {"type": "Floor", "variants": 0}}
	],
	"patches": [{"block.duo.health": 321}, {"block.duo.requirements.+": "dp-tin/3", "item.copper.hardness": 4}],
	"sprites": {"tin": {"image": "rbxassetid://12", "width": 32, "height": 32}, "tin-wall-top": {"image": "rbxassetid://13", "width": 64, "height": 48}}
}]]

local ORE = '{"name": "ore", "planets": ["erekir"], "content": [{"type": "item", "name": "ore", "data": {"cost": 1}}],'
	.. ' "patches": [{"block.duo.health": 9}], "sprites": {"ore": {"image": "a", "width": 1, "height": 2000}}}'

local open: { Api.World } = {}

local function create(options: any): Api.World
	local world = Api.createWorld(options)
	table.insert(open, world)
	return world
end

-- Closes a test's worlds however it ends.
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

local function with(options: { [string]: any }): any
	local made: any = {
		map = { width = 30, height = 30, blocks = { { block = "core-shard", x = 10, y = 10 } } },
	}
	for key, value in options do
		made[key] = value
	end
	return made
end

local function using(packs: any, more: { [string]: any }?): any
	local made = with(more or {})
	made.packs = packs
	return made
end

local function played(options: any, ticks: number): string
	local world = create(options)
	world:step(ticks)
	local hash = world:hash()
	world:close()
	return hash
end

-- A pack with this for its fields.
local function pack(fields: string): string
	return `\{"name": "bad", {fields}}`
end

local function content(data: string, type: string?): string
	return pack(`"content": [\{"type": "{type or "item"}", "name": "x", "data": {data}}]`)
end

local function refuses(packs: any, message: string, more: { [string]: any }?)
	local ok, err = pcall(create, using(packs, more))
	assert.equal(ok, false, message)
	assert.truthy(
		string.sub(tostring(err), 1, #message + 7) == "World: " .. message,
		`expected "World: {message}", got "{string.sub(tostring(err), 1, 600)}"`
	)
end

return keep({ Core, Vars }, {
	["what is in a pack is in the world, by its name in the game"] = closing(function()
		local world = create(using({ TIN }, {
			map = {
				width = 30,
				height = 30,
				floor = "dp-slate",
				blocks = {
					{ block = "core-shard", x = 10, y = 10 },
					{ block = "dp-tin-wall", x = 20, y = 20 },
					{ block = "dp-slinger", x = 15, y = 15 },
				},
			},
			rules = { loadout = { ["dp-tin"] = 90, copper = 200 } },
		}))
		local wall = Vars.world:build(20, 20)
		assert.equal(wall.block.name, "dp-tin-wall")
		assert.equal(wall.health, 700)
		assert.equal(Vars.world:tile(3, 3):floor().name, "dp-slate")
		assert.equal(Vars.content:unit("dp-gnat").health, 33)
		assert.equal(Blocks.duo.health, 321)
		assert.equal(Items.copper.hardness, 4)
		assert.equal(Blocks.duo.requirements[#Blocks.duo.requirements].item.name, "dp-tin")

		-- a player builds with it, and pays in it
		assert.equal(world:join({ id = "a", name = "a" }), true)
		world:step(200)
		local core = Vars.world:build(10, 10)
		local tin = Vars.content:item("dp-tin")
		assert.equal(core.items:get(tin), 90)
		assert.equal(
			world:apply(
				"a",
				{
					type = "clientSnapshot",
					building = true,
					plans = { { x = 12, y = 13, block = "dp-tin-wall" } },
				} :: any
			),
			true
		)
		for _ = 1, 40 do
			world:step(10)
			world:apply(
				"a",
				{
					type = "clientSnapshot",
					building = true,
					plans = { { x = 12, y = 13, block = "dp-tin-wall" } },
				} :: any
			)
		end
		assert.equal(Vars.world:build(12, 13).block.name, "dp-tin-wall")
		assert.equal(core.items:get(tin), 84)
	end),

	["a world tells of its packs, in frozen tables"] = closing(function()
		local world = create(using({ TIN, ORE }))
		local packs = world:packs()
		assert.equal(#packs, 2)
		assert.equal(packs[1].name, "tin")
		local names = {}
		for i, piece in packs[1].content do
			names[i] = `{piece.type} {piece.name}`
		end
		assert.equal(
			names,
			{ "item dp-tin", "block dp-tin-wall", "block dp-slinger", "unit dp-gnat", "block dp-slate" }
		)
		assert.equal(packs[1].sprites, {
			["dp-tin"] = { image = "rbxassetid://12", width = 32, height = 32 },
			["dp-tin-wall-top"] = { image = "rbxassetid://13", width = 64, height = 48 },
		})
		assert.equal(packs[1].warnings, {})
		assert.equal(packs[2].content, { { type = "item", name = "dp-ore" } })
		for _, frozen in
			{ packs, packs[1], packs[1].content, packs[1].content[1], packs[1].sprites, packs[1].warnings } :: { any }
		do
			assert.truthy(table.isfrozen(frozen))
		end
		assert.truthy(table.isfrozen(packs[1].sprites["dp-tin"]))
		world:close()
		assert.equal(#create(with({})):packs(), 0)
	end),

	["a pack goes with its world, and leaves the game as it was"] = closing(function()
		local plain = played(with({}), 100)
		local function counts(): { number }
			local world = create(with({}))
			local out = { Vars.content:items().size, Vars.content:blocks().size }
			world:close()
			return out
		end
		local before = counts()
		local health, hardness, cost = Blocks.duo.health, Items.copper.hardness, #Blocks.duo.requirements
		local once = played(using({ TIN, ORE }), 100)
		assert.equal(Blocks.duo.health, health)
		assert.equal(Items.copper.hardness, hardness)
		assert.equal(#Blocks.duo.requirements, cost)
		assert.equal(counts(), before)
		assert.equal(played(with({}), 100), plain)
		assert.equal(played(using({ TIN, ORE }), 100), once, "the same packs give the same game")

		-- An item of one pack isn't taken for one of the next that has its number.
		local takes = '{"name": "takes", "content": [{"type": "item", "name": "one", "data": {}}],'
			.. ' "patches": [{"block.silicon-smelter.consumes": {"item": "dp-one"}}]}'
		create(using({ takes })):close()
		create(using({ TIN }))
		assert.equal(Blocks.siliconSmelter:consumesItem(Vars.content:item("dp-tin")), false)
		table.remove(open):close()
		create(using({ takes }))
		assert.equal(Blocks.siliconSmelter:consumesItem(Vars.content:item("dp-one")), true)
		table.remove(open):close()

		-- A world that couldn't be made leaves nothing of its packs.
		refuses(
			{ TIN },
			'no block "nothing"',
			{ map = { width = 9, height = 9, blocks = { { block = "nothing", x = 1, y = 1 } } } }
		)
		assert.equal(Blocks.duo.health, health)
		assert.equal(played(with({}), 100), plain)
	end),

	["a pack's effects have ids after the game's, the same ones in every world, and go with it"] = closing(function()
		create(with({})):close()
		local before = #Effect.all
		local text = pack([=["content": [
			{"type": "block", "name": "popper", "data": {"type": "ItemTurret", "category": "turret", "requirements": ["copper/1"],
				"shootEffect": {"type": "ParticleEffect", "lifetime": 17, "particles": 9}, "ammoTypes": {"copper": {"damage": 1}}}},
			{"type": "block", "name": "thrower", "data": {"type": "PayloadMassDriver", "category": "units", "requirements": ["copper/1"]}},
			{"type": "block", "name": "nest", "data": {"type": "UnitFactory", "category": "units", "requirements": ["copper/1"],
				"plans": [{"unit": "dagger", "requirements": ["copper/2"]}]}},
			{"type": "unit", "name": "gnat", "data": {"type": "mech"}}
		]]=])
		local ids: { { number } } = {}
		for run = 1, 2 do
			local world = create(using({ text }))
			local function block(name: string): any
				return Vars.content:block("dp-" .. name)
			end
			local effects = {
				block("popper").shootEffect,
				block("thrower").transferEffect,
				Vars.content:unit("dp-gnat").treadEffect,
			}
			assert.equal(effects[1].lifetime, 17)
			assert.equal(effects[2].lifetime, 11)
			assert.equal(block("nest").plans:first().time, 0, "a plan without a time")
			ids[run] = {}
			for i, effect in effects do
				assert.truthy(effect.id >= before, `{effect.id} is one of the game's`)
				ids[run][i] = effect.id
				-- As a server sends it.
				local out = ByteArrayOutputStream.new()
				TypeIO.writeEffect(Writes.get(DataOutputStream.new(out)), effect)
				local read = Reads.get(DataInputStream.new(ByteArrayInputStream.new(out:toByteArray())))
				assert.truthy(rawequal(TypeIO.readEffect(read), effect), "it is read as another effect")
			end
			world:close()
			assert.equal(#Effect.all, before)
		end
		assert.equal(ids[1], ids[2])
	end),

	["a pack for planets that the world doesn't allow isn't in it"] = closing(function()
		local world = create(using({ ORE, TIN }, { planets = { "serpulo" } }))
		assert.equal(#world:packs(), 1)
		assert.equal(world:packs()[1].name, "tin")
		assert.equal(Vars.content:item("dp-ore"), nil)
		assert.equal(Blocks.duo.health, 321)
		assert.equal(Vars.state.data:getAllAssets().size, 7, "nor do its clients get it")
		-- its own content is for every planet
		assert.equal(Vars.state.rules:isBanned(Vars.content:block("dp-tin-wall")), false)
		world:close()

		for _, planets in { { "erekir" }, { "serpulo", "erekir" } } do
			world = create(using({ ORE }, { planets = planets }))
			assert.equal(world:packs()[1].name, "ore")
			assert.equal(Vars.content:item("dp-ore").name, "dp-ore")
			assert.equal(Blocks.duo.health, 9)
			world:close()
		end
		world = create(using({ ORE }, { planets = { "serpulo" } }))
		assert.equal(#world:packs(), 0)
		assert.equal(Vars.state.data:getAllAssets().size, 0)
		world:close()
		assert.equal(#create(using({ ORE })):packs(), 1, "every planet is allowed")
	end),

	["a patch for other planets is left out, as upstream's server does"] = closing(function()
		local text = '{"name": "p", "patches": [{"requiredPlanets": ["erekir"], "item.copper.cost": 7}, '
			.. '{"requiredPlanets": "serpulo", "item.lead.cost": 8}]}'
		local world = create(using({ text }, { planets = { "serpulo" } }))
		assert.equal(Items.lead.cost, 8)
		assert.truthy(Items.copper.cost ~= 7)
		assert.equal(Vars.state.data:getPatches().size, 1)
		world:close()
		create(using({ text }, { planets = { "erekir" } }))
		assert.equal(Items.copper.cost, 7)
		assert.truthy(Items.lead.cost ~= 8)
	end),

	["a preset has its packs in every round, and its config can name what is in them"] = closing(function()
		local world = create({
			mode = "towerDefense",
			config = {
				core = "core-shard",
				firstWave = 10,
				loadout = { { item = "dp-tin", amount = 70 } },
				waves = { { unit = "dp-gnat", begin = 0, amount = 2 } },
			},
			packs = { TIN, ORE },
			rules = { unitCap = 3 },
		})
		for round = 1, 2 do
			assert.equal(world:status().round.number, round)
			assert.equal(#world:packs(), 1, "ore is for another planet than the config's")
			assert.equal({ world:packs()[1].name, world:packs()[1].warnings }, { "tin", {} } :: { any })
			assert.equal(Blocks.duo.health, 321)
			assert.equal(Vars.content:item("dp-ore"), nil)
			assert.equal(Vars.state.rules.unitCap, 3)
			local core = Vars.state.rules.defaultTeam:core()
			assert.equal(core.items:get(Vars.content:item("dp-tin")), 70)
			world:step(30)
			local gnats = 0
			for _, unit in Groups.unit do
				gnats += if unit.type == Vars.content:unit("dp-gnat") then 1 else 0
			end
			assert.equal(gnats, 2, `round {round}`)
			world:startRound()
		end
		world:close()
		assert.equal(Vars.content, nil)
		assert.truthy(Blocks.duo.health ~= 321)

		-- One that can't be is told as a world's own mode does.
		assert.errors(function()
			create({ mode = "hexPvp", config = { rings = 1 }, packs = { "{" } })
		end, "pack 1")
	end),

	["a client gets the packs with the world"] = closing(function()
		local world = create(using({ TIN }, {
			map = {
				width = 30,
				height = 30,
				blocks = { { block = "core-shard", x = 10, y = 10 }, { block = "dp-tin-wall", x = 20, y = 20 } },
			},
			rules = { loadout = { ["dp-tin"] = 90 } },
		}))
		world:join({ id = "a", name = "a" })
		world:step(5)
		local bytes = ByteArrayOutputStream.new()
		NetworkIO.writeWorld(Groups.player:first(), bytes)

		-- What a client has before: a game without the pack.
		local host: any = Host.current()
		host.logic:reset()
		assert.equal(Vars.content:item("dp-tin"), nil)
		Vars.netClient = NetClient.new()
		Vars.player = Player.create()
		local ok, err = pcall(NetworkIO.loadWorld, ByteArrayInputStream.new(bytes:toByteArray()))
		-- The host keeps its globals for the next world.
		Vars.player, Vars.netClient = nil, nil
		assert.truthy(ok, tostring(err))
		local tin = Vars.content:item("dp-tin")
		assert.equal(tin.hardness, 2)
		assert.equal(Blocks.duo.health, 321)
		assert.equal(Vars.world:build(20, 20).block, Vars.content:block("dp-tin-wall"))
		local amount = Vars.world:build(10, 10).items:get(tin)
		assert.equal(amount, 90)
	end),

	["a client's content has the sprites it was sent, before or after it loads"] = closing(function()
		local world = create(using({ TIN }))
		Core.atlas = Sprites.atlas()
		-- the server didn't let this player have the wall's
		local sent = { ["dp-tin"] = world:packs()[1].sprites["dp-tin"] }
		local function shown(): { any }
			local tin, wall = Vars.content:item("dp-tin"), Vars.content:block("dp-tin-wall")
			return { tin.uiIcon.name, tin.uiIcon.texture.name, tin.uiIcon.width, wall.region:found() }
		end
		local drop = PackSprites.add(Core.atlas, sent)
		assert.equal(shown(), { "dp-tin", "dp-tin", 32, false })
		drop()
		assert.equal(Vars.content:item("dp-tin").uiIcon:found(), false)

		drop = PackSprites.add(Core.atlas, sent)
		Vars.headless = false
		local ok, err = pcall(function()
			Vars.state.data:unload()
			Packs.load({ TIN })
		end)
		Vars.headless = true
		assert.truthy(ok, tostring(err))
		assert.equal(shown(), { "dp-tin", "dp-tin", 32, false })
		drop()
	end),

	["a pack is read without a world"] = closing(function()
		create(with({})):close()
		local info = Api.readPack(TIN)
		assert.truthy(info ~= nil)
		if info == nil then
			return
		end
		assert.equal(info.name, "tin")
		assert.equal(info.planets, nil)
		assert.equal(info.patches, 2)
		assert.equal(info.bytes, #TIN)
		assert.equal(#info.content, 5)
		assert.equal(info.sprites["dp-tin"].width, 32)
		assert.truthy(table.isfrozen(info))
		assert.equal(((Api.readPack(ORE)) :: any).planets, { "erekir" })
		assert.equal({ Api.readPack('{"name": "x", "contents": []}') } :: any, { [2] = 'a pack has no "contents"' })
		assert.equal((select(2, Api.readPack(3 :: any))), "it is a JSON text")
		-- upstream's HJSON is taken too, as its own files are written
		assert.equal(((Api.readPack("name: h\npatches: [{item.copper.cost: 3}]")) :: any).patches, 1)
	end),

	["a mistake in a pack is told with its place, and there is no world"] = closing(function()
		local function shape(text: string, message: string)
			refuses({ text }, "pack 1: " .. message)
		end
		refuses("text", "packs is a list of JSON texts")
		refuses({ 3 }, "pack 1: it is a JSON text")
		refuses({ TIN, TIN }, 'two packs are "tin"')
		shape("[1]", "a pack is an object")
		shape('{"name": "x", "content": [}', "it is no JSON: Found a punctuator")
		shape(string.char(255), "it is no UTF-8")
		shape("{}", 'a pack has a name of up to 50 letters, digits, "-" and "_"')
		for _, name in { '""', '"a b"', '"-a"', '"é"', "3", `"{string.rep("a", 51)}"`, '"../a"' } do
			shape(`\{"name": {name}}`, "a pack has a name")
		end
		shape('{"name": "x", "name": "y"}', 'a pack has "name" twice')
		shape(pack('"planets": []'), "planets names one planet or more")
		shape(pack('"planets": "serpulo"'), "planets is a list")
		shape(pack('"planets": ["mars"]'), 'no planet "mars"')
		shape(pack('"planets": [3]'), "planet 1 is a name")
		shape(pack('"content": {}'), "content is a list")
		shape(pack('"content": [3]'), "content 1 is an object")
		shape(pack('"content": [{"type": "item", "name": "x", "data": {}, "size": 1}]'), 'content 1 has no "size"')
		shape(content("{}", "planet"), "content 1 has a type, one of item, block, liquid, status, unit, weather")
		shape(pack('"content": [{"type": "item", "data": {}}]'), "content 1 has a name")
		shape(content("3"), "content 1 has its data, an object")
		shape(
			pack('"content": [{"type": "item", "name": "x", "data": {}}, {"type": "item", "name": "x", "data": {}}]'),
			"it has item/x twice"
		)
		shape(pack('"patches": [3]'), "patch 1 is an object")
		shape(pack('"sprites": []'), "sprites is an object")
		shape(pack('"sprites": {"a/b": {}}'), "the sprite a/b has a name that no sprite can have")
		shape(pack('"sprites": {"a": {"width": 1, "height": 1}}'), "the sprite a has an image")
		shape(
			pack('"sprites": {"a": {"image": "x", "width": 0, "height": 1}}'),
			"the sprite a's width is a whole number from 1 to 2000"
		)
		shape(
			pack('"sprites": {"a": {"image": "x", "width": 1, "height": 2001}}'),
			"the sprite a's height is a whole number from 1 to 2000"
		)
		refuses(
			{ content("{cost: 1}"), '{"name": "other", "content": [{"type": "item", "name": "x", "data": {}}]}' },
			'the packs "bad" and "other" both have item/dp-x'
		)
	end),

	["content that can't be made is told of, all of it, and what upstream only warns of is no error"] = closing(
		function()
			refuses(
				{ content("{size: {a: 1}}", "block") },
				'the pack "bad", block/x: File: x.json [Serialization] Error constructing'
			)
			refuses({ content('{"type": "Nonsense"}', "block") }, 'the pack "bad", block/x: ')
			refuses({ content('{"type": "Wall", "size": 17}', "block") }, 'the pack "bad", block/x: ')
			local ok, err = pcall(
				create,
				using({
					pack(
						'"content": [{"type": "item", "name": "a", "data": {"hardness": [1, 2]}}, {"type": "item", "name": "b", "data": {}},'
							.. '{"type": "block", "name": "c", "data": {"type": "Wal"}}]'
					),
				})
			)
			assert.equal(ok, false)
			local lines = string.split(err :: any, "\n")
			assert.equal(#lines, 2, tostring(err))
			assert.truthy(string.find(lines[1], "item/a: ", 1, true) ~= nil)
			assert.truthy(string.find(lines[2], "block/c: ", 1, true) ~= nil)

			local logged = 0
			local logger = Log.logger
			Log.logger = function()
				logged += 1
			end
			local made, world =
				pcall(create, using({ pack('"patches": [{"item.copper.nonsense": 3, "item.copper.cost": 5}]') }))
			Log.logger = logger
			assert.truthy(made, tostring(world))
			assert.equal(world:packs()[1].warnings, { "patch 1: Unknown field 'nonsense' for class 'Item'" })
			assert.equal(logged, 0, "it is told once")
			assert.equal(Log.level, Log.LogLevel.warn)
			assert.equal(Items.copper.cost, 5)
		end
	),

	["a sound that nobody has and a sprite of nothing are warned of, though a server shows and plays none"] = closing(
		function()
			local text = '{"name": "bad", "patches": [{"block.duo.shootSound": "SOUND"}, {"block.wave.shootSound": ["none", "shootDuo"]}],'
				.. '"content": [{"type": "item", "name": "tin", "data": {}}],'
				.. '"sprites": {"nit": {"image": "a", "width": 1, "height": 1}, "tin": {"image": "a", "width": 1, "height": 1}}}'
			local lost = "the sprite nit: nothing in the packs has this name, so it is never shown"
			local function warned(sound: string): any
				return (string.gsub(text, "SOUND", sound))
			end
			local world = create(using({ warned("bang") }))
			assert.equal(world:packs()[1].warnings, { "patch 1: Sound not found: bang", lost })

			-- One that the map's file brings is there, by the name that upstream gives it.
			local sound = SoundAsset.new()
			sound:setPath("big bang.ogg")
			sound:updateData(buffer.create(4))
			for name, warnings in
				{ ["dp-big_bang"] = { lost }, ["big bang"] = { "patch 1: Sound not found: big bang", lost } } :: { [string]: { string } }
			do
				Vars.state.data:unload()
				local level = Log.level
				Log.level = Log.LogLevel.none
				local ok, loaded: any = pcall(Packs.load, { warned(name) }, nil, function()
					SaveVersion.loadAssets(Seq.with(sound))
				end)
				Log.level = level
				assert.truthy(ok, tostring(loaded))
				assert.equal(loaded[1].warnings, warnings)
			end
			-- Upstream's own reader says nothing of it, as before.
			Vars.state.data:unload()
			local patch = require("../../src/core/mod/data/PatchAsset").new('{"block.duo.shootSound": "bang"}')
			SaveVersion.loadAssets(Seq.with(patch))
			assert.equal((patch :: any).warnings.size, 0)
		end
	),

	["a pack has limits"] = closing(function()
		local many = {}
		for i = 1, 17 do
			many[i] = `\{"name": "p{i}"}`
		end
		refuses(many, "17 packs, and 16 are the most")
		table.remove(many)
		assert.equal(#create(using(many)):packs(), 16)
		table.remove(open):close()

		local function long(name: string, size: number): string
			local start = `\{"name": "{name}"`
			return start .. string.rep(" ", size - #start - 1) .. "}"
		end
		refuses({ long("a", 1000001) }, "pack 1: it is 1000001 bytes, and 1000000 are the most")
		refuses(
			{ long("a", 500000), long("b", 500001) },
			"the packs are 1000001 bytes together, and 1000000 are the most"
		)

		local function list(field: string, item: string, count: number): string
			return pack(`"{field}": [{string.rep(item .. ",", count - 1)}{item}]`)
		end
		refuses({ list("content", "{}", 1001) }, "pack 1: content has 1001 entries, and 1000 are the most")
		refuses({ list("patches", "{}", 1001) }, "pack 1: patches has 1001 entries, and 1000 are the most")
		assert.equal(((Api.readPack(list("patches", "{}", 1000))) :: any).patches, 1000)

		-- the most of each is still let in
		assert.equal(#(Api.readPack(long("a", 1000000)) :: any).content, 0)
		create(using({ long("a", 500000), long("b", 500000) })):close()
		local full = `\{"name": "{string.rep("a", 50)}", "sprites": \{"{string.rep("b", 100)}": `
			.. `\{"image": "{string.rep("c", 200)}", "width": 2000, "height": 1}}}`
		assert.truthy(Api.readPack(full) ~= nil)
		for _, larger in
			{
				{ string.rep("b", 100), string.rep("b", 101), "has a name that no sprite can have" },
				{ string.rep("c", 200), string.rep("c", 201), "has an image, a text of up to 200 bytes" },
				{ '"width": 2000', '"width": "2"', "width is a whole number from 1 to 2000" },
				{ '"width": 2000, ', "", "width is a whole number from 1 to 2000" },
				{ '"width": 2000', '"width": 1.5', "width is a whole number from 1 to 2000" },
			}
		do
			local info, why = Api.readPack((string.gsub(full, larger[1], larger[2])))
			assert.equal(info, nil)
			assert.truthy(string.find(why :: string, larger[3], 1, true) ~= nil, why)
		end

		-- A type of bullet is content too, and a pack can have many. Here the game is made to have them, which is faster.
		-- A world with packs leaves a copy of the lists, so they are asked for anew.
		local function bullets(): any
			local world = create(with({}))
			local all = Vars.content:getBy(ContentType.bullet)
			world:close()
			return all
		end
		local gun = content('{"type": "flying", "weapons": [{"bullet": {}}]}', "unit")
		local size, one = bullets().size, bullets():first()
		local ok, err = pcall(function()
			local all = bullets()
			for _ = size, 32766 - 1 do
				all:add(one)
			end
			create(using({ gun })):close()
			bullets():add(one)
			refuses({ gun }, "the packs bring bullets to 32768, and 32767 are the most")
		end)
		bullets():truncate(size)
		assert.truthy(ok, tostring(err))
	end),
})
