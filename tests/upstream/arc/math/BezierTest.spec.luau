--!strict
-- Rodustry: derived from Arc arc-core/test/math/BezierTest.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: JUnit's parameters as a loop over each test's six cases.

-- BezierTest is parameterized: each test runs with every ImportType (ArcArrays, a Seq; JavaArrays, an array with an
-- offset and length; JavaVarArgs, an array alone) and useSetter (Bezier.new() then set, or the constructor). Here each
-- test loops over those six cases itself.
local assert = require("../../../assert")
local Bezier = require("../../../../src/core/arc/math/geom/Bezier")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")

local epsilon = 1.17549435e-38 -- Float.MIN_NORMAL
local epsilonApprimations = 1e-6

local IMPORT_TYPES = { "ArcArrays", "JavaArrays", "JavaVarArgs" }

local function create(importType: string, useSetter: boolean, points: { Vec2.Vec2 }): Bezier.Bezier
	local bezier
	if useSetter then
		bezier = Bezier.new()
		if importType == "ArcArrays" then
			bezier:set(Seq.new(points), 0, #points)
		elseif importType == "JavaArrays" then
			bezier:set(points, 0, #points)
		else
			bezier:set(points)
		end
	else
		if importType == "ArcArrays" then
			bezier = Bezier.new(Seq.new(points), 0, #points)
		elseif importType == "JavaArrays" then
			bezier = Bezier.new(points, 0, #points)
		else
			bezier = Bezier.new(points)
		end
	end
	return bezier
end

local function each(test: (Bezier.Bezier) -> ())
	for _, importType in IMPORT_TYPES do
		for _, useSetter in { true, false } do
			test(create(importType, useSetter, { Vec2.new(0, 0), Vec2.new(1, 1) }))
		end
	end
end

return {
	testLinear2D = function()
		each(function(bezier)
			local len = bezier:approxLength(2)
			assert.near(len, math.sqrt(2), epsilonApprimations)

			local d = bezier:derivativeAt(Vec2.new(), 0.5)
			assert.near(d.x, 1, epsilon)
			assert.near(d.y, 1, epsilon)

			local v = bezier:valueAt(Vec2.new(), 0.5)
			assert.near(v.x, 0.5, epsilon)
			assert.near(v.y, 0.5, epsilon)

			local t = bezier:approximate(Vec2.new(0.5, 0.5))
			assert.near(t, 0.5, epsilonApprimations)

			-- Upstream checks t here, not l.
			local _l = bezier:locate(Vec2.new(0.5, 0.5))
			assert.near(t, 0.5, epsilon)
		end)
	end,
}
