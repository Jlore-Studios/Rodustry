--!strict
-- Rodustry: original file (GPL-3.0).
-- Camera (src/core/arc/graphics/Camera.luau) against Java's, to the bit, by camera.json (tools/extract/VectorsView.java).
local assert = require("../../../assert")
local Camera = require("../../../../src/core/arc/graphics/Camera")
local Core = require("../../../../src/core/arc/Core")
local json = require("../../../../tools/json")
local Num = require("../../../../src/core/java/Num")
local Rect = require("../../../../src/core/arc/math/geom/Rect")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")

local f32 = Num.f32

local vectors = json.decode(require("@lune/fs").readFile("data/upstream/vectors/camera.json"))

local function floats(values: { number }): { number }
	local out = {}
	for i, value in values do
		out[i] = f32(value)
	end
	return out
end

return {
	["matrices, projections and bounds are Java's"] = function()
		for i, case in vectors do
			local c, p, view = floats(case.camera), floats(case.point), floats(case.viewport)
			local camera = Camera.new()
			camera.position:set(c[1], c[2])
			camera:resize(c[3], c[4])
			assert.equal(camera.mat.val, floats(case.mat), `camera {i}'s mat`)
			assert.equal(camera.inv.val, floats(case.inv), `camera {i}'s inv`)

			local v = Vec2.new(p[1], p[2])
			assert.truthy(camera:unproject(v, view[1], view[2], view[3], view[4]) == v, "it changes its argument")
			assert.equal({ v.x, v.y }, floats(case.unproject), `camera {i}'s unproject`)
			v:set(p[1], p[2])
			assert.truthy(camera:project(v, view[1], view[2], view[3], view[4]) == v, "it changes its argument")
			assert.equal({ v.x, v.y }, floats(case.project), `camera {i}'s project`)

			local bounds = camera:bounds(Rect.new())
			assert.equal(
				{ bounds.x, bounds.y, bounds.width, bounds.height },
				floats(case.bounds),
				`camera {i}'s bounds`
			)
		end
	end,

	["without a viewport, the screen is Core.graphics'"] = function()
		local before = Core.graphics
		Core.graphics = {
			getWidth = function(_self: any)
				return 800
			end,
			getHeight = function(_self: any)
				return 600
			end,
		}
		local camera = Camera.new()
		camera.position:set(100, 50)
		camera:resize(80, 60)
		local v = camera:unproject(Vec2.new(800, 0))
		assert.near(v.x, 140, 1e-3)
		assert.near(v.y, 20, 1e-3)
		local shared = camera:unproject(400, 300)
		assert.near(shared.x, 100, 1e-3)
		assert.near(shared.y, 50, 1e-3)
		assert.truthy(camera:unproject(0, 0) == shared, "the same Vec2 each time")
		v = camera:project(Vec2.new(140, 20))
		assert.near(v.x, 800, 1e-2)
		assert.near(v.y, 0, 1e-2)
		local projected = camera:project(100, 50)
		assert.near(projected.x, 400, 1e-2)
		assert.near(projected.y, 300, 1e-2)
		Core.graphics = before
	end,
}
