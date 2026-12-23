--!strict
-- Rodustry: derived from Mindustry tests/src/test/java/ApplicationTests.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: only testSectorValidity, in parts.

-- ApplicationTests' testSectorValidity: every sector with a map of its own is loaded, and has what a sector must. Upstream
-- makes a test of each. Here require("./sectorvalidity")(part, parts) is the tests of one part of them, one test that
-- names the sector it fails at. The rest of the class is tests/upstream/mindustry/ApplicationTests.spec.luau.
local Blocks = require("../src/core/content/Blocks") :: any
local Core = require("../src/core/arc/Core") :: any
local CoreBlock = require("../src/core/world/blocks/storage/CoreBlock") :: any
local FileTree = require("../src/core/core/FileTree")
local Log = require("../src/core/arc/util/Log")
local MapObjectives = require("../src/core/game/MapObjectives") :: any
local MockSettings = require("../src/core/arc/mock/MockSettings")
local Net = require("../src/core/net/Net")
local NetServer = require("../src/core/core/NetServer")
local ObjectSet = require("../src/core/arc/struct/ObjectSet")
local Planets = require("../src/core/content/Planets") :: any
local StatusEffects = require("../src/core/content/StatusEffects") :: any
local Team = require("../src/core/game/Team") :: any
local Time = require("../src/core/arc/util/Time")
local Vars = require("../src/core/Vars") :: any
local WorldParams = require("../src/core/world/WorldParams")
local assert = require("./assert")
local keep = require("./keep")
local savefiles = require("./savefiles")

local function assertSame(a: any, b: any, message: string?)
	assert.truthy(rawequal(a, b), message)
end

local function sectorValidity(sector: any)
	local world = Vars.world
	Time.setDeltaProvider(function()
		return 1
	end)

	-- which puts the map's file there
	Core.files:internal(sector.generator.map.file:path())
	Vars.logic:reset()
	Vars.state.rules.sector = sector.sector
	world:loadGenerator(sector.generator.map.width, sector.generator.map.height, function(tiles)
		sector.generator:generate(tiles, WorldParams.new())
	end)
	-- The game that was loaded has a state of its own.
	local state = Vars.state
	sector.rules(state.rules)
	local rules = state.rules
	local resources = ObjectSet.new()
	local hasSpawnPoint = false

	assert.truthy(
		not (rules.infiniteResources or Team.sharded:rules().infiniteResources),
		"must not have infinite resources."
	)
	assert.truthy(not rules.allowEditRules, "must not have rule editing enabled.")
	assert.truthy(not rules.allowEditWorldProcessors, "must not have world processor editing enabled.")
	assertSame(rules.defaultTeam, Team.sharded, "must have the Sharded player team.")
	assertSame(
		rules.waveTeam,
		if state:getPlanet() == Planets.serpulo then Team.crux else Team.malis,
		"must have the correct enemy team."
	)

	local timers = rules.objectives.all:select(function(m)
		return getmetatable(m) == MapObjectives.TimerObjective
			and not m.hidden
			and m.text ~= nil
			and m.text ~= ""
			and string.find(m.text, "@", 1, true) == nil
	end)

	if not timers:isEmpty() then
		error("has unlocalized objectives: " .. timers
			:map(function(t)
				return `'{t.text}'`
			end)
			:toString(", "))
	end

	-- TODO: some Erekir sectors (origin, caldera) modify the cap, why?
	-- assertEquals(0, state.rules.unitCap, "Sector " + sector.name + " must not modify the unit cap.");

	for _, tile in world.tiles do
		if tile:drop() ~= nil then
			resources:add(tile:drop())
		end
		if CoreBlock.instanceOf(tile:block()) and tile:team() == rules.defaultTeam then
			hasSpawnPoint = true
		end
	end

	if rules.waves then
		local spawns = rules.spawns

		local bossWave = 0
		if rules.winWave > 0 then
			bossWave = rules.winWave
		else
			for i = 1, 1000 do
				for _, spawn in spawns do
					if spawn.effect == StatusEffects.boss and spawn:getSpawned(i) > 0 then
						bossWave = i
						break
					end
				end
				if bossWave ~= 0 then
					break
				end
			end
		end

		if rules.attackMode then
			bossWave = 100
		else
			assert.truthy(bossWave ~= 0, "doesn't have a boss/end wave.")
		end

		if rules.winWave > 0 then
			bossWave = rules.winWave - 1
		end

		for i = 1, bossWave do
			local total = 0
			for _, spawn in spawns do
				total += spawn:getSpawned(i - 1)
			end

			assert.truthy(total ~= 0, "has no spawned enemies at wave " .. i)
		end
	end

	local indexer = Vars.indexer
	assert.truthy(not indexer:isBlockPresent(Blocks.powerSource), "must not have power sources.")
	assert.truthy(not indexer:isBlockPresent(Blocks.powerVoid), "must not have power voids.")
	assert.truthy(not indexer:isBlockPresent(Blocks.itemSource), "must not have item sources.")
	assert.truthy(not indexer:isBlockPresent(Blocks.liquidSource), "must not have liquid sources.")

	assert.equal(Team.sharded:cores().size, 1, "must have one core")

	assert.truthy(hasSpawnPoint, "has no spawn points.")
	assert.truthy(
		Vars.spawner:countSpawns() > 0 or (rules.attackMode and rules.waveTeam:data():hasCore()),
		"has no enemy spawn points: " .. Vars.spawner:countSpawns()
	)
end

return function(part: number, parts: number): { [string]: () -> () }
	local name = `testSectorValidity, part {part} of {parts}`
	local game = savefiles.inGame({
		[name] = function()
			Log.useColors = false
			Vars.net = Net.new(nil)
			Core.files = savefiles.assets()
			Vars.tree = FileTree.new()
			function Vars.world.getDarkness(_self: any, _x: number, _y: number): number
				-- for world borders
				return 0
			end
			Vars.netServer = NetServer.new()

			local sectors = Vars.content:sectors()
			assert.truthy(sectors.size > 0)
			for i = part - 1, sectors.size - 1, parts do
				local sector = sectors:get(i)
				local ok, thrown = pcall(sectorValidity, sector)
				if not ok then
					error(`Sector {sector.name}: {thrown}`, 0)
				end
			end
		end,
	})
	return keep({ Core, Log }, {
		[name] = function()
			-- The settings are there before the game is.
			Core.settings = MockSettings.new()
			game[name]()
		end,
	})
end
