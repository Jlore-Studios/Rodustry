--!strict
-- Rodustry: original file (GPL-3.0).
-- Build (src/core/world/Build.luau) against Build.java: every query of data/upstream/vectors/build.json
-- (tools/extract/Vectors.java's build(), over real content in a headless game) replayed in a world rebuilt from
-- the case's setup - the placement checks (darkness, shallows, replacement, derelict, bans, limits, core radii,
-- planets), validBreak, the contacts reads and World's getDarkness (border, limited area, a sector's circle) by
-- float bits. By hand: the unported terms error naming their system (Units, fogControl, the indexer), the new
-- Rules fields, and beginBreak/beginPlace up to the world writes they call, with the build events' fields.

local fs = require("@lune/fs")
local assert = require("../../assert")
local keep = require("../../keep")
local json = require("../../../tools/json")
local Build = require("../../../src/core/world/Build")
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType")
local Num = require("../../../src/core/java/Num")
local Planets = require("../../../src/core/content/Planets")
local Position = require("../../../src/core/arc/math/geom/Position")
local Rules = require("../../../src/core/game/Rules")
local Sector = require("../../../src/core/type/Sector")
local Seq = require("../../../src/core/arc/struct/Seq")
local sounds = require("../../sounds")
local Team = require("../../../src/core/game/Team")
local Vars = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")

local vectors = json.decode(fs.readFile("data/upstream/vectors/build.json"))

local built: any = nil
local function withContent()
	Vars.init()
	if built == nil then
		Vars.content:createBaseContent()
		Vars.content:init()
		built = Vars.content
	else
		Vars.content = built
	end
end

local function block(name: string): any
	return Vars.content:block(name)
end

-- A stub core at a world position, with Position's reads as a CoreBuild has.
local function fakeCore(team: any, x: number, y: number): any
	local core: any = {
		team = team,
		x = x,
		y = y,
		getX = function(self: any): number
			return self.x
		end,
		getY = function(self: any): number
			return self.y
		end,
	}
	core.dst2 = Position.dst2
	core.dst = Position.dst
	core.within = Position.within
	return core
end

-- Rebuilds one vector case's world and runs fn in it, then drops the world again.
local function runCase(case: any, fn: (any) -> ())
	withContent()
	local state: any = Vars.state
	local rules: any = state.rules
	for key, value in case.rules do
		rules[key] = value
	end
	rules.planet = if case.planet ~= nil then Planets[case.planet] else nil
	for _, name in case.ban do
		rules.bannedBlocks:add(block(name))
	end
	for name, limit in case.limits do
		rules.blockLimits:put(block(name), limit)
	end

	local world = World.new()
	local varsAny: any = Vars
	varsAny.world = world
	local ok, err = pcall(function()
		world:resize(case.w, case.h)
		world.tiles:fill()
		local air = block("air")
		local defaultFloor = block(case.floor)
		for _, tile in world.tiles do
			tile.floorField = defaultFloor
		end
		for _, entry in case.tiles do
			local tile = world:tile(entry.x, entry.y)
			if entry.floor ~= nil then
				tile.floorField = block(entry.floor)
			end
			if entry.overlay ~= nil then
				tile.overlayField = block(entry.overlay)
			end
			if entry.wall ~= nil then
				tile.blockField = block(entry.wall)
			end
			if entry.data ~= nil then
				tile.data = entry.data
			end
			-- Java's Tile makes a derelict building for a wall that has one; the case retints it.
			local wall = tile.blockField
			if wall ~= air and entry.noBuild ~= true and wall:hasBuilding() then
				tile.build = {
					team = if entry.buildTeam ~= nil then Team.all[entry.buildTeam + 1] else Team.derelict,
					rotation = entry.buildRot or 0,
					tile = tile,
					block = wall,
					canBeReplaced = function(self: any, other: any): boolean
						return other:canReplace(self.block)
					end,
				}
			end
		end
		for _, coreAt in case.cores do
			state.teams:registerCore(fakeCore(Team.all[coreAt[1] + 1], coreAt[2] * 8, coreAt[3] * 8))
		end
		for _, count in case.counts do
			local seq = state.teams:get(Team.all[count[1] + 1]):getBuildings(block(count[2]))
			for _ = 1, count[3] do
				seq:add({})
			end
		end
		if case.sector ~= nil then
			local sector: any = {
				preset = if case.sector.preset then {} else nil,
				rect = { rotation = Num.intBitsToFloat(case.sector.rot) },
				tile = { corners = table.create(case.sector.corners, {}) },
				planet = { generator = nil },
			}
			sector.getSize = function(self: any): number
				return Sector.getSize(self)
			end
			rules.sector = sector
		end
		fn(world)
	end)
	varsAny.world = nil
	if not ok then
		error(err, 0)
	end
end

local function caseByName(name: string): any
	for _, case in vectors.cases do
		if case.name == name then
			return case
		end
	end
	error(`no case {name}`)
end

return keep({}, {
	["every Java answer replays: placement, breaking, contacts and darkness, by bits"] = function()
		for _, case in vectors.cases do
			runCase(case, function(world: any)
				for i, query in case.queries do
					local label = `{case.name} #{i} {query.fn} ({query.x}, {query.y})`
					local blockArg = if query.block ~= nil then block(query.block) else nil
					local team = Team.all[(query.team or 1) + 1]
					if query.fn == "getDarkness" then
						local got = world:getDarkness(query.x, query.y)
						assert.equal(Num.floatToRawIntBits(got) % 4294967296, query.f, label)
					elseif query.fn == "validPlaceIgnoreUnits" then
						assert.equal(
							Build.validPlaceIgnoreUnits(
								blockArg,
								team,
								query.x,
								query.y,
								query.rot,
								query.vis,
								query.core
							),
							query.z,
							label
						)
					elseif query.fn == "validPlace" then
						assert.equal(
							Build.validPlace(blockArg, team, query.x, query.y, query.rot, query.vis, query.core),
							query.z,
							label
						)
					elseif query.fn == "checkNoUnitOverlap" then
						assert.equal(Build.checkNoUnitOverlap(blockArg, query.x, query.y), query.z, label)
					elseif query.fn == "validBreak" then
						assert.equal(Build.validBreak(team, query.x, query.y), query.z, label)
					elseif query.fn == "contactsGround" then
						assert.equal(Build.contactsGround(query.x, query.y, blockArg), query.z, label)
					elseif query.fn == "contactsShallows" then
						assert.equal(Build.contactsShallows(query.x, query.y, blockArg), query.z, label)
					else
						error(`unknown fn {query.fn}`)
					end
				end
			end)
		end
	end,

	["the unported terms error naming their system"] = function()
		-- No world loaded at all.
		withContent()
		local varsAny: any = Vars
		varsAny.world = nil
		assert.errors(function()
			Build.validBreak(Team.sharded, 0, 0)
		end, "not yet ported (Vars.world)")

		runCase(caseByName("open"), function(_world: any)
			-- A solid block's overlap check reads Units (BuildingRuin.spec has units in the way); the fog and
			-- place-range terms read fogControl and the indexer, only once their rules turn them on.
			assert.equal(Build.checkNoUnitOverlap(block("copper-wall"), 4, 4), true)
			assert.equal(Build.validPlace(block("copper-wall"), Team.sharded, 4, 4, 0), true)
			assert.errors(function()
				Build.getEnemyOverlap(block("copper-wall"), Team.sharded, 4, 4)
			end, "not yet ported (indexer)")

			local rules: any = Vars.state.rules
			rules.fog = true
			assert.errors(function()
				Build.validPlaceIgnoreUnits(block("copper-wall"), Team.sharded, 4, 4, 0, true, true)
			end, "not yet ported (fogControl)", "static fog from the start")
			rules.fog = false
			rules.placeRangeCheck = true
			assert.errors(function()
				Build.validPlaceIgnoreUnits(block("copper-wall"), Team.sharded, 4, 4, 0, true, true)
			end, "not yet ported (indexer)", "the place-range term is last")
			-- With no core-radius check, the place-range term is never reached.
			assert.equal(
				Build.validPlaceIgnoreUnits(block("copper-wall"), Team.sharded, 4, 4, 0, true, false),
				true,
				"skipped with the core check"
			)
		end)
	end,

	["the Rules fields Build reads have upstream's defaults, and buildRadius sums its parts"] = function()
		Vars.init()
		local rules: any = Rules.new()
		assert.equal(rules.derelictRepair, true)
		assert.equal(rules.polygonCoreProtection, false)
		assert.equal(rules.placeRangeCheck, false)
		assert.equal(rules.allowEnvironmentDeconstruct, false)
		assert.equal(rules.staticFog, true)
		assert.equal(rules.enemyCoreBuildRadius, 400)
		assert.equal(rules.unitFactoryActivationDelay, 0)
		assert.equal(rules.planet, nil, "made before the planets, as Vars' first rules are upstream")
		assert.equal(Rules.hasEnv(rules, 1), true, "the default env holds the terrestrial flag")
		assert.equal(Rules.hasEnv(rules, 1024), false)
		assert.equal(Rules.buildRadius(rules, Team.sharded), 400)
		rules.teams:get(Team.sharded).extraCoreBuildRadius = 25
		assert.equal(Rules.buildRadius(rules, Team.sharded), 425, "the team's extra spacing adds")
		rules.teams:get(Team.sharded).protectCores = false
		assert.equal(Rules.buildRadius(rules, Team.sharded), 0, "unprotected cores have no radius")
	end,

	["beginBreak and beginPlace bail on invalid spots and write the world in order"] = function()
		runCase(caseByName("walls"), function(world: any)
			-- Invalid: nothing happens, no error.
			Build.beginBreak(nil, Team.sharded, 0, 0)
			Build.beginPlace(nil, block("copper-wall"), Team.sharded, 30, 30, 0)

			-- A valid break marks the building deconstructed and dead, then reaches setBlock.
			local tile = world:tile(4, 4)
			local seen: any = {}
			tile.build.healthf = function(_self: any): number
				return 0.5
			end
			tile.build.onDeconstructed = function(_self: any, unit: any)
				seen.unit = unit
			end
			-- What Tile's swap asks of the building it takes out.
			local build = tile.build
			local neighbor = world:tile(5, 4).build
			neighbor.proximity = Seq.new()
			neighbor.updateProximity = function(_self: any)
				table.insert(seen, "neighbor")
			end
			for _, name in { "onRemoved", "removeFromProximity", "remove" } :: { string } do
				build[name] = function(_self: any)
					table.insert(seen, name)
				end
			end
			local unit: any = {
				getControllerName = function(_self: any): string
					return "builder"
				end,
			}
			neighbor.onProximityUpdate = function(_self: any) end
			neighbor.onProximityAdded = function(_self: any) end
			Build.beginBreak(unit, Team.sharded, 4, 4)
			assert.truthy(rawequal(seen.unit, unit), "the building was told, with its unit")
			assert.equal(build.dead, true, "and marked dead before the swap")
			assert.equal(seen[1], "onRemoved")
			assert.equal(seen[2], "removeFromProximity")
			assert.equal(seen[3], "remove", "the old building leaves before the new one is made")
			assert.equal(seen[4], "neighbor", "and its neighbor hears of it")
			local site = tile.build
			assert.equal(tile:block().name, "build1", "a construct block takes the tile")
			assert.equal(site.current.name, "copper-wall")
			assert.equal(site.progressField, 1)
			assert.equal(site.health, site.maxHealth * 0.5, "with the wall's share of health")
			assert.equal(site.lastAccessed, "builder")
			assert.truthy(rawequal(site.prevBuild:first(), build))
		end)

		runCase(caseByName("open"), function(world: any)
			-- An instant-place floor (editor-only content, so the editor rule goes on) fires the
			-- begin event, then takes the tile's floor.
			local rules: any = Vars.state.rules
			rules.editor = true
			local event: any = nil
			Events.on(EventType.BlockBuildBeginEvent, function(e: any)
				event = e
			end)
			local was = nil
			Events.on(EventType.BlockBuildBeginEvent, function(e: any)
				was = e.tile:floor().name
			end)
			Vars.headless = true
			Build.beginPlace(nil, block("salt"), Team.sharded, 4, 4, 0)
			Vars.headless = false
			assert.truthy(was ~= "salt", "the begin event fired first")
			assert.equal(world:tile(4, 4):floor().name, "salt")
			assert.truthy(event ~= nil and rawequal(event.tile, world:tile(4, 4)))
			assert.equal(event.breaking, false)
			assert.truthy(rawequal(event.team, Team.sharded))
		end)
	end,

	["beginPlace quick-rotates in place, with the rotate sound"] = function()
		runCase(caseByName("walls"), function(world: any)
			local tile = world:tile(5, 4)
			local build = tile.build
			local calls = {}
			build.block = block("conveyor")
			build.x, build.y = 40, 32
			build.updateProximity = function(_self: any)
				table.insert(calls, "proximity")
			end
			build.noSleep = function(_self: any)
				table.insert(calls, "nosleep")
			end
			build.getX = function(self: any)
				return self.x
			end
			build.getY = function(self: any)
				return self.y
			end
			local heard = sounds.heard(function()
				Build.beginPlace(nil, block("conveyor"), Team.sharded, 5, 4, 5)
			end)
			assert.equal(#heard, 1)
			assert.equal(
				{ heard[1][1], heard[1][2], heard[1][3], heard[1][5] },
				{ "blockRotate", 40, 32, 1 } :: { any }
			)
			assert.equal(build.rotation, 1, "rotation is mod 4")
			assert.equal(calls, { "proximity", "nosleep" }, "proximity and sleep, in upstream's order")
		end)
	end,

	["by hand: the environment-deconstruct rule and the shallows center tile"] = function()
		runCase(caseByName("open"), function(_world: any)
			-- The stone wall at (6, 6) is environment: not breakable until the rule allows it.
			assert.equal(Build.validBreak(Team.sharded, 6, 6), false, "environment, by default")
			local rules: any = Vars.state.rules
			rules.allowEnvironmentDeconstruct = true
			assert.equal(Build.validBreak(Team.sharded, 6, 6), true, "the rule allows it")
		end)
		runCase(caseByName("deep"), function(_world: any)
			-- The stone tile at (4, 5) is ringed by deep water: only its own shallowness
			-- counts for contactsShallows, and contactsGround has no such center term.
			assert.equal(Build.contactsShallows(4, 5, block("copper-wall")), true, "the center tile itself")
			assert.equal(Build.contactsGround(4, 5, block("copper-wall")), false, "every neighbour is liquid")
		end)
	end,

	["the build events hold upstream's fields, in upstream's order"] = function()
		local tile, build = {}, {}
		local begin = EventType.BlockBuildBeginEvent.new(tile, Team.crux, nil, true)
		assert.truthy(rawequal(begin.tile, tile) and rawequal(begin.team, Team.crux))
		assert.equal(begin.breaking, true)
		-- The end event's constructor takes (tile, unit, team, breaking, config).
		local unit = {}
		local endEvent = EventType.BlockBuildEndEvent.new(tile, unit, Team.sharded, false, "cfg")
		assert.truthy(rawequal(endEvent.unit, unit) and rawequal(endEvent.team, Team.sharded))
		assert.equal(endEvent.config, "cfg")
		local rotate = EventType.BuildRotateEvent.new(build, unit, 3)
		assert.truthy(rawequal(rotate.build, build))
		assert.equal(rotate.previous, 3)
	end,
})
