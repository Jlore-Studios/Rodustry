--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Circle (src/core/arc/math/geom/Circle.luau), past the cases Arc's Shape2DTest checks: the calls Arc's Circle
-- answered (data/upstream/vectors/circle.json, from tools/extract/Vectors.java), replayed against the port, each result
-- the same float bits, int, boolean, string or circle. Their circles have zero and negative radii, -0, NaN and
-- infinity, and points on their edges. Then the constructors and the setters that return nothing.

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local calls = require("../../../../calls")
local json = require("../../../../../tools/json")
local Circle = require("../../../../../src/core/arc/math/geom/Circle")
local Mathf = require("../../../../../src/core/arc/math/Mathf")
local Num = require("../../../../../src/core/java/Num")
local Vec2 = require("../../../../../src/core/arc/math/geom/Vec2")

local vectors = json.decode(fs.readFile("data/upstream/vectors/circle.json"))

-- What the calls don't cover: the constructor, the setters that return nothing, and the metamethods, tested below.
local ELSEWHERE = { new = true, setX = true, setY = true, setRadius = true, __index = true, __tostring = true }

local float, same, show = calls.float, calls.same, calls.show
local f32 = Num.f32

local types: { [string]: calls.Type } = {
	C = {
		decode = function(v: any): any
			return Circle.new(float(v[1]), float(v[2]), float(v[3]))
		end,
		check = function(results: { any }, want: any): (boolean, string)
			local c = results[1]
			local ok = type(c) == "table" and getmetatable(c) == Circle
			local shown = {}
			for i, key in { "x", "y", "radius" } do
				local value = float(want[i])
				shown[i] = show(value)
				ok = ok and same(c[key], value)
			end
			return ok, `[{table.concat(shown, ", ")}]`
		end,
	},
	V = {
		decode = function(v: any): any
			return Vec2.new(float(v[1]), float(v[2]))
		end,
	},
}

return {
	["every method gives Java's result"] = function()
		local failures, covered = calls.replay(Circle, vectors.calls, { types = types })
		assert.equal(#failures, 0, calls.summary(failures))
		local missing = {}
		for name in Circle do
			if not covered[name] and not ELSEWHERE[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Circle names the vectors never call")
	end,

	["each constructor sets what its set does"] = function()
		local zero = Circle.new()
		assert.truthy(zero.x == 0 and zero.y == 0 and zero.radius == 0)
		local c = Circle.new(1, 2, 3)
		assert.truthy(c.x == 1 and c.y == 2 and c.radius == 3)
		local copy = Circle.new(c)
		assert.truthy(copy:equals(c) and not rawequal(copy, c), "new(circle) copies")
		assert.truthy(Circle.new(Vec2.new(4, 5), 6):equals(Circle.new(4, 5, 6)), "new(position, radius)")
		local edge = Circle.new(Vec2.new(1, 1), Vec2.new(4, 5))
		assert.truthy(edge:equals(Circle.new(1, 1, 5)), "new(center, edge)")
		local a, b = Vec2.new(f32(0.1), f32(0.1)), Vec2.new(f32(0.7), f32(0.7))
		local radius = Mathf.len(f32(a.x - b.x), f32(a.y - b.y))
		assert.truthy(radius ~= Mathf.len(a.x - b.x, a.y - b.y), "the differences round to floats first")
		assert.equal(Circle.new(a, b).radius, radius)
		assert.equal(tostring(c), "1.0,2.0,3.0")
	end,

	["the setters that return nothing"] = function()
		local c = Circle.new(1, 2, 3)
		assert.equal(select("#", c:setX(4)), 0)
		assert.equal(select("#", c:setY(5)), 0)
		assert.equal(select("#", c:setRadius(6)), 0)
		assert.truthy(c:equals(Circle.new(4, 5, 6)))
	end,

	["equals takes only another Circle, and compares as floats do"] = function()
		local c = Circle.new(1, 2, 3)
		assert.truthy(c:equals(c))
		assert.truthy(not c:equals(nil), "nil")
		assert.truthy(not c:equals({ x = 1, y = 2, radius = 3 }), "a table with a Circle's fields")
		assert.truthy(Circle.new(0, 0, 1):equals(Circle.new(-0.0, 0, 1)), "-0 equals 0")
		local nan = Circle.new(0 / 0, 0, 1)
		assert.truthy(nan:equals(nan) and not nan:equals(Circle.new(0 / 0, 0, 1)), "NaN equals only itself")
	end,
}
