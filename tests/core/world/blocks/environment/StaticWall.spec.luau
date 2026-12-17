--!strict
-- Rodustry: original file (GPL-3.0).
-- The walls (src/core/world/blocks/environment/): StaticWall's solid cached defaults, its variant math, its
-- replacement rule, and StaticTree's and ColoredWall's forms. Autotiling and Tile paths error "not yet ported";
-- the content check holds the base game's walls after init.

local assert = require("../../../../assert")
local Color = require("../../../../../src/core/arc/graphics/Color")
local ColoredWall = require("../../../../../src/core/world/blocks/environment/ColoredWall")
local Mathf = require("../../../../../src/core/arc/math/Mathf")
local Point2 = require("../../../../../src/core/arc/math/geom/Point2")
local StaticTree = require("../../../../../src/core/world/blocks/environment/StaticTree")
local StaticWall = require("../../../../../src/core/world/blocks/environment/StaticWall")
local TallBlock = require("../../../../../src/core/world/blocks/environment/TallBlock")
local TreeBlock = require("../../../../../src/core/world/blocks/environment/TreeBlock")
local Vars = require("../../../../../src/core/Vars")

local function setup()
	Vars.init()
end

return {
	["a static wall is solid, cached and replaceable only by static walls"] = function()
		setup()
		local wall = StaticWall.new("sand-wall")
		assert.equal(wall.breakable, false)
		assert.equal(wall.alwaysReplace, false)
		assert.equal(wall.unitMoveBreakable, false)
		assert.equal(wall.solid, true)
		assert.equal(wall.variants, 2)
		assert.equal(wall.allowRectanglePlacement, true)
		assert.equal(wall.instantBuild, true)
		assert.equal(wall.ignoreBuildDarkness, true)
		assert.equal(wall.placeableLiquid, true)
		assert.equal(wall.autotile, false)
		assert.equal(wall.autotileMidVariants, 1)

		local other = StaticWall.new("other-wall")
		local tree = StaticTree.new("pine")
		assert.equal(wall:canReplace(other), true, "a static wall replaces one")
		assert.equal(wall:canReplace(tree), true, "a subclass counts")
		assert.equal(wall:canReplace(wall), true, "itself counts")
		other.privileged = true
		assert.equal(wall:canReplace(other), true, "a static wall replaces one whatever Block says")
		assert.equal(StaticWall.instanceOf(tree), true)
		assert.equal(StaticWall.instanceOf(wall), true)
		assert.equal(StaticWall.instanceOf({}), false)
	end,

	["StaticWall.variant(x, y, max) draws like Java's"] = function()
		setup()
		local wall = StaticWall.new("sand-wall")
		for _, case in { { 3, 7, 4 }, { 0, 0, 1 }, { -5, 9, 2 } } do
			local x, y, max = case[1], case[2], case[3]
			assert.equal(
				wall:variant(x, y, max),
				Mathf.randomSeedInt(Point2.pack(x, y), 0, math.max(0, max - 1)),
				`variant({x}, {y}, {max})`
			)
		end
	end,

	["autotiling, loading and the world's tiles error not yet ported"] = function()
		setup()
		local wall = StaticWall.new("sand-wall")
		assert.errors(function()
			wall:drawBase(nil)
		end, "StaticWall: not yet ported (rendering)")
		assert.errors(function()
			wall:checkAutotileSame(nil, nil)
		end, "StaticWall: not yet ported (Tile)")
		assert.errors(function()
			wall:load()
		end, "StaticWall: not yet ported (rendering)")
		assert.errors(function()
			wall:eq(0, 0)
		end, "StaticWall: not yet ported (World)")
	end,

	["a static tree is a static wall without variants"] = function()
		setup()
		local tree = StaticTree.new("pine")
		assert.equal(tree.variants, 0)
		assert.equal(tree.solid, true)
		assert.errors(function()
			tree:drawBase(nil)
		end, "StaticTree: not yet ported (rendering)")
	end,

	["a colored wall saves its color, defaulting to white"] = function()
		setup()
		local wall = ColoredWall.new("colored-wall")
		assert.equal(wall.saveData, true)
		assert.equal(wall.editorConfigurable, true)
		assert.equal(wall.saveConfig, true)
		wall:init()
		assert.equal(wall.defaultColor, Color.white)
		assert.equal(wall.defaultColorRgba, Color.white:rgba())
		assert.equal(wall.lastConfig, Color.white:rgba())
		assert.errors(function()
			wall:getConfig(nil)
		end, "ColoredWall: not yet ported (Tile)")
		assert.errors(function()
			wall:minimapColor(nil)
		end, "ColoredWall: not yet ported (Tile)")
		assert.errors(function()
			wall:buildEditorConfig(nil)
		end, "ColoredWall: not yet ported (UI)")
	end,

	["a tree sways without drawing its shadow, a tall block with its own"] = function()
		setup()
		local tree = TreeBlock.new("willow")
		assert.equal(tree.solid, true)
		assert.equal(tree.clipSize, 90)
		assert.equal(tree.customShadow, true)
		assert.equal(tree.shadowOffset, -4)
		tree:drawShadow(nil)
		assert.errors(function()
			tree:drawBase(nil)
		end, "TreeBlock: not yet ported (rendering)")

		local tall = TallBlock.new("crystal")
		assert.equal(tall.solid, true)
		assert.equal(tall.clipSize, 90)
		assert.equal(tall.customShadow, true)
		assert.equal(tall.shadowOffset, -3)
		tall:init()
		assert.equal(tall.hasShadow, true)
		tall:drawShadow(nil)
		assert.errors(function()
			tall:drawBase(nil)
		end, "TallBlock: not yet ported (rendering)")
		assert.errors(function()
			tall:icons()
		end, "TallBlock: not yet ported (rendering)")
	end,
}
