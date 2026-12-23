--!strict
-- Rodustry: original file (GPL-3.0).
-- ScissorStack (src/core/arc/graphics/g2d/ScissorStack.luau) against Java's, by scissorstack.json
-- (tools/extract/VectorsView.java): random pushes and pops, and what is clipped after each.
local assert = require("../../../../assert")
local Core = require("../../../../../src/core/arc/Core")
local drawn = require("../../../../drawn")
local json = require("../../../../../tools/json")
local Mat = require("../../../../../src/core/arc/math/Mat")
local Num = require("../../../../../src/core/java/Num")
local Rect = require("../../../../../src/core/arc/math/geom/Rect")
local ScissorStack = require("../../../../../src/core/arc/graphics/g2d/ScissorStack")

local f32 = Num.f32

local vectors = json.decode(require("@lune/fs").readFile("data/upstream/vectors/scissorstack.json"))

local function rect(v: { number }): Rect.Rect
	return Rect.new(f32(v[1]), f32(v[2]), f32(v[3]), f32(v[4]))
end

local function same(got: any, want: { number }, name: string)
	assert.equal(
		{ got.x, got.y, got.width, got.height },
		{ f32(want[1]), f32(want[2]), f32(want[3]), f32(want[4]) },
		name
	)
end

return {
	["pushes, pops and what they clip are Java's"] = function()
		local list = drawn.setup()
		local graphics = Core.graphics
		Core.graphics = {
			getWidth = function(): number
				return 640
			end,
			getHeight = function(): number
				return 360
			end,
		}
		local clipped: { number }? = nil
		local depth = 0
		for i, step in vectors.steps do
			local name = `step {i}`
			list:begin()
			local kind, r = step[1], rect(step[2])
			if kind == 2 then
				same(ScissorStack.pop(), step[3], name)
				depth -= 1
			else
				local pushed = if kind == 0 then ScissorStack.push(r) else ScissorStack.pushWorld(r)
				assert.equal(pushed, step[3], name)
				if pushed then
					depth += 1
					assert.truthy(ScissorStack.peek() == r)
				end
			end
			same(r, step[4], `{name}: the rectangle after`)
			list:finish()
			for c = 0, list.count - 1 do
				local source = list:source(c)
				assert.equal(source.name, "scissor")
				clipped = if source.x == nil then nil else { source.x, source.y, source.width, source.height }
			end
			assert.equal(clipped, step[5], `{name}: the scissor`)
			same(ScissorStack.getViewport(), step[6], `{name}: the viewport`)
		end
		for _ = 1, depth do
			ScissorStack.pop()
		end
		Core.graphics = graphics
		drawn.teardownRenderer()
	end,

	["an area through a transform and a viewport is Java's"] = function()
		drawn.setup()
		for i, view in vectors.views do
			local v, d = view[2], view[3]
			local transform = Mat.new():setToTranslation(f32(d[1]), f32(d[2]))
			local scissor = Rect.new()
			ScissorStack.calculateScissors(
				Core.camera,
				transform,
				rect(view[1]),
				scissor,
				f32(v[1]),
				f32(v[2]),
				f32(v[3]),
				f32(v[4])
			)
			same(scissor, view[4], `view {i}`)
		end
		drawn.teardownRenderer()
	end,
}
