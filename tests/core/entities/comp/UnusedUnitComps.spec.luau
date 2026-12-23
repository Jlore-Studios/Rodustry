--!strict
-- Rodustry: original file (GPL-3.0).
-- WaterCrawlComp and UnitTetherComp (src/core/entities/comp), on real units in a world. No unit upstream has either, so
-- Java makes no class of them to compare with: what is expected here is read off their Java files.

local assert = require("../../../assert")
local savefiles = require("../../../savefiles")
local Blocks = require("../../../../src/core/content/Blocks")
local CrawlComp = require("../../../../src/core/entities/comp/CrawlComp")
local EntityProcess = require("../../../../src/core/entities/EntityProcess")
local Num = require("../../../../src/core/java/Num")
local Team = require("../../../../src/core/game/Team")
local Tile = require("../../../../src/core/world/Tile")
local UnitComp = require("../../../../src/core/entities/comp/UnitComp")
local UnitTetherComp = require("../../../../src/core/entities/comp/UnitTetherComp")
local UnitTypes = require("../../../../src/core/content/UnitTypes")
local Vars = require("../../../../src/core/Vars")
local WaterCrawlComp = require("../../../../src/core/entities/comp/WaterCrawlComp")

local Swimmer: any =
	EntityProcess.define({ name = "SwimmerUnit", value = { UnitComp, WaterCrawlComp }, serialize = false })
local Crawler: any = EntityProcess.define({ name = "CrawlerUnit", value = { UnitComp, CrawlComp }, serialize = false })
local Tethered: any =
	EntityProcess.define({ name = "TetheredUnit", value = { UnitComp, UnitTetherComp }, serialize = false })

-- A map in three strips from the left: stone, shallow water and deep water, each 10 tiles wide.
local function map()
	Vars.logic:reset()
	savefiles.begin(1)
	Vars.world:loadGenerator(30, 30, function(tiles: any)
		for y = 0, 29 do
			for x = 0, 29 do
				local floor = if x < 10 then Blocks.stone elseif x < 20 then Blocks.sandWater else Blocks.deepwater
				tiles:set(x, y, Tile.new(x, y, floor, Blocks.air, Blocks.air))
			end
		end
	end)
	-- A team without a core may have no units: the cap would kill them.
	Vars.state.rules.unitCap = 100
end

local function make(class: any, type: any, tileX: number, team: any?): any
	local unit = class.create()
	unit.team = team or Team.sharded
	unit:setType(type)
	unit:set(tileX * 8, 15 * 8)
	unit:heal()
	unit.elevation = 0
	unit:add()
	return unit
end

return savefiles.inGame({
	["a crawling unit that swims keeps to the water, faster where it is deep"] = function()
		map()
		local rows = {
			-- tile, on solid ground, in a liquid, the floor's factor
			{ 5, true, false, 1.3 },
			{ 15, false, true, 1 },
			{ 17, false, true, 1 },
			{ 25, false, true, 1.3 },
		} :: { any }
		for _, case in rows do
			local unit = make(Swimmer, UnitTypes.renale, case[1])
			local at = `at tile {case[1]}`
			assert.equal(unit:onSolid(), case[2], `{at}: onSolid`)
			assert.equal(unit:onLiquid(), case[3], `{at}: onLiquid`)
			assert.equal(unit:floorSpeedMultiplier(), Num.f32(case[4]), `{at}: floorSpeedMultiplier`)
			unit.speedMultiplier = 0.5
			assert.equal(unit:floorSpeedMultiplier(), Num.f32(Num.f32(case[4]) * 0.5), `{at}: with a slower unit`)
			local solid = unit:solidity()
			assert.equal(solid(5, 15), true, "stone")
			assert.equal(solid(15, 15), false, "water")
			unit.elevation = 1
			assert.equal(unit:solidity(), nil, "in the air")
			assert.equal(unit:floorSpeedMultiplier(), Num.f32(Num.f32(1.3) * 0.5), "in the air")
		end
	end,

	["it stops at the shore, where another crawling unit goes on"] = function()
		map()
		local swimmer, crawler = make(Swimmer, UnitTypes.renale, 12), make(Crawler, UnitTypes.renale, 12)
		for _ = 1, 60 do
			for _, unit in { swimmer, crawler } do
				unit.vel:set(-1, 0)
				unit:update()
			end
		end
		assert.truthy(swimmer.x > 9.5 * 8, `the swimmer is at {swimmer.x}`)
		assert.truthy(crawler.x < 8 * 8, `the crawler is at {crawler.x}`)
	end,

	["a tethered unit lives as long as the unit that made it, on its team"] = function()
		map()
		local causes: { (spawner: any) -> () } = {
			function(spawner)
				spawner:remove()
			end,
			function(spawner)
				spawner.dead = true
			end,
			function(spawner)
				spawner.team = Team.crux
			end,
		}
		for i, cause in causes do
			local spawner = make(Crawler, UnitTypes.renale, 5)
			local unit = make(Tethered, UnitTypes.flare, 6)
			unit.spawner = spawner
			for _ = 1, 3 do
				unit:update()
			end
			assert.equal(unit:isAdded(), true, `cause {i}: while it lives`)
			assert.equal(unit.spawnerUnitId, spawner.id)
			cause(spawner)
			unit:update()
			assert.equal(unit:isAdded(), false, `cause {i}`)
		end
		local alone = make(Tethered, UnitTypes.flare, 6)
		alone:update()
		assert.equal(alone:isAdded(), false, "without one")
	end,

	["a tethered unit finds its maker by the id it was read with"] = function()
		map()
		local spawner = make(Crawler, UnitTypes.renale, 5)
		for _, method in { "afterRead", "afterSync" } do
			local unit = make(Tethered, UnitTypes.flare, 6)
			unit.spawnerUnitId = spawner.id
			unit[method](unit)
			assert.equal(unit.spawner, spawner, method)
			assert.equal(unit.spawnerUnitId, -1, method)
			unit[method](unit)
			assert.equal(unit.spawner, spawner, `{method} without an id keeps it`)
			unit.spawnerUnitId = 999999
			unit[method](unit)
			assert.equal(unit.spawner, nil, `{method} with nobody's id`)
		end
	end,
})
