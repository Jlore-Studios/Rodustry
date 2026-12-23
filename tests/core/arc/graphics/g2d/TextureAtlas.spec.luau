--!strict
-- Rodustry: original file (GPL-3.0).
-- TextureAtlas (src/core/arc/graphics/g2d/TextureAtlas.luau): finding regions, the error region and what isn't ported.
local assert = require("../../../../assert")
local Texture = require("../../../../../src/core/arc/graphics/Texture")
local TextureAtlas = require("../../../../../src/core/arc/graphics/g2d/TextureAtlas")
local TextureRegion = require("../../../../../src/core/arc/graphics/g2d/TextureRegion")

local AtlasRegion = TextureAtlas.AtlasRegion

return {
	["find gives a region, the default, the error region, or throws"] = function()
		local atlas = TextureAtlas.new()
		assert.errors(function()
			atlas:find("router")
		end, 'The region "router" does not exist!')
		assert.equal(atlas:find("error"), nil)
		assert.equal(atlas:setErrorRegion("error"), false, "there is none yet")

		local texture = Texture.new("page", 64, 64)
		local router = atlas:addRegion("router", texture, 0, 32, 32, 16)
		assert.truthy(atlas:find("router") == router)
		assert.equal(
			{ router.name, router.width, router.height, router.originalWidth, router.packedHeight } :: { any },
			{ "router", 32, 16, 32, 16 }
		)
		assert.equal(atlas:has("router"), true)
		assert.equal(atlas:has("conveyor"), false)

		local bad = atlas:addRegion("oh-no", texture, 0, 0, 1, 1)
		assert.equal(atlas:setErrorRegion("oh-no"), true)
		assert.equal(atlas:setErrorRegion("router"), false, "it is set once")
		assert.truthy(atlas:find("conveyor") == bad)
		assert.equal(atlas:isFound(bad), false)
		assert.equal(atlas:isFound(router), true)

		assert.truthy(atlas:find("conveyor", "router") == router)
		assert.truthy(atlas:find("conveyor", router) == router)
		assert.equal(atlas:find("conveyor", nil), nil, "a null default is one")
		assert.truthy(atlas:find("oh-no", router) == router, "the error region counts as none")
		assert.truthy(atlas:find("router", bad) == router)
	end,

	["regions, textures and the white pixel"] = function()
		local atlas = TextureAtlas.new()
		local texture = Texture.new("page", 64, 64)
		local white = atlas:addRegion("white", texture, 0, 0, 1, 1)
		local copy = atlas:addRegion("copy", TextureRegion.newInt(texture, 8, 4, 20, 10))
		assert.equal({ copy:getX(), copy:getY(), copy.width, copy.height }, { 8, 4, 20, 10 })
		assert.truthy(atlas:white() == white)
		assert.equal(atlas:getRegions().size, 2)
		assert.truthy(atlas:getRegionMap():get("copy") == copy)
		assert.equal(atlas:getTextures().size, 1)
		assert.truthy(atlas:texture() == texture)
		atlas:dispose()
		assert.equal(texture:isDisposed(), true)
		assert.equal(atlas:getTextures().size, 0)

		local blank = TextureAtlas.blankAtlas():white()
		assert.equal({ blank.name, blank.width, blank.height } :: { any }, { "unknown", 1, 1 })
	end,

	["an AtlasRegion copies another's name and offsets"] = function()
		local region = AtlasRegion.new(Texture.new("page", 64, 64), 1, 2, 3, 4)
		region.name = "r"
		region.offsetX, region.offsetY = 5, 6
		region.splits = { 1, 2, 3, 4 }
		region.rotate = true
		local copy = AtlasRegion.new(region)
		assert.equal(
			{ copy.name, copy.offsetX, copy.offsetY, copy.packedWidth, copy.originalHeight, copy.rotate } :: { any },
			{ "r", 5, 6, 3, 4, true }
		)
		assert.truthy(copy.splits == region.splits)
		assert.equal(copy:toString(), "r")
		assert.truthy(AtlasRegion.instanceOf(copy) and TextureRegion.instanceOf(copy))
		assert.truthy(not AtlasRegion.instanceOf(TextureRegion.new()))
	end,

	["what needs a Pixmap, a Drawable or a NinePatch errors"] = function()
		local atlas = TextureAtlas.new()
		for name, what in
			{
				getPixmap = "Pixmap",
				getPixmaps = "Pixmap",
				disposePixmap = "Pixmap",
				drawable = "Drawable",
				getDrawable = "Drawable",
				getDrawables = "Drawable",
				createPatch = "NinePatch",
			}
		do
			assert.errors(function()
				atlas[name](atlas, "x")
			end, `not yet ported ({what})`, name)
		end
	end,

	["a Texture's filters and wraps"] = function()
		local texture = Texture.new("t", 3, 4)
		local Filter, Wrap = Texture.TextureFilter, Texture.TextureWrap
		assert.truthy(texture:getMinFilter() == Filter.nearest and texture:getMagFilter() == Filter.nearest)
		assert.truthy(texture:getUWrap() == Wrap.clampToEdge and texture:getVWrap() == Wrap.clampToEdge)
		texture:setFilter(Filter.linear)
		assert.truthy(texture:getMinFilter() == Filter.linear and texture:getMagFilter() == Filter.linear)
		texture:setFilter(Filter.mipMapLinearLinear, Filter.nearest)
		assert.truthy(texture:getMinFilter() == Filter.mipMapLinearLinear and texture:getMagFilter() == Filter.nearest)
		texture:setWrap(Wrap["repeat"])
		assert.truthy(texture:getUWrap() == Wrap["repeat"] and texture:getVWrap() == Wrap["repeat"])
		texture:setWrap(Wrap.mirroredRepeat, Wrap.clampToEdge)
		assert.truthy(texture:getUWrap() == Wrap.mirroredRepeat and texture:getVWrap() == Wrap.clampToEdge)
		assert.equal(Texture.isMipMap(Filter.linear), false)
		assert.equal(Texture.isMipMap(Filter.mipMap), true)
		assert.equal(texture:getDepth(), 0)
		assert.equal(texture:toString(), "t")
		assert.truthy(Texture.instanceOf(texture) and not Texture.instanceOf({}))
	end,
}
