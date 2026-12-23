--!strict
-- Rodustry: original file (GPL-3.0).
-- FrameBuffer (src/core/arc/graphics/gl/FrameBuffer.luau) and CacheBatch (src/core/arc/graphics/g2d/CacheBatch.luau):
-- the rules of FrameBuffer.java, GLFrameBuffer.java and CacheBatch.java that Renderers.spec, which holds them to Java's
-- drawing, has no use for.
local assert = require("../../../../assert")
local Blending: any = require("../../../../../src/core/arc/graphics/Blending")
local CacheBatch = require("../../../../../src/core/arc/graphics/g2d/CacheBatch")
local Color = require("../../../../../src/core/arc/graphics/Color")
local Core: any = require("../../../../../src/core/arc/Core")
local Draw: any = require("../../../../../src/core/arc/graphics/g2d/Draw")
local DrawList = require("../../../../../src/view/DrawList")
local FrameBuffer = require("../../../../../src/core/arc/graphics/gl/FrameBuffer")
local keep = require("../../../../keep")
local Texture = require("../../../../../src/core/arc/graphics/Texture")
local TextureRegion = require("../../../../../src/core/arc/graphics/g2d/TextureRegion")

return keep({ Core }, {
	["a buffer is two pixels wide and high at least, and keeps its filters as it is resized"] = function()
		local buffer = FrameBuffer.new()
		assert.equal({ buffer:getWidth(), buffer:getHeight() }, { 2, 2 })
		local first = buffer:getTexture()
		assert.equal(first:getMinFilter(), Texture.TextureFilter.linear)
		assert.equal(first:getMagFilter(), Texture.TextureFilter.linear)
		first:setFilter(Texture.TextureFilter.linear, Texture.TextureFilter.nearest)

		buffer:resize(0, 1)
		assert.equal(buffer:getTexture() == first, true, "the size is the same")
		assert.equal(buffer:resizeCheck(2, 2), false)
		assert.equal(buffer:resizeCheck(2, 5), true)
		assert.equal(buffer:resizeCheck(7, 5), true)

		local texture = buffer:getTexture()
		assert.equal({ texture.width, texture.height }, { 7, 5 })
		assert.equal(texture:getMinFilter(), Texture.TextureFilter.linear)
		assert.equal(texture:getMagFilter(), Texture.TextureFilter.nearest)
		assert.equal(first:isDisposed(), true)
		assert.equal(texture:isDisposed(), false)
		buffer:dispose()
		assert.equal(texture:isDisposed(), true)
	end,

	["a buffer begun within another goes back to it, and can't begin twice"] = function()
		local list = DrawList.new()
		Core.batch = list
		local outer, inner = FrameBuffer.new(), FrameBuffer.new()
		local color = Color.new(1, 0, 0, 1)
		assert.equal(FrameBuffer.bufferNesting, 0)
		outer:begin(color)
		color.r = 0
		inner:begin()
		assert.equal(FrameBuffer.bufferNesting, 2)
		assert.equal({ outer:isBound(), inner:isBound() }, { false, true })
		assert.errors(function()
			inner:begin()
		end, "Do not begin() twice")
		inner:end_()
		assert.equal({ outer:isBound(), inner:isBound() }, { true, false })
		outer:end_()
		assert.equal({ outer:isBound(), inner:isBound() }, { false, false })
		assert.equal(FrameBuffer.bufferNesting, 0)

		local steps = {}
		for i = 0, list.count - 1 do
			local step = list:source(i)
			table.insert(steps, `{step.name} {if step.buffer == outer then "outer" else "inner"}`)
		end
		assert.equal(steps, { "bufferBegin outer", "bufferBegin inner", "bufferEnd inner", "bufferEnd outer" })
		assert.equal(list:source(0).clear.r, 1, "the color as it was")
		assert.equal(list:source(1).clear, nil)
	end,

	["what waits in the batch is drawn before a buffer begins, and before it ends"] = function()
		local list = DrawList.new()
		Core.batch = list
		local region = TextureRegion.new(Texture.new("spot", 4, 4))
		Draw.sort(true)
		local buffer = FrameBuffer.new()
		Draw.rect(region, 1, 1)
		buffer:begin()
		Draw.rect(region, 2, 2)
		buffer:end_()
		Draw.sort(false)
		assert.equal(list.count, 4)
		assert.equal(list:kind(0), DrawList.SPRITE)
		assert.equal(list:source(1).name, "bufferBegin")
		assert.equal(list:kind(2), DrawList.SPRITE)
		assert.equal(list:source(3).name, "bufferEnd")
	end,

	["a CacheBatch draws into its cache, in order, whatever the layer or the mix color, and takes no shader"] = function()
		local cache = DrawList.new()
		local batch = CacheBatch.new(cache)
		Core.batch = batch
		local region = TextureRegion.new(Texture.new("spot", 4, 4))
		Draw.color(1, 0, 0, 1)
		Draw.mixcol(Color.white, 1)
		Draw.z(50)
		Draw.rect(region, 1, 1)
		Draw.z(10)
		Draw.color()
		Draw.rect(region, 2, 2)
		batch:flush()
		assert.equal(cache.count, 2)
		local x, _, color = cache:corner(0, 0)
		assert.equal(x < 1, true)
		assert.equal(color, 0xfe0000ff)
		assert.equal(cache:color(1), 0xfeffffff)
		assert.equal(cache:mixColor(0), 0)
		assert.equal(cache:blend(0), Blending.normal)
		assert.errors(function()
			batch:setShader({}, true)
		end, "not yet ported")
	end,
})
