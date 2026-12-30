--!strict
-- Rodustry: original file (GPL-3.0).
-- Universe (src/core/game/Universe.luau) against Java's: game-universe.json, by tools/extract/VectorsGameWorld.java, has
-- its clock over many frames, the light it sets the rules to, and what turns do to groups of sectors.
--
-- Sector.saveInfo writes no settings here: it notes the sectors it is called on.
local assert = require("../../assert")
local calls = require("../../calls")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local pathworlds = require("../../pathworlds")
local Core = require("../../../src/core/arc/Core")
local EventType = require("../../../src/core/game/EventType") :: any
local Events = require("../../../src/core/arc/Events")
local GameState = require("../../../src/core/core/GameState") :: any
local ItemSeq = require("../../../src/core/type/ItemSeq") :: any
local Loadouts = require("../../../src/core/content/Loadouts") :: any
local Mathf = require("../../../src/core/arc/math/Mathf")
local ObjectMap = require("../../../src/core/arc/struct/ObjectMap")
local Rules = require("../../../src/core/game/Rules")
local Sector = require("../../../src/core/type/Sector") :: any
local SectorInfo = require("../../../src/core/game/SectorInfo") :: any
local Seq = require("../../../src/core/arc/struct/Seq") :: any
local SerpuloPlanetGenerator = require("../../../src/core/maps/planet/SerpuloPlanetGenerator") :: any
local Settings = require("../../../src/core/arc/Settings") :: any
local Time = require("../../../src/core/arc/util/Time")
local Universe = require("../../../src/core/game/Universe") :: any
local Vars = require("../../../src/core/Vars") :: any

local vectors: any = json.decode(fs.readFile("data/upstream/vectors/game-universe.json"))
local float = calls.float

-- How far the light may be off: a sector's place on its planet comes from sines Java looks up in a table.
local LIGHT = 1e-4

local function planetNamed(name: string): any
	for _, planet in Vars.content:planets() do
		if planet.name == name then
			return planet
		end
	end
	error(`no planet {name}`)
end

-- Runs fn with settings of its own, a fresh state, and Planet and Sector as they were afterwards.
local function campaign(fn: (universe: any) -> ())
	return function()
		-- Loading any world gives Vars the real content.
		pathworlds.load({
			w = 1,
			h = 1,
			floors = { "stone" },
			floor = { 0 },
			wall = { 0 },
			spawns = {},
			builds = {},
			coreCapture = false,
		})
		local settings, delta = Core.settings, Time.delta
		local saveInfo = Sector.saveInfo
		Core.settings = Settings.new()
		Vars.state = GameState.new()
		local ok, err = pcall(function()
			Vars.universe = Universe.new()
			fn(Vars.universe)
		end)
		Core.settings, Time.delta = settings, delta
		Sector.saveInfo = saveInfo
		Vars.universe, Vars.schematics = nil, nil
		if not ok then
			error(err, 0)
		end
	end
end

local function stats(list: { any }): any
	local map = ObjectMap.new()
	for _, entry in list do
		local stat = SectorInfo.ExportStat.new()
		stat.mean = float(entry[2])
		map:put(Vars.content:item(entry[1]), stat)
	end
	return map
end

local function items(list: { any }): any
	local seq = ItemSeq.new()
	for _, entry in list do
		seq:set(Vars.content:item(entry[1]), entry[2])
	end
	return seq
end

local function same(got: any, want: { any }, what: string)
	local shown, wanted = {}, {}
	for _, item in Vars.content:items() do
		if ItemSeq.instanceOf(got) then
			if got:get(item) ~= 0 then
				table.insert(shown, { item.id, got:get(item) })
			end
		elseif got:containsKey(item) then
			table.insert(shown, { item.id, got:get(item).mean })
		end
	end
	for _, entry in want do
		table.insert(wanted, { entry[1], if ItemSeq.instanceOf(got) then entry[2] else float(entry[2]) })
	end
	assert.equal(shown, wanted, what)
end

local function check(sector: any, want: any, where: string)
	local info = sector.info
	assert.equal(
		{ info.minutesCaptured, info.winWave, info.wave },
		{ float(want.minutes), want.winWave, want.wave },
		`{where}: captured for, waves`
	)
	assert.equal({ info.waves, info.attack, info.hasCore }, { want.waves, want.attack, want.hasCore }, where)
	same(info.items, want.items, `{where}: items`)
	same(info.lastImported, want.imported, `{where}: imported`)
	same(info.production, want.production, `{where}: production`)
	same(info.export, want.export, `{where}: export`)
	if want.rates ~= nil and type(want.rates) == "table" then
		for i, rate in want.rates do
			assert.equal(info.importRateCache[i], float(rate), `{where}: import rate {i - 1}`)
		end
	else
		assert.equal(info.importRateCache, nil, where)
	end
end

return pathworlds.tests({
	["its clock counts and saves as Java's does"] = campaign(function()
		Core.settings:putInt("utimei", 1234567)
		Core.settings:putInt("turn", 41)
		local universe = Universe.new()
		assert.equal({ universe:seconds(), universe:turn() }, { 1234567, 41 }, "loaded")
		for i, frame in vectors.clock do
			Time.delta = float(frame[1])
			if i == 201 then
				universe:setSeconds(98765.4296875)
			elseif i == 301 then
				universe:setSeconds(16777216 * 3)
			end
			universe:update()
			assert.equal({
				universe:seconds(),
				universe:secondsf(),
				universe:turn(),
				universe:secondsMod(float(frame[5]), float(frame[6])),
				Core.settings:getInt("utimei"),
				Core.settings:getInt("turn"),
			}, { frame[2], float(frame[3]), frame[4], float(frame[7]), frame[8], frame[9] }, `frame {i}`)
		end
	end),

	["a client takes the server's seconds and keeps no time"] = campaign(function(universe)
		universe:setSeconds(50)
		Vars.net = {
			client = function(): boolean
				return true
			end,
		}
		universe:updateNetSeconds(777)
		Time.delta = 9000
		universe:update()
		assert.equal({ universe:seconds(), universe:turn(), universe.secondsField }, { 777, 0, 50 })
	end),

	["until a client knows the server's time, the light is as the server's rules have it"] = campaign(
		function(universe)
			Time.delta = 0
			local sector = planetNamed("serpulo").sectors:get(86)
			local function played(client: boolean): any
				Vars.net = {
					client = function(): boolean
						return client
					end,
				}
				universe:updateGlobal()
				universe:update()
				return Vars.state.rules
			end
			Vars.state.rules = Rules.new()
			Vars.state.rules.sector = sector
			-- The server's, in the second that is the darkest of a day's.
			local darkest, night = 0, 0
			for second = 0, 1500, 60 do
				universe:setSeconds(second)
				local alpha = played(false).ambientLight.a
				if alpha > night then
					darkest, night = second, alpha
				end
			end
			assert.truthy(night > 0.5, tostring(night))
			universe:setSeconds(0)
			local day = played(false).ambientLight.a
			assert.truthy(night - day > 0.4, `{night} {day}`)

			local rules = Vars.state.rules
			rules.ambientLight.a, rules.lighting = night, true
			assert.equal({ played(true).ambientLight.a, rules.lighting }, { night, true } :: any)
			universe:updateNetSeconds(darkest)
			assert.near(played(true).ambientLight.a, night, 2 * LIGHT)
			universe:updateNetSeconds(0)
			assert.near(played(true).ambientLight.a, day, 2 * LIGHT)
			-- And another server's rules, before it says its time.
			universe:forgetNetSeconds()
			rules.ambientLight.a, rules.lighting = night, true
			assert.equal({ played(true).ambientLight.a, rules.lighting }, { night, true } :: any)
		end
	),

	["a sector's light sets the rules' as Java's does"] = campaign(function(universe)
		Time.delta = 0
		for i, case in vectors.light.sectors do
			local where = `{i}, {case[1]} {case[2]}`
			local sector = planetNamed(case[1]).sectors:get(case[2])
			Vars.state.rules = Rules.new()
			Vars.state.rules.sector = sector
			universe:setSeconds(float(case[3]))
			assert.equal(universe:secondsf(), float(case[3]), where)
			universe:updateGlobal()
			assert.near(sector:getLight(), float(case[4]), LIGHT, `{where}: light`)
			universe:update()
			local rules = Vars.state.rules
			assert.near(rules.ambientLight.a, float(case[5]), 2 * LIGHT, `{where}: ambient light`)
			assert.equal(rules.lighting, case[6], `{where}: lighting`)
		end
	end),

	["the planets go where Java's are"] = campaign(function(universe)
		local cases = vectors.light.sectors
		universe:setSeconds(float(cases[#cases][3]))
		universe:updateGlobal()
		for _, case in vectors.light.planets do
			local planet = planetNamed(case[1])
			local orbit = float(case[2])
			if orbit ~= orbit then -- the sun's orbit takes no time, which is no angle
				assert.truthy(planet:getOrbitAngle() ~= planet:getOrbitAngle(), case[1])
			else
				assert.equal(planet:getOrbitAngle(), orbit, case[1])
			end
			assert.equal(planet:getRotation(), float(case[3]), case[1])
			assert.near(planet.position.x, float(case[4]), 1e-4, case[1])
			assert.near(planet.position.y, float(case[5]), 1e-4, case[1])
			assert.near(planet.position.z, float(case[6]), 1e-4, case[1])
		end
	end),

	["turns move the sectors as Java's do"] = campaign(function(universe)
		local invaded, ended, saved = {}, 0, {} :: { [any]: boolean }
		Sector.saveInfo = function(self: any)
			saved[self] = true
		end
		Events.on(EventType.SectorInvasionEvent, function(e: any)
			table.insert(invaded, e.sector.id)
		end)
		Events.on(EventType.TurnEvent, function()
			ended += 1
		end)
		for c, case in vectors.turns do
			local planet = planetNamed(case.planet)
			local campaignRules = planet.campaignRules
			local pads, invasion = campaignRules.legacyLaunchPads, campaignRules.sectorInvasion
			campaignRules.legacyLaunchPads, campaignRules.sectorInvasion = case.pads, case.invasion
			local bases = {}
			for i, before in case.before do
				local sector = planet.sectors:get(before.id)
				bases[i] = sector.generateEnemyBase
				sector.generateEnemyBase = before.base
				sector.save = if before.save then {} else nil
				local info = SectorInfo.new()
				sector.info = info
				info.hasCore, info.waves, info.attack = before.hasCore, before.waves, before.attack
				info.hasSpawns, info.storageCapacity = before.hasSpawns, before.capacity
				info.minutesCaptured, info.wave, info.winWave = float(before.minutes), before.wave, before.winWave
				info.destination = if before.destination == -1 then nil else planet.sectors:get(before.destination)
				info.items = items(before.items)
				info.production, info.export = stats(before.production), stats(before.export)
				if type(before.rates) == "table" then
					info.importRateCache = table.create(Vars.content:items().size, 0)
				end
			end
			Vars.state = GameState.new()
			if case.played >= 0 then
				Vars.state.rules.sector = planet.sectors:get(case.before[case.played + 1].id)
				Vars.state.rules.waves = case.waves
				Vars.state.rules.winWave = 3
				Vars.state:set(GameState.State.playing)
				Vars.state.wave = 17
			end

			local ok, err = pcall(function()
				for t, turn in case.turns do
					local where = `case {c}, turn {t}`
					Mathf.rand:setSeed((c - 1) * 100 + t - 1)
					table.clear(invaded)
					ended = 0
					table.clear(saved)
					local live = {}
					for _, before in case.before do
						local sector = planet.sectors:get(before.id)
						if sector:hasBase() and not sector:isAttacked() and not sector:isBeingPlayed() then
							table.insert(live, sector)
						end
					end
					universe:runTurn()
					for _, want in turn.after do
						check(planet.sectors:get(want.id), want, `{where}, sector {want.id}`)
					end
					assert.equal(invaded, turn.invaded, `{where}: invaded`)
					assert.equal(ended, turn.ended, `{where}: turn ended`)
					-- each live sector, but never the one being played
					for _, sector in live do
						assert.truthy(saved[sector], `{where}: sector {sector.id} saved`)
					end
					for sector in saved do
						assert.truthy(not sector:isBeingPlayed(), `{where}: played, saved`)
					end
					assert.equal(Mathf.rand:nextFloat(), float(turn.next), `{where}: its random numbers`)
					local rules = Vars.state.rules
					assert.equal({ rules.winWave, rules.waves, rules.attackMode }, turn.rules, `{where}: rules`)
				end
			end)
			campaignRules.legacyLaunchPads, campaignRules.sectorInvasion = pads, invasion
			for i, before in case.before do
				local sector = planet.sectors:get(before.id)
				sector.generateEnemyBase, sector.save, sector.info = bases[i], nil, SectorInfo.new()
			end
			if not ok then
				error(err, 0)
			end
		end
	end),

	["only the played planet and its update group take turns"] = campaign(function(universe)
		Sector.saveInfo = function() end
		local serpulo, erekir = planetNamed("serpulo"), planetNamed("erekir")
		local there = erekir.sectors:get(10)
		there.save, there.info = {}, SectorInfo.new()
		there.info.waves = false
		-- the rules' planet is serpulo unless told otherwise; with none, every planet does
		universe:runTurn()
		assert.equal(there.info.minutesCaptured, 0)
		Vars.state.rules.planet = nil
		universe:runTurn()
		assert.equal(there.info.minutesCaptured, 2)
		Vars.state.rules.sector = serpulo.sectors:get(15)
		universe:runTurn()
		assert.equal(there.info.minutesCaptured, 2)
		for _, pair in { { serpulo, erekir }, { erekir, serpulo } } do
			pair[1].updateGroup:add(pair[2])
			local before = there.info.minutesCaptured
			universe:runTurn()
			assert.equal(there.info.minutesCaptured, before + 2, pair[1].name)
			pair[1].updateGroup:clear()
		end
		there.info.waves = true
		Vars.state.rules.sector = there
		universe:runTurn()
		assert.equal(there.info.minutesCaptured, 0, "attacked")
		there.save, there.info = nil, SectorInfo.new()
	end),

	["a captured sector updates its planet's threats, in a campaign"] = campaign(function()
		local planet = planetNamed("serpulo")
		local updated = 0
		planet.updateBaseCoverage = function()
			updated += 1
		end
		local sector = planet.sectors:get(15)
		Events.fire(EventType.SectorCaptureEvent.new(sector, false))
		assert.equal(updated, 0)
		Vars.state.rules.sector = sector
		Events.fire(EventType.SectorCaptureEvent.new(sector, false))
		planet.updateBaseCoverage = nil
		-- every universe made so far listens, as Java's would
		assert.truthy(updated >= 1)
	end),

	["it remembers what was launched"] = campaign(function(universe)
		assert.equal(universe:getLaunchResources().total, 0)
		local stacks = items({ { 0, 40 }, { 5, 7 } })
		universe:updateLaunchResources(stacks)
		assert.truthy(universe.lastLaunchResources == stacks)
		local read = universe:getLaunchResources()
		assert.truthy(read ~= stacks)
		assert.equal({ read:get(Vars.content:item(0)), read:get(Vars.content:item(5)), read.total }, { 40, 7, 47 })

		local core = Vars.content:block("core-shard")
		local schem: any = {}
		universe:updateLoadout(core, schem)
		assert.equal(Core.settings:getString("lastloadout-core-shard"), "")
		schem.file = {
			nameWithoutExtension = function(): string
				return "mine"
			end,
		}
		universe:updateLoadout(core, schem)
		assert.equal(Core.settings:getString("lastloadout-core-shard"), "mine")
		assert.truthy(universe:getLastLoadout() == schem)
		universe:updateLoadout(core)
		local alone = universe:getLastLoadout()
		assert.equal(Core.settings:getString("lastloadout-core-shard"), "")
		assert.equal({ alone.width, alone.height, alone.tiles.size, alone.tags.size }, { core.size, core.size, 1, 0 })
		local stile = alone.tiles:first()
		assert.truthy(stile.block == core)
		assert.equal({ stile.x, stile.y, stile.rotation }, { 0, 0, 0 })
		assert.equal(stile.config, nil)

		universe:clearLoadoutInfo()
		assert.equal(universe.lastLoadout, nil)
		assert.equal(universe.lastLaunchResources.total, 0)
		assert.equal(Core.settings:has("lastloadout-core-shard"), false)
		assert.equal(universe:getLaunchResources().total, 0)

		-- a planet's generator names its default; without one it is the basic shard
		assert.truthy(Loadouts.basicShard ~= nil)
		assert.truthy(universe:getLastLoadout() == Loadouts.basicShard)
		universe:clearLoadoutInfo()

		-- a core's last one is looked for by its file among the core's loadouts, and is the first of them if it's gone
		assert.truthy(universe:getLoadout(core) == Loadouts.basicShard)
		local all, asked = Seq.with({}, schem), nil
		Vars.schematics = {
			getLoadouts = function(_: any, block: any): any
				asked = block
				return all
			end,
		}
		assert.truthy(universe:getLoadout(core) == all:first())
		assert.truthy(asked == core)
		Core.settings:put("lastloadout-core-shard", "mine")
		assert.truthy(universe:getLoadout(core) == schem)
		all = Seq.new()
		assert.equal(universe:getLoadout(core), nil)
		local planet = planetNamed("serpulo")
		local generator = planet.generator
		planet.generator = { defaultLoadout = schem }
		Vars.state.rules.sector = planet.sectors:get(15)
		local loadout = universe:getLastLoadout()
		-- the game's own generator has a loadout of its own
		planet.generator = generator
		universe:clearLoadoutInfo()
		assert.equal(getmetatable(generator), SerpuloPlanetGenerator)
		assert.truthy(universe:getLastLoadout() == generator.defaultLoadout)
		assert.equal(universe:getLastLoadout().tiles, Loadouts.basicShard.tiles)
		assert.truthy(loadout == schem)
		-- each planet's own: its generator's class says which
		for name, expected in
			{
				serpulo = Loadouts.basicShard,
				erekir = Loadouts.basicBastion,
				tantros = Loadouts.basicShard,
				gier = Loadouts.basicNucleus,
			}
		do
			universe:clearLoadoutInfo()
			local of = planetNamed(name)
			assert.truthy(expected ~= nil and of.generator ~= nil, name)
			Vars.state.rules.sector = { planet = of }
			assert.truthy(rawequal(universe:getLastLoadout(), expected), name)
		end
	end),

	["it turns on the second, the turn and the minute"] = campaign(function(universe)
		Sector.saveInfo = function() end
		assert.equal({ universe.secondsField, universe.turnField, universe.netSeconds }, { 0, 0, 0 })
		for _, frame in { { 60, 1, 0 }, { 7110, 119, 0 }, { 30, 120, 1 }, { 7170, 239, 1 }, { 30, 240, 2 } } do
			Time.delta = frame[1]
			universe:update()
			assert.equal({ universe:seconds(), universe:turn() }, { frame[2], frame[3] }, `after {frame[1]} more`)
		end

		-- invasions, made certain here, start after more than 20 minutes
		local planet = planetNamed("serpulo")
		local sector = planet.sectors:get(100)
		local near = sector:near():first()
		local base, chance, invasion =
			near.generateEnemyBase, Vars.baseInvasionChance, planet.campaignRules.sectorInvasion
		local pads = planet.campaignRules.legacyLaunchPads
		near.generateEnemyBase, Vars.baseInvasionChance = true, 1000
		planet.campaignRules.sectorInvasion, planet.campaignRules.legacyLaunchPads = true, true
		sector.save, sector.info = {}, SectorInfo.new()
		local info = sector.info
		info.waves, info.minutesCaptured, info.storageCapacity = false, 18, 100
		-- one item left still exports at its rate; with none, the rate is what came in
		local copper, lead = Vars.content:item(0), Vars.content:item(1)
		info.items = items({ { 0, 1 } })
		info.production, info.export = ObjectMap.new(), ObjectMap.new()
		for _, item in { copper, lead } do
			local made, sent = SectorInfo.ExportStat.new(), SectorInfo.ExportStat.new()
			made.mean, sent.mean = -0.0001, 5
			info.production:put(item, made)
			info.export:put(item, sent)
		end
		local ok, err = pcall(function()
			universe:runTurn()
			assert.equal({ info.minutesCaptured, info.waves }, { 20, false })
			assert.equal({ info.export:get(copper).mean, info.export:get(lead).mean }, { 5, 0 })
			universe:runTurn()
			assert.equal({ info.minutesCaptured, info.waves }, { 22, true })
		end)
		near.generateEnemyBase, Vars.baseInvasionChance = base, chance
		planet.campaignRules.sectorInvasion, planet.campaignRules.legacyLaunchPads = invasion, pads
		sector.save, sector.info = nil, SectorInfo.new()
		if not ok then
			error(err, 0)
		end
	end),
})
