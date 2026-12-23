--!strict
-- Rodustry: derived from Mindustry tests/src/test/java/PatcherTests.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the game is tests/patches.luau's.

-- Data patches. Each test keeps its Java name; unitFactoryPlans runs once for each of its values.
local assert = require("../../assert")
local patches = require("../../patches")
local Attribute = require("../../../src/core/world/meta/Attribute")
local BlockFlag = require("../../../src/core/world/meta/BlockFlag") :: any
local Blocks = require("../../../src/core/content/Blocks") :: any
local Class = require("../../../src/core/java/Class")
local Items = require("../../../src/core/content/Items") :: any
local LegsUnit = require("../../../src/core/entities/LegsUnit")
local MechUnit = require("../../../src/core/entities/MechUnit")
local PatchAsset = require("../../../src/core/mod/data/PatchAsset")
local Seq = require("../../../src/core/arc/struct/Seq")
local Stat = require("../../../src/core/world/meta/Stat") :: any
local StatCat = require("../../../src/core/world/meta/StatCat") :: any
local StatusEffects = require("../../../src/core/content/StatusEffects") :: any
local UnitTypes = require("../../../src/core/content/UnitTypes") :: any
local Vars = require("../../../src/core/Vars") :: any

-- Java's array.length: an array with a null in it has it as n (UnitType's header), as # stops at a null.
local function lengthOf(array: any): number
	return array.n or #array
end

local function apply(...: string)
	Vars.state.data:load(Seq.with(...):map(PatchAsset.new))
end

local function getPatches(): any
	return Vars.state.data:getPatches()
end

local function assertNoWarnings()
	assert.equal(getPatches():first().warnings:toString(), "[]")
end

local function warnings(): number
	return getPatches():first().warnings.size
end

local function classOf(x: any): string
	return (Class.of(x) :: any):getSimpleName()
end

-- What assertArrayEquals sees of ItemStacks.
local function stacks(array: { any }): { string }
	local out = {}
	for i, stack in array do
		out[i] = `{stack.item.name}/{stack.amount}`
	end
	return out
end

local function names(array: { any }): { string }
	local out = {}
	for i, content in array do
		out[i] = content.name
	end
	return out
end

local function unitFactoryPlans(value: string): () -> ()
	return function()
		apply(value)

		local function find(): any
			return Blocks.groundFactory.plans:find(function(u: any): boolean
				return u.unit == UnitTypes.flare
			end)
		end
		local plan = find()
		assert.truthy(plan, "A plan for flares must have been added.")
		assert.equal(plan.unit.name, "flare")
		assert.equal(stacks(plan.requirements), { "surge-alloy/10" })
		assert.equal(plan.time, 100)

		patches.reset()

		assert.equal(find(), nil)
	end
end

local function upgrades(block: any): { { string } }
	local out = {}
	for i, upgrade in block.upgrades do
		out[i + 1] = names(upgrade)
	end
	return out
end

local function consumedItems(block: any): { string }
	return stacks(block:findConsumer(function(c: any): boolean
		return classOf(c) == "ConsumeItems"
	end).items)
end

return patches.suite({
	["unitFactoryPlans, by path"] = unitFactoryPlans([[
block.ground-factory.plans.+: {
    unit: flare
    requirements: [surge-alloy/10]
    time: 100
}
]]),

	["unitFactoryPlans, by object"] = unitFactoryPlans([[
block: {
    ground-factory: {
        plans.+: {
            unit: flare
            requirements: [surge-alloy/10]
            time: 100
        }
    }
}
]]),

	reconstructorPlans = function()
		local reconstructor = Blocks.additiveReconstructor
		local prev = upgrades(reconstructor)
		local prevConsumes = consumedItems(reconstructor)

		apply([=[
block.additive-reconstructor.upgrades: [[dagger, flare]]
block.additive-reconstructor.consumes: {
    remove: items
    items: [surge-alloy/10, copper/20]
}
]=])

		assertNoWarnings()
		assert.equal(names(reconstructor.upgrades:get(0)), { "dagger", "flare" })
		assert.equal(consumedItems(reconstructor), { "surge-alloy/10", "copper/20" })

		patches.reset()

		assert.equal(upgrades(reconstructor), prev)
		assert.equal(consumedItems(reconstructor), prevConsumes)
	end,

	reconstructorPlansEditSpecific = function()
		local reconstructor = Blocks.additiveReconstructor
		local prev = upgrades(reconstructor)

		apply([[
block.additive-reconstructor.upgrades.1: [dagger, flare]
]])

		assertNoWarnings()
		assert.equal(names(reconstructor.upgrades:get(1)), { "dagger", "flare" })

		patches.reset()

		assert.equal(upgrades(reconstructor), prev)
	end,

	reconstructorPlansAdd = function()
		local reconstructor = Blocks.additiveReconstructor
		local prev = upgrades(reconstructor)

		apply([=[
block.additive-reconstructor.upgrades.+: [[dagger, flare]]
]=])

		assertNoWarnings()
		assert.equal(names(reconstructor.upgrades:peek()), { "dagger", "flare" })

		patches.reset()

		assert.equal(upgrades(reconstructor), prev)
	end,

	consumeApply = function()
		apply([[
block.conveyor.consumes: {power: 1}
]])

		assertNoWarnings()
		assert.equal(Blocks.conveyor.hasPower, true)
		assert.truthy(Blocks.conveyor.consPower)
		assert.equal(#Blocks.conveyor.consumers, 1)

		patches.reset()

		assert.equal(Blocks.conveyor.hasPower, false)
		assert.equal(Blocks.conveyor.consPower, nil)
		assert.equal(#Blocks.conveyor.consumers, 0)
	end,

	unitWeapons = function()
		UnitTypes.dagger.stats:add(Stat.charge, 999)
		assert.truthy(UnitTypes.dagger.stats:toMap():get(StatCat.general):get(Stat.charge))

		apply([[
unit.dagger.weapons.+: {
    name: navanax-weapon
    bullet: {
        type: LightningBulletType
        lightningLength: 999
    }
}
]])

		assertNoWarnings()
		assert.equal(UnitTypes.dagger.weapons.size, 3)
		assert.equal(UnitTypes.dagger.weapons:get(2).name, "navanax-weapon")
		assert.equal(classOf(UnitTypes.dagger.weapons:get(2).bullet), "LightningBulletType")
		assert.equal(UnitTypes.dagger.weapons:get(2).bullet.lightningLength, 999)

		patches.reset()

		UnitTypes.dagger:computeStats()
		assert.equal(UnitTypes.dagger.stats:toMap():get(StatCat.general):get(Stat.charge), nil)
	end,

	uUnitWeaponReassign = function()
		apply([[
unit.dagger.weapons: [
    {
        name: megapoop
        bullet: {
            type: rail
            lightningLength: 999
        }
    }
]
]])

		assert.equal(UnitTypes.dagger.weapons.size, 1)
		assert.equal(UnitTypes.dagger.weapons:get(0).name, "megapoop")
		assert.equal(classOf(UnitTypes.dagger.weapons:get(0).bullet), "RailBulletType")
		assert.equal(UnitTypes.dagger.weapons:get(0).bullet.lightningLength, 999)

		patches.reset()

		assert.equal(UnitTypes.dagger.weapons.size, 2)
		assert.equal(UnitTypes.dagger.weapons:get(0).name, "large-weapon")
	end,

	unitAbilities = function()
		apply([[
unit.dagger.abilities.+: {
    type: ShieldArcAbility
    max: 1000
}
]])

		assert.equal(UnitTypes.dagger.abilities.size, 1)
		assert.equal(classOf(UnitTypes.dagger.abilities:get(0)), "ShieldArcAbility")
		assert.equal(UnitTypes.dagger.abilities:get(0).max, 1000)

		patches.reset()

		assert.equal(UnitTypes.dagger.abilities.size, 0)
	end,

	unitAbilitiesArray = function()
		apply([[
unit.dagger.abilities.+: [
    {
        type: ShieldArcAbility
        max: 1000
    },
    {
        type: MoveEffectAbility
        amount: 10
    }
]
]])

		assert.equal(UnitTypes.dagger.abilities.size, 2)
		assert.equal(classOf(UnitTypes.dagger.abilities:get(0)), "ShieldArcAbility")
		assert.equal(UnitTypes.dagger.abilities:get(0).max, 1000)

		assert.equal(classOf(UnitTypes.dagger.abilities:get(1)), "MoveEffectAbility")
		assert.equal(UnitTypes.dagger.abilities:get(1).amount, 10)

		patches.reset()

		assert.equal(UnitTypes.dagger.abilities.size, 0)
	end,

	unitTypeObject = function()
		apply([[
{
    "name": "object syntax",
    "unit.dagger": {
        "type": "legs"
    }
}
]])

		assertNoWarnings()
	end,

	unitFlagsArray = function()
		local oldLength = lengthOf(UnitTypes.dagger.targetFlags)

		apply([[
unit.dagger.targetFlags.+: [
    shield, drill
]
]])

		local flags = UnitTypes.dagger.targetFlags
		assert.equal(lengthOf(flags), oldLength + 2)
		assert.equal(flags[lengthOf(flags) - 1], BlockFlag.shield)
		assert.equal(flags[lengthOf(flags)], BlockFlag.drill)

		patches.reset()

		assert.equal(lengthOf(UnitTypes.dagger.targetFlags), oldLength)
	end,

	unitFlags = function()
		local oldLength = lengthOf(UnitTypes.dagger.targetFlags)

		apply([[
unit.dagger.targetFlags.+: shield
]])

		local flags = UnitTypes.dagger.targetFlags
		assert.equal(lengthOf(flags), oldLength + 1)
		assert.equal(flags[lengthOf(flags)], BlockFlag.shield)

		patches.reset()

		assert.equal(lengthOf(UnitTypes.dagger.targetFlags), oldLength)
	end,

	unitType = function()
		apply([[
unit.dagger.type: legs
]])

		assert.equal(warnings(), 0)
		assert.equal(getmetatable(UnitTypes.dagger.constructor()), LegsUnit)

		patches.reset()

		assert.equal(getmetatable(UnitTypes.dagger.constructor()), MechUnit)
	end,

	cannotPatch = function()
		apply([[
block.conveyor.size: 2
]])

		assert.equal(warnings(), 1)
		assert.equal(Blocks.conveyor.size, 1)
	end,

	assignStringToObject = function()
		apply([[
unit.dagger.weapons: ["frog"]
]])

		assert.equal(warnings(), 1)
		assert.equal(UnitTypes.dagger.weapons.size, 2)
	end,

	gibberish = function()
		apply([=[
}[35209509()jfkjhadsf,
,,,,,[]
]{
]=])

		assert.equal(warnings(), 1)
	end,

	noIdAssign = function()
		apply([[
block.router.id: 9231
]])

		assert.equal(warnings(), 1)
	end,

	unknownFieldWarn = function()
		apply([[
unit.dagger.weapons.+: {
    bullet: {
        frogs: 99
    }
}
unit.dagger.frogs: 10
]])

		assert.equal(warnings(), 2)
	end,

	objectFloatMap = function()
		apply([[
block.mechanical-drill.drillMultipliers: {
    titanium: 2.0
}

block.mechanical-drill: {
    drillMultipliers: {
        copper: 3.0
    }
}
block.mechanical-drill.drillMultipliers.surge-alloy: 10
]])

		assertNoWarnings()
		local function get(item: any): number
			return Blocks.mechanicalDrill.drillMultipliers:get(item, 0)
		end
		assert.equal(get(Items.titanium), 2)
		assert.equal(get(Items.copper), 3)
		assert.equal(get(Items.surgeAlloy), 10)

		patches.reset()

		assert.equal(get(Items.titanium), 0)
		assert.equal(get(Items.surgeAlloy), 0)
	end,

	specificArrayRequirements = function()
		local reqs = stacks(Blocks.scatter.requirements)
		apply([[
block.scatter.requirements: {
    0: surge-alloy/10
}
block.duo.requirements: [titanium/5, surge-alloy/20]
]])

		assertNoWarnings()
		assert.equal(stacks(Blocks.scatter.requirements)[1], "surge-alloy/10")
		assert.equal(stacks(Blocks.scatter.requirements)[2], reqs[2])
		assert.equal(stacks(Blocks.duo.requirements)[1], "titanium/5")

		patches.reset()
		assert.equal(stacks(Blocks.scatter.requirements), reqs)
	end,

	attributes = function()
		apply([[
block.grass.attributes: {
    oil: 99
}
block.grass.attributes.heat: 77
]])

		assertNoWarnings()
		assert.equal(Blocks.grass.attributes:get(Attribute.oil), 99)
		assert.equal(Blocks.grass.attributes:get(Attribute.heat), 77)

		patches.reset()

		assert.equal(Blocks.grass.attributes:get(Attribute.oil), 0)
		assert.equal(Blocks.grass.attributes:get(Attribute.heat), 0)
	end,

	singleValue = function()
		apply([[
block: {
 graphite-press.craftTime: 1
}
]])

		assertNoWarnings()
		assert.equal(Blocks.graphitePress.craftTime, 1)
	end,

	singleValue2 = function()
		apply([[
block: {
 graphite-press: {
    craftTime: 1
 }
}
]])

		assertNoWarnings()
		assert.equal(Blocks.graphitePress.craftTime, 1)
	end,

	noResolution = function()
		apply([[
block.conveyor.lastConfig: {
    class: mindustry.ai.Pathfinder
}
]])

		assert.equal(warnings(), 1)
	end,

	setMultiAdd = function()
		apply([[
unit.dagger.immunities.+: [slow, fast]
]])

		assertNoWarnings()
		assert.equal(UnitTypes.dagger.immunities:contains(StatusEffects.slow), true)
		assert.equal(UnitTypes.dagger.immunities:contains(StatusEffects.fast), true)

		patches.reset()

		assert.equal(UnitTypes.dagger.immunities:contains(StatusEffects.slow), false)
		assert.equal(UnitTypes.dagger.immunities:contains(StatusEffects.fast), false)
	end,

	ammoReassign = function()
		apply([[
block.fuse.ammoTypes: {
  titanium: "-"
  surge-alloy: {
    type: LaserBulletType
    ammoMultiplier: 1
    reloadMultiplier: 0.5
    damage: 100
    colors: ["000000", "ff0000", "ffffff"]
  }
}
]])

		assertNoWarnings()
		local ammo = Blocks.fuse.ammoTypes
		assert.equal(ammo:containsKey(Items.surgeAlloy), true)
		assert.equal(ammo:containsKey(Items.titanium), false)
		assert.equal(ammo:get(Items.surgeAlloy).damage, 100)

		patches.reset()

		assert.equal(Blocks.fuse.ammoTypes:containsKey(Items.surgeAlloy), false)
		assert.equal(Blocks.fuse.ammoTypes:containsKey(Items.titanium), true)
	end,

	indexAccess = function()
		local oldDamage = UnitTypes.dagger.weapons:first().bullet.damage
		apply([[
unit.dagger.weapons.0.bullet.damage: 100
]])

		assertNoWarnings()
		assert.equal(UnitTypes.dagger.weapons:first().bullet.damage, 100)

		patches.reset()

		assert.equal(UnitTypes.dagger.weapons:first().bullet.damage, oldDamage)
	end,

	nestedArrays = function()
		apply([[
{
    "block.ship-refabricator.upgrades.0": {
        "0": "dagger",
        "1": "mace"
    }
}
]])
		assertNoWarnings()

		assert.equal(names(Blocks.shipRefabricator.upgrades:get(0)), { "dagger", "mace" })

		patches.reset()

		assert.equal(names(Blocks.shipRefabricator.upgrades:get(0)), { "elude", "avert" })
	end,

	nestedArrays2 = function()
		apply([[
{
    "block.ship-refabricator": {
        "upgrades.0.0": "dagger",
        "upgrades.0.1": "mace"
    }
}
]])
		assertNoWarnings()

		assert.equal(names(Blocks.shipRefabricator.upgrades:get(0)), { "dagger", "mace" })

		patches.reset()

		assert.equal(names(Blocks.shipRefabricator.upgrades:get(0)), { "elude", "avert" })
	end,

	arrayMulti = function()
		local size = UnitTypes.emanate.weapons.size

		apply([[
{"name":"Patch0","unit":{"emanate":{"weapons":{"0":{"type":"Weapon","name":"toxopid-cannon"}},"weapons.+":[{"name":"sei-launcher"}]}}}
]])

		assert.equal(UnitTypes.emanate.weapons.size, size + 1)

		patches.reset()

		assert.equal(UnitTypes.emanate.weapons.size, size)
	end,

	customAttribute = function()
		local amount = #Attribute.all

		apply([[
block.grass.attributes: {
  frogs: 10
}
]])

		assert.equal(Attribute.exists("frogs"), true)
		assert.equal(#Attribute.all, amount + 1)
		assert.equal(Blocks.grass:asFloor().attributes:get(Attribute.get("frogs")), 10)

		patches.reset()

		assert.equal(Attribute.exists("frogs"), false)
		assert.equal(#Attribute.all, amount)
	end,

	addWeapon = function()
		local oldSize = UnitTypes.flare.weapons.size
		apply([[
unit.flare.weapons.+: {
  x: 0
  y: 0
  reload: 10
  bullet: {
    type: LaserBulletType
    damage: 100
  }
}
]])

		assertNoWarnings()
		assert.equal(UnitTypes.flare.weapons.size, oldSize + 1)
		assert.equal(UnitTypes.flare.weapons:peek().bullet.damage, 100)
	end,

	bigPatch = function()
		apply([[
item: {
	fissile-matter: {
	    localizedName: Duo
		hidden: false
		fullIcon: duo-preview
		uiIcon: block-duo-ui
	}
}
block: {
	pulverizer: {
	    localizedName: Duo Factory
		consumes: {
			remove: all
			item: copper
		}
		uiIcon: block-duo-ui
		region: block-duo-full
		outputItems: [fissile-matter/1]
		drawer: [
			{
				type: DrawRegion
				name: block-1
			}
			{
				type: DrawRegion
				rotateSpeed: 1
				name: duo-preview
			}
		]
	}
}
unit: {
	dagger: {
		region: duo-preview
		weapons: [
			{
			    x: 0
			    y: 0
			    reload: 20
				shoot: {
					type: ShootAlternate
					spread: 3.5
				}
				bullet: {
					width: 7
					height: 9
					lifetime: 60
					frontColor: eac1a8
					backColor: d39169
				}
			}
		]
	}
}
]])

		assertNoWarnings()
	end,
})
