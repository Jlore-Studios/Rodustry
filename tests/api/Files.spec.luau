--!strict
-- Rodustry: original file (GPL-3.0).
-- The API's worlds from Mindustry's own files, and their saves: started, saved, gone on with, and refused.
local fs = require("@lune/fs")
local Api = require("../../src/api")
local Blocks: any = require("../../src/core/content/Blocks")
local ByteArrayOutputStream = require("../../src/core/java/ByteArrayOutputStream")
local Core = require("../../src/core/arc/Core")
local FastDeflaterOutputStream = require("../../src/core/arc/util/io/FastDeflaterOutputStream")
local FileSystem = require("../../src/core/java/FileSystem")
local Files = require("../../src/api/Files")
local Host = require("../../src/api/Host")
local JsonIO: any = require("../../src/core/io/JsonIO")
local Items: any = require("../../src/core/content/Items")
local PatchAsset: any = require("../../src/core/mod/data/PatchAsset")
local SaveIO: any = require("../../src/core/io/SaveIO")
local SaveOptions: any = require("../../src/core/io/SaveOptions")
local Seq = require("../../src/core/arc/struct/Seq")
local SpawnGroup: any = require("../../src/core/game/SpawnGroup")
local StringMap: any = require("../../src/core/arc/struct/StringMap")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local baseparts = require("../baseparts")
local keep = require("../keep")
local savefiles = require("../savefiles")

local open: { Api.World } = {}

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

local function create(options: any): Api.World
	local world = Api.createWorld(options)
	table.insert(open, world)
	return world
end

local function load(data: buffer, options: any?): Api.World
	local world = Api.loadWorld(data, options)
	table.insert(open, world)
	return world
end

local function bundled(name: string): buffer
	return buffer.fromstring(fs.readFile(`upstream/mindustry/core/assets/maps/{name}.msav`))
end

-- What each region of a file holds, but for when it was saved and how long it had been played.
local function regionsOf(data: buffer): { any }
	return savefiles.regions(savefiles.inflatedBytes(data))
end

local function refuses(run: () -> (), message: string)
	assert.errors(run, message)
	assert.equal(Host.current(), nil, "what it had begun is gone")
end

local function small(): any
	return {
		map = {
			width = 70,
			height = 20,
			ground = {
				{ x = 20, y = 10, x2 = 21, y2 = 11, overlay = "ore-copper" },
				{ x = 68, y = 10, overlay = "spawn" },
			},
			blocks = {
				{ block = "core-shard", x = 6, y = 6 },
				{ block = "mechanical-drill", x = 20, y = 10 },
				{ block = "conveyor", x = 22, y = 10 },
				{ block = "duo", x = 23, y = 10 },
			},
		},
		rules = { waveSpacing = 200, initialWaveSpacing = 30, buildSpeedMultiplier = 3 },
	}
end

return keep({ Core, Vars }, {
	["a world starts on Mindustry's map file, by its rules and then the options'"] = closing(function()
		local data = bundled("default/labyrinth")
		local info = Api.readMap(data) :: any
		assert.truthy(table.isfrozen(info))
		assert.equal(Host.current(), nil, "reading one leaves no world")

		local world = create({ map = data, mode = "survival", rules = { waveSpacing = 600 }, seed = 5 })
		assert.equal({ Vars.world:width(), Vars.world:height() }, { info.width, info.height })
		assert.equal(Vars.state.rules.waveSpacing, 600)
		assert.equal(Vars.state.map:name(), info.name)
		-- A world that is open can ask too.
		assert.equal(Api.readMap(data), info)
		assert.equal(world:status().teams, { "sharded" })
		assert.truthy(world:join({ id = "ana", name = "Ana" }))
		world:step(120)
		assert.equal(world:status().tick, 120)
		local hash = world:hash()
		world:close()

		local again = create({ map = data, mode = "survival", rules = { waveSpacing = 600 }, seed = 5 })
		assert.truthy(again:join({ id = "ana", name = "Ana" }))
		again:step(120)
		assert.equal(again:hash(), hash)
	end),

	["a save changes nothing, and what it loads as is the world it was"] = closing(function()
		local world = create(small())
		world:step(300)
		local before, status, hash = world:events(), world:status(), world:hash()
		assert.truthy(#before > 0)
		local data = world:save()
		assert.equal(world:hash(), hash)
		assert.equal(world:events(), {})
		local regions = regionsOf(data)
		local rules = string.gsub(JsonIO.write(Vars.state.rules), ",effect:none", "")
		world:close()

		local info = Api.readMap(data) :: any
		assert.equal({ info.width, info.height, info.wave }, { 70, 20, status.wave })

		local loaded = load(data, { seed = 9 })
		local now = loaded:status()
		-- Not "buildings": a belt that stands still is out of upstream's group of them, until it is loaded.
		for _, field in { "wave", "waveCountdown", "units", "teams", "gameOver" } do
			assert.equal((now :: any)[field], (status :: any)[field], field)
		end
		assert.equal(Vars.state.rules.waveSpacing, 200)
		assert.equal(Vars.state.rules.buildSpeedMultiplier, 3)
		local resaved = regionsOf(loaded:save())
		-- A wave's effect that was null is read as "none", as in Java, so the rules' text differs in that alone.
		for _, tags in { regions[3], resaved[3] } do
			tags[2] = ""
		end
		assert.equal((string.gsub(JsonIO.write(Vars.state.rules), ",effect:none", "")), rules)
		for i, region in regions do
			assert.equal(resaved[i], region, `saved again, region {i} is the same`)
		end
		assert.truthy(loaded:join({ id = "ana", name = "Ana" }))
		loaded:step(300)
		assert.truthy(loaded:status().wave > status.wave, "its waves go on")
		local ended = loaded:hash()
		loaded:close()

		local again = load(data, { seed = 9 })
		assert.truthy(again:join({ id = "ana", name = "Ana" }))
		again:step(300)
		assert.equal(again:hash(), ended, "the same seed goes on the same")
	end),

	["a preset, a map's file and a made map each take turns, with their packs and rules"] = closing(function()
		local tin = '{"name": "tin", "content": [{"type": "item", "name": "tin", "data": {"cost": 1}}], '
			.. '"patches": [{"block.duo.health": 321}]}'
		local duo = nil
		local function check(world: Api.World, core: any, where: string)
			assert.equal(#world:packs(), 1, where)
			assert.equal(Blocks.duo.health, 321, where)
			assert.equal(Vars.state.rules.unitCap, 7, where)
			assert.equal(core.items:get(Vars.content:item("dp-tin")), 9, where)
			world:close()
			assert.truthy(Blocks.duo.health ~= 321, where)
			duo = duo or Blocks.duo.health
			assert.equal(Blocks.duo.health, duo, where)
		end
		local rules = { unitCap = 7, loadout = { ["dp-tin"] = 9 } }
		for turn = 1, 2 do
			local world = create({
				mode = "towerDefense",
				config = { core = "core-shard" },
				packs = { tin },
				rules = rules,
			})
			for round = 1, 2 do
				assert.equal(world:status().round.number, round)
				assert.equal(Vars.state.rules.defaultTeam:core().items:get(Vars.content:item("dp-tin")), 9)
				if round == 1 then
					world:startRound()
				end
			end
			check(world, Vars.state.rules.defaultTeam:core(), `preset, {turn}`)

			world = create({ map = bundled("default/labyrinth"), packs = { tin }, rules = rules })
			assert.equal(world:status().round, nil)
			check(world, Vars.state.rules.defaultTeam:core(), `file, {turn}`)

			local made = small()
			made.packs, made.rules = { tin }, rules
			world = create(made)
			check(world, Vars.state.rules.defaultTeam:core(), `made, {turn}`)
		end

		refuses(function()
			create({ mode = "hexPvp", map = bundled("default/labyrinth") })
		end, `"hexPvp" has no map option`)
		refuses(function()
			create({ map = bundled("default/labyrinth"), config = {} })
		end, `config is for "hexPvp", "towerDefense" and "show"`)
		refuses(function()
			create({ mode = "survival" })
		end, "map")
	end),

	["a preset's world is saved as its map stands, and loads as one without rounds"] = closing(function()
		local world = create({ mode = "hexPvp", config = { rings = 1 }, seed = 3 })
		assert.truthy(world:join({ id = "ana", name = "Ana" }))
		world:step(5)
		local held: { [string]: number } = {}
		for _, hex in world:hexes() do
			held[hex.team] = (held[hex.team] or 0) + 1
		end
		local hash = world:hash()
		local data = world:save()
		assert.equal(world:hash(), hash)
		world:close()

		local again = load(data)
		assert.equal(again:status().round, nil)
		assert.errors(function()
			again:startRound()
		end, "rounds")
		local cores: { [string]: number } = {}
		for _, team in Vars.state.teams:getActive() do
			if team:hasCore() then
				cores[team.team.name] = team.cores.size
			end
		end
		assert.equal(cores, held)
		again:step(60)
		assert.equal(again:status().gameOver, false)
	end),

	["a file that can't be a world is refused, and says why"] = closing(function()
		local good = bundled("default/labyrinth")
		local cut = buffer.create(buffer.len(good) // 2)
		buffer.copy(cut, 0, good, 0, buffer.len(cut))
		for _, start in
			{
				function(data: any)
					Api.createWorld({ map = data })
				end,
				function(data: any)
					Api.loadWorld(data)
				end,
			}
		do
			for _, bad in { buffer.create(0), buffer.fromstring("not a map at all"), cut } do
				refuses(function()
					start(bad)
				end, "can't be read: ")
			end
		end
		refuses(function()
			Api.loadWorld("a.msav" :: any)
		end, "the save is a buffer of a .msav file, not a string")
		refuses(function()
			Api.loadWorld(good, { sede = 1 } :: any)
		end, 'the options has no "sede"')
		local info, why = Api.readMap(buffer.fromstring("nothing"))
		assert.equal(info, nil)
		assert.truthy(string.find(why :: string, "the map can't be read: ", 1, true) == 1, why)

		local empty = create({ map = { width = 5, height = 5 }, rules = { canGameOver = false } })
		local coreless = empty:save()
		empty:close()
		refuses(function()
			Api.createWorld({ map = coreless })
		end, "the map has no cores")
	end),

	["a map suits the modes that upstream offers it for"] = closing(function()
		local modes = { "survival", "attack", "sandbox", "pvp" }
		-- glacier has no place for waves, and fortress no second team.
		for name, want in { glacier = { "attack", "sandbox", "pvp" }, fortress = { "survival", "sandbox" } } do
			local data, suits = bundled(`default/{name}`), {}
			for _, mode in modes do
				if Api.mapSuits(data, mode) then
					table.insert(suits, mode)
				end
			end
			assert.equal(suits, want)
		end
		-- With a world open too, which stays as it is.
		local world = create({ map = { width = 5, height = 5 }, rules = { canGameOver = false } })
		local tiles = Vars.world.tiles
		assert.equal(Api.mapSuits(bundled("default/glacier"), "attack"), true)
		assert.truthy(Vars.world.tiles == tiles and not Vars.world:isGenerating())
		world:step()
		world:close()
		refuses(function()
			Api.mapSuits(bundled("default/glacier"), "editor")
		end, 'no mode "editor"')
		refuses(function()
			Api.mapSuits(buffer.fromstring("nothing"), "attack")
		end, "the map can't be read")
	end),

	["a team that builds its own bases needs the game's base parts"] = closing(function()
		local data = bundled("default/veins")
		refuses(function()
			Api.createWorld({ map = data, mode = "attack" })
		end, "the team crux builds its own bases, and there are no base parts here")
		local function rule(teams: any, message: string)
			refuses(function()
				Api.createWorld({ map = { width = 5, height = 5 }, rules = { teams = teams } :: any })
			end, message)
		end
		rule({ crux = { buildAy = false } }, 'no rule "buildAy" that can be set here')
		rule({ crux = { teams = {} } }, 'no rule "teams" that can be set here')
		rule({ crux = { buildAi = 1 } }, "the rule buildAi is a boolean, not 1")
		rule({ purple = {} }, 'no team "purple"')
		rule({ crux = 5 }, "the rules of the team crux are a table")
		rule(5, "the rule teams is a table of rules by team")
		local world =
			create({ map = data, mode = "attack", rules = { teams = { crux = { buildAi = false, cheat = true } } } })
		assert.equal(Vars.state.rules.waveTeam:rules().buildAi, false)
		assert.equal(Vars.state.rules.waveTeam:rules().cheat, true)
		assert.equal(world:status().teams, { "sharded", "crux" })
		-- The rule goes on in its save.
		local saved = world:save()
		world:close()
		local loaded = load(saved)
		loaded:step(60)
		loaded:close()
		refuses(function()
			Api.useFiles(5 :: any)
		end, "useFiles takes a function")

		-- With the files it plays as it is, and its team builds.
		local before = FileSystem.current.resource
		Api.useFiles(baseparts.read)
		local ok, err = pcall(function()
			local whole = create({ map = data, mode = "attack" })
			assert.equal(Vars.bases.parts.size, #baseparts.vectors.parts)
			assert.errors(function()
				Api.useFiles(baseparts.read)
			end, "useFiles comes before a world, and one is open")
			local had = whole:status()
			whole:step(1500)
			local crux = Vars.state.rules.waveTeam:data()
			assert.truthy(
				crux.plans.size > 0 or whole:status().buildings > had.buildings,
				"the enemy has something to build"
			)
			whole:close()
		end)
		-- As it was, for whatever runs next.
		for _, opened in open do
			opened:close()
		end
		Api.useFiles(before)
		if not ok then
			error(err, 0)
		end
	end),

	["a map whose tiles are more than its tags say is refused before they are made"] = closing(function()
		local world = create(small())
		-- A save whose map region names a size of its own.
		local ver = SaveIO.getVersion()
		ver.writeMap = function(_: any, stream: any)
			stream:writeShort(30000)
			stream:writeShort(30000)
		end
		local bytes = ByteArrayOutputStream.new(1024)
		local ok, err = pcall(SaveIO.write, FastDeflaterOutputStream.new(bytes))
		ver.writeMap = nil
		assert.truthy(ok, tostring(err))
		world:close()
		local data = bytes:toByteArray()
		assert.equal((Api.readMap(data) :: any).width, 70, "what the tags say")
		for _, start in
			{
				function()
					Api.createWorld({ map = data })
				end,
				function()
					Api.loadWorld(data)
				end,
			}
		do
			refuses(start, `it is 30000 by 30000, and a map's sides are 1 to {Files.MAX_SIZE}`)
		end
		create(small())
		assert.equal(Vars.world:width(), 70, "the next world is as ever")
	end),

	["a mass driver in a state that there is none of is refused, for its world could never be saved"] = closing(
		function()
			for _, name in { "mass-driver", "payload-mass-driver" } do
				for _, state in { -10, -1, 3 } do
					local options = small()
					table.insert(options.map.blocks, { block = name, x = 40, y = 10 })
					local world = create(options)
					Vars.world:build(40, 10).state = { ordinal = state }
					local data = world:save()
					world:close()
					local message = `Index {state} out of bounds for length 3`
					refuses(function()
						Api.createWorld({ map = data })
					end, message)
					refuses(function()
						Api.loadWorld(data)
					end, message)
				end
			end
		end
	),

	["a map whose waves no server could update is refused, and one that is only hard is played"] = closing(function()
		-- The small map with one group of daggers in its waves, saved: the editor's dialogs take any number.
		local function waves(units: number, spawns: number, rules: { [string]: any }?): buffer
			local world = create(small())
			local group = SpawnGroup.new(Vars.content:unit("dagger"))
			group.begin, group.unitAmount, group.max = 40, units, units
			Vars.state.rules.spawns = Seq.with(group)
			for name, value in rules or {} do
				Vars.state.rules[name] = value
			end
			for x = 1, spawns - 1 do
				Vars.world:tile(30 + x, 5):setOverlay(Vars.content:block("spawn"))
			end
			local data = world:save()
			world:close()
			return data
		end
		local function plays(data: buffer, rules: any?)
			local world = create({ map = data, rules = rules })
			world:step(5)
			world:close()
		end
		local function refused(data: buffer, wave: number, units: number)
			refuses(function()
				Api.createWorld({ map = data })
			end, `by its wave {wave}, the map's waves bring {units} units within a minute, and 3000 is the most`)
		end
		local slow = { waveSpacing = 7200 }
		refused(waves(1000000, 1, slow), 41, 1000000)
		-- As many come at each spawn.
		refused(waves(301, 10, slow), 41, 3010)
		plays(waves(300, 10, slow))
		-- One without its waves is as good as any.
		plays(waves(1000000, 1, slow), { waves = false })
		-- Those that come soon after another count together, unless they wait for the enemies.
		refused(waves(300, 1, { waveSpacing = 60 }), 51, 3300)
		plays(waves(300, 1, { waveSpacing = 60, waitEnemies = true }))
		plays(waves(300, 1, { waveSpacing = 60, waveTimer = false }))
		-- Without any time between them one comes each tick, and nothing makes them wait.
		refused(waves(1, 1, { waveSpacing = 0, waitEnemies = true }), 3041, 3001)
	end),

	["a map whose filters would never end is refused, and one with all that the editor gives is played"] = closing(
		function()
			local function filters(text: string): buffer
				local world = create(small())
				local options = SaveOptions.new()
				options.extraTags = StringMap.of("genfilters", text)
				local bytes = ByteArrayOutputStream.new(1024)
				SaveIO.write(FastDeflaterOutputStream.new(bytes), options)
				world:close()
				return bytes:toByteArray()
			end
			for _, name in { "noise", "ore", "riverNoise", "terrain" } do
				refuses(function()
					Api.createWorld({ map = filters(`[\{class:{name},octaves:1000000000}]`) })
				end, "octaves = 1000000000, and 10 is the most")
			end
			for _, name in { "median", "oreMedian", "blend", "spawnPath" } do
				refuses(function()
					Api.createWorld({ map = filters(`[\{class:{name},radius:100000}]`) })
				end, "radius = 100000, and 12 is the most")
			end
			create({ map = filters("[{class:noise,octaves:10},{class:oreMedian,radius:12}]") }):step(2)
		end
	),

	["packs join what a map's file brings, before its tiles are read"] = closing(function()
		local tin = '{"name": "tin", "content": [{"type": "item", "name": "tin", "data": {"cost": 0.5}}, '
			.. '{"type": "block", "name": "tin-wall", "data": {"type": "Wall", "health": 700, "requirements": ["tin/6"]}}], '
			.. '"patches": [{"block.duo.health": 321}]}'
		local lead = '{"name": "lead", "planets": ["erekir"], "patches": [{"item.lead.cost": 5}]}'
		-- A map from before files had assets.
		local old =
			create({ map = bundled("default/labyrinth"), packs = { tin }, rules = { loadout = { ["dp-tin"] = 9 } } })
		assert.equal(#old:packs(), 1)
		assert.equal(Vars.state.rules.loadout:first().item, Vars.content:item("dp-tin"))
		old:step(5)
		old:close()

		-- A save of a world with content of its own, on a map that uses it.
		local options = small()
		table.insert(options.map.blocks, { block = "dp-tin-wall", x = 30, y = 5 })
		options.packs = { tin }
		local world = create(options)
		world:step(10)
		local saved = world:save()
		world:close()
		local loaded = load(saved)
		assert.equal(Vars.world:build(30, 5).block.name, "dp-tin-wall")
		assert.equal(Vars.world:build(30, 5).health, 700)
		assert.equal(Vars.content:block("duo").health, 321)
		assert.equal(loaded:packs(), {}, "the file doesn't say what were packs")
		loaded:step(10)
		loaded:close()

		-- More on top of what the file has, in this order, and only for the planets that are allowed.
		local more = '{"name": "more", "content": [{"type": "block", "name": "zinc-wall", "data": {"type": "Wall", "health": 50, '
			.. '"requirements": ["copper/1"]}}], "patches": [{"block.duo.health": 400}]}'
		local both = create({ map = saved, packs = { lead, more }, planets = { "serpulo" } })
		assert.equal(Vars.world:build(30, 5).block.name, "dp-tin-wall")
		assert.truthy(Vars.content:block("dp-zinc-wall") ~= nil)
		assert.equal(Vars.content:block("duo").health, 400)
		assert.equal(Vars.state.rules.planet.name, "serpulo")
		assert.equal(#both:packs(), 1)
		both:step(10)
		both:close()

		refuses(function()
			Api.createWorld({ map = saved, packs = { tin } })
		end, 'the map and the pack "tin" both have content of one type and name')
		refuses(function()
			Api.createWorld({ map = buffer.fromstring("no map"), packs = { tin } })
		end, "World: the map can't be read: ")
		create(small())
		assert.equal(Vars.content:item("dp-tin"), nil, "gone with its world")
		assert.equal(Vars.content:block("duo").health, 250)
	end),

	["what a map's patches change of the content goes with its world"] = closing(function()
		local world = create(small())
		local cost = Items.copper.cost
		Vars.state.data:load(Seq.with(PatchAsset.new('{"item": {"copper": {"cost": 9}}}')))
		assert.equal(Items.copper.cost, 9)
		local data = world:save()
		world:close()
		assert.equal(Items.copper.cost, cost)

		local patched = load(data)
		assert.equal(Items.copper.cost, 9)
		patched:close()
		assert.equal(Items.copper.cost, cost)
		create(small())
		assert.equal(Items.copper.cost, cost)
	end),
})
