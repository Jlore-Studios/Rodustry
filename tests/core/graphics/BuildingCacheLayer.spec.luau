--!strict
-- Rodustry: original file (GPL-3.0).
-- BuildingCacheLayer (src/core/graphics/BuildingCacheLayer.luau) against BuildingCacheLayer.java: under and normal,
-- their layers, and the layers array.

local assert = require("../../assert")
local BuildingCacheLayer = require("../../../src/core/graphics/BuildingCacheLayer")
local Layer = require("../../../src/core/graphics/Layer")

return {
	["under draws half a layer below normal, and layers holds both"] = function()
		assert.equal(BuildingCacheLayer.under.ordinal, 0)
		assert.equal(BuildingCacheLayer.normal.ordinal, 1)
		assert.equal(BuildingCacheLayer.normal.layer, Layer.block)
		assert.equal(BuildingCacheLayer.under.layer, Layer.block - 0.5)
		assert.equal(BuildingCacheLayer.amount, 2)
		assert.equal(#BuildingCacheLayer.all, 2)
		assert.equal(BuildingCacheLayer.all[1], BuildingCacheLayer.under)
		assert.equal(BuildingCacheLayer.layers[1], BuildingCacheLayer.under.layer)
		assert.equal(BuildingCacheLayer.layers[2], BuildingCacheLayer.normal.layer)
	end,
}
