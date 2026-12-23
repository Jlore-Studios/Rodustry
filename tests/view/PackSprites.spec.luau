--!strict
-- Rodustry: original file (GPL-3.0).
local PackSprites = require("../../src/view/PackSprites")
local Sprites = require("../../src/view/Sprites")
local assert = require("../assert")

return {
	["a pack's sprites are in the atlas until they are taken out"] = function()
		local atlas = Sprites.atlas()
		local textures, duo, icon = atlas:getTextures().size, atlas:find("duo"), atlas:drawable("duo")
		local drop = PackSprites.add(atlas, {
			["dp-a"] = { image = "x", width = 32, height = 48 },
			duo = { image = "y", width = 8, height = 8 },
		})
		local region = atlas:find("dp-a")
		assert.equal({ region.name, region.texture.name }, { "dp-a", "dp-a" })
		assert.equal({ region.width, region.height, region.texture.width, region.texture.height }, { 32, 48, 32, 48 })
		assert.equal({ region.u, region.v, region.u2, region.v2 }, { 0, 0, 1, 1 })
		assert.equal(atlas:find("duo").width, 8)
		assert.truthy(atlas:drawable("duo") ~= icon, "a drawable of the one before isn't kept")
		assert.equal(atlas:getTextures().size, textures + 2)

		drop()
		assert.equal(atlas:has("dp-a"), false)
		assert.equal(atlas:find("duo"), duo)
		assert.equal(atlas:drawable("duo"):getRegion(), duo)
		assert.equal(atlas:getTextures().size, textures)
		drop()
		assert.equal(atlas:find("duo"), duo, "it is done once")
	end,
}
