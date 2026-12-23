--!strict
-- Rodustry: original file (GPL-3.0).
-- The rest of the defense blocks (src/core/world/blocks/defense: BaseShield, ForceProjector, MendProjector,
-- OverdriveProjector, Radar, RegenProjector, ShockMine, ShockwaveTower, TargetDummy): their defaults and
-- constructors, the two shield inits' clip radii, each block's setStats held to Java's stats vectors by
-- shape (with the booster lines' bundle errors held by hand), the bars setBars stores, ForceProjector's constructor-made
-- coolant consumer and a dumped one's reinstalled filter, TargetDummy's int-array config handler, and every
-- block of these classes in a content build held to Java's initialized content dump through the content
-- check's compare (tools/content/parity.luau), which "block" pending whole would otherwise skip. The
-- UnitTypes holder is exercised by target-dummy, whose unitType is UnitTypes.dummy.

local assert = require("../../../../assert")
local drawn = require("../../../../drawn")
local keep = require("../../../../keep")
local Drawf = require("../../../../../src/core/graphics/Drawf") :: any
local BaseShield = require("../../../../../src/core/world/blocks/defense/BaseShield")
local Block = require("../../../../../src/core/world/Block")
local BlockFlag = require("../../../../../src/core/world/meta/BlockFlag")
local BlockGroup = require("../../../../../src/core/world/meta/BlockGroup")
local Blocks = require("../../../../../src/core/content/Blocks")
local Color = require("../../../../../src/core/arc/graphics/Color")
local ConsumeCoolant = require("../../../../../src/core/world/consumers/ConsumeCoolant")
local ConsumeItems = require("../../../../../src/core/world/consumers/ConsumeItems")
local ContentData = require("../../../../../src/core/content/ContentData")
local DrawDefault = require("../../../../../src/core/world/draw/DrawDefault")
local Env = require("../../../../../src/core/world/meta/Env")
local ForceProjector = require("../../../../../src/core/world/blocks/defense/ForceProjector")
local Fx = require("../../../../../src/core/content/Fx")
local MendProjector = require("../../../../../src/core/world/blocks/defense/MendProjector")
local Num = require("../../../../../src/core/java/Num")
local OverdriveProjector = require("../../../../../src/core/world/blocks/defense/OverdriveProjector")
local Pal = require("../../../../../src/core/graphics/Pal")
local Radar = require("../../../../../src/core/world/blocks/defense/Radar")
local RegenProjector = require("../../../../../src/core/world/blocks/defense/RegenProjector")
local ShockMine = require("../../../../../src/core/world/blocks/defense/ShockMine")
local ShockwaveTower = require("../../../../../src/core/world/blocks/defense/ShockwaveTower")
local TargetDummy = require("../../../../../src/core/world/blocks/defense/TargetDummy")
local Team = require("../../../../../src/core/game/Team")
local UnitTypes = require("../../../../../src/core/content/UnitTypes")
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

local function initializedBlock(name: string): { [string]: any }
	for _, entry in lib.decode(fs.readFile("data/upstream/content/initialized/block.json")).entries do
		if entry.name == name then
			return entry
		end
	end
	error(`no block {name} in the initialized dump`, 2)
end

return keep({ Vars }, {
	["MendProjector has upstream's defaults and constructor values"] = function()
		Vars.init()
		local mend = MendProjector.new("menderish")
		assert.truthy(MendProjector.instanceOf(mend))
		assert.equal(mend.timerUse, 1, "Block's own timer took 0")
		assert.equal(mend.timers, 2)
		assert.equal(mend.baseColor:toString(), Color.valueOf("84f491"):toString())
		assert.truthy(rawequal(mend.phaseColor, mend.baseColor), "phaseColor starts as baseColor itself")
		assert.equal(mend.reload, 250)
		assert.equal(mend.range, 60)
		assert.equal(mend.healPercent, 12)
		assert.equal(mend.phaseBoost, 12)
		assert.equal(mend.phaseRangeBoost, 50)
		assert.equal(mend.useTime, 400)
		assert.equal(mend.mendSoundVolume, f32(0.5))
		assert.equal(mend.any, false)
		assert.equal(mend.solid, true)
		assert.equal(mend.update, true)
		assert.equal(mend.group, BlockGroup.projectors)
		assert.equal(mend.hasPower, true)
		assert.equal(mend.hasItems, true)
		assert.equal(mend.emitLight, true)
		assert.equal(mend.lightRadius, 50)
		assert.equal(mend.suppressable, true)
		assert.truthy(bit32.band(mend.envEnabled, Env.space) ~= 0, "space joins its environments")
		assert.truthy(mend.flags:contains(BlockFlag.blockRepair))
		assert.equal(mend.drawCached, true)
		assert.equal(mend:outputsItems(), false)
		mend:setStats()
		assert.equal(mend.stats.useCategories, true, "setStats runs")
	end,

	["MendProjector circles its range where it is placed, and marks its team's buildings in it"] = function()
		Vars.init()
		local mend = MendProjector.new("menderish")
		local team = Team.sharded
		local calls: { any } = {}
		Vars.world = {
			tile = function()
				return nil
			end,
		} :: any
		Vars.player = {
			team = function()
				return team
			end,
		} :: any
		local other = {}
		Vars.indexer = {
			eachBlock = function(_self: any, of: any, x: number, y: number, range: number, pred: any, cons: any)
				assert.truthy(of == team)
				assert.truthy(pred(other), "any building will do")
				table.insert(calls, { "each", x, y, range })
				cons(other)
			end,
		} :: any
		local dashCircle, selected = Drawf.dashCircle, Drawf.selected
		Drawf.dashCircle = function(x: number, y: number, radius: number, color: any)
			table.insert(calls, { "circle", x, y, radius, color:toString() } :: { any })
		end
		Drawf.selected = function(marked: any, color: any)
			assert.truthy(marked == other)
			table.insert(calls, { "selected", string.sub(color:toString(), 1, 6) } :: { any })
		end
		local ok, err = pcall(function()
			mend:drawPlace(3, 5, 0, true)
		end)
		Drawf.dashCircle, Drawf.selected = dashCircle, selected
		assert.truthy(ok, tostring(err))
		assert.equal(
			calls,
			{
				{ "circle", 24, 40, 60, "84f491ff" },
				{ "each", 24, 40, 60 },
				{ "selected", "84f491" },
			} :: { any }
		)
	end,

	["OverdriveProjector boosts, and its init stores the boost bar"] = function()
		build()
		local over = OverdriveProjector.new("overish")
		assert.truthy(OverdriveProjector.instanceOf(over))
		assert.equal(over.reload, 60)
		assert.equal(over.range, 80)
		assert.equal(over.speedBoost, f32(1.5))
		assert.equal(over.speedBoostPhase, f32(0.75))
		assert.equal(over.useTime, 400)
		assert.equal(over.phaseRangeBoost, 20)
		assert.equal(over.hasBoost, true)
		assert.equal(over.baseColor:toString(), Color.valueOf("feb380"):toString())
		assert.equal(over.phaseColor:toString(), Color.valueOf("ffd59e"):toString())
		assert.equal(over.canOverdrive, false)
		assert.equal(over.ambientSoundVolume, f32(0.13))
		assert.equal(over:outputsItems(), false)
		over:init()
		assert.truthy(over.barMap:containsKey("boost"))
		assert.truthy(over.barMap:containsKey("health"), "Block's own bars are still there")
		assert.errors(function()
			over.barMap:get("boost")({})
		end, "not yet ported (UI)")
	end,

	["RegenProjector heals per frame, with its statics empty"] = function()
		build()
		local regen = RegenProjector.new("regenish")
		assert.truthy(RegenProjector.instanceOf(regen))
		assert.equal(regen.range, 14)
		assert.equal(regen.healPercent, f32(0.2))
		assert.equal(regen.optionalMultiplier, 2)
		assert.equal(regen.optionalUseTime, 480)
		assert.truthy(DrawDefault.instanceOf(regen.drawer))
		assert.equal(regen.effectChance, f32(0.003))
		assert.truthy(rawequal(regen.baseColor, Pal.accent))
		assert.truthy(rawequal(regen.effect, Fx.regenParticle))
		assert.equal(regen.rotateDraw, false)
		assert.equal(regen.ambientSoundVolume, f32(0.45))
		assert.truthy(regen.flags:contains(BlockFlag.blockRepair))
		assert.equal(regen:outputsItems(), false)
		assert.equal(RegenProjector.taken.size, 0)
		assert.equal(RegenProjector.mendMap.size, 0)
		assert.equal(RegenProjector.lastUpdateFrameHi, 4294967295)
		assert.equal(RegenProjector.lastUpdateFrameLo, 4294967295)
		drawn.withAtlas({ regen.name }, function()
			regen:load()
			assert.equal(drawn.regionNames(regen:icons()), { regen.name })
		end)
	end,

	["Radar reveals fog and icons with its base region"] = function()
		Vars.init()
		local radar = Radar.new("radarish")
		assert.truthy(Radar.instanceOf(radar))
		assert.equal(radar.discoveryTime, 600)
		assert.equal(radar.rotateSpeed, 2)
		assert.truthy(rawequal(radar.glowColor, Pal.turretHeat))
		assert.equal(radar.glowScl, 5)
		assert.equal(radar.glowMag, f32(0.6))
		assert.equal(radar.update, true)
		assert.equal(radar.solid, true)
		assert.truthy(radar.flags:contains(BlockFlag.hasFogRadius))
		assert.equal(radar.outlineIcon, true)
		assert.equal(radar.fogRadius, 10)
		radar.baseRegion = "base"
		radar.region = "dish"
		local icons = radar:icons()
		assert.equal(icons[1], "base")
		assert.equal(icons[2], "dish")
	end,

	["ShockMine waits armed but not solid, with no bullet"] = function()
		Vars.init()
		local mine = ShockMine.new("minish")
		assert.truthy(ShockMine.instanceOf(mine))
		assert.equal(mine.timerDamage, 1)
		assert.equal(mine.timers, 2)
		assert.equal(mine.cooldown, 80)
		assert.equal(mine.tileDamage, 5)
		assert.equal(mine.damage, 13)
		assert.equal(mine.length, 10)
		assert.equal(mine.tendrils, 6)
		assert.truthy(rawequal(mine.lightningColor, Pal.lancerLaser))
		assert.equal(mine.shots, 6)
		assert.equal(mine.inaccuracy, 0)
		assert.equal(mine.bullet, nil)
		assert.equal(mine.teamAlpha, f32(0.3))
		assert.equal(mine.update, false)
		assert.equal(mine.destructible, true)
		assert.equal(mine.solid, false)
		assert.equal(mine.targetable, false)
		mine:setStats()
		assert.equal(mine.stats.useCategories, true, "setStats runs")
	end,

	["ShockwaveTower watches for bullets with its effects ready"] = function()
		build()
		local tower = ShockwaveTower.new("wavy")
		assert.truthy(ShockwaveTower.instanceOf(tower))
		assert.equal(tower.timerCheck, 1)
		assert.equal(tower.range, 110)
		assert.equal(tower.reload, 90)
		assert.equal(tower.bulletDamage, 160)
		assert.equal(tower.falloffCount, 20)
		assert.equal(tower.shake, 2)
		assert.equal(tower.checkInterval, 8)
		assert.truthy(rawequal(tower.waveColor, Pal.accent))
		assert.truthy(rawequal(tower.heatColor, Pal.turretHeat))
		assert.equal(tower.shapeColor:toString(), Color.valueOf("f29c83"):toString())
		assert.equal(tower.cooldownMultiplier, 1)
		assert.truthy(rawequal(tower.hitEffect, Fx.hitSquaresColor))
		assert.truthy(rawequal(tower.waveEffect, Fx.pointShockwave))
		assert.equal(tower.shapeRotateSpeed, 1)
		assert.equal(tower.shapeRadius, 6)
		assert.equal(tower.shapeSides, 4)
		assert.equal(tower.update, true)
		assert.equal(tower.solid, true)
		tower:setStats()
		assert.equal(tower.stats.useCategories, true, "setStats runs")
	end,

	["BaseShield's init clips to its radius after Block's"] = function()
		build()
		local shield = BaseShield.new("domish")
		assert.truthy(BaseShield.instanceOf(shield))
		assert.equal(shield.radius, 200)
		assert.equal(shield.sides, 24)
		assert.equal(shield.shieldColor, nil)
		assert.equal(shield.hasPower, true)
		assert.equal(shield.rebuildable, false)
		assert.equal(shield.allowedInPayloads, false)
		shield:init()
		assert.equal(shield.clipSize, 408, "size 1 in tiles, plus the radius both ways")
		assert.equal(BaseShield.paramBuild, nil, "set by a building's update; DefenseVectors runs the consumers")
	end,

	["ForceProjector makes its coolant consumer and clips past its boosted radius"] = function()
		build()
		local force = ForceProjector.new("forcish")
		assert.truthy(ForceProjector.instanceOf(force))
		assert.equal(force.timerUse, 1)
		assert.equal(force.phaseUseTime, 350)
		assert.equal(force.phaseRadiusBoost, 80)
		assert.equal(force.phaseShieldBoost, 400)
		assert.equal(force.radius, f32(101.7))
		assert.equal(force.sides, 6)
		assert.equal(force.shieldRotation, 0)
		assert.equal(force.shieldHealth, 700)
		assert.equal(force.cooldownNormal, f32(1.75))
		assert.equal(force.cooldownLiquid, f32(1.5))
		assert.equal(force.cooldownBrokenBase, f32(0.35))
		assert.equal(force.coolantConsumption, f32(0.1))
		assert.equal(force.consumeCoolant, true, "the field, beside Block's builder of the same name")
		assert.equal(force.crashDamageMultiplier, 2)
		assert.equal(force.hitSoundVolume, f32(0.12))
		assert.truthy(rawequal(force.absorbEffect, Fx.absorb))
		assert.truthy(rawequal(force.shieldBreakEffect, Fx.shieldBreak))
		assert.truthy(rawequal(force.forceShrinkEffect, Fx.forceShrink))
		assert.equal(force.itemConsumer, nil)
		assert.truthy(ConsumeCoolant.instanceOf(force.coolantConsumer))
		assert.equal(force.coolantConsumer.amount, f32(0.1))
		assert.equal(force.coolantConsumer.booster, true)
		assert.equal(force.coolantConsumer.optional, true)
		assert.equal(force.coolantConsumer.update, false)
		assert.equal(force.consumeBuilder.size, 1)
		assert.truthy(rawequal(force.consumeBuilder.items[1], force.coolantConsumer))
		assert.truthy(force.flags:contains(BlockFlag.shield))
		assert.equal(force:outputsItems(), false)
		force:init()
		local reach = f32(f32(force.radius + force.phaseRadiusBoost) + 3)
		assert.equal(force.clipSize, f32(8 + f32(reach * 2)), "clipped before Block's init, and kept")
		assert.truthy(force.barMap:containsKey("shield"))
		assert.errors(function()
			force.barMap:get("shield")({})
		end, "not yet ported (UI)")
	end,

	["TargetDummy registers its int-array config and reads it"] = function()
		build()
		local dummy = TargetDummy.new("dummyish")
		assert.truthy(TargetDummy.instanceOf(dummy))
		assert.equal(dummy.dpsUpdateTime, 1)
		assert.truthy(rawequal(dummy.unitType, UnitTypes.dummy))
		assert.truthy(rawequal(dummy.unitType, Vars.content:unit("dummy")))
		assert.equal(dummy.pullScale, f32(0.33))
		assert.equal(dummy.emptyStr, "---")
		assert.equal(TargetDummy.maxDummySize, 30)
		assert.equal(dummy.alwaysUpdateInUnits, true)
		assert.equal(dummy.configurable, true)
		assert.equal(dummy.logicConfigurable, true)
		assert.equal(dummy.underBullets, true)
		assert.equal(dummy.targetable, false)
		assert.equal(dummy.allowedInPayloads, false)
		assert.equal(dummy.canOverdrive, false)
		assert.equal(dummy.saveConfig, true)
		assert.equal(dummy.configurations:containsKey(Block.INT_ARRAY), true, "int[].class is Block.INT_ARRAY")
		local handler = dummy.configurations:get(Block.INT_ARRAY)
		local tile: any = { team = Team.sharded, unitTeam = Team.derelict, boosting = false }
		tile.dummyTeam = function(_self: any): number
			return Team.crux.id
		end
		handler(tile, { 1, 0, 7, 90 })
		assert.truthy(rawequal(tile.unitTeam, Team.derelict), "a config without 5 values is ignored")
		handler(tile, { 1, 1, 250000, 90, Num.floatToRawIntBits(500) })
		assert.truthy(rawequal(tile.unitTeam, Team.crux), "value 0 set: the dummy fights for the other team")
		assert.equal(tile.boosting, true)
		assert.equal(tile.unitArmor, 100000, "armor clamps at upstream's cap")
		assert.equal(tile.resetTime, 90)
		assert.equal(tile.dummySize, 240, "size clamps at 30 tiles")
		handler(tile, { 0, 0, 5, 120, Num.floatToIntBits(0 / 0) })
		assert.truthy(rawequal(tile.unitTeam, Team.sharded), "value 0 clear: back to its own team")
		assert.equal(tile.dummySize, 8, "a NaN size falls back to one tile")
		dummy.previewRegion = "preview"
		assert.equal(dummy:icons()[1], "preview")
		dummy:init()
		assert.truthy(dummy.barMap:containsKey("dps"))
		assert.equal(dummy.barMap:containsKey("health"), false, "setBars takes the health bar away")
	end,

	["every projector, shield and dummy block is upstream's after a content build"] = function()
		parity.build()
		-- Every type but block, whose blocks of these classes this test holds to the dump.
		local skip = {
			bullet = true,
			effect = true,
			item = true,
			liquid = true,
			planet = true,
			sector = true,
			status = true,
			techtree = true,
			unit = true,
			unitCommand = true,
			unitStance = true,
			weather = true,
		}
		local ours = {
			["mindustry.world.blocks.defense.BaseShield"] = true,
			["mindustry.world.blocks.defense.ForceProjector"] = true,
			["mindustry.world.blocks.defense.MendProjector"] = true,
			["mindustry.world.blocks.defense.OverdriveProjector"] = true,
			["mindustry.world.blocks.defense.Radar"] = true,
			["mindustry.world.blocks.defense.RegenProjector"] = true,
			["mindustry.world.blocks.defense.ShockMine"] = true,
			["mindustry.world.blocks.defense.ShockwaveTower"] = true,
			["mindustry.world.blocks.defense.TargetDummy"] = true,
		}
		local mismatches, compared = parity.mismatches(skip)
		assert.truthy(compared > 0, "it compares the blocks")
		local wrong = {}
		for _, mismatch in mismatches do
			if ours[mismatch.class] then
				-- The check expects the tech trees' planets; a block in no tree gets its planet from
				-- Block.postInit instead, and is held to the dump below (Wall.spec).
				if mismatch.field ~= "shownPlanets" then
					table.insert(wrong, `{mismatch.ref}: {mismatch.why}`)
				end
			end
		end
		assert.equal(#wrong, 0, table.concat(wrong, "\n"))

		-- By hand: the classes are the ported ones, the holder fields are set, each block's
		-- shownPlanets is Java's, and force-projector's dumped coolant filters again.
		local content = Vars.content
		assert.truthy(rawequal(Blocks.mender, content:block("mender")))
		assert.truthy(MendProjector.instanceOf(Blocks.mendProjector))
		assert.truthy(OverdriveProjector.instanceOf(Blocks.overdriveDome))
		assert.truthy(ForceProjector.instanceOf(Blocks.forceProjector))
		assert.truthy(ShockMine.instanceOf(Blocks.shockMine))
		assert.truthy(Radar.instanceOf(Blocks.radar))
		assert.truthy(RegenProjector.instanceOf(Blocks.regenProjector))
		assert.truthy(ShockwaveTower.instanceOf(Blocks.shockwaveTower))
		assert.truthy(BaseShield.instanceOf(Blocks.largeShieldProjector))
		assert.truthy(TargetDummy.instanceOf(Blocks.targetDummy))
		assert.truthy(rawequal(Blocks.targetDummy.unitType, UnitTypes.dummy))
		local coolant = Blocks.forceProjector.coolantConsumer
		assert.truthy(ConsumeCoolant.instanceOf(coolant))
		assert.truthy(rawequal(coolant, Blocks.forceProjector.consumeBuilder.items[1]), "the dump's one object")
		assert.equal(type(coolant.filter), "function", "convertConsumers reinstalls a coolant's filter")
		assert.equal(coolant.filter(content:liquid("water")), true)
		assert.equal(coolant.filter(content:liquid("oil")), false, "oil is too flammable")
		local names = {
			"mender",
			"mend-projector",
			"overdrive-projector",
			"overdrive-dome",
			"force-projector",
			"shock-mine",
			"radar",
			"regen-projector",
			"shockwave-tower",
			"shield-projector",
			"large-shield-projector",
			"target-dummy",
		}
		for _, name in names do
			local block = content:block(name)
			assert.truthy(block ~= nil, name)
			assert.equal(ContentData.isStandIn(block), false, name)
			assert.equal(
				parity.compare(initializedBlock(name).shownPlanets, block.shownPlanets),
				nil,
				`{name}'s shownPlanets`
			)
		end
	end,

	["each block's setStats adds Java's entries, and its booster line follows its consumer"] = function()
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
		byName.mendProjector = statBlock(MendProjector.new("statshape-mend"))
		byName.overdriveProjector = statBlock(OverdriveProjector.new("statshape-overdrive"))
		byName.regenProjector = statBlock(RegenProjector.new("statshape-regen"))
		byName.forceProjector = statBlock(ForceProjector.new("statshape-force"))
		byName.shockMine = statBlock(ShockMine.new("statshape-mine"))
		byName.shockwaveTower = statBlock(ShockwaveTower.new("statshape-shockwave"))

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
		assert.equal(seen, 6, "every Java defense case replayed")
		assert.equal(byName.mendProjector.stats.timePeriod, 400, "a mend projector's period is its use time")
		assert.equal(byName.overdriveProjector.stats.timePeriod, 400, "an overdrive projector's period is its use time")
		assert.equal(byName.regenProjector.stats.timePeriod, 480, "a regen projector's period is its optional use time")
		assert.equal(byName.forceProjector.stats.timePeriod, -1, "no item consumer, no period")

		-- StatTexts.spec holds the text of the mine's damage to Java's.
		for _, entry in byName.shockMine.stats:toMap():entries() do
			for _, inner in entry.value:entries() do
				if inner.key.name == "damage" then
					local texts = {}
					inner.value:get(0)({
						add = function(_self: any, text: string)
							table.insert(texts, text)
						end,
					})
					assert.equal(#texts, 1, "the mine's damage value")
				end
			end
		end

		-- The booster lines, which the vectors' consumerless blocks never reach: Mend's, Regen's
		-- and Force's each add a booster of their own beside their consumer's, and so does Overdrive's
		-- (only with a boost of its own: hasBoost off leaves it out).
		local function boosted(block: any, booster: string, label: string)
			block:setStats()
			local shape = statshape.shape(block.stats)
			assert.truthy(string.find(shape, booster, 1, true) ~= nil, `{label}: {shape}`)
		end
		local mend = statBlock(MendProjector.new("statshape-mend-boost"))
		mend.consumeBuilder:add(ConsumeItems.new())
		boosted(mend, "booster:1", "a mend booster")
		local regen = statBlock(RegenProjector.new("statshape-regen-boost"))
		regen.consumeBuilder:add(ConsumeItems.new())
		boosted(regen, "booster:1", "a regen booster")
		local force = statBlock(ForceProjector.new("statshape-force-boost"))
		force.itemConsumer = ConsumeItems.new()
		boosted(force, "booster:2", "a force booster, and its coolant's")
		assert.equal(force.stats.timePeriod, 350, "an item consumer sets the phase period first")
		local over = statBlock(OverdriveProjector.new("statshape-overdrive-boost"))
		over.consumeBuilder:add(ConsumeItems.new())
		over:setStats()
		assert.truthy(
			string.find(statshape.shape(over.stats), "booster:1", 1, true) ~= nil,
			"an overdrive booster beside its item consumer"
		)
		local unboosted = statBlock(OverdriveProjector.new("statshape-overdrive-unboosted"))
		unboosted.hasBoost = false
		unboosted.consumeBuilder:add(ConsumeItems.new())
		unboosted:setStats()
		assert.truthy(
			string.find(statshape.shape(unboosted.stats), "booster", 1, true) == nil,
			"no booster without a boost of its own"
		)
	end,
})
