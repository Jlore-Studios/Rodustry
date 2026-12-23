--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/SectorInfo.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the private interval is renamed for the purity scan.

-- A sector's stored state: its items, its production, import and export statistics, and how its last game went.
--
-- The translation:
--   - The nested ExportStat is SectorInfo.ExportStat. Java's ObjectMap.get(item, ExportStat::new) is getProv.
--   - float[] importRateCache and the int[] deltas are Luau arrays from 1: Java's cache[item.id] is cache[id + 1].
--   - The private Interval field `time` is timeField: the purity scan bans the name `time` (CLAUDE.md, rule 2),
--     and nothing outside this module reads it. The private statics (valueWindow, refreshPeriod, returnf) are
--     module locals.
--   - Java's Math.min and Math.max of floats are Num.min and Num.max.
--   - prepare ends with the planet's generator, whose absence a headless game ignores until the maps lane has them.
local Blocks = require("../content/Blocks")
local BlockFlag = require("../world/meta/BlockFlag")
local Interval = require("../arc/util/Interval")
local ItemSeq = require("../type/ItemSeq")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local ObjectFloatMap = require("../arc/struct/ObjectFloatMap")
local ObjectMap = require("../arc/struct/ObjectMap")
local Seq = require("../arc/struct/Seq")
local Structs = require("../arc/util/Structs")
local Time = require("../arc/util/Time")
local Vars = require("../Vars")
local WindowedMean = require("../arc/math/WindowedMean")

local f32 = Num.f32

local SectorInfo = {}
SectorInfo.__index = SectorInfo

export type SectorInfo = any

-- average window size in samples
local valueWindow = 60
-- refresh period of export in ticks
local refreshPeriod = 60
local returnf = 0

local ExportStat = {}
ExportStat.__index = ExportStat
SectorInfo.ExportStat = ExportStat

function ExportStat.new(): any
	local self = setmetatable({}, ExportStat) :: any
	self.counter = 0
	self.means = WindowedMean.new(valueWindow)
	self.loaded = false
	-- mean in terms of items produced per refresh rate (currently, per second)
	self.mean = 0
	return self
end

function ExportStat.toString(self: any): string
	return Num.floatToString(self.mean)
end

ExportStat.__tostring = ExportStat.toString

function SectorInfo.construct(self: SectorInfo)
	-- Core input statistics.
	self.production = ObjectMap.new()
	-- Raw item production statistics.
	self.rawProduction = ObjectMap.new()
	-- Export statistics.
	self.export = ObjectMap.new()
	-- Import statistics, based on what launch pads are actually receiving.
	self.imports = ObjectMap.new()
	-- Items stored in all cores.
	self.items = ItemSeq.new()
	-- The best available core type.
	self.bestCoreType = Blocks.coreShard
	-- Max storage capacity.
	self.storageCapacity = 0
	-- Whether a core is available here.
	self.hasCore = true
	-- Last sector preset name set to this sector.
	self.lastPresetName = nil
	-- Last size of the map.
	self.lastWidth = 0
	self.lastHeight = 0
	-- Whether this sector was ever fully captured.
	self.wasCaptured = false
	-- Sector that was launched from.
	self.origin = nil
	-- Launch destination.
	self.destination = nil
	-- Resources known to occur at this sector.
	self.resources = Seq.new()
	-- Whether waves are enabled here.
	self.waves = true
	-- Whether attack mode is enabled here.
	self.attack = false
	-- Whether this sector has any enemy spawns.
	self.hasSpawns = true
	-- How many times the player has tried to land at this sector with a fresh core.
	self.attempts = 0
	-- Wave # from state
	self.wave = 1
	self.winWave = -1
	-- Time between waves.
	self.waveSpacing = 2 * Time.toMinutes
	-- Packed core spawn position.
	self.spawnPosition = 0
	-- How many minutes this sector has been captured.
	self.minutesCaptured = 0
	-- Light coverage in terms of radius.
	self.lightCoverage = 0
	-- Display name.
	self.name = nil
	-- Displayed icon.
	self.icon = nil
	-- Displayed icon, as content.
	self.contentIcon = nil
	-- Version of generated waves. When it doesn't match, new waves are generated.
	self.waveVersion = -1
	-- Whether this sector was indicated to the player or not.
	self.shown = false

	self.importCooldownTimers = ObjectFloatMap.new()
	self.importRateCache = nil

	-- Temporary seq for last imported items. Do not use.
	self.lastImported = ItemSeq.new()

	-- Counter refresh state.
	self.timeField = Interval.new()
	-- Core item storage input/output deltas.
	self.coreDeltas = nil
	self.productionDeltas = nil
end

function SectorInfo.new(): SectorInfo
	local self = setmetatable({}, SectorInfo)
	SectorInfo.construct(self)
	return self
end

-- whether the sector was last saved with the same preset. if false, this means the preset changed, and thus the
-- spawn/plan data should be discarded.
function SectorInfo.sectorDataMatches(self: SectorInfo, sector: any): boolean
	if
		sector.preset ~= nil
		and (
			sector.preset.generator.map.width ~= self.lastWidth
			or sector.preset.generator.map.height ~= self.lastHeight
		)
	then
		return false
	end
	return Structs.eq(if sector.preset == nil then nil else sector.preset.name, self.lastPresetName)
end

-- Handles core item changes.
function SectorInfo.handleCoreItem(self: SectorInfo, item: any, amount: number)
	if self.coreDeltas == nil then
		self.coreDeltas = table.create(Vars.content:items().size, 0)
	end
	self.coreDeltas[item.id + 1] += amount
end

-- Handles raw production stats.
function SectorInfo.handleProduction(self: SectorInfo, item: any, amount: number)
	if self.productionDeltas == nil then
		self.productionDeltas = table.create(Vars.content:items().size, 0)
	end
	self.productionDeltas[item.id + 1] += amount
end

-- Updates export statistics: handleItemExport(stack) and handleItemExport(item, amount).
function SectorInfo.handleItemExport(self: SectorInfo, stack: any, amount: number?)
	if amount == nil then
		self:handleItemExport(stack.item, stack.amount)
		return
	end
	local stat = self.export:getProv(stack, ExportStat.new)
	stat.counter = f32(stat.counter + amount)
end

-- Updates import statistics.
function SectorInfo.handleItemImport(self: SectorInfo, item: any, amount: number)
	local stat = self.imports:getProv(item, ExportStat.new)
	stat.counter = f32(stat.counter + amount)
end

function SectorInfo.getExport(self: SectorInfo, item: any): number
	return self.export:getProv(item, ExportStat.new).mean
end

function SectorInfo.hasExport(self: SectorInfo, item: any): boolean
	local exp = self.export:get(item)
	return exp ~= nil and exp.mean > 0
end

function SectorInfo.refreshImportRates(self: SectorInfo, planet: any)
	if self.importRateCache == nil or #self.importRateCache ~= Vars.content:items().size then
		self.importRateCache = table.create(Vars.content:items().size, 0)
	else
		table.clear(self.importRateCache)
		for i = 1, Vars.content:items().size do
			self.importRateCache[i] = 0
		end
	end
	self:eachImport(planet, function(sector: any)
		sector.info.export:each(function(item: any, stat: any)
			self.importRateCache[item.id + 1] = f32(self.importRateCache[item.id + 1] + stat.mean)
		end)
	end)
end

function SectorInfo.getImportRates(self: SectorInfo, planet: any): { number }
	if self.importRateCache == nil then
		self:refreshImportRates(planet)
	end
	return self.importRateCache
end

-- the import rate of an item as item/second. This is the *raw* max import rate, not what landing pads are
-- actually using.
function SectorInfo.getImportRate(self: SectorInfo, planet: any, item: any): number
	return self:getImportRates(planet)[item.id + 1]
end

-- Write contents of meta into main storage.
function SectorInfo.write(self: SectorInfo)
	local state = Vars.state

	-- enable attack mode when there's a core.
	if state.rules.waveTeam:core() ~= nil then
		self.attack = true
		if not state.rules.sector.planet.allowWaves then
			self.winWave = 0
		end
	end

	-- if there are infinite waves and no win wave, add a win wave.
	if self.winWave <= 0 and not self.attack and state.rules.sector.planet.allowWaves then
		self.winWave = 30
	end

	if
		state.rules.sector ~= nil
		and state.rules.sector.preset ~= nil
		and state.rules.sector.preset.captureWave > 0
		and not state.rules.sector.planet.allowWaves
	then
		self.winWave = state.rules.sector.preset.captureWave
	end

	state.wave = self.wave
	state.rules.waves = self.waves
	state.rules.waveSpacing = self.waveSpacing
	state.rules.winWave = self.winWave
	state.rules.attackMode = self.attack

	local entity = state.rules.defaultTeam:core()
	if entity ~= nil then
		entity.items:clear()
		entity.items:add(self.items)
		-- ensure capacity.
		entity.items:each(function(i: any, a: number)
			entity.items:set(i, Mathf.clampInt(a, 0, entity.storageCapacity))
		end)
	end
end

-- Prepare data for writing to a save.
function SectorInfo.prepare(self: SectorInfo, sector: any)
	local state = Vars.state

	-- update core items
	self.items:clear()

	local entity = state.rules.defaultTeam:core()

	if entity ~= nil then
		local items = entity.items
		for i = 0, items:length() - 1 do
			self.items:set(Vars.content:item(i), items:get(i))
		end

		-- don't change the spawn position after the sector spawn is set by the generator once
		if self.spawnPosition == 0 then
			self.spawnPosition = entity:pos()
		end
	end

	self.waveSpacing = state.rules.waveSpacing
	self.wave = state.wave
	self.winWave = state.rules.winWave
	self.waves = state.rules.waves
	self.attack = state.rules.attackMode
	self.hasCore = entity ~= nil
	self.bestCoreType = if not self.hasCore
		then Blocks.air
		else state.rules.defaultTeam:cores():maxFloatf(function(e: any): number
			return e.block.size
		end).block
	self.storageCapacity = if entity ~= nil then entity.storageCapacity else 0
	self.hasSpawns = Vars.spawner:countSpawns() > 0
	self.lastPresetName = if sector.preset == nil then nil else sector.preset.name
	self.lastWidth = Vars.world:width()
	self.lastHeight = Vars.world:height()

	self.lightCoverage = 0
	for _, build in state.rules.defaultTeam:data().buildings do
		if build.block.emitLight then
			self.lightCoverage = f32(self.lightCoverage + f32(build.block.lightRadius * build.efficiency))
		end
	end

	self.lightCoverage = f32(self.lightCoverage + state.rules.defaultTeam:data().units:sumf(function(u: any): number
		return f32(u.type.lightRadius / 2)
	end))

	-- cap production at raw production.
	self.production:each(function(item: any, stat: any)
		stat.mean = Num.min(stat.mean, self.rawProduction:getProv(item, ExportStat.new).mean)
	end)

	local pads = Vars.indexer:getFlagged(state.rules.defaultTeam, BlockFlag.launchPad)

	-- disable export when launch pads are disabled, or there aren't any active ones
	if pads.size == 0 or not pads:containsBoolf(function(t: any): boolean
		return t.efficiency > 0
	end) then
		self.export:clear()
	end

	sector:saveInfo()

	-- Until the maps lane's planet generators are in, the content has a table in each one's place that only names its class
	-- (Logic's tellGenerator): all that any of them does here is redraw the planet, which a headless game doesn't.
	local generator = sector.planet.generator
	if generator ~= nil then
		if generator.beforeSaveWrite ~= nil then
			generator:beforeSaveWrite(sector)
		elseif not Vars.headless then
			error("SectorInfo: not yet ported (the planets' generators)", 2)
		end
	end
end

-- Update averages of various stats, updates some special sector logic. Called every frame.
function SectorInfo.update(self: SectorInfo)
	-- updating in multiplayer as a client doesn't make sense
	if Vars.net:client() then
		return
	end

	-- refresh throughput
	if self.timeField:get(refreshPeriod) then
		self:updateStats(self.export)
		self:updateStats(self.imports)

		local size = Vars.content:items().size
		if self.coreDeltas == nil then
			self.coreDeltas = table.create(size, 0)
		end
		if self.productionDeltas == nil then
			self.productionDeltas = table.create(size, 0)
		end

		-- refresh core items
		for _, item in Vars.content:items() do
			self:updateDelta(item, self.production, self.coreDeltas)
			self:updateDelta(item, self.rawProduction, self.productionDeltas)

			-- cap production/export by production
			local production, raw = self.production:get(item), self.rawProduction:get(item)
			production.mean = Num.min(production.mean, raw.mean)

			local export = self.export:get(item)
			if export ~= nil then
				-- export can, at most, be the raw items being produced from factories + the items being taken from the
				-- core
				export.mean = Num.min(export.mean, f32(raw.mean + Num.max(-production.mean, 0)))
			end

			local import = self.imports:get(item)
			if import ~= nil then
				-- import can't exceed max import rate
				import.mean = Num.min(import.mean, self:getImportRate(Vars.state:getPlanet(), item))
			end
		end

		for i = 1, size do
			self.coreDeltas[i] = 0
			self.productionDeltas[i] = 0
		end
	end
end

function SectorInfo.updateStats(_self: SectorInfo, map: any)
	map:each(function(_item: any, stat: any)
		-- initialize stat after loading
		if not stat.loaded then
			stat.means:fill(stat.mean)
			stat.loaded = true
		end

		stat.means:add(Num.max(stat.counter, 0))
		stat.counter = 0
		stat.mean = stat.means:rawMean()
	end)
end

function SectorInfo.updateDelta(_self: SectorInfo, item: any, map: any, deltas: { number })
	local stat = map:getProv(item, ExportStat.new)
	if not stat.loaded then
		stat.means:fill(stat.mean)
		stat.loaded = true
	end

	-- store means
	stat.means:add(deltas[item.id + 1])
	stat.mean = stat.means:rawMean()
end

function SectorInfo.exportRates(self: SectorInfo): any
	local map = ObjectFloatMap.new()
	self.export:each(function(item: any, value: any)
		map:put(item, value.mean)
	end)
	return map
end

function SectorInfo.anyExports(self: SectorInfo): boolean
	if self.export.size == 0 then
		return false
	end
	returnf = 0
	self.export:each(function(_i: any, e: any)
		returnf = f32(returnf + e.mean)
	end)
	return returnf >= f32(0.01)
end

-- a newly allocated map with import statistics. Use sparingly.
function SectorInfo.importStats(self: SectorInfo, planet: any): any
	local imports = ObjectMap.new()
	self:eachImport(planet, function(sector: any)
		sector.info.export:each(function(item: any, stat: any)
			local total = imports:getProv(item, ExportStat.new)
			total.mean = f32(total.mean + stat.mean)
		end)
	end)
	return imports
end

-- Iterates through every sector this one imports from.
function SectorInfo.eachImport(self: SectorInfo, planet: any, cons: (any) -> ())
	for _, sector in planet.sectors do
		local dest = sector.info.destination
		if
			sector:hasBase()
			and sector.info ~= self
			and dest ~= nil
			and dest.info == self
			and sector.info:anyExports()
		then
			cons(sector)
		end
	end
end

function SectorInfo.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == SectorInfo then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return SectorInfo
