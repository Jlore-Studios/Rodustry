--!strict
-- Rodustry: original file (GPL-3.0).
-- Teams (src/core/game/Teams.luau) and SectorInfo's live half against Java's, on twelve worlds of real buildings:
-- game-teams.json, by tools/extract/VectorsGameWorld.java. Each world's team stats, a sector's trade over 400 frames,
-- its info written to the rules and read back, then a team's collapse (timeDestroy or destroyToDerelict): what turns
-- derelict, what is planned, which floors change, and when each building and unit falls.
--
-- The unit cap kills some units before the collapse. Explosions do no damage and there are no ghost blocks, in Java's run
-- as here, so that all of what falls or is planned is Teams' doing.
local assert = require("../../assert")
local calls = require("../../calls")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local keep = require("../../keep")
local Blocks = require("../../../src/core/content/Blocks") :: any
local BuildPayload = require("../../../src/core/world/blocks/payloads/BuildPayload") :: any
local Core = require("../../../src/core/arc/Core") :: any
local GameState = require("../../../src/core/core/GameState") :: any
local Groups = require("../../../src/core/gen/Groups") :: any
local ItemSeq = require("../../../src/core/type/ItemSeq") :: any
local Mathf = require("../../../src/core/arc/math/Mathf")
local MockSettings = require("../../../src/core/arc/mock/MockSettings")
local ObjectMap = require("../../../src/core/arc/struct/ObjectMap")
local Rules = require("../../../src/core/game/Rules")
local Sector = require("../../../src/core/type/Sector") :: any
local SectorInfo = require("../../../src/core/game/SectorInfo") :: any
local Seq = require("../../../src/core/arc/struct/Seq")
local StatusEffects = require("../../../src/core/content/StatusEffects") :: any
local Team = require("../../../src/core/game/Team") :: any
local Teams = require("../../../src/core/game/Teams") :: any
local Time = require("../../../src/core/arc/util/Time") :: any
local UnitPayload = require("../../../src/core/world/blocks/payloads/UnitPayload") :: any
local Vars = require("../../../src/core/Vars") :: any

local vectors: any = json.decode(fs.readFile("data/upstream/vectors/game-teams.json"))
local float = calls.float

local SIDES = { 1, 2, 3, 0 }

local function block(id: number): any
	return Vars.content:blocks():get(id)
end

local function unitType(id: number): any
	return Vars.content:units():get(id)
end

-- A unit as Java's run made it. Its payloads, if any, are { type, a dagger inside or -1 }, or { -1, -1 } for a router.
local function unitOf(case: { any }, where: string): any
	local team = Team.get(case[2])
	local unit = unitType(case[1]):create(team)
	unit:set(float(case[3]), float(case[4]))
	if case[6] then
		unit:apply(StatusEffects.boss, 99999)
	end
	assert.equal({ unit.x, unit.y, unit.hitSize }, { float(case[3]), float(case[4]), float(case[5]) }, where)
	assert.equal(unit:isBoss(), case[6], where)
	for _, cargo in case[7] do
		if cargo[1] == -1 then
			unit:addPayload(BuildPayload.new(Blocks.router, team))
		else
			local carried = unitType(cargo[1]):create(team)
			if cargo[2] ~= -1 then
				carried:addPayload(UnitPayload.new(unitType(cargo[2]):create(team)))
			end
			unit:addPayload(UnitPayload.new(carried))
		end
	end
	unit:add()
	return unit
end

local function indices(units: { any }, seq: any): { number }
	local out = {}
	for _, unit in seq do
		table.insert(out, table.find(units, unit) :: number - 1)
	end
	return out
end

local function sorted(list: { number }): { number }
	table.sort(list)
	return list
end

local function checkStats(units: { any }, want: any, where: string)
	local teams = Vars.state.teams
	local present = {}
	for _, data in teams.present do
		table.insert(present, data.team.id)
	end
	assert.equal(present, want.present, `{where}: present`)
	assert.equal(indices(units, teams.bosses), want.bosses, `{where}: bosses`)
	for _, side in want.teams do
		local data = Team.get(side.team):data()
		local at = `{where}, team {side.team}`
		assert.equal(indices(units, data.units), side.units, `{at}: units`)
		assert.equal(data.unitCount, side.count, `{at}: count`)
		local counts, types = {}, {}
		for _, unit in Vars.content:units() do
			if data:countType(unit) ~= 0 then
				table.insert(counts, { unit.id, data:countType(unit) })
			end
			if data:unitCache(unit) ~= nil then
				table.insert(types, { unit.id, indices(units, data:unitCache(unit)) } :: any)
			end
		end
		assert.equal(counts, side.counts, `{at}: type counts`)
		assert.equal(types, side.types, `{at}: units by type`)
		local near = Seq.new()
		data:tree():intersect(300, 0, 100, 100, near)
		assert.equal(sorted(indices(units, near)), sorted(table.clone(side.near)), `{at}: in the tree`)
		assert.equal(if data.lastCore == nil then -1 else data.lastCore:pos(), side.lastCore, `{at}: last core`)
		assert.equal(data.buildings.size, side.buildings, `{at}: buildings`)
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

local function checkMeans(got: any, want: { any }, what: string)
	local shown, wanted = {}, {}
	for _, item in Vars.content:items() do
		if got:containsKey(item) then
			table.insert(shown, { item.id, got:get(item).mean })
		end
	end
	for _, entry in want do
		table.insert(wanted, { entry[1], float(entry[2]) })
	end
	assert.equal(shown, wanted, what)
end

local function itemsOf(holder: any): { any }
	local out = {}
	for _, item in Vars.content:items() do
		if holder:get(item) ~= 0 then
			table.insert(out, { item.id, holder:get(item) })
		end
	end
	return out
end

local function standing(): { any }
	local out = {}
	for _, tile in Vars.world.tiles do
		if tile.build ~= nil and tile.build.tile == tile then
			table.insert(out, { tile:pos(), tile.build.team.id, tile.build.health })
		end
	end
	return out
end

local function healths(list: { any }): { any }
	local out = {}
	for i, entry in list do
		out[i] = { entry[1], entry[2], float(entry[3]) }
	end
	return out
end

local function floors(): { number }
	local out = {}
	for _, tile in Vars.world.tiles do
		table.insert(out, tile:floor().id)
	end
	return out
end

local function trade(case: any, sector: any, where: string)
	local from = sector.planet.sectors:get(case.from)
	local info = SectorInfo.new()
	sector.info, from.info, from.save = info, SectorInfo.new(), {}
	from.info.destination = sector
	from.info.export, info.export = stats(case.partner), stats(case.began)
	local at = 1
	for f = 0, 399 do
		Time.update()
		local op = case.trade[at]
		if op ~= nil and op[1] == f then
			at += 1
			local item = Vars.content:item(op[3])
			if op[2] == 0 then
				info:handleItemExport(item, op[4])
			elseif op[2] == 1 then
				info:handleItemImport(item, op[4])
			elseif op[2] == 2 then
				info:handleCoreItem(item, op[4])
			else
				info:handleProduction(item, op[4])
			end
		end
		info:update()
		if f % 57 == 56 then
			local want = case.means[(f + 1) // 57]
			checkMeans(info.production, want.production, `{where}, frame {f}: production`)
			checkMeans(info.rawProduction, want.raw, `{where}, frame {f}: raw production`)
			checkMeans(info.export, want.export, `{where}, frame {f}: export`)
			checkMeans(info.imports, want.imports, `{where}, frame {f}: imports`)
		end
	end
	assert.equal(at, #case.trade + 1)
	from.save, from.info = nil, SectorInfo.new()
	return info
end

local function writeAndPrepare(c: number, case: any, sector: any, info: any, where: string)
	local state = Vars.state
	info.winWave = c - 3
	info.wave, info.waves, info.attack, info.waveSpacing = 30 + c, c % 2 == 1, c % 4 == 2, 555 + c
	info.items = ItemSeq.new()
	for _, entry in case.held[1] do
		info.items:set(Vars.content:item(entry[1]), entry[2])
	end
	info:write()
	local wrote = case.wrote
	assert.equal({
		state.wave,
		state.rules.waves,
		state.rules.waveSpacing,
		state.rules.winWave,
		state.rules.attackMode,
	}, { wrote.wave, wrote.waves, float(wrote.spacing), wrote.winWave, wrote.attack }, `{where}: written`)
	local core = state.rules.defaultTeam:core()
	assert.equal(if core == nil then {} else itemsOf(core.items), wrote.core, `{where}: core`)

	for _, power in case.powers do
		Vars.world:build(power[1]).efficiency = float(power[2])
	end
	if c % 4 == 3 then
		info.spawnPosition = 77
	end
	local saved = nil
	local saveInfo, beforeSaveWrite = Sector.saveInfo, sector.planet.generator.beforeSaveWrite
	Sector.saveInfo = function(self: any)
		saved = self
	end
	local told = nil
	sector.planet.generator.beforeSaveWrite = function(_self: any, it: any)
		told = it
	end
	info:prepare(sector)
	Sector.saveInfo, sector.planet.generator.beforeSaveWrite = saveInfo, beforeSaveWrite
	assert.truthy(saved == sector and told == sector)

	local read, want = case.read, case.read.info
	assert.equal({
		info.wave,
		info.winWave,
		info.waves,
		info.attack,
		info.hasCore,
		info.hasSpawns,
		info.storageCapacity,
		info.waveSpacing,
		info.bestCoreType.id,
		info.lastPresetName or "none",
		info.lastWidth,
		info.lastHeight,
		info.spawnPosition,
	}, {
		want.wave,
		want.winWave,
		want.waves,
		want.attack,
		want.hasCore,
		want.hasSpawns,
		want.capacity,
		float(read.spacing),
		read.core,
		if type(read.preset) == "string" then read.preset else "none",
		read.size[1],
		read.size[2],
		read.spawn,
	}, `{where}: prepared`)
	assert.equal(info.lightCoverage, float(read.light), `{where}: light`)
	assert.equal(itemsOf(info.items), want.items, `{where}: items`)
	checkMeans(info.production, want.production, `{where}: production`)
	checkMeans(info.export, want.export, `{where}: export`)
end

local function collapse(c: number, case: any, units: { any }, where: string)
	Time.clear()
	Mathf.rand:setSeed(c)
	local dead = {}
	for i, unit in units do
		if unit.dead then
			table.insert(dead, i - 1)
		end
	end
	assert.equal(dead, case.dead, `{where}: over the unit cap`)
	local data = Team.get(case.team):data()
	if case.all then
		data:destroyToDerelict()
	else
		data:timeDestroy(float(case.at[1]), float(case.at[2]), float(case.at[3]))
	end
	local after = case.after
	assert.equal(Mathf.rand:nextFloat(), float(after.next), `{where}: random numbers`)
	assert.equal(standing(), healths(after.standing), `{where}: standing`)
	assert.equal(floors(), after.floors, `{where}: floors`)
	local plans = {}
	for _, id in SIDES do
		for _, plan in Team.get(id):data().plans do
			table.insert(plans, { id, plan.x, plan.y, plan.rotation, plan.block.id })
		end
	end
	assert.equal(plans, after.plans, `{where}: plans`)

	local alive, living, fell = {}, {}, {}
	for _, tile in Vars.world.tiles do
		if tile.build ~= nil and tile.build.tile == tile then
			table.insert(alive, tile.build)
		end
	end
	for _, unit in units do
		if not unit.dead then
			table.insert(living, unit)
		end
	end
	for f = 0, 369 do
		Time.update()
		for _, build in table.clone(alive) do
			if build.dead then
				table.remove(alive, table.find(alive, build))
				table.insert(fell, { f, 0, build:pos() })
			end
		end
		for _, unit in table.clone(living) do
			if unit.dead then
				table.remove(living, table.find(living, unit))
				table.insert(fell, { f, 1, table.find(units, unit) :: number - 1 })
			end
		end
	end
	assert.equal(fell, case.fell, `{where}: fell`)
	assert.equal(standing(), healths(case.ends), `{where}: at the end`)
end

-- Loaded once: it is most of a world's time.
local content: any = nil

local function run(c: number)
	local case = vectors[c + 1]
	local where = `case {c}`
	Vars.headless = true
	Core.settings = MockSettings.new()
	-- What dies over the unit cap is destroyed next frame, which never comes: Java's run was all in one.
	Core.app = { post = function() end }
	Vars.init()
	if content == nil then
		Vars.content:createBaseContent()
		Vars.content:init()
		content = Vars.content
	end
	Vars.content = content
	Vars.initWorld()
	Groups.clear()
	Time.clear()
	local delta = Time.delta
	Time.delta = 1
	local now = Time.getInternalTime()
	Time.setInternalTime(c * 100)

	local planet: any = nil
	for _, p in Vars.content:planets() do
		if p.name == case.planet then
			planet = p
		end
	end
	local sector = planet.sectors:get(case.sector)
	Vars.state = GameState.new()
	local rules = Rules.new()
	Vars.state.rules = rules
	rules.sector = sector
	rules.waves = c % 3 == 0
	rules.attackMode = c % 5 == 1
	rules.damageExplosions = false
	rules.ghostBlocks = false

	local ok, err = pcall(function()
		Vars.world:loadGenerator(60, 26, function(tiles: any)
			tiles:fill()
			local i = 0
			for _, tile in tiles do
				i += 1
				tile:setFloor(block(case.floors[i]))
			end
		end)
		for _, placed in case.placed do
			Vars.world:tile(placed[2], placed[3]):setBlock(block(placed[1]), Team.get(placed[4]), placed[5])
		end
		local units = {}
		for i, made in case.units do
			units[i] = unitOf(made, `{where}, unit {i - 1}`)
		end

		Vars.state.teams:updateTeamStats()
		checkStats(units, case.stats, where)
		-- again: it starts over
		Vars.state.teams:updateTeamStats()
		checkStats(units, case.stats, `{where}, again`)
		local info = trade(case, sector, where)
		writeAndPrepare(c, case, sector, info, where)
		collapse(c, case, units, where)
	end)
	Groups.clear()
	Time.delta = delta
	sector.info = SectorInfo.new()
	Time.clear()
	Time.setInternalTime(now)
	Vars.init() -- the world stops listening
	if not ok then
		error(err, 0)
	end
end

local tests: { [string]: () -> () } = {}
for c = 0, #vectors - 1 do
	tests[`world {c} counts, trades and falls as Java's does`] = function()
		run(c)
	end
end

tests["a payload unit dies with its building"] = function()
	local killed, dumped = 0, 0
	local unit = UnitPayload.new({
		killed = function()
			killed += 1
		end,
	})
	unit.dump = function(): boolean
		dumped += 1
		return true
	end
	local held: any = unit
	local build = {
		getPayload = function(): any
			return held
		end,
		takePayload = function(): any
			local taken = held
			held = nil
			return taken
		end,
	}
	Teams.destroyPayload(nil)
	Teams.destroyPayload(build)
	assert.equal({ killed, dumped, held }, { 1, 1 })
	Teams.destroyPayload(build)
	held = {}
	Teams.destroyPayload(build)
	assert.equal({ killed, dumped }, { 1, 1 })
	assert.truthy(held ~= nil)
end

return keep({ Core, Vars, Time }, tests)
