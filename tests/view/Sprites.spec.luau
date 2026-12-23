--!strict
-- Rodustry: original file (GPL-3.0).
-- The sprite manifest (tools/sprites, src/view/Sprites.luau): the atlas it makes, and what stays out of it.
local assert = require("../assert")
local fs = require("@lune/fs")
local json = require("../../tools/json")
local lib = require("../../tools/sprites/lib")
local Sprites = require("../../src/view/Sprites")
local Texture = require("../../src/core/arc/graphics/Texture")

local manifest = fs.readFile(lib.MANIFEST)
local rows = json.decode(manifest)

return {
	["SpriteData is what tools/sprites writes from the manifest"] = function()
		assert.truthy(fs.readFile(lib.MODULE) == lib.module(manifest), "run lune run tools/sprites generate")
	end,

	["every sprite is in the atlas, with a texture of its own"] = function()
		local atlas = Sprites.atlas()
		assert.equal(atlas:getRegions().size, #rows)
		assert.equal(atlas:getTextures().size, #rows)
		for i, row in rows do
			local r = atlas:getRegions():get(i - 1)
			local crop = row[5] or { 0, 0, row[3], row[4] }
			assert.equal(
				{ r.name, r.texture.name, r.texture.width, r.texture.height } :: { any },
				{ row[1], row[1], row[3], row[4] }
			)
			assert.equal({ r:getX(), r:getY(), r.width, r.height }, crop, row[1])
			assert.truthy(crop[1] + crop[3] <= row[3] and crop[2] + crop[4] <= row[4], row[1])
			assert.truthy(atlas:find(row[1]) == r, "names are unique")
		end
		assert.equal(atlas:find("no such sprite").name, "error")
	end,

	["whole, cropped and nine patch sprites"] = function()
		local atlas = Sprites.atlas()
		local whole = atlas:find("additive-reconstructor")
		assert.equal({ whole.u, whole.v, whole.u2, whole.v2, whole.width }, { 0, 0, 1, 1, 96 })
		assert.equal({ whole.offsetX, whole.originalWidth }, { 0, 0 }, "as upstream's atlas has it")
		assert.truthy(whole.texture:getMinFilter() == Texture.TextureFilter.nearest)
		assert.truthy(whole.texture:getUWrap() == Texture.TextureWrap.clampToEdge)

		local cropped = atlas:find("advanced-launch-pad-light")
		assert.equal(
			{ cropped.width, cropped.height, cropped.offsetX, cropped.offsetY, cropped.originalWidth },
			{ 62, 62, 17, 17, 96 }
		)
		local bar = atlas:createPatch("bar-top")
		assert.equal({ bar:getLeftWidth(), bar:getRightWidth(), bar:getTotalWidth() }, { 9, 10, 27 })
		assert.equal({ bar:getTopHeight(), bar:getBottomHeight(), bar:getTotalHeight() }, { 9, 10, 36 })
	end,

	["no logo, sound or music is in it"] = function()
		for _, row in rows do
			assert.truthy(string.find(row[1], "logo", 1, true) == nil, row[1])
			assert.truthy(string.match(row[2], "%.png$") ~= nil, row[2])
		end
	end,
}
