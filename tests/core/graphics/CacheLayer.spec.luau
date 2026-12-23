--!strict
-- Rodustry: original file (GPL-3.0).
-- CacheLayer (src/core/graphics/CacheLayer.luau) against CacheLayer.java: init()'s default layers and ids, add and
-- addLast, each ShaderLayer's shader, and what it draws around its layer. Renderers.spec holds that to Java.

local assert = require("../../assert")
local CacheLayer = require("../../../src/core/graphics/CacheLayer")
local Color = require("../../../src/core/arc/graphics/Color")
local drawn = require("../../drawn")
local DrawList = require("../../../src/view/DrawList")
local FrameBuffer = require("../../../src/core/arc/graphics/gl/FrameBuffer")
local Shaders = require("../../../src/core/graphics/Shaders")
local Vars: any = require("../../../src/core/Vars")

return {
	["init makes the nine default layers, in Java's order"] = function()
		CacheLayer.init()
		local names = {
			"water",
			"mud",
			"tar",
			"slag",
			"arkycite",
			"cryofluid",
			"space",
			"normal",
			"walls",
		}
		assert.equal(#CacheLayer.all, 9)
		for i, name in names do
			local layer = CacheLayer[name]
			assert.equal(layer.id, i - 1, name)
			assert.equal(CacheLayer.all[i], layer, name)
		end
		for _, name in { "water", "mud", "tar", "slag", "arkycite", "cryofluid" } do
			assert.equal(CacheLayer[name].liquid, true, name)
		end
		for _, name in { "water", "mud", "tar", "slag", "arkycite", "cryofluid", "space" } do
			assert.equal(CacheLayer[name].shader.name, name)
			assert.truthy(CacheLayer[name].shader == Shaders[name], name)
		end
		assert.equal(CacheLayer.space.liquid, false)
		assert.equal(CacheLayer.normal.liquid, false)
	end,

	["init starts over, and the base layer's begin and end stay empty"] = function()
		CacheLayer.init()
		CacheLayer.init()
		assert.equal(#CacheLayer.all, 9)
		assert.equal(CacheLayer.normal.id, 7)
		CacheLayer.normal:begin()
		CacheLayer.normal:end_()
	end,

	["addLast appends with new ids, and add inserts at an index"] = function()
		CacheLayer.init()
		local extra = CacheLayer.new()
		CacheLayer.addLast({ extra })
		assert.equal(#CacheLayer.all, 10)
		assert.equal(extra.id, 9)
		local inserted = CacheLayer.new()
		CacheLayer.add(2, inserted)
		assert.equal(#CacheLayer.all, 11)
		assert.equal(inserted.id, 2)
		assert.equal(CacheLayer.all[3], inserted)
		assert.equal(CacheLayer.normal.id, 8)
		assert.equal(extra.id, 10)
	end,

	["add's array form registers before the normal layer, one at a time"] = function()
		CacheLayer.init()
		local first, second = CacheLayer.new(), CacheLayer.new()
		CacheLayer.add({ first, second })
		assert.equal(second.id, 7)
		assert.equal(first.id, 8)
		assert.equal(CacheLayer.normal.id, 9)
	end,

	["a ShaderLayer draws into the effect buffer, then that through its shader, where water is animated"] = function()
		CacheLayer.init()
		local list = drawn.setupRenderer()
		local renderer, starts = Vars.renderer, 0
		renderer.effectBuffer = FrameBuffer.new(8, 8)
		renderer.blocks = {
			floor = {
				beginDraw = function()
					starts += 1
				end,
			},
		}
		local ok, err = pcall(function()
			renderer.animateWater = false
			CacheLayer.water:begin()
			CacheLayer.water:end_()
			list:finish()
			assert.equal(list.count, 0)
			assert.equal(starts, 0)

			renderer.animateWater = true
			CacheLayer.tar:begin()
			assert.equal(starts, 1)
			assert.equal(renderer.effectBuffer:isBound(), true)
			CacheLayer.tar:end_()
			assert.equal(starts, 2)
			assert.equal(renderer.effectBuffer:isBound(), false)
			list:finish()
			assert.equal(list.count, 3)
			assert.equal(list:source(0).name, "bufferBegin")
			assert.equal(list:source(0).clear:equals(Color.clear), true)
			assert.equal(list:source(1).name, "bufferEnd")
			assert.equal(list:kind(2), DrawList.BLIT)
			assert.equal(list:source(2).shader, Shaders.tar)
			assert.equal(list:source(2).texture, renderer.effectBuffer:getTexture())
		end)
		drawn.teardownRenderer()
		assert.equal(ok, true, tostring(err))
	end,
}
