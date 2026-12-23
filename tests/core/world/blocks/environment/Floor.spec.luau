--!strict
-- Rodustry: original file (GPL-3.0).
-- Floor and its data-only kin (src/core/world/blocks/environment/): Floor's defaults and constructor forms, its
-- variant math, its damage/deep/surface predicates, its wall and decoration lookup in init, and the defaults of
-- OverlayFloor, AirBlock, EmptyFloor, SpawnBlock, RemoveOre, RemoveWall and ShallowLiquid. What
-- needs a Pixmap or the UI errors "not yet ported"; EnvironmentDraws.spec holds what they draw to Java's, and the content check holds the base game's entries after init.

local assert = require("../../../../assert")
local AirBlock = require("../../../../../src/core/world/blocks/environment/AirBlock")
local Blocks = require("../../../../../src/core/content/Blocks")
local BuildPlan = require("../../../../../src/core/entities/units/BuildPlan")
local drawn = require("../../../../drawn")
local EmptyFloor = require("../../../../../src/core/world/blocks/environment/EmptyFloor")
local Floor = require("../../../../../src/core/world/blocks/environment/Floor")
local Mathf = require("../../../../../src/core/arc/math/Mathf")
local OverlayFloor = require("../../../../../src/core/world/blocks/environment/OverlayFloor")
local Point2 = require("../../../../../src/core/arc/math/geom/Point2")
local RemoveOre = require("../../../../../src/core/world/blocks/environment/RemoveOre")
local RemoveWall = require("../../../../../src/core/world/blocks/environment/RemoveWall")
local ShallowLiquid = require("../../../../../src/core/world/blocks/environment/ShallowLiquid")
local SpawnBlock = require("../../../../../src/core/world/blocks/environment/SpawnBlock")
local StaticWall = require("../../../../../src/core/world/blocks/environment/StaticWall")
local Vars = require("../../../../../src/core/Vars")

-- A fresh loader with the real content: init's lookups resolve through it, as they do in the game, whatever
-- other specs loaded before.
local function setup()
	Vars.init()
	Vars.content:createBaseContent()
end

return {
	["Floor(name) has upstream's defaults and variants, Floor(name, variants) keeps its count"] = function()
		setup()
		local floor = Floor.new("sand")
		assert.equal(floor.name, "sand")
		assert.equal(floor.variants, 3)
		assert.equal(floor.edge, "stone")
		assert.equal(floor.speedMultiplier, 1)
		assert.equal(floor.dragMultiplier, 1)
		assert.equal(floor.damageTaken, 0)
		assert.equal(floor.drownTime, 0)
		assert.equal(floor.liquidMultiplier, 1)
		assert.equal(floor.isLiquid, false)
		assert.equal(floor.supportsOverlay, false)
		assert.equal(floor.supportsBeingOverlaid, true)
		assert.equal(floor.shallow, false)
		assert.equal(floor.oreDefault, false)
		assert.equal(floor.oreScale, 24)
		assert.equal(floor.canShadow, true)
		assert.equal(floor.forceDrawLight, false)
		assert.equal(floor.needsSurface, true)
		assert.equal(floor.allowCorePlacement, false)
		assert.equal(floor.wallOre, false)
		assert.equal(floor.blendId, -1)
		assert.equal(floor.tilingVariants, 0)
		assert.equal(floor.autotile, false)
		assert.equal(floor.autotileMidVariants, 1)
		assert.equal(floor.autotileVariants, 1)
		assert.equal(floor.drawEdgeIn, true)
		assert.equal(floor.drawEdgeOut, true)
		assert.equal(floor.placeableLiquid, true)
		assert.equal(floor.allowRectanglePlacement, true)
		assert.equal(floor.instantBuild, true)
		assert.equal(floor.ignoreBuildDarkness, true)
		assert.equal(floor.obstructsLight, false)

		local loud = Floor.new("loud", 5)
		assert.equal(loud.variants, 5)
	end,

	["Floor.variant(x, y, max) draws like Java's, and variant(x, y) counts the regions"] = function()
		setup()
		local floor = Floor.new("sand")
		for _, case in { { 3, 7, 4 }, { 0, 0, 1 }, { -5, 9, 3 }, { 12, -4, 10 } } do
			local x, y, max = case[1], case[2], case[3]
			assert.equal(
				floor:variant(x, y, max),
				Mathf.randomSeedInt(Point2.pack(x, y), 0, math.max(0, max - 1)),
				`variant({x}, {y}, {max})`
			)
		end
		assert.equal(floor:variant(3, 7, 1), 0, "max 1 always draws 0")
		floor.variantRegions = { "a", "b", "c", "d" }
		assert.equal(floor:variant(3, 7), floor:variant(3, 7, 4), "of the regions it has")
	end,

	["Floor.damages, isDeep and hasSurface read the damage, drowning and surface flags"] = function()
		setup()
		local floor = Floor.new("sand")
		assert.equal(floor:damages(), false)
		assert.equal(floor:isDeep(), false)
		assert.equal(floor:hasSurface(), true)

		floor.damageTaken = 0.5
		assert.equal(floor:damages(), true)
		floor.damageTaken = 0
		floor.status = { damage = 2 }
		assert.equal(floor:damages(), true)
		floor.status = { damage = 0 }
		assert.equal(floor:damages(), false)

		floor.drownTime = 100
		assert.equal(floor:isDeep(), true)

		floor.isLiquid = true
		assert.equal(floor:hasSurface(), false)
		floor.isLiquid = false
		floor.solid = true
		assert.equal(floor:hasSurface(), false)
	end,

	["Floor.init finds the wall and the boulder, with the darksand fallback"] = function()
		setup()
		local sand = Floor.new("sand")
		sand:init()
		assert.truthy(sand.wall == Vars.content:block("sand-wall"), "the wall by name")
		-- init only looks a boulder up for a nil decoration, as Java's null check does; with Blocks.air loaded a
		-- fresh floor keeps air, and an explicit nil falls back to the lookup.
		assert.truthy(sand.decoration == Blocks.air, "a looked-up decoration stays air")
		sand.decoration = nil
		sand:init()
		assert.truthy(sand.decoration == Vars.content:block("sand-boulder"), "a nil decoration looks up")

		local lone = Floor.new("lone")
		lone:init()
		assert.truthy(lone.wall == Blocks.air, "no wall stays air")
		assert.truthy(lone.decoration == Blocks.air, "no boulder stays air")

		-- The darksand fallback, on an empty loader: only the dune wall the test registers exists, so the test
		-- never collides with the real content.
		Vars.init()
		local duneWall = StaticWall.new("dune-wall")
		local darksand = Floor.new("darksand")
		darksand:init()
		assert.truthy(darksand.wall == duneWall, "darksand falls back to dune")
		assert.truthy(darksand.decoration == Blocks.air, "a missing boulder stays air")
	end,

	["a liquid floor walks like water and ripples"] = function()
		setup()
		local Fx = require("../../../../../src/core/content/Fx")
		local water = Floor.new("water")
		water.isLiquid = true
		water:init()
		assert.equal(water.walkEffect, Fx.ripple, "a liquid's walk effect ripples")
		assert.equal(water.walkSound, nil, "sounds aren't ported")

		local sand = Floor.new("sand")
		sand:init()
		assert.equal(sand.walkEffect, Fx.none, "a dry floor keeps no walk effect")
	end,

	["Floor.shouldIndex is true, updateRender false, and the render loop hooks do nothing"] = function()
		setup()
		local floor = Floor.new("sand")
		assert.equal(floor:shouldIndex(nil), true)
		assert.equal(floor:updateRender(nil), false)
		floor:floorChanged(nil)
		floor:renderUpdate(nil)
		local state = Floor.UpdateRenderState.new(nil, floor)
		assert.equal(state.floor, floor)
		assert.equal(state.data, 0)
	end,

	["OverlayFloor is Floor without color, and places anywhere unless it is a wall ore"] = function()
		setup()
		local ore = OverlayFloor.new("ore")
		assert.equal(ore.useColor, false)
		assert.equal(ore:canPlaceOn(nil, nil, 0), true, "not a wall ore places anywhere")
		ore.wallOre = true
		assert.equal(
			drawn.drawnBy({ "ore1" }, function()
				ore.variants = 1
				ore:load()
				ore:drawBase(drawn.tileOf(nil, ore))
			end),
			{ "ore1" }
		)
	end,

	["RemoveOre and RemoveWall are editor tools with editor defaults"] = function()
		setup()
		local removeOre = RemoveOre.new("test-remove-ore")
		assert.equal(removeOre.variants, 0)
		assert.equal(removeOre.inEditor, false)
		assert.equal(removeOre:canReplace(nil), true)
		assert.equal(
			drawn.drawnBy({ "test-remove-ore" }, function()
				removeOre:load()
				removeOre:loadIcon()
				removeOre:drawPlan(BuildPlan.new(1, 2, 0, removeOre), nil, false)
			end),
			{ "test-remove-ore" }
		)

		local air = Vars.content:block("air")
		local removeWall = RemoveWall.new("test-remove-wall")
		assert.equal(removeWall.inEditor, false)
		assert.equal(removeWall:canReplace(air), false, "air is not replaced")
	end,

	["ShallowLiquid.set takes the liquid's properties and the floor's variants"] = function()
		setup()
		local water = Floor.new("test-water")
		water.isLiquid = true
		water.variants = 3
		local sand = Floor.new("test-sand")
		sand.variants = 2
		local shallow = ShallowLiquid.new("test-shallow")
		shallow:set(water, sand)
		assert.equal(shallow.isLiquid, true)
		assert.equal(shallow.shallow, true)
		assert.equal(shallow.variants, 2)
		assert.equal(shallow.liquidBase, water)
		assert.equal(shallow.floorBase, sand)
		assert.equal(shallow.status, water.status)
		assert.equal(shallow.liquidDrop, water.liquidDrop)
		assert.errors(function()
			shallow:createIcons(nil)
		end, "ShallowLiquid: not yet ported (Pixmap)")
	end,

	["AirBlock is hidden and only sets its decoration, EmptyFloor is a solid edge-drawer"] = function()
		setup()
		local air = AirBlock.new("test-air")
		assert.equal(air:isHidden(), true)
		air:init()
		assert.equal(air.decoration, air)
		assert.equal(air.wall, air, "init does not run Floor's")
		air:drawBase(nil)
		air:load()
		assert.equal(
			drawn.drawnBy({ "clear" }, function()
				assert.equal(drawn.regionNames(air:getVariantRegions()), { "clear" })
				air:drawBase(nil)
			end),
			{}
		)

		local empty = EmptyFloor.new("test-empty")
		assert.equal(empty.variants, 0)
		assert.equal(empty.solid, true)
		assert.equal(empty.drawEdgeOut, false)
		assert.equal(empty.supportsBeingOverlaid, false)
		assert.equal(
			drawn.drawnBy({ "ore1" }, function()
				local ore = OverlayFloor.new("ore", 1)
				ore.variants = 1
				ore:load()
				empty:drawBase(drawn.tileOf(empty, ore))
			end),
			{ "ore1" }
		)

		local spawn = SpawnBlock.new("test-spawn")
		assert.equal(spawn.variants, 0)
		assert.equal(spawn.needsSurface, false)
		assert.equal(
			drawn.drawnBy({ "test-spawn" }, function()
				spawn:load()
				local tile = drawn.tileOf(nil, spawn)
				spawn:drawBase(tile)
				tile.isEditorTile = function(): boolean
					return true
				end
				spawn:drawBase(tile)
			end),
			{ "test-spawn" },
			"only on the editor's tiles"
		)
	end,
}
