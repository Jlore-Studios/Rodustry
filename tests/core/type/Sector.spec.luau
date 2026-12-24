--!strict
-- Rodustry: original file (GPL-3.0).
-- Sector (src/core/type/Sector.luau) and SectorDifficulty: the rect a tile makes, neighbours, the base and
-- threat queries, and item counts. The rect, plane and threat of every base-game sector are held to Java's by
-- the content check (tools/content/parity.luau); these tests hold the built-by-hand paths.

local Fonts: any = require("../../../src/core/ui/Fonts")
local gamefonts = require("../../gamefonts")
local assert = require("../../assert")
local keep = require("../../keep")
local Core = require("../../../src/core/arc/Core")
local Item = require("../../../src/core/type/Item")
local ItemStack = require("../../../src/core/type/ItemStack")
local Num = require("../../../src/core/java/Num")
local Planet = require("../../../src/core/type/Planet")
local PlanetGrid = require("../../../src/core/graphics/g3d/PlanetGrid")
local Sector = require("../../../src/core/type/Sector")
local SectorDifficulty = require("../../../src/core/type/SectorDifficulty")
local Settings = require("../../../src/core/arc/Settings") :: any
local Vars = require("../../../src/core/Vars")
local Vec3 = require("../../../src/core/arc/math/geom/Vec3")

-- A planet with a size-1 grid (32 sectors) and two items to count, with settings that hold nothing.
local function world(): (any, any, any)
	Core.settings = Settings.new()
	Core.settings:setJson((require("../../../src/core/io/JsonIO") :: any).json)
	Vars.init()
	local copper = Item.new("copper")
	local lead = Item.new("lead")
	return Planet.new("serpulo", nil, 1, 1), copper, lead
end

return keep({ Core }, {
	["SectorDifficulty's constants"] = function()
		assert.equal(SectorDifficulty.low, 0)
		assert.equal(SectorDifficulty.medium, 3)
		assert.equal(SectorDifficulty.high, 5)
		assert.equal(SectorDifficulty.extreme, 8)
		assert.equal(SectorDifficulty.eradication, 10)
		assert.equal(SectorDifficulty.unreasonable, 13)
	end,

	["new takes the tile's id, plane and rect: Java's for sector 0 of a size-2 grid"] = function()
		Vars.init()
		local planet = Planet.new("erekir", nil, 1, 2)
		local sector = planet.sectors:get(0)
		assert.truthy(Sector.instanceOf(sector))
		assert.equal(sector.id, 0)
		assert.truthy(sector.planet == planet)
		assert.truthy(sector.tile == planet.grid.tiles[1])
		-- The initialized content dump's values for erekir's sector 0.
		assert.equal(tostring(sector.plane.normal), "(0.5257313,0.0,-0.8506507)")
		assert.equal(sector.plane.d, -0.9805874824523926)
		assert.equal(tostring(sector.rect.center), "(0.5155253,-7.450581E-9,-0.83413756)")
		assert.equal(sector.rect.radius, 0.19216060638427734)
		assert.equal(sector.rect.rotation, 89.99999237060547)
		assert.equal(sector.threat, 0)
		assert.equal(sector.generateEnemyBase, false)
		assert.equal(sector.save, nil)
		assert.equal(sector.preset, nil)
		assert.equal(sector.shieldTarget, nil)
	end,

	["the empty tile makes the special rect, and SectorRect.project interpolates it"] = function()
		Vars.init()
		local planet = Planet.new("gier", nil, 0.12)
		local sector = Sector.new(planet, PlanetGrid.Ptile.empty)
		assert.equal(sector.id, 0)
		assert.equal(sector.rect.radius, 1)
		assert.equal(sector.rect.rotation, 0)
		assert.equal(tostring(sector.rect.center), "(0.0,0.0,0.0)")
		assert.equal(tostring(sector.rect.top), "(0.0,1.0,0.0)")
		assert.equal(tostring(sector.rect.right), "(1.0,0.0,0.0)")
		assert.equal(sector.plane.d, 0)
		local middle = sector.rect:project(0.5, 0.5)
		assert.truthy(middle == sector.rect.result)
		assert.equal({ middle.x, middle.y, middle.z }, { 0, 0, 0 })
		assert.equal({ sector.rect:project(1, 0).x, sector.rect:project(1, 0).y }, { 1, -1 })
	end,

	["SectorRect.coordinates are what Java's vectors make of the rect"] = function()
		local planet = world()
		for id = 0, 11 do
			local rect = planet.sectors:get(id).rect
			for i = 0, 20 do
				local sx, sy = Num.f32(i / 7 - 1), Num.f32(i * i / 90)
				local nx, ny = Num.f32(Num.f32(sx - 0.5) * 2), Num.f32(Num.f32(sy - 0.5) * 2)
				local want = Vec3.new():set(rect.center):add(rect.right, nx):add(rect.top, ny)
				local x, y, z = rect:coordinates(sx, sy)
				assert.equal({ x, y, z }, { want.x, want.y, want.z }, `sector {id} at {sx}, {sy}`)
			end
		end
	end,

	["near lists the tile's neighbours, both ways; isNear agrees"] = function()
		local planet = world()
		local sector = planet.sectors:get(0)
		local near = sector:near()
		assert.equal(near.size, 5)
		for i = 1, 5 do
			assert.truthy(near:get(i - 1) == planet.sectors:get(sector.tile.tiles[i].id))
		end
		-- the same sequence is refilled, as upstream's static is
		assert.truthy(sector:near() == near)
		local seen = {}
		sector:near(function(other: any)
			table.insert(seen, other.id)
		end)
		assert.equal(#seen, 5)
		local first = near:get(0)
		assert.truthy(sector:isNear(first))
		assert.truthy(first:isNear(sector))
		assert.truthy(not sector:isNear(sector))
	end,

	["name falls back to the id, the planet, then the preset"] = function()
		local planet = world()
		local sector = planet.sectors:get(3)
		assert.equal(sector:name(), "3")
		assert.equal(sector:toString(), "serpulo#3 (3)")
		sector.info.name = "Home"
		assert.equal(sector:name(), "Home")
		sector.info.name = nil
		sector.preset = { requireUnlock = true, localizedName = "Ground Zero" }
		assert.equal(sector:name(), "Ground Zero")

		local single = Planet.new("gier", nil, 0.12)
		local only = Sector.new(single, PlanetGrid.Ptile.empty)
		single.sectors:add(only)
		assert.equal(only:name(), "gier")
		assert.equal(Sector.threats, { "low", "medium", "high", "extreme", "eradication" })
	end,

	["the base, capture and attack queries read the save and the info"] = function()
		local planet = world()
		local sector = planet.sectors:get(0)
		assert.equal(sector:hasSave(), false)
		assert.equal(sector:hasBase(), false)
		assert.equal(sector:isCaptured(), false)
		assert.equal(sector:isAttacked(), false)
		assert.equal(sector:unlocked(), false)
		assert.equal(sector:locked(), true)
		assert.equal(sector:hasEnemyBase(), false)

		sector.generateEnemyBase = true
		assert.equal(sector:hasEnemyBase(), true)
		sector.preset = {
			captureWave = 10,
			alwaysUnlocked = true,
			allowLaunchSchematics = false,
			allowLaunchLoadout = false,
		}
		assert.equal(sector:hasEnemyBase(), false)
		assert.equal(sector:unlocked(), true)

		sector.save = {}
		assert.equal(sector:hasBase(), true)
		assert.equal(sector:isCaptured(), false) -- waves still on
		assert.equal(sector:isAttacked(), true)
		assert.equal(sector:isFrozen(), true)
		sector.info.waves = false
		assert.equal(sector:isCaptured(), true)
		assert.equal(sector:isAttacked(), false)
		sector.info.hasCore = false
		assert.equal(sector:hasBase(), false)

		-- the launch defaults, and the preset's override of them
		planet.allowLaunchSchematics = true
		assert.equal(sector:allowLaunchSchematics(), true)
		assert.equal(sector:allowLaunchLoadout(), false)
		sector.preset.overrideLaunchDefaults = true
		sector.preset.allowLaunchLoadout = true
		assert.equal(sector:allowLaunchSchematics(), false)
		assert.equal(sector:allowLaunchLoadout(), true)
		assert.equal(sector:getSize(), 1) -- no generator
	end,

	["isShielded needs an uncaptured shield sector"] = function()
		local planet = world()
		local sector, shield = planet.sectors:get(0), planet.sectors:get(1)
		local Seq = require("../../../src/core/arc/struct/Seq")
		local shields = Seq.new()
		shields:add(shield)
		sector.preset = { shieldSectors = shields }
		assert.equal(sector:isShielded(), true)
		shield.save = {}
		shield.info.waves = false
		assert.equal(sector:isShielded(), false)
	end,

	["updateBaseCoverage prices nearby bases into the threat"] = function()
		local planet = world()
		local base = planet.sectors:get(0)
		base.generateEnemyBase = true
		local presetSector = planet.sectors:get(8)
		presetSector.preset = { requireUnlock = true, difficulty = 5, captureWave = 10 }
		planet:updateBaseCoverage()
		-- the base itself: (1 + 0.88) / 5; a neighbour: (1 + 0.9) / 5; a preset: its difficulty out of 10; the
		-- rest sit at the 0.3 floor. Held as Java's float text, as the content dump writes these very threats.
		assert.equal(Num.floatToString(base.threat), "0.376")
		assert.equal(Num.floatToString(base:near():get(0).threat), "0.38")
		assert.equal(Num.floatToString(presetSector.threat), "0.5")
		for _, sector in planet.sectors do
			if sector ~= base and sector ~= presetSector and not base:isNear(sector) then
				assert.equal(Num.floatToString(sector.threat), "0.3")
				break
			end
		end
	end,

	["items counts the stored ones; addItems clamps at the capacity, then saves"] = function()
		local planet, copper, lead = world()
		local sector = planet.sectors:get(0)
		sector.info.items:add(copper, 30)
		local counted = sector:items()
		assert.equal(counted:get(copper), 30)
		assert.equal(counted:get(lead), 0)

		sector.save = {}
		sector.info.storageCapacity = 40
		local shipment = sector:items()
		shipment:clear()
		shipment:add(copper, 25)
		shipment:add(lead, 5)
		assert.equal(Core.settings:has("serpulo-s-0-info"), false)
		sector:addItems(shipment)
		assert.equal(Core.settings:has("serpulo-s-0-info"), true)
		assert.equal(sector.info.items:get(copper), 40)
		assert.equal(sector.info.items:get(lead), 5)

		sector:removeItems(shipment)
		assert.equal(sector.info.items:get(copper), 15)
		assert.equal(sector.info.items:get(lead), 0)
		sector:removeItem(copper, 5)
		assert.equal(sector.info.items:get(copper), 10)

		local stack = ItemStack.new(copper, 3)
		assert.equal(stack.item, copper)
	end,

	["setName saves, an icon is what the sector has, and the light needs a universe"] = function()
		local planet = world()
		local sector = planet.sectors:get(0)
		sector:setName("x")
		assert.equal(sector.info.name, "x")
		sector.info.name = "y"
		sector:loadInfo()
		assert.equal(sector.info.name, "x")
		assert.equal(sector:icon(), nil)
		assert.equal(sector:iconChar(), nil)
		local own = { uiIcon = {} :: any, requireUnlock = true, unlocked = true, found = true }
		own.uiIcon.found = function()
			return own.found
		end
		own.isUnlocked = function()
			return own.unlocked
		end
		sector.preset = own
		assert.equal(sector:icon(), own.uiIcon)
		for _, field in { "requireUnlock", "unlocked", "found" } do
			own[field] = false
			assert.equal(sector:icon(), nil, field)
			own[field] = true
		end
		sector.info.icon = "warning"
		local large = Fonts.iconLarge
		Fonts.iconLarge = gamefonts.font("iconLarge", (string.gsub(gamefonts.world(), "char id=77 ", "char id=9888 ")))
		assert.equal(sector:icon().width, Fonts.iconLarge.data:getGlyph(9888).width)
		Fonts.iconLarge = large
		Fonts.clearIcons()
		assert.equal(sector:iconChar(), utf8.char(9888))
		sector.info.contentIcon = {
			uiIcon = "ui",
			emoji = function()
				return "e"
			end,
		}
		assert.equal(sector:icon(), "ui")
		assert.equal(sector:iconChar(), "e")
		sector.preset, sector.info.icon, sector.info.contentIcon = nil, nil, nil
		assert.errors(function()
			sector:getLight()
		end, "secondsf")
		-- Universe.spec holds it to Java's.
		Vars.universe = {
			secondsf = function(): number
				return 0
			end,
		}
		local light = sector:getLight()
		assert.truthy(light >= 0 and light <= 1)
		Vars.universe = nil
	end,
})
