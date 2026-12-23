--!strict
-- Rodustry: original file (GPL-3.0).
-- SectorPreset (src/core/type/SectorPreset.luau): the data, initialize's remap and assignment, init's shield
-- targets, its icon, and the map of a dumped preset.

local assert = require("../../assert")
local maptiles = require("../../maptiles")
local ContentType = require("../../../src/core/ctype/ContentType")
local Core = require("../../../src/core/arc/Core")
local FileMapGenerator = require("../../../src/core/maps/generators/FileMapGenerator")
local Icon = require("../../../src/core/gen/Icon")
local Map = require("../../../src/core/maps/Map")
local SectorPreset = require("../../../src/core/type/SectorPreset")
local Vars = require("../../../src/core/Vars")
local Seq = require("../../../src/core/arc/struct/Seq")

-- A stub planet: sectors by index from 0, a preset setter, and data (or nil).
local function planet(sectors: { any }, data: any?): any
	local self = {
		sectors = Seq.new(),
		getData = function()
			return data
		end,
		-- Like Planet.preset: sectors.get(index).preset = preset.
		preset = function(inner: any, index: number, preset: any)
			inner.sectors:get(index).preset = preset
		end,
	}
	for _, sector in sectors do
		self.sectors:add(sector)
	end
	return self
end

return {
	["new names the preset and defaults the rest"] = function()
		Vars.init()
		local p = SectorPreset.new("groundZero")
		assert.equal(p.name, "groundZero")
		assert.equal(p.captureWave, 0)
		assert.equal(p.difficulty, 0)
		assert.equal(p.startWaveTimeMultiplier, 2)
		assert.equal(p.requireUnlock, true)
		assert.equal(p.showHidden, false)
		assert.equal(p.showSectorLandInfo, true)
		assert.equal(p.outline, true)
		assert.equal(p.outlineRadius, 5)
		assert.equal(p.shieldSectors.size, 0)
		assert.equal(p.planet, nil)
		assert.equal(p.sector, nil)
		assert.equal(p.generator, nil)
		assert.equal(p.fileName, nil)
		assert.truthy(SectorPreset.instanceOf(p))
		assert.truthy(not SectorPreset.instanceOf({}))

		-- The rules set the win wave from the capture wave when they run.
		local rules = { winWave = -1 }
		p.captureWave = 10
		p.rules(rules)
		assert.equal(rules.winWave, 10)
	end,

	["isHidden is description == nil, and the content type is sector"] = function()
		Vars.init()
		local p = SectorPreset.new("groundZero")
		assert.equal(p:isHidden(), true)
		p.description = "Fight."
		assert.equal(p:isHidden(), false)
		assert.equal(p:getContentType(), ContentType.sector)
	end,

	["newModded makes a preset of the mod, with no planet"] = function()
		Vars.init()
		local mod = { name = "pack" }
		local p = SectorPreset.newModded("pack-x", "map", mod)
		assert.equal(p.name, "pack-x")
		assert.equal(p.fileName, "map")
		assert.truthy(p.minfo.mod == mod)
		assert.equal(p.planet, nil)
		assert.equal(SectorPreset.newModded("pack-y").minfo.mod, nil)
	end,

	["its icon is its sprite, or else the terrain's, once there are icons"] = function()
		Vars.init()
		local atlas, terrain = Core.atlas, Icon.terrain
		local asked: { any } = {}
		Core.atlas = {
			find = function(_self: any, name: string, default: any): any
				table.insert(asked, { name, default })
				return "found"
			end,
		} :: any
		local p = SectorPreset.new("groundZero")
		Icon.terrain = nil
		p:loadIcon()
		local before = { #asked, p.uiIcon, p.fullIcon } :: { any }
		Icon.terrain = {
			getRegion = function(_self: any): any
				return "terrain"
			end,
		}
		p:loadIcon()
		Core.atlas, Icon.terrain = atlas, terrain
		assert.equal(before, { 0 } :: { any })
		assert.equal(asked, { { "sector-groundZero", "terrain" } } :: { any })
		assert.equal({ p.uiIcon, p.fullIcon }, { "found", "found" })
	end,

	["a dumped preset's map is a Map, by its file's place"] = function()
		maptiles.withContent()
		for _, preset in Vars.content:getBy(ContentType.sector) do
			local map = (preset :: any).generator.map
			assert.truthy(getmetatable(map) == Map, preset.name)
			assert.equal(
				map.file:path(),
				`maps/{(preset :: any).planet.name}/{(preset :: any).fileName or preset.name}.msav`
			)
			assert.truthy(map:name() ~= "unknown" and map.width > 0, preset.name)
		end
	end,

	["initialize assigns the planet and the sector, and presets it"] = function()
		Vars.init()
		local a, b = { preset = nil }, { preset = nil }
		local p = SectorPreset.new("groundZero")
		p.generator = "G"
		local map = planet({ a, b }, nil)
		p:initialize(map, 1)
		assert.truthy(p.planet == map)
		assert.truthy(p.sector == b)
		assert.equal(p.originalPosition, 1)
		assert.truthy(a.preset == nil)
		assert.truthy(b.preset == p)
	end,

	["initialize remaps the sector through the planet's data"] = function()
		Vars.init()
		local a, b = { preset = nil }, { preset = nil }
		local p = SectorPreset.new("groundZero")
		p.generator = "G"
		local ObjectIntMap = require("../../../src/core/arc/struct/ObjectIntMap")
		local presets = ObjectIntMap.new()
		presets:put("groundZero", 1)
		p:initialize(planet({ a, b }, { presets = presets }), 0)
		assert.equal(p.sector, b)
		assert.equal(p.originalPosition, 0)
		assert.equal(a.preset, nil)
		assert.truthy(b.preset == p)
	end,

	["a -1 sector takes the first, and presets nothing"] = function()
		Vars.init()
		local a = { preset = nil }
		local b = { preset = nil }
		local p = SectorPreset.new("groundZero")
		p.generator = "G"
		local map = planet({ a, b }, nil)
		p:initialize(map, -1, true)
		assert.truthy(p.sector == a)
		assert.truthy(a.preset == nil)
	end,

	["without a generator, initialize makes one for its file"] = function()
		Vars.init()
		-- As before the game's maps are there, when the generator has no map.
		Vars.maps = nil :: any
		local p = SectorPreset.new("groundZero")
		p:initialize(planet({ { preset = nil } :: any }, nil), 0)
		assert.truthy(getmetatable(p.generator) == FileMapGenerator)
		assert.truthy(p.generator.preset == p)
	end,

	["init points every shield sector at this one's sector"] = function()
		Vars.init()
		local target = { preset = nil }
		local p = SectorPreset.new("groundZero")
		p.sector = target
		local s1: any = {}
		local s2: any = {}
		p.shieldSectors:add(s1)
		p.shieldSectors:add(s2)
		p:init()
		assert.equal(s1.shieldTarget, target)
		assert.equal(s2.shieldTarget, target)
	end,

	["removeContent clears the sector's preset when it is this"] = function()
		Vars.init()
		local sector: any = {}
		local p = SectorPreset.new("groundZero")
		p.sector = sector
		sector.preset = p
		p:removeContent()
		assert.equal(sector.preset, nil)

		sector.preset = "other"
		p:removeContent()
		assert.equal(sector.preset, "other")
	end,
}
