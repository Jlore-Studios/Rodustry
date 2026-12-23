--!strict
-- Rodustry: original file (GPL-3.0).
-- BuildTurret and its base BaseTurret (src/core/world/blocks/defense/): the defaults, init's fog and overlap
-- radii, the coolant lookup, each one's setStats held to Java's stats vectors by shape, and build-tower in
-- a content build (its unit type still errors not yet ported
-- with the units, so Java's last unit and tread effect are still missing; dummy, built as a UnitType, took
-- its own tread slot). Java's own numbers come from data/upstream/content/initialized.

local assert = require("../../../../assert")
local BaseTurret = require("../../../../../src/core/world/blocks/defense/turrets/BaseTurret")
local Blocks = require("../../../../../src/core/content/Blocks")
local BlockFlag = require("../../../../../src/core/world/meta/BlockFlag")
local BlockGroup = require("../../../../../src/core/world/meta/BlockGroup")
local BuildTurret = require("../../../../../src/core/world/blocks/defense/BuildTurret")
local ConsumeCoolant = require("../../../../../src/core/world/consumers/ConsumeCoolant")
local ContentData = require("../../../../../src/core/content/ContentData")
local ContentType = require("../../../../../src/core/ctype/ContentType")
local Fx = require("../../../../../src/core/content/Fx")
local Num = require("../../../../../src/core/java/Num")
local Pal = require("../../../../../src/core/graphics/Pal")
local TargetPriority = require("../../../../../src/core/entities/TargetPriority")
local Team = require("../../../../../src/core/game/Team")
local UnitType = require("../../../../../src/core/type/UnitType")
local Vars = require("../../../../../src/core/Vars")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local lib = require("../../../../../tools/content/lib")
local parity = require("../../../../../tools/content/parity")
local statshape = require("../../../../statshape")

local f32 = Num.f32

local function build()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

local function initialized(typeName: string, name: string): { [string]: any }
	for _, entry in lib.decode(fs.readFile(`data/upstream/content/initialized/{typeName}.json`)).entries do
		if entry.name == name then
			return entry
		end
	end
	error(`no {typeName} {name} in the initialized dump`, 2)
end

return {
	["BaseTurret has upstream's defaults, and BuildTurret its timers, colors and flags"] = function()
		Vars.init()
		local turret = BaseTurret.new("plain")
		assert.equal(turret.range, 80)
		assert.equal(turret.placeOverlapMargin, 56)
		assert.equal(turret.rotateSpeed, 5)
		assert.equal(turret.fogRadiusMultiplier, 1)
		assert.equal(turret.activationTime, 0)
		assert.truthy(rawequal(turret.coolEffect, Fx.fuelburn))
		assert.equal(turret.coolantMultiplier, 5)
		assert.equal(turret.coolant, nil)
		assert.equal(turret.update, true)
		assert.equal(turret.solid, true)
		assert.equal(turret.attacks, true)
		assert.equal(turret.priority, TargetPriority.turret)
		assert.equal(turret.group, BlockGroup.turrets)
		assert.truthy(turret.flags:contains(BlockFlag.turret))

		local tower = BuildTurret.new("tower")
		assert.equal(tower.timerTarget, 1, "Block's own timer took 0")
		assert.equal(tower.timerTarget2, 2)
		assert.equal(tower.timers, 3)
		assert.equal(tower.targetInterval, 15)
		assert.equal(tower.buildSpeed, 1)
		assert.equal(tower.buildBeamOffset, 5)
		assert.equal(tower.unitType, nil)
		assert.equal(tower.elevation, -1)
		assert.equal(tower.heatColor:toString(), Pal.accent:cpy():aFloat(f32(0.9)):toString())
		assert.equal(tower.sync, false)
		assert.equal(tower.rotateSpeed, 10)
		assert.equal(tower.suppressable, true)
		assert.truthy(BaseTurret.instanceOf(tower))
		tower:setStats()
		assert.equal(tower.stats.useCategories, true, "setStats runs")
		assert.errors(function()
			turret:drawPlace(0, 0, 0, true)
		end, "not yet ported")
	end,

	["init makes the fog and overlap radii, finds the coolant, and marks it a booster"] = function()
		build()
		local turret = BaseTurret.new("cool")
		local coolant = turret:consumeCoolant(0.5)
		assert.truthy(ConsumeCoolant.instanceOf(coolant))
		turret.range = 200
		turret:init()
		assert.truthy(rawequal(turret.coolant, coolant))
		assert.equal(coolant.update, false)
		assert.equal(coolant.booster, true)
		assert.equal(coolant.optional, true)
		assert.equal(turret.placeOverlapRange, 256, "200 of range, 56 of margin")
		assert.equal(turret.fogRadius, 25, "200 / 8, rounded")
		assert.truthy(turret.flags:contains(BlockFlag.hasFogRadius))

		local blind = BaseTurret.new("blind")
		blind.disableOverlapCheck = true
		blind.range = 200
		blind:init()
		assert.equal(blind.placeOverlapRange, 50, "the check off, Block's default stays")
		assert.equal(blind.coolant, nil)
	end,

	["build-tower after a content build is Java's, with its unit type"] = function()
		build()
		local tower = Blocks.buildTower
		assert.truthy(BuildTurret.instanceOf(tower))
		assert.equal(ContentData.isStandIn(tower), false)
		local dump = initialized("block", "build-tower")
		assert.equal(parity.compare(dump.elevation, tower.elevation), nil)
		assert.equal(parity.compare(dump.placeOverlapRange, tower.placeOverlapRange), nil)
		assert.equal(parity.compare(dump.fogRadius, tower.fogRadius), nil)

		-- The unit type upstream's init makes: turret-unit-build-tower, id 69.
		local unitType = tower.unitType
		assert.equal(Vars.content:units().size, 70)
		assert.equal(Vars.content:getByID(ContentType.unit, 69), unitType)
		assert.equal(unitType.name, "turret-unit-build-tower")
		assert.equal(unitType.hidden and unitType.internal, true)
		assert.equal(unitType:create(Team.sharded).className, "BlockUnitUnit")

		-- a patch of the block reaches its unit type
		local before = { tower.rotateSpeed, tower.buildBeamOffset, tower.range, tower.buildSpeed }
		tower.rotateSpeed, tower.buildBeamOffset, tower.range, tower.buildSpeed = 1, 2, 3, 4
		tower:afterPatch()
		assert.equal(
			{ unitType.rotateSpeed, unitType.buildBeamOffset, unitType.buildRange, unitType.buildSpeed },
			{ 1, 2, 3, 4 }
		)
		tower.rotateSpeed, tower.buildBeamOffset, tower.range, tower.buildSpeed = table.unpack(before)
		tower:afterPatch()

		local dummy = Vars.content:getByName(ContentType.unit, "dummy")
		assert.truthy(UnitType.instanceOf(dummy))
		assert.equal(ContentData.isStandIn(dummy), false, "dummy is a UnitType, not a stand-in")
		assert.equal(
			parity.compare(initialized("unit", "dummy").treadEffect, dummy.treadEffect),
			nil,
			"dummy's tread effect took Java's slot"
		)
		assert.equal(#ContentData.effects(), 428, "Fx's 358 and a tread for each of the 70 unit types")
		for _, unit in Vars.content:units() do
			assert.equal(ContentData.isStandIn(unit), false, unit.name)
		end
	end,

	["each turret base's setStats adds Java's entries"] = function()
		build()
		-- Vectors.java's blockstats: each block allocated with what Block.setStats reads set the
		-- same way (size 2, no requirements or consumers, items and liquids held, not synthetic).
		local function statBlock(block: any): any
			block.size = 2
			block.update = false
			block.destructible = false
			block.requirements = {}
			block.consumers = {}
			block.hasItems = true
			block.itemCapacity = 10
			block.hasLiquids = true
			block.liquidCapacity = 20
			block.instantTransfer = false
			return block
		end
		local byName: { [string]: any } = {}
		local base = statBlock(BaseTurret.new("statshape-base-turret"))
		base.activationTime = 90
		byName.baseTurret = base
		byName.buildTurret = statBlock(BuildTurret.new("statshape-build-turret"))

		local vectors = json.decode(fs.readFile("data/upstream/vectors/stats.json"))
		local seen = 0
		for _, want in vectors.blockstats do
			local block = byName[want.name]
			if block == nil then
				continue -- the other families' cases are their own specs'
			end
			block:setStats()
			assert.equal(statshape.shape(block.stats), want.shape, want.name)
			seen += 1
		end
		assert.equal(seen, 2, "every Java turret-base case replayed")
	end,
}
