--!strict
-- Rodustry: original file (GPL-3.0).
-- SectorInfo (src/core/game/SectorInfo.luau): the defaults, the item stat handlers, the mean refreshers and the
-- import walks, and what write and update do without a world. TeamWorlds.spec holds write, prepare and update to Java's
-- in worlds, and the content check (tools/content/parity.luau) the defaults of every base-game sector's info.

local assert = require("../../assert")
local keep = require("../../keep")
local BlockFlag = require("../../../src/core/world/meta/BlockFlag")
local Blocks = require("../../../src/core/content/Blocks")
local Item = require("../../../src/core/type/Item")
local ItemStack = require("../../../src/core/type/ItemStack")
local ItemModule = require("../../../src/core/world/modules/ItemModule")
local Planet = require("../../../src/core/type/Planet")
local SectorInfo = require("../../../src/core/game/SectorInfo")
local Seq = require("../../../src/core/arc/struct/Seq")
local Time = require("../../../src/core/arc/util/Time") :: any
local Vars = require("../../../src/core/Vars") :: any

local function items(): (any, any)
	Vars.init()
	return Item.new("copper"), Item.new("lead")
end

return keep({ Vars, Time }, {
	["new defaults the fields as Java's initializers do"] = function()
		Vars.init()
		local info = SectorInfo.new()
		assert.truthy(SectorInfo.instanceOf(info))
		assert.truthy(not SectorInfo.instanceOf({}))
		assert.equal(info.production.size, 0)
		assert.equal(info.rawProduction.size, 0)
		assert.equal(info.export.size, 0)
		assert.equal(info.imports.size, 0)
		assert.equal(info.items.total, 0)
		assert.equal(info.storageCapacity, 0)
		assert.equal(info.hasCore, true)
		assert.equal(info.waves, true)
		assert.equal(info.attack, false)
		assert.equal(info.hasSpawns, true)
		assert.equal(info.wave, 1)
		assert.equal(info.winWave, -1)
		assert.equal(info.waveSpacing, 7200)
		assert.equal(info.waveVersion, -1)
		assert.equal(info.resources.size, 0)
		assert.equal(info.importCooldownTimers.size, 0)
		assert.equal(info.importRateCache, nil)
		assert.equal(info.lastImported.total, 0)
		assert.truthy(info.bestCoreType == Blocks.coreShard)
	end,

	["the stat handlers count into the maps and the deltas"] = function()
		local copper, lead = items()
		local info = SectorInfo.new()
		info:handleItemExport(ItemStack.new(copper, 7))
		info:handleItemExport(copper, 3)
		info:handleItemImport(lead, 4)
		assert.equal(info.export:get(copper).counter, 10)
		assert.equal(info.imports:get(lead).counter, 4)
		assert.equal(info:getExport(copper), 0)
		assert.equal(info:hasExport(copper), false)
		info.export:get(copper).mean = 2
		assert.equal(info:hasExport(copper), true)
		assert.equal(info:getExport(lead), 0) -- makes the stat it reads
		assert.truthy(info.export:get(lead) ~= nil)
		assert.equal(tostring(info.export:get(copper)), "2.0")

		info:handleCoreItem(copper, 5)
		info:handleCoreItem(copper, -2)
		info:handleProduction(lead, 9)
		assert.equal(info.coreDeltas[copper.id + 1], 3)
		assert.equal(info.productionDeltas[lead.id + 1], 9)
		assert.equal(info.coreDeltas[lead.id + 1], 0)
	end,

	["updateStats and updateDelta fold counters into the windowed mean"] = function()
		local copper, lead = items()
		local info = SectorInfo.new()
		local stat = info.export:getProv(copper, SectorInfo.ExportStat.new)
		stat.counter = 120
		info:updateStats(info.export)
		assert.equal(stat.counter, 0)
		assert.truthy(stat.loaded)
		-- the fill of 60 zeroes, with 120 added over one of them: 120 / 60
		assert.equal(stat.mean, 2)
		stat.counter = -30
		info:updateStats(info.export)
		assert.equal(stat.mean, 2) -- a negative counter folds in as 0, so the window only gains a zero

		local production = info.production
		local deltas = table.create(2, 0)
		deltas[lead.id + 1] = 30
		info:updateDelta(lead, production, deltas)
		assert.equal(production:get(lead).mean, 0.5)

		local rates = info:exportRates()
		assert.equal(rates:get(copper, 0), 2)
		assert.equal(info:anyExports(), true)
		assert.equal(SectorInfo.new():anyExports(), false)
		info.export:get(copper).mean = 0
		assert.equal(info:anyExports(), false)
	end,

	["eachImport walks a planet's exporters into this sector"] = function()
		local copper = items()
		local planet = Planet.new("serpulo", nil, 1, 1)
		local from, into, other = planet.sectors:get(0), planet.sectors:get(1), planet.sectors:get(2)
		from.save = {}
		from.info.destination = into
		from.info.export:getProv(copper, SectorInfo.ExportStat.new).mean = 4
		other.save = {}
		other.info.export:getProv(copper, SectorInfo.ExportStat.new).mean = 100

		local seen = {}
		into.info:eachImport(planet, function(sector: any)
			table.insert(seen, sector)
		end)
		assert.equal(#seen, 1)
		assert.truthy(seen[1] == from)

		local stats = into.info:importStats(planet)
		assert.equal(stats:get(copper).mean, 4)
		assert.equal(into.info:getImportRate(planet, copper), 4)
		local rates = into.info:getImportRates(planet)
		assert.equal(rates[copper.id + 1], 4)
		-- a second refresh zeroes the cache before it refills it
		from.info.export:get(copper).mean = 1
		into.info:refreshImportRates(planet)
		assert.equal(rates[copper.id + 1], 1)
	end,

	["sectorDataMatches reads the preset's map size and name"] = function()
		items()
		local info = SectorInfo.new()
		assert.equal(info:sectorDataMatches({ preset = nil }), true)
		local sector = { preset = { name = "groundZero", generator = { map = { width = 0, height = 0 } } } }
		assert.equal(info:sectorDataMatches(sector), false)
		info.lastPresetName = "groundZero"
		assert.equal(info:sectorDataMatches(sector), true)
		info.lastWidth = 10
		assert.equal(info:sectorDataMatches(sector), false)
	end,

	["write picks the waves, and takes a preset's where the planet has none"] = function()
		Vars.init()
		local planet = { allowWaves = true }
		local sector: any = { planet = planet }
		Vars.state.rules.sector = sector
		local info = SectorInfo.new()
		info.winWave = 0
		info:write()
		assert.equal({ info.winWave, Vars.state.rules.winWave }, { 30, 30 })
		planet.allowWaves = false
		info.winWave = 0
		info:write()
		assert.equal(info.winWave, 0)
		sector.preset = { captureWave = 12 }
		info:write()
		assert.equal({ info.winWave, Vars.state.rules.winWave }, { 12, 12 })
		sector.preset.captureWave = 1
		info:write()
		assert.equal(info.winWave, 1)
		sector.preset.captureWave = 0
		info.winWave = 5
		info:write()
		assert.equal(info.winWave, 5)
		planet.allowWaves = true
		info.winWave = 1
		info:write()
		assert.equal(info.winWave, 1)
		info.winWave = 7
		info:write()
		assert.equal(info.winWave, 7)
	end,

	["prepare reads every item, a single spawn and a single launch pad"] = function()
		local _, lead = items()
		local rules = Vars.state.rules
		local spawns = 1
		local pad = { efficiency = 1 }
		local pads = Seq.with(pad)
		Vars.spawner = {
			countSpawns = function(): number
				return spawns
			end,
		}
		Vars.world = {
			width = function(): number
				return 3
			end,
			height = function(): number
				return 4
			end,
		}
		Vars.indexer = {
			getFlagged = function(_self: any, team: any, flag: any): any
				assert.truthy(team == rules.defaultTeam and flag == BlockFlag.launchPad)
				return pads
			end,
		}
		local held = ItemModule.new()
		held:set(lead, 9)
		rules.defaultTeam:data().cores:add({
			items = held,
			storageCapacity = 50,
			block = { size = 3 },
			pos = function(): number
				return 12
			end,
		})
		local sector: any = { planet = {}, saveInfo = function() end }
		local info = SectorInfo.new()
		info.export:getProv(lead, SectorInfo.ExportStat.new).mean = 2
		info:prepare(sector)
		assert.equal({ info.items:get(lead), info.hasSpawns, info.export.size }, { 9, true, 1 })
		assert.equal({ info.spawnPosition, info.lastWidth, info.lastHeight }, { 12, 3, 4 })
		spawns = 0
		pad.efficiency = 0
		info:prepare(sector)
		assert.equal({ info.hasSpawns, info.export.size }, { false, 0 })
		info.export:getProv(lead, SectorInfo.ExportStat.new).mean = 2
		pads = Seq.new()
		info:prepare(sector)
		assert.equal(info.export.size, 0)
	end,

	["update does nothing for a client, and waits a second between refreshes"] = function()
		local copper = items()
		local client = true
		Vars.net = {
			client = function(): boolean
				return client
			end,
		}
		Time.time = 1000
		local info = SectorInfo.new()
		info:handleCoreItem(copper, 60)
		info:handleProduction(copper, 60)
		info:update()
		assert.equal(info.production.size, 0)
		client = false
		info:update()
		assert.equal(info.production:get(copper).mean, 1)
		assert.equal(info.coreDeltas[copper.id + 1], 0)
		info:handleCoreItem(copper, 60)
		info:handleProduction(copper, 60)
		Time.time = 1059
		info:update()
		assert.equal(info.production:get(copper).mean, 1)
		Time.time = 1060
		info:update()
		assert.equal(info.production:get(copper).mean, 2)
	end,
})
