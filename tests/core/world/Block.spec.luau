--!strict
-- Rodustry: original file (GPL-3.0).
-- Block (src/core/world/Block.luau) against Block.java: the data-only surface and the power, liquid and item
-- consumers. A path that needs a world errors without one.

local LAccess = require("../../../src/core/logic/LAccess")
local Senseable = require("../../../src/core/logic/Senseable")
local assert = require("../../assert")
local json = require("../../../tools/json")
local fs = require("@lune/fs")
local drawcases = require("../../drawcases")
local drawn = require("../../drawn")
local Attribute = require("../../../src/core/world/meta/Attribute")
local Block = require("../../../src/core/world/Block")
local BlockFlag = require("../../../src/core/world/meta/BlockFlag")
local BlockGroup = require("../../../src/core/world/meta/BlockGroup")
local BuildVisibility = require("../../../src/core/world/meta/BuildVisibility")
local Building = require("../../../src/core/entities/Building")
local CacheLayer = require("../../../src/core/graphics/CacheLayer")
local Category = require("../../../src/core/type/Category")
local Color = require("../../../src/core/arc/graphics/Color")
local Consume = require("../../../src/core/world/consumers/Consume")
local ConsumeCoolant = require("../../../src/core/world/consumers/ConsumeCoolant")
local ConsumeItems = require("../../../src/core/world/consumers/ConsumeItems")
local ConsumeLiquid = require("../../../src/core/world/consumers/ConsumeLiquid")
local ConsumeLiquids = require("../../../src/core/world/consumers/ConsumeLiquids")
local ConsumePower = require("../../../src/core/world/consumers/ConsumePower")
local ConsumePowerCondition = require("../../../src/core/world/consumers/ConsumePowerCondition")
local ConsumePowerDynamic = require("../../../src/core/world/consumers/ConsumePowerDynamic")
local ContentType = require("../../../src/core/ctype/ContentType")
local Env = require("../../../src/core/world/meta/Env")
local InputHandler = require("../../../src/core/input/InputHandler")
local Item = require("../../../src/core/type/Item")
local Planet = require("../../../src/core/type/Planet")
local ItemStack = require("../../../src/core/type/ItemStack")
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local Rect = require("../../../src/core/arc/math/geom/Rect")
local Seq = require("../../../src/core/arc/struct/Seq")
local TargetPriority = require("../../../src/core/entities/TargetPriority")
local Team = require("../../../src/core/game/Team")
local BuildPlan = require("../../../src/core/entities/units/BuildPlan")
local Core = require("../../../src/core/arc/Core")
local Draw = require("../../../src/core/arc/graphics/g2d/Draw")
local Num = require("../../../src/core/java/Num")
local sounds = require("../../sounds")
local Tile = require("../../../src/core/world/Tile")
local Time = require("../../../src/core/arc/util/Time")
local Sprites = require("../../../src/view/Sprites")
local Vars = require("../../../src/core/Vars")

-- Runs fn with a fresh loader and state, then puts the old ones back.
local function withWorld(fn: () -> ())
	local oldState, oldContent = Vars.state, Vars.content
	Vars.init()
	local ok, err = pcall(fn)
	Vars.state, Vars.content = oldState, oldContent
	if not ok then
		error(err, 0)
	end
end

local function withTilesize(fn: () -> ())
	local V: any = Vars
	local old = V.tilesize
	V.tilesize = 8
	local ok, err = pcall(function()
		withWorld(fn)
	end)
	V.tilesize = old
	if not ok then
		error(err, 0)
	end
end

local nextName = 0
local function newBlock(): any
	nextName += 1
	return Block.new(`test-block-{nextName}`)
end

return {
	["the constructor sets Java's field initializers, in its order"] = function()
		withWorld(function()
			CacheLayer.init()
			local Fx = require("../../../src/core/content/Fx")
			local block = newBlock()
			assert.equal(block.id, 0)
			assert.truthy(string.find(block.name, "^test%-block%-%d+$") ~= nil, block.name)
			assert.equal(block.hasItems, false)
			assert.equal(block.hasLiquids, false)
			assert.equal(block.hasPower, false)
			assert.equal(block.outputsLiquid, false)
			assert.equal(block.consumesPower, true)
			assert.equal(block.outputsPower, false)
			assert.equal(block.itemCapacity, 10)
			assert.equal(block.liquidCapacity, -1)
			assert.equal(block.liquidPressure, 1)
			assert.equal(block.outputFacing, true)
			assert.equal(block.displayFlow, true)
			assert.equal(block.inEditor, true)
			assert.equal(block.unloadable, true)
			assert.equal(block.rotateDraw, true)
			assert.equal(block.lockRotation, true)
			assert.equal(block.drawArrow, true)
			assert.equal(block.drawTeamOverlay, true)
			assert.equal(block.rebuildable, true)
			assert.equal(block.placeablePlayer, true)
			assert.equal(block.placeableOn, true)
			assert.equal(block.squareSprite, true)
			assert.equal(block.enableDrawStatus, true)
			assert.equal(block.drawDisabled, true)
			assert.equal(block.autoResetEnabled, true)
			assert.equal(block.updateInUnits, true)
			assert.equal(block.canPickup, true)
			assert.equal(block.useColor, true)
			assert.equal(block.itemDrop, nil)
			assert.equal(block.attributes:get(Attribute.heat), 0)
			assert.equal(block.scaledHealth, -1)
			assert.equal(block.health, -1)
			assert.equal(block.baseShake, 3)
			assert.equal(block.destroyBulletSameTeam, false)
			assert.equal(block.size, 1)
			assert.equal(block.offset, 0)
			assert.equal(block.sizeOffset, 0)
			assert.equal(block.clipSize, -1)
			assert.equal(block.placeOverlapRange, 50)
			assert.equal(block.crushDamageMultiplier, 1)
			-- timers++ runs as the initializer assigns timerDump, as Java's does.
			assert.equal(block.timers, 1)
			assert.equal(block.timerDump, 0)
			assert.equal(block.cacheLayer, CacheLayer.normal)
			assert.equal(block.drawDynamic, true)
			assert.equal(block.drawCached, false)
			assert.equal(block.fillsTile, true)
			assert.equal(block.replaceable, true)
			assert.equal(block.group, BlockGroup.none)
			assert.equal(block.flags:contains(BlockFlag.core), false)
			assert.equal(block.priority, TargetPriority.base)
			assert.equal(block.category, Category.distribution)
			assert.equal(block.buildTime, -1)
			assert.equal(block.buildVisibility, BuildVisibility.hidden)
			assert.equal(block.buildCostMultiplier, 1)
			assert.equal(block.placeEffect, Fx.placeBlock)
			assert.equal(block.breakEffect, Fx.breakBlock)
			assert.equal(block.destroyEffect, Fx.dynamicExplosion)
			assert.equal(block.researchCostMultiplier, 1)
			assert.equal(block.forceTeam, nil)
			assert.equal(block.maxConsecutive, 2)
			assert.equal(block.quickRotate, true)
			assert.equal(block.allowDerelictRepair, true)
			assert.equal(block.subclass, Block)
			assert.equal(block.buildType ~= nil, true)
			assert.equal(block.configurations:isEmpty(), true)
			assert.equal(#block.consumers, 0)
			assert.equal(block.hasConsumers, false)
			assert.equal(block.dumpTime, 5)
			assert.equal(block.selectionSize, 28)
			assert.equal(block:getContentType(), ContentType.block)
		end)
	end,

	["colors and light copy Java's defaults"] = function()
		withWorld(function()
			local block = newBlock()
			assert.equal(block.mapColor:rgba(), Color.new(0, 0, 0, 1):rgba())
			assert.equal(block.lightColor:rgba(), Color.white:rgba())
			assert.equal(block.outlineColor:rgba(), Color.valueOf("404049"):rgba())
			assert.equal(block.emitLight, false)
			assert.equal(block.obstructsLight, true)
			assert.equal(block.lightRadius, 60)
			assert.equal(block.fogRadius, -1)
			assert.equal(sounds.name(block.ambientSound), "none")
			-- Java's 0.05f, not the double 0.05.
			assert.equal(block.ambientSoundVolume, 0.05000000074505806)
			assert.equal(block.albedo, 0)
		end)
	end,

	["initBuilding records the class, and a block without a building class makes a plain Building"] = function()
		withWorld(function()
			local block = newBlock()
			assert.equal(block.subclass, Block)
			local building = block:newBuilding()
			assert.equal(getmetatable(building), Building)
			assert.equal(building.block, nil, "create sets the block, as Java's does")
			assert.truthy(block:newBuilding() ~= building, "each call makes a new one")
			local Child = setmetatable({}, Block)
			Child.__index = Child
			local child = setmetatable({}, Child)
			nextName += 1
			Block.construct(child, `test-child-{nextName}`)
			assert.equal(child.subclass, Child)
			assert.equal(getmetatable(child:newBuilding()), Building)
		end)
	end,

	["newBuilding makes the nearest building class up the block's class chain"] = function()
		withWorld(function()
			local made: { any } = {}
			local Parent = setmetatable({}, Block) :: any
			Parent.__index = Parent
			local ParentBuild = setmetatable({}, Building) :: any
			ParentBuild.__index = ParentBuild
			Parent.buildClass = ParentBuild
			function ParentBuild.construct(self: any, block: any)
				Building.construct(self, block)
				self.warmupField = 0
				table.insert(made, block)
			end
			function ParentBuild.moduleBitmask(_self: any): number
				return 77
			end

			local Child = setmetatable({}, Parent) :: any
			Child.__index = Child
			local GrandChild = setmetatable({}, Child) :: any
			GrandChild.__index = GrandChild
			local GrandChildBuild = setmetatable({}, ParentBuild) :: any
			GrandChildBuild.__index = GrandChildBuild
			GrandChild.buildClass = GrandChildBuild

			local function make(class: any): any
				nextName += 1
				local block = setmetatable({}, class) :: any
				Block.construct(block, `test-build-{nextName}`)
				return block
			end

			local child = make(Child)
			local building = child:newBuilding()
			assert.equal(getmetatable(building), ParentBuild, "a class without one takes its superclass's")
			assert.equal(made[1], child, "construct gets the outer block")
			assert.equal(building.warmupField, 0)
			assert.equal(building.timeScale, 1, "Building's own fields are set")
			assert.equal(building:moduleBitmask(), 77)
			assert.truthy(Building.instanceOf(building, ParentBuild))
			assert.truthy(Building.instanceOf(building))
			assert.truthy(not Building.instanceOf(building, GrandChildBuild))

			local grand = make(GrandChild):newBuilding()
			assert.equal(getmetatable(grand), GrandChildBuild)
			assert.equal(grand.warmupField, 0, "an inherited construct runs")
			assert.truthy(Building.instanceOf(grand, ParentBuild))
			assert.truthy(not Building.instanceOf(child))
			assert.truthy(not Building.instanceOf(nil))
		end)
	end,

	["canReplace follows Java's truth table"] = function()
		withWorld(function()
			local a = newBlock()
			local b = newBlock()
			-- another block that always replaces is replaced
			b.alwaysReplace = true
			assert.equal(a:canReplace(b), true)
			b.alwaysReplace = false
			-- a privileged other is never replaced
			b.privileged = true
			assert.equal(a:canReplace(b), false)
			b.privileged = false
			-- an unreplaceable other is never replaced
			b.replaceable = false
			assert.equal(a:canReplace(b), false)
			b.replaceable = true
			-- the same block without rotation is not replaced
			assert.equal(a:canReplace(a), false)
			-- the same block with rotation and quick rotate is
			a.rotate = true
			assert.equal(a:canReplace(a), true)
			a.rotate = false
			-- blocks in no group never replace each other
			assert.equal(a:canReplace(b), false)
			-- blocks in the same group do
			a.group = BlockGroup.walls
			b.group = BlockGroup.walls
			assert.equal(a:canReplace(b), true)
			-- a bigger block of the same class replaces the smaller
			local big = newBlock()
			big.group = BlockGroup.walls
			big.size = 2
			assert.equal(big:canReplace(b), true)
			-- a smaller one does not
			assert.equal(b:canReplace(big), false)
			-- different groups never replace, whatever the size
			big.group = BlockGroup.turrets
			assert.equal(big:canReplace(b), false)
		end)
	end,

	["supportsEnv checks the enabled, disabled and required masks"] = function()
		withWorld(function()
			local block = newBlock()
			assert.equal(block:supportsEnv(Env.terrestrial), true)
			assert.equal(block:supportsEnv(Env.space), false)
			block.envDisabled = Env.space
			assert.equal(block:supportsEnv(bit32.bor(Env.terrestrial, Env.space)), false)
			block.envDisabled = 0
			block.envRequired = Env.oxygen
			assert.equal(block:supportsEnv(Env.terrestrial), false)
			assert.equal(block:supportsEnv(bit32.bor(Env.terrestrial, Env.space)), false)
			block.envEnabled = bit32.bor(Env.terrestrial, Env.oxygen)
			assert.equal(block:supportsEnv(bit32.bor(Env.terrestrial, Env.oxygen)), true)
		end)
	end,

	["the simple predicates read their fields"] = function()
		withWorld(function()
			local block = newBlock()
			assert.equal(block:outputsItems(), false)
			assert.equal(block:canPlaceOn(nil, nil, 0), true)
			assert.equal(block:canBreak(nil), true)
			assert.equal(block:hasBuilding(), false)
			assert.equal(block:synthetic(), false)
			assert.equal(block:isMultiblock(), false)
			assert.equal(block:isAccessible(), false)
			assert.equal(block:logicVisible(), false)
			assert.equal(block:displayShadow(nil), true)
			assert.equal(block:minimapColor(nil), 0)
			assert.equal(block:getColor(nil), block.mapColor)
			assert.equal(block:rotatedOutput(0, 0), false)
			block.rotate = true
			assert.equal(block:rotatedOutput(0, 0), true)
			block.update = true
			assert.equal(block:synthetic(), true)
			assert.equal(block:hasBuilding(), true)
			block.destructible = true
			block.update = false
			assert.equal(block:synthetic(), true)
			block.size = 3
			assert.equal(block:isMultiblock(), true)
			block.hasItems = true
			assert.equal(block:isAccessible(), true)
			block.buildVisibility = BuildVisibility.shown
			assert.equal(block:logicVisible(), true)
			block.hasShadow = false
			assert.equal(block:displayShadow(nil), false)
		end)
	end,

	["isDarkened needs solidity without synthesis, or force dark"] = function()
		withWorld(function()
			local block = newBlock()
			assert.equal(block:isDarkened(nil), false)
			block.solid = true
			assert.equal(block:isDarkened(nil), true)
			block.update = true
			assert.equal(block:isDarkened(nil), false)
			block.update = false
			block.forceDark = true
			assert.equal(block:isDarkened(nil), true)
		end)
	end,

	["nearbySide finds the index-th side outside the block"] = function()
		withWorld(function()
			local block = newBlock()
			local out = Point2.new()
			block:nearbySide(10, 20, 0, 0, out)
			assert.equal({ out.x, out.y }, { 11, 20 })
			block:nearbySide(10, 20, 1, 2, out)
			assert.equal({ out.x, out.y }, { 12, 21 })
			block:nearbySide(10, 20, 2, 1, out)
			assert.equal({ out.x, out.y }, { 9, 21 })
			block:nearbySide(10, 20, 3, 0, out)
			assert.equal({ out.x, out.y }, { 10, 19 })
			block.size = 3
			block:nearbySide(10, 20, 0, 0, out)
			assert.equal({ out.x, out.y }, { 12, 19 })
			block:nearbySide(10, 20, 2, 2, out)
			assert.equal({ out.x, out.y }, { 8, 21 })
		end)
	end,

	["iterateTaken visits every taken tile, or just the one"] = function()
		withWorld(function()
			local block = newBlock()
			local visited = {}
			block:iterateTaken(5, 5, function(x, y)
				table.insert(visited, { x, y })
			end)
			assert.equal(visited, { { 5, 5 } })
			block.size = 2
			visited = {}
			block:iterateTaken(5, 5, function(x, y)
				table.insert(visited, { x, y })
			end)
			assert.equal(visited, { { 5, 5 }, { 5, 6 }, { 6, 5 }, { 6, 6 } })
			block.size = 3
			visited = {}
			block:iterateTaken(5, 5, function(x, y)
				table.insert(visited, { x, y })
			end)
			assert.equal(#visited, 9)
			assert.equal(visited[1], { 4, 4 })
			assert.equal(visited[9], { 6, 6 })
		end)
	end,

	["planRotation locks unrotatable blocks, and flipRotation mirrors Java's"] = function()
		withWorld(function()
			local block = newBlock()
			assert.equal(block:planRotation(3), 0)
			block.rotate = true
			assert.equal(block:planRotation(3), 3)
			local plain = newBlock()
			local req = { rotation = 1 }
			plain:flipRotation(req, false)
			assert.equal(req.rotation, 0)
			req.rotation = 1
			plain:flipRotation(req, true)
			assert.equal(req.rotation, 1)
			plain.invertFlip = true
			plain:flipRotation(req, true)
			assert.equal(req.rotation, 0)
		end)
	end,

	["setupRequirements sorts by item id and defaults to shown"] = function()
		withWorld(function()
			local block = newBlock()
			local stacks = {
				{ item = { id = 3 }, amount = 1 },
				{ item = { id = 1 }, amount = 2 },
				{ item = { id = 2 }, amount = 3 },
			}
			block:setupRequirements(Category.production, stacks)
			assert.equal(block.category, Category.production)
			assert.equal(block.buildVisibility, BuildVisibility.shown)
			assert.equal(stacks[1].item.id, 1)
			assert.equal(stacks[2].item.id, 2)
			assert.equal(stacks[3].item.id, 3)
			block:setupRequirements(Category.units, BuildVisibility.editorOnly, stacks)
			assert.equal(block.buildVisibility, BuildVisibility.editorOnly)
			block:setRequirementsBool(Category.turret, stacks, true)
			assert.equal(block.category, Category.turret)
			assert.equal(block.buildVisibility, BuildVisibility.shown)
			assert.equal(block.alwaysUnlocked, true)
		end)
	end,

	["bars store their functions by name"] = function()
		withWorld(function()
			local block = newBlock()
			local fn = function()
				return 1
			end
			block:addBar("custom", fn)
			assert.equal(block.barMap:get("custom"), fn)
			block:removeBar("custom")
			assert.equal(block.barMap:get("custom"), nil)
			block:setBars()
			assert.truthy(block.barMap:get("health") ~= nil)
			block:addLiquidBar({ name = "water" })
			assert.truthy(block.barMap:get("liquid-water") ~= nil)
			block:addLiquidBarFunc(function()
				return nil
			end)
			assert.truthy(block.barMap:get("liquid") ~= nil)
			block.unitCapModifier = 1
			block:setBars()
			assert.equal(block.stats.dirty, true, "setBars states the unit cap")
		end)
	end,

	["config handlers register by class, and sense the configuration"] = function()
		withWorld(function()
			local block = newBlock()
			assert.equal(block:configSenseable(), false)
			assert.equal(block:nextConfig(), nil)
			local fn = function() end
			block:config(Item, fn)
			assert.equal(block:configSenseable(), true)
			assert.equal(block.configurations:get(Item), fn)
			block:configClear(function() end)
			assert.truthy(block.configurations:get(Block.VOID) ~= nil)
			block.saveConfig = true
			block.lastConfig = 7
			assert.equal(block:nextConfig(), 7)
			-- the loader is empty, so the item and liquid lists add nothing
			local options = Seq.new()
			block:getPlanConfigs(options)
			assert.equal(options.size, 0)
		end)
	end,

	["consumers read the empty builder, and error paths name their cause"] = function()
		withWorld(function()
			local block = newBlock()
			assert.equal(
				block:findConsumer(function()
					return true
				end),
				nil
			)
			assert.equal(block:hasConsumer({}), false)
			block:removeConsumer({})
			local options = Seq.new()
			block:removeConsumers(function()
				return true
			end)
			assert.equal(options.size, 0)
			block.consumers = { {} }
			assert.errors(function()
				block:removeConsumer({})
			end, "IllegalStateException")
			local liquids = block:consumeLiquids({})
			assert.truthy(ConsumeLiquids.instanceOf(liquids))
			assert.equal(#liquids.liquids, 0)
			local items = block:consumeItems({})
			assert.truthy(ConsumeItems.instanceOf(items))
			assert.equal(#items.items, 0)
			local one = block:consumeItem(nil)
			assert.truthy(ConsumeItems.instanceOf(one))
			assert.equal(#one.items, 1, "consumeItem(item) is one stack")
			assert.equal(one.items[1].amount, 1, "of one by default")
			local three = block:consumeItem(nil, 3)
			assert.equal(three.items[1].amount, 3)
			assert.equal(block.consumeBuilder.size, 4, "every builder joined the builder")
		end)
	end,

	["afterPatch sets the offset grid and clears the bars"] = function()
		withTilesize(function()
			local one = newBlock()
			one.barMap:put("stale", function()
				return nil
			end)
			one:afterPatch()
			assert.equal(one.offset, 0)
			assert.equal(one.sizeOffset, 0)
			assert.equal(one.barMap:get("stale"), nil)
			assert.truthy(one.barMap:get("health") ~= nil)
			assert.equal(#one.itemFilter, 0)
			local two = newBlock()
			two.size = 2
			two:afterPatch()
			assert.equal(two.offset, 4)
			assert.equal(two.sizeOffset, 0)
			local three = newBlock()
			three.size = 3
			three:afterPatch()
			assert.equal(three.offset, 0)
			assert.equal(three.sizeOffset, -1)
			local busy = newBlock()
			busy.consumeBuilder:add({})
			assert.errors(function()
				busy:afterPatch()
			end, "not yet ported (consumers)")
		end)
	end,

	["the geometry reads Vars.tilesize"] = function()
		withWorld(function()
			local V: any = Vars
			assert.equal(V.tilesize, 8)
			local block = newBlock()
			block:afterPatch()
			assert.equal(block.offset, 0)
			assert.equal(block.sizeOffset, 0)
			local rect = Rect.new()
			assert.equal(block:bounds(0, 0, rect), rect)
			assert.equal(rect.width, 8)
			assert.equal(rect.height, 8)
			assert.equal(rect.x, -4)
			assert.equal(rect.y, -4)
			block:updateClipRadius(1)
			assert.equal(block.clipSize, 10)
		end)
	end,

	["bounds and updateClipRadius follow Java's arithmetic"] = function()
		withTilesize(function()
			local block = newBlock()
			local rect = block:bounds(0, 0, Rect.new())
			assert.equal({ rect.x, rect.y, rect.width, rect.height }, { -4, -4, 8, 8 })
			block:updateClipRadius(10)
			assert.equal(block.clipSize, 28)
			block:updateClipRadius(1)
			assert.equal(block.clipSize, 28)
		end)
	end,

	["init fills Java's defaults, with health 40 for bare blocks"] = function()
		withTilesize(function()
			CacheLayer.init()
			local block = newBlock()
			block:init()
			assert.equal(block.health, 40)
			assert.equal(block.buildTime, 20)
			assert.equal(block.liquidCapacity, 10)
			assert.equal(block.clipSize, 8)
			assert.equal(block.lightClipSize, 8)
			assert.equal(block.offset, 0)
			assert.equal(block.sizeOffset, 0)
			assert.equal(#block.itemFilter, 0)
			assert.equal(#block.liquidFilter, 0)
			assert.equal(#block.consumers, 0)
			assert.equal(block.hasConsumers, false)
			assert.truthy(block.barMap:get("health") ~= nil)
			assert.equal(block.acceptsItems, true)
			assert.equal(block.hideDetails, true)
			assert.equal(block.logicConfigurable, false)
			local shadowed = newBlock()
			shadowed.customShadow = true
			shadowed:init()
			assert.equal(shadowed.hasShadow, false)
			local fogged = newBlock()
			fogged.fogRadius = 2
			fogged.sync = true
			fogged.underBullets = true
			fogged:init()
			assert.equal(fogged.priority, TargetPriority.under)
			assert.equal(fogged.flags:contains(BlockFlag.hasFogRadius), true)
			assert.equal(fogged.flags:contains(BlockFlag.synced), true)
			local lit = newBlock()
			lit.hasLiquids = true
			lit:init()
			assert.equal(lit.emitLight, true)
			assert.equal(lit.lightClipSize, 120)
			local sandbox = newBlock()
			sandbox.buildVisibility = BuildVisibility.sandboxOnly
			sandbox:init()
			assert.equal(sandbox.hideDetails, false)
			local configured = newBlock()
			configured:config(Item, function() end)
			configured:init()
			assert.equal(configured.logicConfigurable, true)
			local buffered = newBlock()
			buffered.consPower = { buffered = true }
			buffered:init()
			assert.equal(buffered.consPower.buffered, false)
			local busy = newBlock()
			busy.consumeBuilder:add({})
			assert.errors(function()
				busy:init()
			end, "not yet ported (consumers)")
		end)
	end,

	["the power consumer builders make one consPower, the last one added"] = function()
		withWorld(function()
			local block = newBlock()
			local direct = block:consumePower(2)
			assert.truthy(ConsumePower.instanceOf(direct))
			assert.equal(direct.usage, 2)
			assert.equal(direct.capacity, 0)
			assert.equal(direct.buffered, false)
			assert.truthy(block.consPower == direct)
			assert.equal(block.consumeBuilder.size, 1)

			local buffered = block:consumePowerBuffered(50)
			assert.equal(buffered.usage, 0)
			assert.equal(buffered.capacity, 50)
			assert.equal(buffered.buffered, true)
			assert.truthy(block.consPower == buffered, "there can only be one power consumer")
			assert.equal(block.consumeBuilder.size, 1, "the direct one was removed")

			local cond = block:consumePowerCond(3, function(_b: any)
				return true
			end)
			assert.truthy(ConsumePowerCondition.instanceOf(cond))
			assert.truthy(block.consPower == cond)

			local dyn = block:consumePowerDynamic(function(_b: any)
				return 4
			end)
			assert.truthy(ConsumePowerDynamic.instanceOf(dyn))
			assert.truthy(block.consPower == dyn)
			assert.equal(block.consumeBuilder.size, 1)

			-- A non-power consumer joins the builder and leaves consPower alone.
			local plain = Consume.new()
			assert.truthy(block:consume(plain) == plain)
			assert.truthy(block.consPower == dyn)
			assert.equal(block.consumeBuilder.size, 2)
			assert.truthy(block:hasConsumer(plain))

			-- Removing every consumer unassigns the power consumer (removeConsumers' ConsumePower check).
			block:removeConsumers(function()
				return true
			end)
			assert.equal(block.consPower, nil)
			assert.equal(block.consumeBuilder.size, 0)
		end)
	end,

	["the liquid consumer builders join the builder, and init applies them"] = function()
		withTilesize(function()
			local liquid: any = { id = 0, name = "waterish" }
			local block = newBlock()
			local one = block:consumeLiquid(liquid, 0.5)
			assert.truthy(ConsumeLiquid.instanceOf(one))
			assert.truthy(one.liquid == liquid)
			assert.equal(one.amount, 0.5)
			local coolant = block:consumeCoolant(2)
			assert.truthy(ConsumeCoolant.instanceOf(coolant))
			assert.equal(coolant.amount, 2)
			assert.equal(coolant.allowLiquid, true, "consumeCoolant(amount)'s chain")
			local gas = block:consumeCoolant(2, false, true)
			assert.equal(gas.allowLiquid, false)
			assert.equal(gas.allowGas, true)
			assert.equal(block.consumeBuilder.size, 3)
			assert.equal(block.consPower, nil)

			block:init()
			assert.equal(#block.consumers, 3)
			assert.equal(block.hasLiquids, true, "ConsumeLiquid.apply ran")
			assert.equal(block.liquidCapacity, 1200, "10 * max(1, 2 * 60), the coolant's rate")
			assert.truthy(block.barMap:get("liquid-waterish") ~= nil, "the consumed liquid's bar")
		end)
	end,

	["reinitializeConsumers resets the consumer state"] = function()
		withTilesize(function()
			local block = newBlock()
			block:init()
			block.consumers = { {} }
			block.consPower = {}
			block:reinitializeConsumers()
			assert.equal(#block.consumers, 0)
			assert.equal(block.consPower, nil)
			assert.equal(block.hasConsumers, false)
			local busy = newBlock()
			local cons = busy:consumePower(3)
			busy:consume(Consume.new():boost())
			busy:reinitializeConsumers()
			assert.equal(#busy.consumers, 2)
			assert.truthy(busy.consPower == cons, "Structs.find picks the power consumer")
			assert.equal(busy.hasConsumers, true)
			assert.equal(busy.hasPower, true, "ConsumePower.apply ran")
			assert.equal(#busy.optionalConsumers, 1, "the boosted one is optional")
			assert.equal(#busy.nonOptionalConsumers, 1)
			assert.equal(#busy.updateConsumers, 2)
			block.outputsPower = true
			block:reinitializeConsumers()
			assert.equal(block.hasPower, true)
		end)
	end,

	["checkContentArrayCapacity pads the filters, as Java's copyOf does"] = function()
		withTilesize(function()
			local block = newBlock()
			block:init()
			block:checkContentArrayCapacity(3, 2)
			assert.equal(#block.itemFilter, 3)
			assert.equal(#block.liquidFilter, 2)
			block.itemFilter[1] = true
			block:checkContentArrayCapacity(3, 2)
			assert.equal(block.itemFilter[1], true)
		end)
	end,

	["postInit tags the database, and assigns planets from listed requirements"] = function()
		withWorld(function()
			local block = newBlock()
			block:postInit()
			assert.equal(block.databaseTag, "distribution")
			assert.equal(block.databaseCategory, "block")
			local home = Planet.new("listed-home", nil, 1, 1)
			local away = Planet.new("listed-away", nil, 1, 1)
			local item = Item.new("listed-item")
			item.shownPlanets:add(away)
			local listed = newBlock()
			listed.requirements = { { item = item, amount = 1 } }
			listed:postInit()
			assert.equal(listed.shownPlanets:contains(away), true, "every requirement item is on it")
			assert.equal(listed.shownPlanets:contains(home), false, "the item is not shown there")
			local unlisted = Item.new("unlisted-item")
			local everywhere = newBlock()
			everywhere.requirements = { { item = unlisted, amount = 1 } }
			everywhere:postInit()
			assert.equal(everywhere.shownPlanets:contains(home), true, "an item with no planets is on all")
		end)
	end,

	["researchRequirements returns the override, then computes from ItemStack"] = function()
		withWorld(function()
			local block = newBlock()
			local override = { { item = { id = 1 }, amount = 2 } }
			block.researchCost = override
			assert.equal(block:researchRequirements(), override)
			block.researchCost = nil
			assert.equal(block:researchRequirements(), {})
			block.researchCostMultiplier = 0
			assert.equal(block:researchRequirements(), ItemStack.empty)
		end)
	end,

	["requirements, filters and plans read real items"] = function()
		local oldState, oldContent = Vars.state, Vars.content
		local V: any = Vars
		local oldTilesize = V.tilesize
		local ok, err = pcall(function()
			Vars.init()
			V.tilesize = 8
			Vars.content:createBaseContent()
			local Items = require("../../../src/core/content/Items")
			local block = Block.new("content-block")
			block.requirements = {
				{ item = Items.copper, amount = 10 },
				{ item = Items.thorium, amount = 5 },
			}
			block:init()
			assert.equal(block.health, 45)
			assert.equal(block.buildTime, 10.5)
			assert.equal(#block.itemFilter, Vars.content:items().size)
			local seen = {}
			block:getDependencies(function(content)
				table.insert(seen, content)
			end)
			assert.equal(seen, { Items.copper, Items.thorium })
			assert.equal(block:consumesItem(Items.copper), false)
			assert.errors(function()
				block:consumesItem({ id = 99999 })
			end, "ArrayIndexOutOfBounds")
			block:config(Item, function() end)
			local options = Seq.new()
			block:getPlanConfigs(options)
			assert.equal(options.size, Vars.content:items().size)
		end)
		Vars.state, Vars.content = oldState, oldContent
		V.tilesize = oldTilesize
		if not ok then
			error(err, 0)
		end
	end,

	["isHidden, isBanned, isVisible and isPlaceable read the Rules fields"] = function()
		withWorld(function()
			local block = newBlock()
			assert.equal(block:isHidden(), true)
			assert.equal(block:isBanned(), false)
			assert.equal(block:isVisible(), false)
			assert.equal(block:isPlaceable(), false)
			block.buildVisibility = BuildVisibility.shown
			assert.equal(block:isHidden(), false)
			assert.equal(block:isVisible(), true)
			assert.equal(block:isPlaceable(), true)
			assert.equal(block:isOverPlacementLimit(Team.crux), false, "no limit set")
			Vars.state.rules.blockLimits:put(block, 1)
			assert.equal(block:isOverPlacementLimit(Team.crux), false, "none placed yet")
			Vars.state.teams:get(Team.crux):getBuildings(block):add({})
			assert.equal(block:isOverPlacementLimit(Team.crux), true, "at the limit")
			Vars.state.rules.editor = true
			assert.equal(block:isOverPlacementLimit(Team.crux), false, "the editor ignores limits")
			Vars.state.rules.editor = false
			Vars.state.rules.waves = true
			assert.equal(block:isOverPlacementLimit(Team.crux), false, "an AI team ignores limits")
		end)
	end,

	["the world, Tile, Team and plans paths error by name"] = function()
		withWorld(function()
			local block = newBlock()
			assert.equal(block:sumAttribute(nil, 0, 0), 0)
			assert.errors(function()
				block:sumAttribute(Attribute.heat, 0, 0)
			end, "Vars.world isn't set")
			assert.errors(function()
				block:percentSolid(0, 0)
			end, "Vars.world isn't set")
			assert.equal(block:getDisplayName({}), block.localizedName)
			block.uiIcon = "icon"
			assert.equal(block:getDisplayIcon({}), "icon")
			local shown: any = {
				getDisplayName = function()
					return "its own"
				end,
				getDisplayIcon = function()
					return "its icon"
				end,
			}
			assert.equal(block:getDisplayName({ build = shown }), "its own", "a building has the say")
			assert.equal(block:getDisplayIcon({ build = shown }), "its icon")
			assert.equal(#block:getEdges(), 4, "a size-1 block's edges are Edges' ring")
			assert.equal(#block:getInsideEdges(), 4)
			-- Only InputHandler's QueryEachable finds, in a square a tile wide unless told. LiquidDraws.spec holds what
			-- it finds to Java's.
			local none: any = function(): boolean
				return false
			end
			assert.equal(Block.findPlan(nil, 0, 0, none), nil, "no list")
			assert.equal(Block.findPlan(Seq.with({ x = 0, y = 0 }), 0, 0, none), nil, "a list that can't find")
			local query: any = setmetatable({}, InputHandler.QueryEachable)
			function query.find(_self: any, x: number, y: number, size: number, check: any): any
				return { x, y, size, check }
			end
			assert.equal(Block.findPlan(query, 2, 3, none), { 2, 3, 1, none })
			assert.equal(Block.findPlan(query, 2, 3, 5, none), { 2, 3, 5, none })
			assert.equal(
				Block.findPlan(Seq.with({}), 0, 0, function()
					return true
				end),
				nil
			)
			local asked: any = {}
			local tree = InputHandler.QueryEachable.new({
				find = function(_self: any, x: number, y: number, w: number, h: number)
					asked = { x, y, w, h }
					return "a plan"
				end,
			}, {})
			assert.equal(Block.findPlan(tree, 3, 4, function() end), "a plan")
			assert.equal(asked, { 20, 28, 8, 8 })
			assert.equal(Block.findPlan(tree, 3, 4, 2, function() end), "a plan")
			assert.equal(asked, { 16, 24, 16, 16 })
			assert.equal(block:isFloor(), false)
			assert.equal(block:isOverlay(), false)
			assert.equal(block:environmentBuildable(), true, "shown on every planet while the set is empty")
			local home, away = { name = "home" }, { name = "away" }
			block.shownPlanets:add(home)
			Vars.state.rules.planet = away
			assert.equal(block:environmentBuildable(), false, "not shown on the rules' planet")
			Vars.state.rules.planet = home
			assert.equal(block:environmentBuildable(), true)
			Vars.state.rules.planet = nil
			assert.equal(block:environmentBuildable(), true, "no planet set: buildable")
			assert.equal(block:sense(LAccess.size), block.size)
			assert.truthy(block:sense(LAccess.range) ~= block:sense(LAccess.range), "NaN for what a block hasn't")
			assert.equal(block:senseObject(LAccess.name), block.name)
			assert.truthy(rawequal(block:senseObject(LAccess.size), Senseable.noSensed))
		end)
	end,

	["a block's own methods draw what Java's do"] = function()
		withWorld(function()
			Vars.content:createBaseContent()
			Vars.content:init()
			local list = drawn.setupRenderer()
			Core.atlas = Sprites.atlas()
			local globalTime = Time.globalTime
			Time.globalTime = 37.5
			local block: any = newBlock()
			block.fullIcon = Core.atlas:find("router")
			local failures = {}
			for i, case in json.decode(fs.readFile("data/upstream/vectors/blockmethods.json")) do
				block.size = case.size
				block.offset = (case.size + 1) % 2 * Vars.tilesize / 2
				block.region = Core.atlas:find(case.region)
				block.variants = case.variants
				block.variantRegions =
					{ Core.atlas:find("router"), Core.atlas:find("container"), Core.atlas:find("silicon-smelter") }
				block.lightRadius = Num.f32(case.lightRadius)
				block.lightColor = drawcases.color(case.lightColor)
				block.rotate, block.rotateDraw = case.rotate, case.rotateDraw
				local tile: any = Tile.new(case.tile[1], case.tile[2])
				tile.blockField = block
				local plan = BuildPlan.new(case.plan[1], case.plan[2], case.plan[3], block)
				plan.animScale = Num.f32(case.plan[4])
				local calls: { [string]: () -> () } = {
					drawBase = function()
						block:drawBase(tile)
					end,
					drawBaseCached = function()
						block:drawBaseCached(tile)
					end,
					drawEnvironmentLight = function()
						block:drawEnvironmentLight(tile)
						drawn.lights()
					end,
					drawPlace = function()
						block:drawPlace(3, 4, case.rotation, true)
					end,
					drawSideRegion = function()
						block:drawSideRegion(block.region, case.x, case.y, case.rotation)
					end,
					drawOtherPlayerPlan = function()
						block:drawOtherPlayerPlan(plan, Seq.new(), Num.f32(case.alpha))
					end,
					drawPlanConfigCenter = function()
						local water, duo = Vars.content:liquid("water"), Vars.content:block("duo")
						block:drawPlanConfigCenter(plan, Vars.content:item(case.item), "unloader-center")
						block:drawPlanConfigCenter(plan, water, "unloader-center", true)
						block:drawPlanConfigCenter(plan, nil, "unloader-center", true)
						block:drawPlanConfigCenter(plan, nil, "unloader-center")
						block:drawPlanConfigCenter(plan, duo, "unloader-center", true)
					end,
				}
				for name, want in case.drawn do
					list:begin()
					Draw.reset()
					Draw.z(30)
					calls[name]()
					list:finish()
					local why = drawn.difference(list, want)
					if why ~= nil then
						table.insert(failures, `{i} {name}: {why}`)
					end
				end
			end
			Time.globalTime = globalTime
			Draw.z(0)
			drawn.teardownRenderer()
			assert.equal(failures, {})
		end)
	end,

	["blocks without a region for teams have one list of them, and one with a region has its own"] = function()
		withWorld(function()
			local plain, other, painted = newBlock(), newBlock(), newBlock()
			drawn.withAtlas({ `{painted.name}-team`, `{painted.name}-team-crux` }, function()
				for _, block in { plain, painted, other } do
					block:load()
					assert.equal(#block.teamRegions, #Team.all)
				end
				assert.truthy(rawequal(plain.teamRegions, other.teamRegions), "256 times the same region, once")
				for _, team in Team.all do
					assert.truthy(rawequal(plain.teamRegions[team.id + 1], plain.teamRegion))
				end
				assert.equal(painted.teamRegions[Team.crux.id + 1].name, `{painted.name}-team-crux`)
				assert.equal(painted.teamRegions[Team.sharded.id + 1].name, `{painted.name}-team`)
			end)
			-- With other images it is another list.
			local before = plain.teamRegions
			drawn.withAtlas({}, function()
				plain:load()
				assert.truthy(
					not rawequal(before[1], plain.teamRegion),
					"the atlas has a region of its own for what it hasn't"
				)
				assert.truthy(rawequal(plain.teamRegions[1], plain.teamRegion))
			end)
		end)
	end,

	["the regions, icons and colors of a block answer as Java's do"] = function()
		withWorld(function()
			local block = newBlock()
			drawn.withAtlas({ block.name, `{block.name}1`, `{block.name}2`, `{block.name}-team` }, function()
				block:loadIcon()
				block:load()
				assert.equal(block.region.name, block.name)
				assert.equal(block.teamRegion.name, `{block.name}-team`)
				assert.equal(#block.teamRegions, #Team.all)
				assert.equal(drawn.regionNames(block:icons()), { block.name, `{block.name}-team` })
				assert.truthy(rawequal(block:getGeneratedIcons(), block:getGeneratedIcons()), "made once")
				assert.equal(block:makeIconRegions(), {})
				local plan = { block = block }
				assert.truthy(rawequal(block:getPlanRegion(plan, nil), block.fullIcon))
				block.variants = 2
				block:load()
				assert.equal(drawn.regionNames(block:getVariantRegions()), { `{block.name}1`, `{block.name}2` })
				block:resetGeneratedIcons()
				assert.equal(drawn.regionNames(block:getGeneratedIcons()), { `{block.name}1`, `{block.name}-team` })
			end)
			assert.truthy(rawequal(block:getColor(nil), block.mapColor))
			block.minimapColor = function()
				return 0x336699ff
			end
			assert.equal(block:getColor(nil):toString(), "336699ff")
		end)
	end,

	["a block without power has no links to draw, and stats"] = function()
		withWorld(function()
			local block = newBlock()
			-- A block without power has no links to draw. PowerDraws.spec holds one with power to Java's.
			block:drawPotentialLinks(0, 0)
			block:setStats()
			assert.equal(block.stats.useCategories, true, "setStats runs")
		end)
	end,

	["the empty hooks stay empty, and the getters return"] = function()
		withWorld(function()
			local block = newBlock()
			assert.equal(block:onNewPlan(nil), nil)
			assert.equal(block:drawPlanConfig(nil, nil), nil)
			assert.equal(block:drawPlanConfigTop(nil, nil), nil)
			assert.equal(block:getRegionsToOutline(nil), nil)
			assert.equal(block:buildEditorConfig(nil), nil)
			assert.equal(block:onPicked(nil), nil)
			assert.equal(block:blockChanged(nil), nil)
			assert.equal(block:placeBegan(nil, block), nil)
			assert.equal(block:placeEnded(nil, nil, 0, nil), nil)
			assert.equal(block:beforePlaceBegan(nil, block), nil)
			assert.equal(block:editorPicked(nil), nil)
			assert.equal(block:changePlacementPath(nil, 0), nil)
			assert.equal(block:handlePlacementLine(nil), nil)
			assert.equal(block:drawOverlay(0, 0, 0), nil)
			assert.equal(block:getConfig(nil), nil)
			assert.equal(block:getReplacement(nil, nil), block)
			assert.equal(block:resetGeneratedIcons(), nil)
			local config = {}
			assert.equal(block:pointConfig(config, function() end), config)
		end)
	end,
}
