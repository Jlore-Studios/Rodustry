--!strict
-- Rodustry: original file (GPL-3.0).
-- The distribution blocks (src/core/world/blocks/distribution: Conveyor, ArmoredConveyor,
-- StackConveyor, Duct, DuctJunction, DuctRouter, OverflowDuct, StackRouter, Junction,
-- Router, OverflowGate, Sorter, DirectionalUnloader, ItemBridge, BufferedItemBridge,
-- DirectionBridge, DuctBridge, DirectionLiquidBridge and MassDriver) and the interfaces
-- they implement (Autotiler, ControlBlock, RotBlock and ChainedBuilding): their defaults
-- and constructors, the inits that wire the bridge and junction replacements and the clip
-- radii, the live config handlers (an item config keyed by the Item module, a point2 one
-- packed relative to the building), the pure Autotiler reads, each block's setStats held
-- to Java's stats vectors by shape, and the paths that error until the buildings
-- and Placement land, and every distribution block in a
-- content build held to Java's initialized content dump through the content check's
-- compare (tools/content/parity.luau), which "block" pending whole would otherwise skip.
-- That compare also proves the replacements after init: conveyor's are Blocks.junction
-- and Blocks.itemBridge (the bridge conveyor), duct's is Blocks.ductBridge.

local assert = require("../../../../assert")
local json = require("../../../../../tools/json")
local statshape = require("../../../../statshape")
local ArmoredConveyor = require("../../../../../src/core/world/blocks/distribution/ArmoredConveyor")
local Autotiler = require("../../../../../src/core/world/blocks/Autotiler")
local Block = require("../../../../../src/core/world/Block")
local BlockGroup = require("../../../../../src/core/world/meta/BlockGroup")
local BufferedItemBridge = require("../../../../../src/core/world/blocks/distribution/BufferedItemBridge")
local BuildingCacheLayer = require("../../../../../src/core/graphics/BuildingCacheLayer")
local ContentData = require("../../../../../src/core/content/ContentData")
local Core = require("../../../../../src/core/arc/Core")
local ContentType: any = require("../../../../../src/core/ctype/ContentType")
local ControlBlock = require("../../../../../src/core/world/blocks/ControlBlock")
local Conveyor = require("../../../../../src/core/world/blocks/distribution/Conveyor")
local Core = require("../../../../../src/core/arc/Core")
local I18NBundle = require("../../../../../src/core/arc/util/I18NBundle")
local DirectionBridge = require("../../../../../src/core/world/blocks/distribution/DirectionBridge")
local DirectionLiquidBridge = require("../../../../../src/core/world/blocks/distribution/DirectionLiquidBridge")
local DirectionalUnloader = require("../../../../../src/core/world/blocks/distribution/DirectionalUnloader")
local Duct = require("../../../../../src/core/world/blocks/distribution/Duct")
local DuctBridge = require("../../../../../src/core/world/blocks/distribution/DuctBridge")
local DuctJunction = require("../../../../../src/core/world/blocks/distribution/DuctJunction")
local DuctRouter = require("../../../../../src/core/world/blocks/distribution/DuctRouter")
local Env = require("../../../../../src/core/world/meta/Env")
local Fx = require("../../../../../src/core/content/Fx")
local InputHandler = require("../../../../../src/core/input/InputHandler")
local Item = require("../../../../../src/core/type/Item")
local ItemBridge = require("../../../../../src/core/world/blocks/distribution/ItemBridge")
local Junction = require("../../../../../src/core/world/blocks/distribution/Junction")
local MassDriver = require("../../../../../src/core/world/blocks/distribution/MassDriver")
local MassDriverBolt = require("../../../../../src/core/entities/bullet/MassDriverBolt")
local Num = require("../../../../../src/core/java/Num")
local OverflowDuct = require("../../../../../src/core/world/blocks/distribution/OverflowDuct")
local OverflowGate = require("../../../../../src/core/world/blocks/distribution/OverflowGate")
local Pal = require("../../../../../src/core/graphics/Pal")
local Placement = require("../../../../../src/core/input/Placement")
local Point2 = require("../../../../../src/core/arc/math/geom/Point2")
local Pool = require("../../../../../src/core/arc/util/pooling/Pool")
local Router = require("../../../../../src/core/world/blocks/distribution/Router")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local Sorter = require("../../../../../src/core/world/blocks/distribution/Sorter")
local StackConveyor = require("../../../../../src/core/world/blocks/distribution/StackConveyor")
local StackRouter = require("../../../../../src/core/world/blocks/distribution/StackRouter")
local TargetPriority = require("../../../../../src/core/entities/TargetPriority")
local Tile = require("../../../../../src/core/world/Tile")
local Texture = require("../../../../../src/core/arc/graphics/Texture")
local TextureRegion = require("../../../../../src/core/arc/graphics/g2d/TextureRegion")
local Vars = require("../../../../../src/core/Vars")
local drawn = require("../../../../drawn")
local fs = require("@lune/fs")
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

-- A block that outputs items to its rotation, for the blending reads. Each takes its
-- own name, as two content objects can't share one.
local otherCount = 0
local function fakeOther(rotate: boolean): any
	otherCount += 1
	local other = Block.new(`otherish-{otherCount}`)
	other.hasItems = true
	other.rotate = rotate
	return other
end

-- A world answering tile(x, y) with real tiles at the given spots (Edges reads it for a
-- facing edge), and the call that puts the old world back.
local function grantWorld(coords: { { number } }): () -> ()
	local byKey: { [string]: any } = {}
	for _, c in coords do
		byKey[`{c[1]},{c[2]}`] = Tile.new(c[1], c[2])
	end
	local varsAny = Vars :: any
	local saved = varsAny.world
	varsAny.world = {
		tile = function(_self: any, x: number, y: number): any
			return byKey[`{x},{y}`]
		end,
	}
	return function()
		varsAny.world = saved
	end
end

-- What a belt's handlePlacementLine hands Placement.calculateBridges: the plans, the bridge, whether there is a junction,
-- and which of the other blocks the bridge avoids.
local function placementCall(belt: any, plans: any, others: { any }): { any }
	local placement: any = Placement
	local original = placement.calculateBridges
	local calls: { any } = {}
	placement.calculateBridges = function(got: any, bridge: any, hasJunction: boolean, avoid: (any) -> boolean)
		local avoids = {}
		for i, other in others do
			avoids[i] = avoid(other)
		end
		table.insert(calls, { got, bridge, hasJunction, avoids })
	end
	local ok, err = pcall(belt.handlePlacementLine, belt, plans)
	placement.calculateBridges = original
	assert.truthy(ok, tostring(err))
	assert.equal(#calls, 1, "one kind of bridge")
	return calls[1]
end

return {
	["Autotiler's enum, holder and pure defaults are upstream's, and it blends with builds and plans"] = function()
		build()
		assert.equal(Autotiler.SliceMode.none.ordinal, 0)
		assert.equal(Autotiler.SliceMode.bottom.ordinal, 1)
		assert.equal(Autotiler.SliceMode.top.ordinal, 2)
		assert.equal(#Autotiler.AutotilerHolder.blendresult, 5)

		local bits = { 9, 9, 9, 9, 9 }
		Autotiler.transformCase(nil, 0, bits)
		assert.equal(bits[1], 3)
		Autotiler.transformCase(nil, 1, bits)
		assert.equal(bits[1], 4)
		Autotiler.transformCase(nil, 3, bits)
		assert.equal(bits[1], 2)
		assert.equal(bits[3], -1)
		Autotiler.transformCase(nil, 4, bits)
		assert.equal(bits[1], 1)
		assert.equal(bits[3], -1)
		bits = { 9, 9, 9, 9, 9 }
		Autotiler.transformCase(nil, 5, bits)
		assert.equal(bits[1], 1)
		assert.equal(bits[3], 9, "case 5 leaves the y scale")
		Autotiler.transformCase(nil, -1, bits)
		assert.equal(bits[1], 1, "no case, nothing written")

		assert.equal(Autotiler.facing(nil, 2, 3, 0, 3, 3), true, "rotation 0 faces +x")
		assert.equal(Autotiler.facing(nil, 2, 3, 0, 2, 4), false)
		assert.equal(Autotiler.facing(nil, 2, 3, 1, 2, 4), true)

		local tile: any = { x = 0, y = 0 }
		assert.equal(Autotiler.notLookingAt(nil, tile, 0, 1, 0, 2, fakeOther(true)), false, "facing back at it")
		assert.equal(Autotiler.notLookingAt(nil, tile, 0, 1, 0, 0, fakeOther(true)), true)
		assert.equal(
			Autotiler.lookingAtEither(nil, tile, 0, 1, 0, 0, fakeOther(true)),
			true,
			"this one faces the other"
		)
		assert.equal(
			Autotiler.lookingAtEither(nil, tile, 1, 1, 0, 0, fakeOther(false)),
			true,
			"no rotation: always facing"
		)
		assert.equal(Autotiler.lookingAtEither(nil, tile, 1, 1, 0, 0, fakeOther(true)), false)
		assert.equal(Autotiler.blendsArmored(nil, tile, 0, 1, 0, 0, fakeOther(true)), true, "facing it head-on")
		assert.equal(Autotiler.blendsArmored(nil, tile, 0, 5, 5, 2, fakeOther(true)), false)
		local restoreWorld = grantWorld({ { 5, 5 }, { 1, 0 } })
		assert.equal(
			Autotiler.blendsArmored(nil, tile, 0, 5, 5, 0, fakeOther(false)),
			false,
			"its facing edge is nowhere near this tile"
		)
		assert.equal(
			Autotiler.lookingAt(nil, tile, 0, 1, 0, fakeOther(true)),
			true,
			"looking at the other's facing edge"
		)
		restoreWorld()
		-- LiquidDraws.spec holds what the slices draw to Java's.
		local whole = TextureRegion.newInt(Texture.new("whole", 64, 32), 8, 0, 32, 32)
		local function slice(mode: any): string
			local region = Autotiler.sliced(Autotiler, whole, mode)
			return `{region:getX()} {region.width}`
		end
		assert.equal(slice(Autotiler.SliceMode.none), "8 32")
		assert.equal(slice(Autotiler.SliceMode.top), "8 16", "the first half")
		assert.equal(slice(Autotiler.SliceMode.bottom), "40 16", "Java's: from a whole width on, back to the middle")
		-- Halves by the pixel, of a region 32 wide in a texture of its own.
		local sheet = TextureRegion.new(Texture.new("whole", 32, 16))
		assert.truthy(rawequal(Autotiler.sliced(Autotiler, sheet, Autotiler.SliceMode.none), sheet))
		local top = Autotiler.sliced(Autotiler, sheet, Autotiler.SliceMode.top)
		assert.equal({ top.u, top.u2, top.width, top.height }, { 0, 0.5, 16, 16 }, "the top half")
		local bottom = Autotiler.sliced(Autotiler, sheet, Autotiler.SliceMode.bottom)
		assert.equal(
			{ bottom.u, bottom.u2, bottom.width, bottom.height },
			{ 1, 0.5, 16, 16 },
			"the bottom half, mirrored"
		)
		assert.equal({ sheet.u, sheet.u2, sheet.width }, { 0, 1, 32 }, "the input stays sheet")

		-- A conveyor facing +x at the origin, with a conveyor below it (rotation - 1, so direction 1) facing up into it.
		local belt = Conveyor.new("tiledish")
		local team: any, otherTeam: any = {}, {}
		local below: any = { team = team, rotation = 1, block = belt }
		function below.tileX(_self: any): number
			return 0
		end
		function below.tileY(_self: any): number
			return -1
		end
		local near: { [number]: any } = { [3] = below }
		local spot: any = { x = 0, y = 0 }
		function spot.team(_self: any): any
			return team
		end
		function spot.nearbyBuild(_self: any, rotation: number): any
			return near[rotation]
		end
		assert.equal(belt:blendsInt(spot, 0, 1), true, "the build below feeds it")
		assert.equal(belt:blendsInt(spot, 0, 2), false, "nothing behind")
		assert.equal(
			table.concat(belt:buildBlending(spot, 0, nil, true), " "),
			"1 1 -1 2 0",
			"a curve, flipped (case 4)"
		)
		assert.equal(table.concat(belt:buildBlending(spot, 0, nil, false), " "), "0 1 1 0 0", "the world left out")
		below.block = setmetatable({ squareSprite = false }, { __index = belt })
		assert.equal(belt:buildBlending(spot, 0, nil, true)[5], 2, "a sprite that isn't square")
		below.block = belt
		below.team = otherTeam
		assert.equal(belt:blendsInt(spot, 0, 1), false, "another team's")

		-- A plan at the same place, with a plan behind it facing it.
		local plan: any = { x = 0, y = 0, rotation = 0, block = belt, worldContext = true }
		local tileOfPlan: any = nil
		function plan.tile(_self: any): any
			return tileOfPlan
		end
		local behindPlan: any = { x = -1, y = 0, rotation = 0, block = belt, breaking = false }
		local list = Seq.with(plan, behindPlan)
		assert.equal(belt:getTiling(plan, list), nil, "off the map")
		tileOfPlan = spot
		assert.equal(
			table.concat(belt:getTiling(plan, list), " "),
			"0 1 1 0 0",
			"a list that isn't the input handler's"
		)
		local plans = InputHandler.QueryEachable.new(nil, { list })
		assert.equal(table.concat(belt:getTiling(plan, plans), " "), "0 1 1 4 0", "fed from the plan behind")
		local query: any = setmetatable({}, InputHandler.QueryEachable)
		function query.find(_self: any, x: number, y: number, size: number, check: (any) -> boolean): any
			assert.equal({ x, y, size }, { 0, 0, 3 }, "a tile around it")
			assert.equal({ check(plan), check(behindPlan) }, { false, false }, "it looks at every plan")
			return nil
		end
		assert.equal(table.concat(belt:getTiling(plan, query), " "), "0 1 1 4 0", "with the plan behind")
		-- What getTiling passes on: the plans by direction, Java's index 2 the one behind.
		local directional: any = { [3] = behindPlan }
		assert.equal(table.concat(belt:buildBlending(spot, 0, directional, true), " "), "0 1 1 4 0", "fed from behind")

		local holder = Autotiler.AutotilerHolder
		holder.plan = { x = 10, y = 10, breaking = false }
		holder.directionals = {}
		local neighbour: any = { x = 11, y = 10, breaking = false, block = { size = 1 } }
		assert.equal(holder.blendFinder(neighbour), false)
		assert.truthy(rawequal(holder.directionals[1], neighbour), "the +x spot (Java's slot 0)")
		local breaking: any = { x = 10, y = 11, breaking = true, block = { size = 1 } }
		assert.equal(holder.blendFinder(breaking), false)
		assert.equal(holder.directionals[2], nil, "a breaking plan records nothing")
		holder.plan = nil
	end,

	["ControlBlock's defaults read the proxy unit, and the marker interfaces are types"] = function()
		local proxy: any = {}
		proxy.unit = function(_self: any): any
			return {
				isPlayer = function(_unit: any): boolean
					return true
				end,
			}
		end
		proxy.isControlled = ControlBlock.isControlled
		proxy.canControl = ControlBlock.canControl
		proxy.shouldAutoTarget = ControlBlock.shouldAutoTarget
		assert.equal(proxy:isControlled(), true)
		assert.equal(proxy:canControl(), true)
		assert.equal(proxy:shouldAutoTarget(), true)
		assert.truthy(table.isfrozen(ControlBlock))
		assert.truthy(table.isfrozen(require("../../../../../src/core/world/blocks/RotBlock")))
		assert.truthy(table.isfrozen(require("../../../../../src/core/world/blocks/distribution/ChainedBuilding")))
	end,

	["Conveyor has upstream's defaults, and init wires the junction and bridge replacements"] = function()
		build()
		local belt = Conveyor.new("beltish")
		assert.truthy(Conveyor.instanceOf(belt))
		assert.truthy(Block.instanceOf(belt))
		assert.equal(belt.regions, nil)
		assert.equal(belt.speed, 0)
		assert.equal(belt.displayedSpeed, 0)
		assert.equal(belt.pushUnits, true)
		assert.equal(belt.junctionReplacement, nil)
		assert.equal(belt.bridgeReplacement, nil)
		assert.equal(belt.rotate, true)
		assert.equal(belt.update, true)
		assert.truthy(rawequal(belt.group, BlockGroup.transportation))
		assert.equal(belt.hasItems, true)
		assert.equal(belt.itemCapacity, 3, "the private capacity")
		assert.equal(belt.priority, TargetPriority.transport)
		assert.equal(belt.conveyorPlacement, true)
		assert.equal(belt.underBullets, true)
		assert.equal(sounds.name(belt.ambientSound), "loopConveyor")
		assert.equal(belt.ambientSoundVolume, f32(0.0022))
		assert.equal(belt.unloadable, false)
		assert.equal(belt.noUpdateDisabled, false)
		assert.equal(Conveyor.itemSpace, f32(0.4))
		assert.equal(Conveyor.capacity, 3)
		assert.equal(belt:isAccessible(), true)
		assert.truthy(rawequal(belt:getReplacement({}, nil), belt), "no junction replacement yet")
		assert.equal(belt:canReplace(StackConveyor.new("stackish")), false, "stack conveyors are bridged over")
		belt:setStats()
		assert.equal(belt.stats.useCategories, true, "setStats runs")
		belt.regions = { { "first" }, { "second" } }
		assert.equal(belt:icons(), { "first" })

		belt:init()
		local content = Vars.content
		assert.truthy(rawequal(belt.junctionReplacement, content:block("junction")))
		assert.truthy(rawequal(belt.bridgeReplacement, content:block("bridge-conveyor")), "Blocks.itemBridge")

		-- A plan crossing a belt that runs up, with belt plans before and after it, becomes a junction.
		local crossed: any = { build = { rotation = 1 } }
		function crossed.block(_self: any): any
			return belt
		end
		local function planAt(x: number): any
			local plan: any = { x = x, y = 0, rotation = 0, block = belt }
			function plan.tile(_self: any): any
				return crossed
			end
			return plan
		end
		local middle = planAt(1)
		local plans = Seq.with(planAt(0), middle, planAt(2))
		assert.truthy(rawequal(belt:getReplacement(middle, plans), belt.junctionReplacement))
		assert.truthy(rawequal(belt:getReplacement(middle, Seq.with(middle, planAt(2))), belt), "nothing behind it")
		crossed.build.rotation = 2
		assert.truthy(rawequal(belt:getReplacement(middle, plans), belt), "along the belt, not across it")
		-- The belts a bridge avoids: conveyor, duct, stack conveyor.
		local others = { Conveyor.new("lineconv"), Duct.new("lineduct"), StackConveyor.new("linestack") }
		local itemBridge = belt.bridgeReplacement
		assert.equal(placementCall(belt, plans, others), { plans, itemBridge, true, { true, false, false } })
		belt.bridgeReplacement = DuctBridge.new("lineway")
		belt.junctionReplacement = nil
		assert.equal(
			placementCall(belt, plans, others),
			{ plans, belt.bridgeReplacement, false, { true, true, false } }
		)

		local kept = Conveyor.new("keptish")
		local ductBridge = DuctBridge.new("bridgish")
		kept.bridgeReplacement = ductBridge
		kept:init()
		assert.truthy(rawequal(kept.bridgeReplacement, ductBridge), "a legal bridge replacement is kept")

		local tile: any = { x = 0, y = 0 }
		assert.equal(belt:blends(tile, 0, 1, 0, 0, fakeOther(true)), true)
		local shut = fakeOther(true)
		shut.hasItems = false
		local restoreWorld = grantWorld({ { 1, 0 } })
		assert.equal(
			belt:blends(tile, 0, 1, 0, 0, shut),
			false,
			"outputsItems false: looking at it, but it holds no items"
		)
		restoreWorld()
	end,

	["ArmoredConveyor blends only head-on, and only from conveyors behind it"] = function()
		build()
		local belt = ArmoredConveyor.new("armorish")
		assert.truthy(ArmoredConveyor.instanceOf(belt))
		assert.truthy(Conveyor.instanceOf(belt))
		assert.equal(belt.noSideBlend, true)
		assert.equal(belt.itemCapacity, 3)

		local tile: any = { x = 0, y = 0 }
		assert.equal(belt:blends(tile, 0, 1, 0, 0, fakeOther(true)), true, "facing the other head-on")
		local behind = Conveyor.new("behindish")
		assert.equal(belt:blendsArmored(tile, 0, -1, 0, 0, behind), true, "a conveyor behind facing it")
		assert.equal(
			belt:blendsArmored(tile, 0, -1, 0, 0, fakeOther(true)),
			false,
			"a plain block behind does not blend"
		)
		local restoreWorld = grantWorld({ { -1, 0 } })
		assert.equal(
			belt:blendsArmored(tile, 0, -1, 0, 0, fakeOther(false)),
			true,
			"a non-rotating block behind: its facing edge is beside this one, at its rotation"
		)
		restoreWorld()
	end,

	["StackConveyor has upstream's defaults and states, and blends by its building's state"] = function()
		build()
		local belt = StackConveyor.new("stackish")
		assert.truthy(StackConveyor.instanceOf(belt))
		assert.equal(StackConveyor.stateMove, 0)
		assert.equal(StackConveyor.stateLoad, 1)
		assert.equal(StackConveyor.stateUnload, 2)
		assert.equal(belt.regions, nil)
		assert.equal(belt.glowAlpha, f32(1))
		assert.truthy(rawequal(belt.glowColor, Pal.redLight))
		assert.equal(belt.baseEfficiency, 0)
		assert.equal(belt.speed, 0)
		assert.equal(belt.outputRouter, true)
		assert.equal(belt.recharge, f32(2))
		assert.truthy(rawequal(belt.loadEffect, Fx.conveyorPoof))
		assert.truthy(rawequal(belt.unloadEffect, Fx.conveyorPoof))
		assert.equal(belt.itemCapacity, 10)
		assert.truthy(rawequal(belt.group, BlockGroup.transportation))
		assert.truthy(rawequal(belt.buildingCacheLayer, BuildingCacheLayer.under))
		assert.equal(belt.ambientSoundVolume, f32(0.004))
		belt:setStats()
		assert.equal(belt.stats.useCategories, true, "setStats runs")

		local tile: any = { x = 0, y = 0 }
		local other = StackConveyor.new("nextish")
		assert.equal(belt:blends(tile, 0, 1, 0, 0, other), true, "the fall-through: a stack conveyor ahead")
		assert.equal(belt:blends(tile, 0, 1, 0, 0, Conveyor.new("plainish")), false, "a plain conveyor is not one")
		assert.equal(belt:blends({ x = 0, y = 0, build = {} }, 0, 1, 0, 0, other), true, "another block's build")

		-- Builds holding only their state, at the tile and in the world.
		local builds: { [string]: any } = {}
		local varsAny = Vars :: any
		local savedWorld = varsAny.world
		varsAny.world = {
			build = function(_self: any, x: number, y: number): any
				return builds[`{x},{y}`]
			end,
		}
		local function stackBuild(state: number): any
			return setmetatable({ state = state }, StackConveyor.StackConveyorBuild)
		end
		builds["0,0"] = stackBuild(StackConveyor.stateUnload)
		assert.equal(belt:rotatedOutput(0, 0), false, "an unloading end outputs every way")
		builds["0,0"] = stackBuild(StackConveyor.stateMove)
		assert.equal(belt:rotatedOutput(0, 0), true)
		builds["0,0"] = nil
		assert.equal(belt:rotatedOutput(0, 0), true, "no build: Block's, which is rotate")

		local source = fakeOther(true)
		function source.outputsItems(_self: any): boolean
			return true
		end
		local loading: any = { x = 0, y = 0, build = stackBuild(StackConveyor.stateLoad) }
		assert.equal(belt:blends(loading, 0, -1, 0, 0, source), true, "loading: a block that faces it")
		assert.equal(belt:blends(loading, 0, -1, 0, 2, source), false, "loading: one that faces away")

		belt.outputRouter = false
		local unloading: any = { x = 0, y = 0, build = stackBuild(StackConveyor.stateUnload) }
		local taker = fakeOther(true)
		taker.acceptsItems = true
		taker.noSideBlend = false
		assert.equal(belt:blends(unloading, 0, 0, 1, 1, taker), true, "unloading: a side block that takes items")
		taker.acceptsItems = false
		assert.equal(belt:blends(unloading, 0, 0, 1, 1, taker), false)
		builds["1,0"] = stackBuild(StackConveyor.stateUnload)
		assert.equal(belt:blends(unloading, 0, 1, 0, 0, other), false, "unloading: another unloading end")
		varsAny.world = savedWorld
	end,

	["Duct has upstream's defaults, init wires the duct bridge, and armored ducts blend head-on"] = function()
		build()
		local duct = Duct.new("ductish")
		assert.truthy(Duct.instanceOf(duct))
		assert.equal(duct.speed, f32(5))
		assert.equal(duct.armored, false)
		assert.equal(duct.topRegions, nil)
		assert.equal(duct.bridgeReplacement, nil)
		assert.equal(duct.junctionReplacement, nil)
		assert.truthy(rawequal(duct.group, BlockGroup.transportation))
		assert.equal(duct.solid, false)
		assert.equal(duct.itemCapacity, 1)
		assert.equal(duct.noSideBlend, true)
		assert.equal(duct.isDuct, true)
		assert.equal(duct.envEnabled, Num.int32(bit32.bor(Env.space, Env.terrestrial, Env.underwater)))
		assert.truthy(rawequal(duct.buildingCacheLayer, BuildingCacheLayer.under))
		assert.truthy(rawequal(duct:getReplacement({}, nil), duct))
		duct:handlePlacementLine(nil) -- no bridge replacement yet: upstream returns
		duct:setStats()
		assert.equal(duct.stats.useCategories, true, "setStats runs")
		duct.topRegions = { "top" }
		drawn.withAtlas({ "duct-bottom" }, function()
			local icons = duct:icons()
			assert.equal({ icons[1].name, icons[2] }, { "duct-bottom", "top" })
		end)

		duct:init()
		assert.truthy(rawequal(duct.bridgeReplacement, Vars.content:block("duct-bridge")))
		assert.equal(duct.junctionReplacement, nil, "upstream's duct junction line is commented out")
		local others =
			{ Conveyor.new("dlineconv"), Duct.new("dlineduct"), StackConveyor.new("dlinestack"), Router.new("dlineno") }
		local plans = Seq.new()
		local every = { true, true, true, false }
		assert.equal(placementCall(duct, plans, others), { plans, duct.bridgeReplacement, false, every })

		local tile: any = { x = 0, y = 0 }
		assert.equal(duct:blends(tile, 0, 1, 0, 0, fakeOther(true)), true)
		duct.armored = true
		local behind = Duct.new("behinduct")
		assert.equal(duct:blendsArmored(tile, 0, -1, 0, 0, behind), true, "a duct behind facing it")
		assert.equal(duct:blendsArmored(tile, 0, -1, 0, 0, fakeOther(true)), false, "isDuct is the armored test")
		assert.equal(duct:blends(tile, 0, 1, 0, 0, fakeOther(true)), true)
	end,

	["DuctJunction crosses at speed, holds four after init, and outputs items"] = function()
		build()
		local junction = DuctJunction.new("crossish")
		assert.truthy(DuctJunction.instanceOf(junction))
		assert.equal(junction.transparentColor:toString(), "66666619")
		assert.equal(junction.bottomRegion, nil)
		assert.equal(junction.speed, f32(5))
		assert.equal(junction.floating, true)
		assert.equal(junction.hasItems, true)
		assert.equal(junction.priority, TargetPriority.transport)
		assert.equal(junction:outputsItems(), true)
		junction.squareSprite = false
		drawn.withAtlas({ "crossish-bottom", "crossish-top" }, function()
			junction:load()
		end)
		assert.equal(junction.squareSprite, true, "load marks it square")
		assert.equal({ junction.bottomRegion.name, junction.topRegion.name }, { "crossish-bottom", "crossish-top" })
		junction:setStats()
		assert.equal(junction.stats.useCategories, true, "setStats runs")
		junction:init()
		assert.equal(junction.itemCapacity, 4, "init sets it past the constructor")
	end,

	["DuctRouter sorts by its item config; StackRouter stacks ten and glows red"] = function()
		build()
		local content = Vars.content
		local router = DuctRouter.new("routduct")
		assert.truthy(DuctRouter.instanceOf(router))
		assert.equal(router.speed, f32(5))
		assert.equal(router.topRegion, nil)
		assert.equal(router.configurable, true)
		assert.equal(router.saveConfig, true)
		assert.equal(router.itemCapacity, 1)
		assert.equal(router:rotatedOutput(0, 0), false)
		assert.equal(router:rotatedOutput(0, 0, {}), false)
		router:setStats()
		assert.equal(router.stats.useCategories, true, "setStats runs")

		local copper = content:item("copper")
		local fakeBuild: any = {}
		router.configurations:get(Item)(fakeBuild, copper)
		assert.truthy(rawequal(fakeBuild.sortItem, copper), "the Item config is the building's sortItem")
		router.configurations:get(Block.VOID)(fakeBuild, nil)
		assert.equal(fakeBuild.sortItem, nil, "configClear clears it")
		assert.equal(router:minimapColor({ build = nil }), 0)
		assert.equal(router:minimapColor({ build = { sortItem = nil } }), 0)
		assert.equal(router:minimapColor({ build = { sortItem = copper } }), copper.color:rgba())

		router.region = {}
		router.topRegion = {}
		local icons = router:icons()
		assert.truthy(rawequal(icons[1], router.region))
		assert.truthy(rawequal(icons[2], router.topRegion))

		local stack = StackRouter.new("stackrout")
		assert.truthy(StackRouter.instanceOf(stack))
		assert.truthy(DuctRouter.instanceOf(stack))
		assert.equal(stack.baseEfficiency, 0)
		assert.equal(stack.glowRegion, nil)
		assert.equal(stack.glowAlpha, f32(1))
		assert.truthy(rawequal(stack.glowColor, Pal.redLight))
		assert.equal(stack.itemCapacity, 10, "past DuctRouter's one")
		assert.equal(stack.drawDynamic, true, "past DuctRouter's false")
		assert.equal(stack.speed, f32(5), "DuctRouter's, kept")
	end,

	["OverflowDuct goes straight first; Junction, Router and OverflowGate keep upstream's shapes"] = function()
		build()
		local duct = OverflowDuct.new("overduct")
		assert.truthy(OverflowDuct.instanceOf(duct))
		assert.equal(duct.speed, f32(5))
		assert.equal(duct.invert, false)
		assert.equal(duct.conveyorPlacement, true)
		assert.equal(duct.regionRotated1, 1)
		assert.equal(duct:rotatedOutput(0, 0), false)
		duct:setStats()
		assert.equal(duct.stats.useCategories, true, "setStats runs")

		local junction = Junction.new("junctionish")
		assert.truthy(Junction.instanceOf(junction))
		assert.equal(junction.speed, f32(26))
		assert.equal(junction.capacity, 6)
		assert.equal(junction.displayedSpeed, f32(13))
		assert.equal(junction.solid, false)
		assert.equal(junction:outputsItems(), true, "past Block's hasItems (false here)")
		junction:setStats()
		assert.equal(junction.stats.useCategories, true, "setStats runs")

		local router = Router.new("routerish")
		assert.truthy(Router.instanceOf(router))
		assert.equal(router.speed, f32(8))
		assert.equal(router.solid, false)
		assert.equal(router.itemCapacity, 1)
		assert.equal(router.noUpdateDisabled, true)
		assert.equal(router.drawCached, true)
		assert.equal(router.drawDynamic, false)

		local gate = OverflowGate.new("gateish")
		assert.truthy(OverflowGate.instanceOf(gate))
		assert.equal(gate.speed, f32(1))
		assert.equal(gate.invert, false)
		assert.equal(gate.update, false)
		assert.equal(gate.instantTransfer, true)
		assert.equal(gate.canOverdrive, false)
		assert.equal(gate.itemCapacity, 0)
		assert.equal(gate:outputsItems(), true)
	end,

	["Sorter sends its item straight by config, and the minimap takes its color"] = function()
		build()
		local content = Vars.content
		local sorter = Sorter.new("sortish")
		assert.truthy(Sorter.instanceOf(sorter))
		assert.equal(sorter.cross, nil)
		assert.equal(sorter.invert, false)
		assert.equal(sorter.update, false)
		assert.equal(sorter.instantTransfer, true)
		assert.equal(sorter.configurable, true)
		assert.equal(sorter.saveConfig, true)
		assert.equal(sorter:outputsItems(), true)
		sorter.region = "sortish"
		drawn.withAtlas({ "source-bottom" }, function()
			local icons = sorter:icons()
			assert.equal({ icons[1].name, icons[2] }, { "source-bottom", "sortish" })
		end)

		local coal = content:item("coal")
		local fakeBuild: any = {}
		sorter.configurations:get(Item)(fakeBuild, coal)
		assert.truthy(rawequal(fakeBuild.sortItem, coal))
		sorter.configurations:get(Block.VOID)(fakeBuild, nil)
		assert.equal(fakeBuild.sortItem, nil)
		assert.equal(sorter:minimapColor({ build = nil }), 0)
		assert.equal(sorter:minimapColor({ build = { sortItem = nil } }), 0)
		assert.equal(sorter:minimapColor({ build = { sortItem = coal } }), coal.color:rgba())
	end,

	["DirectionalUnloader pulls by config, recaches, and drops the items bar"] = function()
		build()
		local content = Vars.content
		local unloader = DirectionalUnloader.new("unloadish")
		assert.truthy(DirectionalUnloader.instanceOf(unloader))
		assert.equal(unloader.speed, f32(1))
		assert.equal(unloader.allowCoreUnload, false)
		assert.equal(unloader.itemCapacity, 0)
		assert.equal(unloader.isDuct, true)
		assert.equal(unloader.envDisabled, Env.none)
		assert.equal(unloader.centerRegion, nil)
		-- A hand-made unloader holds items with no capacity: Block.setStats' "none" line, which reads the bundle.
		local bundle = Core.bundle
		Core.bundle = I18NBundle.createEmptyBundle()
		local ok, err = pcall(function()
			unloader:setStats()
		end)
		Core.bundle = bundle
		assert.truthy(ok, tostring(err))

		local recached = 0
		local fakeBuild: any = {
			recache = function(_self: any)
				recached += 1
			end,
		}
		local lead = content:item("lead")
		unloader.configurations:get(Item)(fakeBuild, lead)
		assert.truthy(rawequal(fakeBuild.unloadItem, lead))
		assert.equal(recached, 1)
		unloader.configurations:get(Block.VOID)(fakeBuild, nil)
		assert.equal(fakeBuild.unloadItem, nil)
		assert.equal(recached, 2)

		unloader:init()
		assert.truthy(unloader.barMap:containsKey("health"))
		assert.equal(unloader.barMap:containsKey("items"), false, "setBars removes it: it holds nothing")

		unloader.region = {}
		unloader.topRegion = {}
		unloader.arrowRegion = {}
		local icons = unloader:icons()
		assert.truthy(rawequal(icons[3], unloader.arrowRegion))
	end,

	["ItemBridge links by packed points, and BufferedItemBridge buffers unpowered"] = function()
		build()
		local bridge = ItemBridge.new("bridgeish")
		assert.truthy(ItemBridge.instanceOf(bridge))
		assert.equal(bridge.timerCheckMoved, 1, "Block's dump timer took 0")
		assert.equal(bridge.timers, 2)
		assert.equal(bridge.range, 0)
		assert.equal(bridge.transportTime, 0)
		assert.equal(bridge.fadeIn, true)
		assert.equal(bridge.moveArrows, true)
		assert.equal(bridge.pulse, false)
		assert.equal(bridge.linkSameType, true)
		assert.equal(bridge.arrowSpacing, f32(4))
		assert.equal(bridge.arrowPeriod, f32(0.4))
		assert.equal(bridge.arrowTimeScl, f32(6.2))
		assert.equal(bridge.bridgeWidth, f32(6.5))
		assert.equal(bridge.noAcceptDisabled, false)
		assert.equal(bridge.lastBuild, nil)
		assert.equal(bridge.hasPower, true)
		assert.equal(bridge.itemCapacity, 10)
		assert.equal(bridge.copyConfig, false)
		assert.equal(bridge.diagonalConfigInventory, true)
		assert.equal(bridge.delayLandingConfig, true)

		local fakeBuild: any = {
			tileX = function(_self: any): number
				return 10
			end,
			tileY = function(_self: any): number
				return 20
			end,
		}
		bridge.configurations:get(Point2)(fakeBuild, Point2.new(3, -2))
		assert.equal(fakeBuild.link, Point2.pack(13, 18), "the point2 config is relative")
		bridge.configurations:get(Block.INTEGER)(fakeBuild, 77)
		assert.equal(fakeBuild.link, 77, "the integer one is not")

		bridge.range = 4
		assert.equal(bridge:positionsValid(0, 0, 0, 4), true)
		assert.equal(bridge:positionsValid(0, 0, 0, 5), false)
		assert.equal(bridge:positionsValid(0, 0, -4, 0), true)
		assert.equal(bridge:positionsValid(0, 0, 1, 1), false)
		assert.equal(bridge:positionsValid(0, 0, 0, 9, 9), true, "the wider form's own range")

		-- Tiles holding only what a link reads: the block, the team, and the building's own link.
		local team: any, otherTeam: any = {}, {}
		local function tileOf(x: number, y: number, block: any, owner: any, link: number): any
			local tile: any = { x = x, y = y, build = { link = link } }
			tile.build.tile = tile
			function tile.block(_self: any): any
				return block
			end
			function tile.team(_self: any): any
				return owner
			end
			function tile.pos(_self: any): number
				return Point2.pack(x, y)
			end
			return tile
		end
		local from = tileOf(0, 0, bridge, team, -1)
		local to = tileOf(4, 0, bridge, team, -1)
		assert.equal(bridge:linkValid(from, to), true)
		assert.equal(bridge:linkValid(from, nil), false)
		assert.equal(bridge:linkValid(from, tileOf(5, 0, bridge, team, -1)), false, "out of range")
		assert.equal(bridge:linkValid(from, tileOf(4, 0, bridge, otherTeam, -1)), false, "another team's")
		to.build.link = from:pos()
		assert.equal(bridge:linkValid(from, to), false, "linked back already")
		assert.equal(bridge:linkValid(from, to, false), true, "without the double check")
		to.build.link = -1
		local longer = ItemBridge.new("longer")
		longer.range = 9
		local far = tileOf(8, 0, longer, team, -1)
		assert.equal(bridge:linkValid(from, far), false, "another block")
		bridge.linkSameType = false
		assert.equal(bridge:linkValid(from, far), true, "any bridge, by the longer range")
		longer.hasItems = false
		assert.equal(bridge:linkValid(from, far), false, "neither shares items nor liquids")
		bridge.linkSameType = true

		local savedWorld = (Vars :: any).world;
		(Vars :: any).world = {
			tile = function(_self: any, x: number, y: number): any
				return if x == 4 and y == 0 then to else nil
			end,
		}
		assert.equal(bridge:findLink(4, 0), nil, "no last build")
		bridge.lastBuild = from.build
		assert.truthy(rawequal(bridge:findLink(4, 0), from), "the last bridge placed")
		from.build.link = 7
		assert.equal(bridge:findLink(4, 0), nil, "it links elsewhere");
		(Vars :: any).world = savedWorld

		local plans = Seq.with({ x = 0, y = 0 } :: any, { x = 0, y = 3 } :: any, { x = 9, y = 3 } :: any)
		bridge:handlePlacementLine(plans)
		local first = plans:get(0).config
		assert.truthy(first ~= nil and first.x == 0 and first.y == 3, "linked to the next plan in range")
		assert.equal(plans:get(1).config, nil, "nine away is out of range")

		bridge:init()
		-- size 1: the block, plus twice (range + 0.5) tiles
		assert.equal(bridge.clipSize, 80)

		local buffered = BufferedItemBridge.new("buffish")
		assert.truthy(BufferedItemBridge.instanceOf(buffered))
		assert.truthy(ItemBridge.instanceOf(buffered))
		assert.equal(buffered.timerAccept, 2, "past ItemBridge's")
		assert.equal(buffered.timers, 3)
		assert.equal(buffered.speed, f32(40))
		assert.equal(buffered.bufferCapacity, 50)
		assert.equal(buffered.displayedSpeed, f32(11))
		assert.equal(buffered.hasPower, false, "past ItemBridge's true")
		assert.equal(buffered.canOverdrive, true)
		buffered:setStats()
		assert.equal(buffered.stats.useCategories, true, "setStats runs")
	end,

	["DirectionBridge faces one way within range; its item and liquid forms carry their payloads"] = function()
		build()
		local bridge = DirectionBridge.new("wayish")
		assert.truthy(DirectionBridge.instanceOf(bridge))
		assert.equal(bridge.range, 4)
		assert.equal(bridge.bridgeRegion, nil)
		assert.equal(bridge.drawArrow, false)
		assert.equal(bridge.regionRotated1, 1)
		assert.equal(bridge.envEnabled, Num.int32(bit32.bor(Env.space, Env.terrestrial, Env.underwater)))
		assert.equal(bridge:positionsValid(5, 5, 5, 9), true)
		assert.equal(bridge:positionsValid(5, 5, 5, 10), false)
		assert.equal(bridge:positionsValid(5, 5, 6, 6), false)
		bridge:init()
		assert.equal(bridge.clipSize, 80, "the block, plus twice (range + 0.5) tiles")

		DirectionBridge.currentPlan = { x = 0, y = 0, rotation = 0 }
		DirectionBridge.otherPlan = nil
		bridge.otherDst = bridge.range
		local ahead: any = { x = 3, y = 0, block = bridge }
		assert.equal(bridge.planFinder(ahead), false)
		assert.truthy(rawequal(DirectionBridge.otherPlan, ahead))
		assert.equal(bridge.otherDst, 3)
		local behind: any = { x = -2, y = 0, block = bridge }
		assert.equal(bridge.planFinder(behind), false)
		assert.truthy(rawequal(DirectionBridge.otherPlan, ahead), "behind is not ahead")
		DirectionBridge.currentPlan = nil
		DirectionBridge.otherPlan = nil

		bridge.region = {}
		bridge.dirRegion = {}
		local icons = bridge:icons()
		assert.truthy(rawequal(icons[2], bridge.dirRegion))

		local duct = DuctBridge.new("ductway")
		assert.truthy(DuctBridge.instanceOf(duct))
		assert.truthy(DirectionBridge.instanceOf(duct))
		assert.equal(duct.speed, f32(5))
		assert.equal(duct.itemCapacity, 4)
		assert.equal(duct.isDuct, true)
		duct:setStats()
		assert.equal(duct.stats.useCategories, true, "setStats runs")

		local liquid = DirectionLiquidBridge.new("liquidway")
		assert.truthy(DirectionLiquidBridge.instanceOf(liquid))
		assert.equal(liquid.timerFlow, 1, "Block's dump timer took 0")
		assert.equal(liquid.timers, 2)
		assert.equal(liquid.speed, f32(5))
		assert.equal(liquid.liquidPadding, f32(1))
		assert.equal(liquid.outputsLiquid, true)
		assert.truthy(rawequal(liquid.group, BlockGroup.liquids))
		assert.equal(liquid.liquidCapacity, f32(20))
		assert.equal(liquid.regionRotated1, 2, "past DirectionBridge's one")
		liquid.bottomRegion = {}
		liquid.region = {}
		liquid.dirRegion = {}
		assert.truthy(rawequal(liquid:icons()[1], liquid.bottomRegion))
	end,

	["MassDriver shoots its bolt, links by config, and its bullet data pools"] = function()
		build()
		local driver = MassDriver.new("driverish")
		assert.truthy(MassDriver.instanceOf(driver))
		assert.equal(driver.range, 0)
		assert.equal(driver.rotateSpeed, f32(5))
		assert.equal(driver.translation, f32(7))
		assert.equal(driver.minDistribute, 10)
		assert.equal(driver.knockback, f32(4))
		assert.equal(driver.reload, f32(100))
		local ownBolt = driver.bullet
		assert.truthy(MassDriverBolt.instanceOf(ownBolt), "its own bolt")
		assert.truthy(rawequal(Vars.content:getBy(ContentType.bullet):peek(), ownBolt), "which is content")
		assert.equal(driver.bulletSpeed, f32(5.5))
		assert.equal(driver.bulletLifetime, f32(200))
		assert.truthy(rawequal(driver.shootEffect, Fx.shootBig2))
		assert.truthy(rawequal(driver.smokeEffect, Fx.shootBigSmoke2))
		assert.truthy(rawequal(driver.receiveEffect, Fx.mineBig))
		assert.equal(sounds.name(driver.shootSound), "massdriver")
		assert.equal(driver.shootSoundVolume, f32(0.5))
		assert.equal(driver.shake, f32(3))
		assert.equal(driver.outlineIcon, true)
		assert.equal(driver.sync, true)
		assert.truthy(bit32.band(driver.envEnabled, Env.space) ~= 0)
		-- After its own regions, load is the bolt's.
		local bolt = { loads = 0 }
		function bolt.load(self: any)
			self.loads += 1
		end
		driver.bullet = bolt
		drawn.withAtlas({ "driverish-base" }, function()
			driver:load()
		end)
		driver.bullet = ownBolt
		assert.equal({ driver.baseRegion.name, bolt.loads }, { "driverish-base", 1 })
		driver:setStats()
		assert.equal(driver.stats.useCategories, true, "setStats runs")

		local fakeBuild: any = {
			tileX = function(_self: any): number
				return 4
			end,
			tileY = function(_self: any): number
				return 6
			end,
		}
		driver.configurations:get(Point2)(fakeBuild, Point2.new(-1, 2))
		assert.equal(fakeBuild.link, Point2.pack(3, 8))
		driver.configurations:get(Block.INTEGER)(fakeBuild, 12)
		assert.equal(fakeBuild.link, 12)

		driver.baseRegion = {}
		driver.region = {}
		assert.truthy(rawequal(driver:icons()[1], driver.baseRegion))

		local state = MassDriver.DriverState
		assert.equal(state.idle.ordinal, 0)
		assert.equal(state.accepting.ordinal, 1)
		assert.equal(state.shooting.ordinal, 2)
		assert.truthy(rawequal(state.all[2], state.accepting), "all is upstream's values()")

		local data = MassDriver.DriverBulletData.new()
		assert.equal(#data.items, Vars.content:items().size)
		assert.equal(data.items[1], 0)
		assert.truthy(data[Pool.Poolable] == true)
		data.from = fakeBuild
		data.to = fakeBuild
		data:reset()
		assert.equal(data.from, nil)
		assert.equal(data.to, nil)
	end,

	["every distribution block is upstream's after a content build"] = function()
		parity.build()
		-- Every type but block, whose distribution blocks this test holds to the dump.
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
			["mindustry.world.blocks.distribution.ArmoredConveyor"] = true,
			["mindustry.world.blocks.distribution.BufferedItemBridge"] = true,
			["mindustry.world.blocks.distribution.Conveyor"] = true,
			["mindustry.world.blocks.distribution.DirectionBridge"] = true,
			["mindustry.world.blocks.distribution.DirectionLiquidBridge"] = true,
			["mindustry.world.blocks.distribution.DirectionalUnloader"] = true,
			["mindustry.world.blocks.distribution.Duct"] = true,
			["mindustry.world.blocks.distribution.DuctBridge"] = true,
			["mindustry.world.blocks.distribution.DuctJunction"] = true,
			["mindustry.world.blocks.distribution.DuctRouter"] = true,
			["mindustry.world.blocks.distribution.ItemBridge"] = true,
			["mindustry.world.blocks.distribution.Junction"] = true,
			["mindustry.world.blocks.distribution.MassDriver"] = true,
			["mindustry.world.blocks.distribution.OverflowDuct"] = true,
			["mindustry.world.blocks.distribution.OverflowGate"] = true,
			["mindustry.world.blocks.distribution.Router"] = true,
			["mindustry.world.blocks.distribution.Sorter"] = true,
			["mindustry.world.blocks.distribution.StackConveyor"] = true,
			["mindustry.world.blocks.distribution.StackRouter"] = true,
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
		-- init's wiring is real: conveyor's replacements are the junction and the bridge
		-- conveyor, duct's is the duct bridge, and the mass driver's bullet stayed its bolt.
		local content = Vars.content
		assert.truthy(Conveyor.instanceOf(content:block("conveyor")))
		assert.truthy(ArmoredConveyor.instanceOf(content:block("armored-conveyor")))
		assert.truthy(StackConveyor.instanceOf(content:block("plastanium-conveyor")))
		assert.truthy(StackConveyor.instanceOf(content:block("surge-conveyor")))
		assert.truthy(Junction.instanceOf(content:block("junction")))
		assert.truthy(BufferedItemBridge.instanceOf(content:block("bridge-conveyor")))
		assert.truthy(ItemBridge.instanceOf(content:block("phase-conveyor")))
		assert.truthy(Sorter.instanceOf(content:block("sorter")))
		assert.truthy(Router.instanceOf(content:block("router")))
		assert.truthy(Router.instanceOf(content:block("distributor")))
		assert.truthy(OverflowGate.instanceOf(content:block("overflow-gate")))
		assert.truthy(MassDriver.instanceOf(content:block("mass-driver")))
		assert.truthy(Duct.instanceOf(content:block("duct")))
		assert.truthy(DuctRouter.instanceOf(content:block("duct-router")))
		assert.truthy(OverflowDuct.instanceOf(content:block("overflow-duct")))
		assert.truthy(DuctBridge.instanceOf(content:block("duct-bridge")))
		assert.truthy(DirectionalUnloader.instanceOf(content:block("duct-unloader")))
		assert.truthy(StackRouter.instanceOf(content:block("surge-router")))
		assert.truthy(DirectionLiquidBridge.instanceOf(content:block("reinforced-bridge-conduit")))
		local belt = content:block("conveyor") :: any
		assert.truthy(rawequal(belt.junctionReplacement, content:block("junction")), "init ran")
		assert.truthy(rawequal(belt.bridgeReplacement, content:block("bridge-conveyor")))
		local duct = content:block("duct") :: any
		assert.truthy(rawequal(duct.bridgeReplacement, content:block("duct-bridge")))
		assert.truthy(MassDriverBolt.instanceOf((content:block("mass-driver") :: any).bullet))
		assert.equal((content:block("mass-driver") :: any).bullet.id, 112, "the dump's bolt entry, not a second bolt")
		assert.equal((content:block("duct-unloader") :: any).barMap:containsKey("items"), false, "setBars ran")
		local names = {
			"conveyor",
			"titanium-conveyor",
			"plastanium-conveyor",
			"armored-conveyor",
			"junction",
			"bridge-conveyor",
			"phase-conveyor",
			"sorter",
			"inverted-sorter",
			"router",
			"distributor",
			"overflow-gate",
			"underflow-gate",
			"mass-driver",
			"duct",
			"armored-duct",
			"duct-router",
			"overflow-duct",
			"underflow-duct",
			"duct-bridge",
			"duct-unloader",
			"surge-conveyor",
			"surge-router",
			"reinforced-bridge-conduit",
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

	["each block's setStats adds and removes Java's entries"] = function()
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
		local conveyor = statBlock(Conveyor.new("statshape-conveyor"))
		conveyor.displayedSpeed = 11
		byName.conveyor = conveyor
		local duct = statBlock(Duct.new("statshape-duct"))
		duct.speed = f32(5)
		byName.duct = duct
		byName.ductJunction = statBlock(DuctJunction.new("statshape-duct-junction"))
		local ductRouter = statBlock(DuctRouter.new("statshape-duct-router"))
		ductRouter.speed = f32(5)
		byName.ductRouter = ductRouter
		local overflowDuct = statBlock(OverflowDuct.new("statshape-overflow-duct"))
		overflowDuct.speed = f32(5)
		byName.overflowDuct = overflowDuct
		local junction = statBlock(Junction.new("statshape-junction"))
		junction.displayedSpeed = f32(13)
		junction.capacity = 6
		byName.junction = junction
		local itemBridge = statBlock(ItemBridge.new("statshape-item-bridge"))
		itemBridge.transportTime = f32(2)
		byName.itemBridge = itemBridge
		local itemBridgeStill = statBlock(ItemBridge.new("statshape-item-bridge-still"))
		itemBridgeStill.transportTime = 0
		byName.itemBridgeStill = itemBridgeStill
		local buffered = statBlock(BufferedItemBridge.new("statshape-buffered-bridge"))
		buffered.transportTime = f32(2)
		buffered.displayedSpeed = f32(11)
		byName.bufferedItemBridge = buffered
		local ductBridge = statBlock(DuctBridge.new("statshape-duct-bridge"))
		ductBridge.speed = f32(5)
		byName.ductBridge = ductBridge
		local unloader = statBlock(DirectionalUnloader.new("statshape-unloader"))
		unloader.speed = f32(1)
		byName.directionalUnloader = unloader
		local stack = statBlock(StackConveyor.new("statshape-stack-conveyor"))
		stack.speed = f32(0.5)
		byName.stackConveyor = stack
		local driver = statBlock(MassDriver.new("statshape-mass-driver"))
		driver.range = f32(440)
		driver.reload = f32(100)
		byName.massDriver = driver

		local vectors = json.decode(fs.readFile("data/upstream/vectors/stats.json"))
		local seen = 0
		for _, want in vectors.blockstats do
			local block = byName[want.name]
			if block == nil then
				continue -- liquidJunction is LiquidBlocks.spec's case
			end
			block:setStats()
			assert.equal(statshape.shape(block.stats), want.shape, want.name)
			seen += 1
		end
		assert.equal(seen, 13, "every Java distribution case replayed")

		-- Junction's second itemCapacity value and the driver's reload value are texts, which StatTexts.spec holds to
		-- Java's for the game's own blocks.
		local function textOf(value: any): string
			local text = nil
			local anyCore: any = Core
			local bundle = anyCore.bundle
			anyCore.bundle = {
				get = function(_self: any, key: string): string
					return `<{key}>`
				end,
			}
			local ok, err = pcall(value, {
				add = function(_self: any, added: string)
					text = added
				end,
			})
			anyCore.bundle = bundle
			assert.truthy(ok, tostring(err))
			return text :: any
		end
		local function statValues(block: any, statName: string): any
			for _, entry in block.stats:toMap():entries() do
				for _, inner in entry.value:entries() do
					if inner.key.name == statName then
						return inner.value
					end
				end
			end
			return nil
		end
		local junctionValues = statValues(junction, "itemCapacity")
		assert.equal(junctionValues.size, 2, "Block's number, then Junction's per-side value")
		assert.equal(textOf(junctionValues:get(1)), `{junction.capacity} <unit.items> <unit.perside>`)
		local reloadValues = statValues(driver, "reload")
		assert.equal(reloadValues.size, 1)
		assert.equal(textOf(reloadValues:get(0)), "0.6<unit.persecond> ~ 6 <unit.itemssecond>")
	end,
}
