--!strict
-- Rodustry: original file (GPL-3.0).
-- OreBlock (src/core/world/blocks/environment/OreBlock.luau): its three constructors, setup's wall-ore naming,
-- init's item-drop requirement, and getDisplayName. Rendering errors "not yet ported"; the content check holds the
-- base game's ores after init, wall ores reading "???wallore???" as Java's own dump does.

local assert = require("../../../../assert")
local Color = require("../../../../../src/core/arc/graphics/Color")
local OreBlock = require("../../../../../src/core/world/blocks/environment/OreBlock")
local OverlayFloor = require("../../../../../src/core/world/blocks/environment/OverlayFloor")
local Vars = require("../../../../../src/core/Vars")

local function setup()
	Vars.init()
end

-- An item with the fields setup reads.
local function fakeOre(name: string): any
	return { name = name, localizedName = name, color = Color.new(1, 0.5, 0, 1) }
end

return {
	["OreBlock(name, ore) takes the ore's name, item and color"] = function()
		setup()
		local copper = fakeOre("copper")
		local ore = OreBlock.new("ore-copper", copper)
		assert.equal(ore.name, "ore-copper")
		assert.equal(ore.localizedName, "copper")
		assert.equal(ore.itemDrop, copper)
		assert.equal(ore.variants, 3)
		assert.equal(ore.useColor, true)
		assert.equal(ore.mapColor, copper.color, "setup shares the ore's color")
	end,

	["OreBlock(ore) is named for the ore, OreBlock(name) waits for setup"] = function()
		setup()
		local lead = fakeOre("lead")
		local named = OreBlock.new(lead)
		assert.equal(named.name, "ore-lead")
		assert.equal(named.localizedName, "lead")
		assert.equal(named.itemDrop, lead)

		local bare = OreBlock.new("ore-void")
		assert.equal(bare.itemDrop, nil)
		assert.equal(bare.useColor, true)
		assert.equal(bare.variants, 3)
		bare:setup(lead)
		assert.equal(bare.itemDrop, lead)
		assert.equal(bare.localizedName, "lead")
	end,

	["setup names a wall ore with the bundle's missing key, as Java's dump does"] = function()
		setup()
		local thorium = fakeOre("thorium")
		local wall = OreBlock.new("ore-wall-thorium", thorium)
		wall.wallOre = true
		wall:setup(thorium)
		assert.equal(wall.localizedName, "thorium ???wallore???")
	end,

	["init runs setup when the ore is there, and errors without one"] = function()
		setup()
		local coal = fakeOre("coal")
		local ore = OreBlock.new("ore-coal", coal)
		ore:init()
		assert.equal(ore.localizedName, "coal")
		assert.equal(ore:getDisplayName(nil), "coal", "the display name is the ore's")

		local bare = OreBlock.new("ore-void")
		assert.errors(function()
			bare:init()
		end, "IllegalArgumentException: ore-void must have an item drop!")
	end,

	["an ore is an overlay floor, and its icons need rendering"] = function()
		setup()
		local ore = OreBlock.new("ore-coal", fakeOre("coal"))
		assert.equal(getmetatable(ore), OreBlock)
		assert.equal(getmetatable(getmetatable(ore)), OverlayFloor)
		assert.errors(function()
			ore:createIcons(nil)
		end, "OreBlock: not yet ported (rendering)")
	end,
}
