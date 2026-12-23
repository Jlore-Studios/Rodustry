--!strict
-- Rodustry: original file (GPL-3.0).
-- The campaign blocks (src/core/world/blocks/campaign: LaunchPad,
-- LandingPad and Accelerator) and the LaunchAnimator defaults: their
-- defaults and constructors, the landing pad's reset statics, item config
-- and init-made liquid consumer, the accelerator's init capacities over
-- its launch block's requirements, the bar slots, each pad's setStats held
-- to Java's blockstats vectors (stats.json), the paths that error until
-- the buildings land, and every campaign block in a
-- content build held to Java's initialized content dump through the
-- content check's compare (tools/content/parity.luau), which "block"
-- pending whole would otherwise skip.

local Accelerator = require("../../../../../src/core/world/blocks/campaign/Accelerator")
local Block = require("../../../../../src/core/world/Block")
local BlockFlag = require("../../../../../src/core/world/meta/BlockFlag")
local Blocks = require("../../../../../src/core/content/Blocks")
local Color = require("../../../../../src/core/arc/graphics/Color")
local ConsumeItems = require("../../../../../src/core/world/consumers/ConsumeItems")
local ConsumeLiquid = require("../../../../../src/core/world/consumers/ConsumeLiquid")
local ContentData = require("../../../../../src/core/content/ContentData")
local EventType = require("../../../../../src/core/game/EventType")
local Events = require("../../../../../src/core/arc/Events")
local Fx = require("../../../../../src/core/content/Fx")
local Interp = require("../../../../../src/core/arc/math/Interp")
local Item = require("../../../../../src/core/type/Item")
local ItemStack = require("../../../../../src/core/type/ItemStack")
local Items = require("../../../../../src/core/content/Items")
local LandingPad = require("../../../../../src/core/world/blocks/campaign/LandingPad")
local LaunchAnimator = require("../../../../../src/core/world/blocks/LaunchAnimator")
local EntityProcess = require("../../../../../src/core/entities/EntityProcess")
local LaunchPad = require("../../../../../src/core/world/blocks/campaign/LaunchPad")
local Liquids = require("../../../../../src/core/content/Liquids")
local Num = require("../../../../../src/core/java/Num")
local Pal = require("../../../../../src/core/graphics/Pal")
local Planets = require("../../../../../src/core/content/Planets")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local Stats = require("../../../../../src/core/world/meta/Stats")
local Vars = require("../../../../../src/core/Vars")
local assert = require("../../../../assert")
local statshape = require("../../../../statshape")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local lib = require("../../../../../tools/content/lib")
local parity = require("../../../../../tools/content/parity")
local sounds = require("../../../../sounds")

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

return {
	["LaunchAnimator has upstream's two defaults"] = function()
		local animator: any = {}
		LaunchAnimator.drawLaunchGlobalZ(animator) -- upstream's empty default: it does nothing
		assert.equal(sounds.name(LaunchAnimator.landMusic(animator)), "land")
	end,

	["LaunchPad has upstream's defaults, flag, icons and bar slots"] = function()
		build()
		local pad = LaunchPad.new("launchpadish")
		assert.truthy(LaunchPad.instanceOf(pad))
		assert.truthy(Block.instanceOf(pad))
		assert.equal(pad.launchTime, 1)
		assert.equal(pad.launchSoundPitchRand, f32(0.1))
		assert.equal(sounds.name(pad.launchSound), "padLaunch")
		assert.equal(pad.lightRegion, nil)
		assert.equal(pad.podRegion, nil)
		assert.equal(pad.previewRegion, nil)
		assert.equal(pad.lightColor:toString(), Color.valueOf("eab678"):toString())
		assert.equal(pad.acceptMultipleItems, false)
		assert.equal(pad.lightStep, 1)
		assert.equal(pad.lightSteps, 3)
		assert.equal(pad.liquidPad, 2)
		assert.equal(pad.drawLiquid, nil)
		assert.truthy(rawequal(pad.bottomColor, Pal.darkerMetal))
		assert.equal(pad.hasItems, true)
		assert.equal(pad.solid, true)
		assert.equal(pad.update, true)
		assert.equal(pad.configurable, true)
		assert.truthy(pad.flags:contains(BlockFlag.launchPad))
		assert.equal(pad.flags.size, 1)

		assert.equal(pad:outputsItems(), false)
		pad.hasItems = false
		assert.equal(pad:outputsItems(), false, "upstream's returns false outright")
		pad.hasItems = true

		pad.previewRegion = "previewish"
		assert.equal(pad:icons()[1], "previewish", "the preview is the icon")

		pad:setBars()
		assert.equal(pad.barMap:containsKey("health"), true)
		assert.equal(pad.barMap:containsKey("items"), true)
		assert.equal(pad.barMap:containsKey("progress"), true)
	end,

	["LaunchPayload is assembled as Java's is"] = function()
		local LaunchPayload = LaunchPad.LaunchPayload
		local declared = json.decode(fs.readFile("data/entities/comps.json")).comps.LaunchPayloadComp
		for _, method in declared.methods do
			assert.equal(type(LaunchPad.LaunchPayloadComp[method.name]), "function", method.name)
		end
		assert.equal(LaunchPad.LaunchPayloadComp.component.base, declared.base)

		local generated
		for _, class in json.decode(fs.readFile("data/entities/classes.json")) do
			if class.name == "LaunchPayload" then
				generated = class
			end
		end
		local pod = LaunchPayload.create()
		assert.equal(pod:classId(), generated.classId)
		assert.equal(
			table.concat(EntityProcess.groupsOf(EntityProcess.allComponents({ LaunchPad.LaunchPayloadComp })), " "),
			table.concat(generated.groups, " ")
		)
		-- Each pod has its own items and its own timer.
		pod.stacks:add("itemish")
		assert.equal(LaunchPayload.create().stacks.size, 0)
		-- At the start it is where it was put, however it will drift.
		pod.lifetime = 120
		pod:set(40, 56)
		assert.equal(pod:cx(), 40)
		assert.equal(pod:cy(), 56)
	end,

	["LandingPad has upstream's defaults, reset statics and remote guard"] = function()
		build()
		local pad = LandingPad.new("landingpadish")
		assert.truthy(LandingPad.instanceOf(pad))
		assert.truthy(Block.instanceOf(pad))
		assert.equal(pad.podRegion, nil)
		assert.equal(pad.arrivalDuration, 150)
		assert.equal(pad.cooldownTime, 150)
		assert.equal(pad.consumeLiquidAmount, 100)
		assert.truthy(rawequal(pad.consumeLiquid, Liquids.water))
		assert.truthy(rawequal(pad.landEffect, Fx.podLandShockwave))
		assert.truthy(rawequal(pad.coolingEffect, Fx.none))
		assert.equal(pad.coolingEffectChance, f32(0.2))
		assert.equal(pad.liquidPad, 2)
		assert.truthy(rawequal(pad.bottomColor, Pal.darkerMetal))
		assert.equal(pad.landSoundVolume, f32(0.75))
		assert.equal(sounds.name(pad.landSound), "padLand")
		assert.equal(pad.hasItems, true)
		assert.equal(pad.hasLiquids, true)
		assert.equal(pad.solid, true)
		assert.equal(pad.update, true)
		assert.equal(pad.configurable, true)
		assert.equal(pad.acceptsItems, false)
		assert.equal(pad.canOverdrive, false)
		assert.equal(pad.emitLight, true)
		assert.equal(pad.lightRadius, 90)
		assert.equal(pad:outputsItems(), true)
		pad.hasItems = false
		assert.equal(pad:outputsItems(), true, "upstream's returns true outright")

		-- The statics, and the reset that upstream's static block wires up.
		assert.equal(LandingPad.lastUpdateIdHi, 4294967295, "a long -1's high half")
		assert.equal(LandingPad.lastUpdateIdLo, 4294967295, "a long -1's low half")
		LandingPad.waiting:put(Items.copper, Seq.new())
		LandingPad.lastUpdateIdHi = 0
		LandingPad.lastUpdateIdLo = 0
		Events.fire(EventType.ResetEvent.new())
		assert.equal(LandingPad.waiting.size, 0, "the reset clears the queue")
		assert.equal(LandingPad.lastUpdateIdHi, 4294967295, "the reset puts the id back at -1")
		assert.equal(LandingPad.lastUpdateIdLo, 4294967295)

		LandingPad.landingPadLanded(nil) -- upstream's remote ignores a missing tile
		local landed = 0
		local arriving: any = {}
		function arriving.handleLanding(_self: any)
			landed += 1
		end
		LandingPad.landingPadLanded({})
		LandingPad.landingPadLanded({ build = arriving })
		assert.equal(landed, 0, "and a tile without a landing pad's building")
		LandingPad.landingPadLanded({ build = setmetatable(arriving, LandingPad.buildClass) })
		assert.equal(landed, 1)
	end,

	["LandingPad's config checks its building before its item"] = function()
		build()
		local pad = LandingPad.new("landingpadish")
		local closed: any = {
			configField = Items.copper,
			accessible = function(_build: any): boolean
				return false
			end,
		}
		pad.configurations:get(Item)(closed, Items.lead)
		assert.truthy(rawequal(closed.configField, Items.copper), "an inaccessible pad keeps its config")
		pad.configurations:get(Block.VOID)(closed, nil)
		assert.truthy(rawequal(closed.configField, Items.copper), "and cannot be cleared")

		local open: any = {
			configField = Items.copper,
			accessible = function(_build: any): boolean
				return true
			end,
		}
		-- Outside the campaign the planet is the rules': an item another planet shows is refused.
		Vars.state.rules.planet = Planets.serpulo
		pad.configurations:get(Item)(open, Items.beryllium)
		assert.truthy(rawequal(open.configField, Items.copper), "Erekir's item stays on Erekir")
		pad.configurations:get(Item)(open, Items.lead)
		assert.truthy(rawequal(open.configField, Items.lead))
		pad.configurations:get(Block.VOID)(open, nil)
		assert.equal(open.configField, nil, "an accessible pad clears")
	end,

	["LandingPad init makes its whole-amount liquid consumer, unupdated"] = function()
		build()
		local pad = LandingPad.new("landingpadish")
		pad.consumeLiquidAmount = 40
		pad:init()

		assert.equal(pad.consumeBuilder.size, 1)
		local consumer = pad.consumeBuilder:get(0)
		assert.truthy(ConsumeLiquid.instanceOf(consumer))
		assert.truthy(rawequal(consumer.liquid, Liquids.water))
		assert.equal(consumer.amount, 40, "the block's amount at init, not at construction")
		assert.equal(consumer.update, false, "the building spends the liquid itself")
		assert.equal(pad.liquidFilter[Liquids.water.id + 1], true, "applied by Block's init")

		local held = 39
		local fakeBuild: any = {
			liquids = {
				get = function(_liquids: any, _liquid: any): number
					return held
				end,
			},
		}
		assert.equal(consumer:efficiency(fakeBuild), 0, "short of the whole amount")
		held = 40
		assert.equal(consumer:efficiency(fakeBuild), 1, "the whole amount aboard")
		local stats = Stats.new()
		consumer:display(stats)
		assert.equal(statshape.shape(stats), "crafting>input:1")

		assert.equal(pad.barMap:containsKey("liquid-water"), true, "setBars ran in init")
		assert.equal(pad.barMap:containsKey("cooldown"), true)
	end,

	["Accelerator has upstream's defaults"] = function()
		build()
		local accelerator = Accelerator.new("acceleratorish")
		assert.truthy(Accelerator.instanceOf(accelerator))
		assert.truthy(Block.instanceOf(accelerator))
		assert.equal(accelerator.arrowRegion, nil)
		assert.equal(accelerator.selectArrowRegion, nil)
		assert.truthy(rawequal(accelerator.launchBlock, Blocks.coreNucleus))
		assert.equal(accelerator.powerBufferRequirement, 0)
		assert.equal(accelerator.launchCandidates, nil)
		assert.equal(sounds.name(accelerator.lightningSound), "acceleratorLightning1|acceleratorLightning2|shootArc")
		assert.equal(accelerator.lightningSoundVolume, f32(0.85))
		assert.equal(sounds.name(accelerator.chargeSound), "acceleratorCharge")
		assert.equal(sounds.name(accelerator.launchSound), "acceleratorLaunch")
		assert.equal(sounds.name(accelerator.constructSound), "acceleratorConstruct")
		assert.equal(accelerator.launchDuration, 120)
		assert.equal(accelerator.chargeDuration, 220)
		assert.equal(accelerator.buildDuration, 120)
		assert.truthy(rawequal(accelerator.landZoomInterp, Interp.pow4In))
		assert.truthy(rawequal(accelerator.chargeZoomInterp, accelerator.landZoomInterp), "one interp in both fields")
		assert.equal(accelerator.landZoomFrom, f32(0.02))
		assert.equal(accelerator.landZoomTo, 4)
		assert.equal(accelerator.chargeZoomTo, 5)
		assert.equal(accelerator.chargeRings, 4)
		assert.equal(accelerator.ringRadBase, 60)
		assert.equal(accelerator.ringRadSpacing, 25)
		assert.equal(accelerator.ringRadPow, f32(1.6))
		assert.equal(accelerator.ringStroke, 3)
		assert.equal(accelerator.ringSpeedup, f32(1.4))
		assert.equal(accelerator.chargeRingMerge, 2)
		assert.equal(accelerator.ringArrowRad, 3)
		assert.equal(accelerator.ringHandleTilt, f32(0.8))
		assert.equal(accelerator.ringHandleLen, 30)
		assert.truthy(rawequal(accelerator.ringColor, Pal.accent))
		assert.equal(accelerator.launchLightning, 20)
		assert.truthy(rawequal(accelerator.lightningColor, Pal.accent))
		assert.equal(accelerator.lightningDamage, 40)
		assert.equal(accelerator.lightningOffset, 24)
		assert.equal(accelerator.lightningLengthMin, 5)
		assert.equal(accelerator.lightningLengthMax, 25)
		assert.equal(accelerator.lightningLaunchChance, 0.8)
		assert.equal(#accelerator.capacities, 0)
		assert.equal(accelerator.update, true)
		assert.equal(accelerator.solid, true)
		assert.equal(accelerator.hasItems, true)
		assert.equal(accelerator.hasPower, true)
		assert.equal(accelerator.itemCapacity, 8000, "the constructor's, before init sizes it")
		assert.equal(accelerator.configurable, true)
		assert.equal(accelerator.emitLight, true)
		assert.equal(accelerator.lightRadius, 70)
		assert.truthy(rawequal(accelerator.lightColor, Pal.accent))
		assert.equal(accelerator:outputsItems(), false)
	end,

	["Accelerator init sizes its hold from the launch block's requirements"] = function()
		build()
		local accelerator = Accelerator.new("acceleratorish")
		accelerator.launchBlock = {
			requirements = { ItemStack.new(Items.copper, 10), ItemStack.new(Items.lead, 5) },
		}
		accelerator:setBars()
		assert.equal(accelerator.barMap:containsKey("powerBufferRequirement"), false, "no buffer, no bar")
		accelerator.powerBufferRequirement = 100
		accelerator:setBars()
		assert.equal(accelerator.barMap:containsKey("powerBufferRequirement"), true)
		accelerator:init()

		assert.equal(accelerator.itemCapacity, 15, "the requirements' sum, replacing the constructor's 8000")
		assert.equal(#accelerator.capacities, Vars.content:items().size, "one slot a item")
		assert.equal(accelerator.capacities[Items.copper.id + 1], 10)
		assert.equal(accelerator.capacities[Items.lead.id + 1], 5)
		assert.equal(accelerator.capacities[Items.coal.id + 1], 0, "every other item takes none")

		assert.equal(accelerator.consumeBuilder.size, 1)
		local consumer = accelerator.consumeBuilder:get(0)
		assert.truthy(ConsumeItems.instanceOf(consumer))
		assert.truthy(
			rawequal(consumer.items, accelerator.launchBlock.requirements),
			"upstream's consumer holds the requirements themselves"
		)
		assert.equal(accelerator.barMap:containsKey("powerBufferRequirement"), true, "setBars ran in init")

		-- The content capacity check copies capacities out to the new item count.
		accelerator:checkContentArrayCapacity(#accelerator.capacities + 3, Vars.content:liquids().size)
		assert.equal(#accelerator.capacities, Vars.content:items().size + 3)
		assert.equal(accelerator.capacities[Items.copper.id + 1], 10, "kept over the copy")
		assert.equal(accelerator.capacities[#accelerator.capacities], 0, "the new slots are zero")
		accelerator:checkContentArrayCapacity(Items.lead.id + 1, Vars.content:liquids().size)
		assert.equal(#accelerator.capacities, Items.lead.id + 1, "and a smaller count trims it")
		assert.equal(accelerator.capacities[Items.lead.id + 1], 5)

		local unbuffered = Accelerator.new("acceleratorish-two")
		unbuffered:setBars()
		assert.equal(unbuffered.barMap:containsKey("powerBufferRequirement"), false, "no bar without a requirement")
	end,

	["each pad's setStats adds Java's entries"] = function()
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
		local launch = statBlock(LaunchPad.new("statshape-launch-pad"))
		launch.launchTime = 60
		byName.launchPad = launch
		local landing = statBlock(LandingPad.new("statshape-landing-pad"))
		landing.cooldownTime = 150
		landing.arrivalDuration = 150
		byName.landingPad = landing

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
		assert.equal(seen, 2, "every Java campaign case replayed")
	end,

	["every campaign block is upstream's after a content build"] = function()
		parity.build()
		-- Every type but block, whose campaign blocks this test holds to the dump.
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
			["mindustry.world.blocks.campaign.Accelerator"] = true,
			["mindustry.world.blocks.campaign.LandingPad"] = true,
			["mindustry.world.blocks.campaign.LaunchPad"] = true,
		}
		local mismatches, compared = parity.mismatches(skip)
		assert.truthy(compared > 0, "it compares the blocks")
		local wrong = {}
		for _, mismatch in mismatches do
			if ours[mismatch.class] then
				-- The check expects the tech trees' planets; a block in no tree gets its planet
				-- from Block.postInit instead, and is held to the dump below (PowerBlocks.spec).
				if mismatch.field ~= "shownPlanets" then
					table.insert(wrong, `{mismatch.ref}: {mismatch.why}`)
				end
			end
		end
		assert.equal(#wrong, 0, table.concat(wrong, "\n"))

		-- By hand: the classes are the ported ones, each block's shownPlanets is Java's, and
		-- init's wiring is real: the accelerator's hold is core-nucleus' bill, and the
		-- landing pad's consumer takes its Blocks amount of water, unupdated.
		local content = Vars.content
		assert.truthy(LaunchPad.instanceOf(content:block("launch-pad")))
		assert.truthy(LaunchPad.instanceOf(content:block("advanced-launch-pad")))
		assert.truthy(LandingPad.instanceOf(content:block("landing-pad")))
		assert.truthy(Accelerator.instanceOf(content:block("interplanetary-accelerator")))
		local accelerator = content:block("interplanetary-accelerator") :: any
		assert.equal(accelerator.itemCapacity, initializedBlock("interplanetary-accelerator").itemCapacity)
		assert.equal(
			parity.compare(initializedBlock("interplanetary-accelerator").capacities, accelerator.capacities),
			nil,
			"its capacities are Java's"
		)
		local landing = content:block("landing-pad") :: any
		assert.equal(landing.consumeBuilder.size, 1)
		local consumer = landing.consumeBuilder:get(0)
		assert.truthy(ConsumeLiquid.instanceOf(consumer))
		assert.equal(consumer.amount, initializedBlock("landing-pad").consumeBuilder[1].amount)
		assert.equal(consumer.update, false)
		assert.equal((content:block("launch-pad") :: any):outputsItems(), false)
		assert.equal(landing:outputsItems(), true)
		local names = {
			"launch-pad",
			"advanced-launch-pad",
			"landing-pad",
			"interplanetary-accelerator",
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
}
