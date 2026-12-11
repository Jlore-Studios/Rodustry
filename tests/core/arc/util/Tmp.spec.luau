--!strict
-- Rodustry: original file (GPL-3.0).
-- Tmp (src/core/arc/util/Tmp.luau): one fresh object of each kind per field, and no TextureRegions yet.
local assert = require("../../../assert")
local Bezier = require("../../../../src/core/arc/math/geom/Bezier")
local Circle = require("../../../../src/core/arc/math/geom/Circle")
local Color = require("../../../../src/core/arc/graphics/Color")
local Mat = require("../../../../src/core/arc/math/Mat")
local Point2 = require("../../../../src/core/arc/math/geom/Point2")
local Rect = require("../../../../src/core/arc/math/geom/Rect")
local Tmp = require("../../../../src/core/arc/util/Tmp")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")
local Vec3 = require("../../../../src/core/arc/math/geom/Vec3")

local KINDS = {
	{ Vec2, { "v1", "v2", "v3", "v4", "v5", "v6", "t1" } },
	{ Vec3, { "v31", "v32", "v33", "v34" } },
	{ Rect, { "r1", "r2", "r3" } },
	{ Circle, { "cr1", "cr2", "cr3" } },
	{ Color, { "c1", "c2", "c3", "c4" } },
	{ Point2, { "p1", "p2", "p3" } },
	{ Mat, { "m1", "m2", "m3", "m4" } },
	{ Bezier, { "bz2", "bz3" } },
}

return {
	["each field is its own object of its class"] = function()
		local seen = {}
		for _, kind in KINDS do
			for _, name in kind[2] do
				local value = (Tmp :: any)[name]
				assert.equal(getmetatable(value), kind[1], name)
				assert.truthy(not seen[value], `{name} is shared`)
				seen[value] = true
			end
		end
	end,

	["the TextureRegions error until rendering is ported"] = function()
		assert.errors(function()
			local _ = (Tmp :: any).tr1
		end, "not yet ported (TextureRegion)")
		assert.errors(function()
			local _ = (Tmp :: any).tr2
		end, "not yet ported (TextureRegion)")
		assert.equal((Tmp :: any).nothing, nil)
	end,
}
