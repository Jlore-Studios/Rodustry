--!strict
-- Rodustry: derived from Arc arc-core/test/PixmapTest.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: no natives to load, and raycasts, a benchmark, runs each a thousand times.

local assert = require("../../assert")
local Color = require("../../../src/core/arc/graphics/Color")
local Intersector = require("../../../src/core/arc/math/geom/Intersector")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Pixmap = require("../../../src/core/arc/graphics/Pixmap")
local Rect = require("../../../src/core/arc/math/geom/Rect")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

local rect = Rect.new()
local v1, v2 = Vec2.new(), Vec2.new()

local function randomize()
	rect:set(Mathf.random(30), Mathf.random(30), 8, 8)
	v1:set(Mathf.random(30), Mathf.random(30))
	v2:set(Mathf.random(30), Mathf.random(30))
end

return {
	pixmapCreate = function()
		local pix = Pixmap.new(100, 100)
		pix:fillCircle(50, 50, 30, Color.red:rgba())

		assert.equal(pix:get(50, 50), Color.red:rgba())
		assert.equal(pix:get(54, 54), Color.red:rgba())
		assert.equal(pix:get(0, 0), 0)
	end,

	pixmapBounds = function()
		local x = 176

		local base = Pixmap.new(176, 269)
		local crop = Pixmap.new(176, 176)

		crop:draw(base, 0, 176, x, x, 0, 0, x, x, true)
	end,

	testPixmapDraw = function()
		local src = Pixmap.new(500, 500)
		local dst = src:copy()

		for x = 0, src.width - 1 do
			for y = 0, src.height - 1 do
				src:setRaw(x, y, Mathf.rand:nextInt())
			end
		end

		for _ = 1, 50 do
			dst:draw(src, Mathf.randomInt(src.width), Mathf.randomInt(src.height))
		end
	end,

	raycasts = function()
		local results = 0

		for _ = 1, 1000 do
			randomize()

			results += if Intersector.intersectSegmentRectangle(v1, v2, rect) then 1 else 0
		end

		for _ = 1, 1000 do
			randomize()

			local x, y, w, h = rect.x, rect.y, rect.width, rect.height
			results += if Intersector.intersectSegmentRectangleFast(v1.x, v1.y, v2.x, v2.y, x, y, w, h) then 1 else 0
		end

		-- Upstream only logs the count.
		assert.truthy(results > 0 and results < 2000)
	end,
}
