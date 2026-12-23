--!strict
-- Rodustry: original file (GPL-3.0).
-- The game's sectors with a map of their own (src/core/content/SectorPresets.luau) and those players made
-- (src/core/maps/SectorSubmissions.luau). ContentParity.spec holds each preset's values to upstream's; the links of the
-- submissions are Java's (data/upstream/vectors/liquids-techtree.json, tools/extract/VectorsLiquids.java).

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local ContentType = require("../../../src/core/ctype/ContentType")
local Planets = require("../../../src/core/content/Planets")
local SectorPreset = require("../../../src/core/type/SectorPreset")
local SectorPresets = require("../../../src/core/content/SectorPresets")
local SectorSubmissions = require("../../../src/core/maps/SectorSubmissions")
local Vars: any = require("../../../src/core/Vars")

local java: any = json.decode(fs.readFile("data/upstream/vectors/liquids-techtree.json"))

local function build()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

return {
	["Serpulo's presets come first, then players', then Erekir's, each field the preset of its name"] = function()
		build()
		local all = Vars.content:getBy(ContentType.sector)
		assert.equal(all.size, 95)
		local order = {}
		for _, preset in all do
			assert.truthy(SectorPreset.instanceOf(preset))
			local named = SectorPresets[preset.name] == preset
				or preset.name == "caldera-erekir" and SectorPresets.caldera == preset
			local kind = if not named then "submission" else preset.planet.name
			if order[#order] ~= kind then
				table.insert(order, kind)
			end
		end
		assert.equal(order, { "serpulo", "submission", "erekir" })
		local fields = 0
		for name, value in SectorPresets :: any do
			if name ~= "load" then
				assert.truthy(SectorPreset.instanceOf(value), name)
				fields += 1
			end
		end
		assert.equal(fields, 46)
	end,

	["a sector players made has the link upstream gives it"] = function()
		build()
		local checked = 0
		for _, case in java.threads do
			local sector = Planets[case.planet].sectors:get(case.id)
			assert.equal(sector.generateEnemyBase, case.base, `{case.planet} {case.id}`)
			for _, base in { case.base, not case.base } do
				sector.generateEnemyBase = base
				local want = if base == case.base then case.thread else case.other
				assert.equal(SectorSubmissions.getSectorThread(sector) or "", want, `{case.planet} {case.id} {base}`)
			end
			sector.generateEnemyBase = case.base
			checked += 1
		end
		assert.equal(checked, Planets.serpulo.sectors.size + Planets.erekir.sectors.size)
	end,
}
