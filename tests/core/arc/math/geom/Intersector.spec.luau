--!strict
-- Rodustry: original file (GPL-3.0).
-- Intersector (src/core/arc/math/geom/Intersector.luau). Arc's IntersectorTest has no tests, so: every function, with
-- random and degenerate points, segments, triangles, polygons, rectangles and circles (data/upstream/vectors/
-- intersector.json, from tools/extract/Vectors.java), replayed against the port, to the bit. Where Java fills in an
-- argument, the vectors record what it filled under a name of this spec's (module, below).

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local calls = require("../../../../calls")
local json = require("../../../../../tools/json")
local polygons = require("../../../../polygons")
local Circle = require("../../../../../src/core/arc/math/geom/Circle")
local Intersector = require("../../../../../src/core/arc/math/geom/Intersector")
local Rect = require("../../../../../src/core/arc/math/geom/Rect")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local Vec2 = require("../../../../../src/core/arc/math/geom/Vec2")
local Vec3 = require("../../../../../src/core/arc/math/geom/Vec3")

local vectors = json.decode(fs.readFile("data/upstream/vectors/intersector.json"))

local function vec(v: any): Vec2.Vec2
	return Vec2.new(calls.float(v[1]), calls.float(v[2]))
end

local types: { [string]: calls.Type } = {
	V = {
		decode = vec,
		check = function(results: { any }, want: any): (boolean, string)
			local v = results[1]
			local x, y = calls.float(want[1]), calls.float(want[2])
			local ok = type(v) == "table" and getmetatable(v) == Vec2 and calls.same(v.x, x) and calls.same(v.y, y)
			return ok, `({calls.show(x)}, {calls.show(y)})`
		end,
	},
	T = {
		decode = function(v: any): any
			return Vec3.new(calls.float(v[1]), calls.float(v[2]), calls.float(v[3]))
		end,
	},
	W = {
		decode = function(v: any): any
			local seq = Seq.new()
			for _, p in v do
				seq:add(vec(p))
			end
			return seq
		end,
	},
	B = {
		decode = function(v: any): any
			return Rect.new(calls.float(v[1]), calls.float(v[2]), calls.float(v[3]), calls.float(v[4]))
		end,
		check = function(results: { any }, want: any): (boolean, string)
			local got = results[1]
			local x, y, w, h = calls.float(want[1]), calls.float(want[2]), calls.float(want[3]), calls.float(want[4])
			local ok = type(got) == "table"
				and getmetatable(got) == Rect
				and calls.same(got.x, x)
				and calls.same(got.y, y)
				and calls.same(got.width, w)
				and calls.same(got.height, h)
			return ok, `rect ({calls.show(x)}, {calls.show(y)}, {calls.show(w)}, {calls.show(h)})`
		end,
	},
	C = {
		decode = function(v: any): any
			return Circle.new(calls.float(v[1]), calls.float(v[2]), calls.float(v[3]))
		end,
	},
	G = polygons.type,
}

-- The arguments of a call, then one more.
local function plus(extra: any, ...: any): ...any
	local args = table.pack(...)
	args[args.n + 1] = extra
	return table.unpack(args, 1, args.n + 1)
end

-- Intersector, and the names Vectors.java records what Java filled in under.
local module = setmetatable({
	intersectLinesPoint = function(...: any): Vec2.Vec2
		local at = Vec2.new(7, 7)
		Intersector.intersectLines(plus(at, ...))
		return at
	end,
	intersectSegmentsPoint = function(...: any): Vec2.Vec2
		local at = Vec2.new(7, 7)
		Intersector.intersectSegments(plus(at, ...))
		return at
	end,
	intersectSegmentCircleDisplaceVector = function(start: any, end_: any, point: any, radius: number): Vec2.Vec2
		local displacement = Vec2.new(7, 7)
		Intersector.intersectSegmentCircleDisplace(start, end_, point, radius, displacement)
		return displacement
	end,
	intersectRectanglesRect = function(rect1: any, rect2: any): Rect.Rect
		local overlap = Rect.new(7, 7, 7, 7)
		Intersector.intersectRectangles(rect1, rect2, overlap)
		return overlap
	end,
	overlapConvexPolygonsMtv = function(...: any): { number }
		local mtv = Intersector.MinimumTranslationVector.new()
		local args = table.pack(...)
		-- The float[] and Polygon forms take mtv third, the offset form seventh.
		if args.n == 2 then
			Intersector.overlapConvexPolygons(args[1], args[2], mtv)
		else
			Intersector.overlapConvexPolygons(plus(mtv, ...))
		end
		return { mtv.normal.x, mtv.normal.y, mtv.depth }
	end,
	intersectPolygonsOverlap = function(p1: any, p2: any, overlap: any): any
		Intersector.intersectPolygons(p1, p2, overlap)
		return overlap
	end,
}, { __index = Intersector })

-- What the vectors don't call, and the test that covers each instead.
local ELSEWHERE = {
	MinimumTranslationVector = "overlapConvexPolygonsMtv makes one for each call",
}

return {
	["every function gives Java's result, bit for bit"] = function()
		local failures, covered = calls.replay(module :: any, vectors.calls, { types = types })
		assert.equal(#failures, 0, calls.summary(failures))

		local missing = {}
		for name in Intersector do
			if not covered[name] and not ELSEWHERE[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Intersector names the vectors never call")
	end,

	["an overlap Polygon of the right size is written in place, without marking it dirty"] = function()
		local Polygon = require("../../../../../src/core/arc/math/geom/Polygon")
		local p1 = Polygon.new({ 0, 0, 0, 2, 2, 2, 2, 0 })
		local p2 = Polygon.new({ 1, 1, 1, 3, 3, 3, 3, 1 })
		local overlap = Polygon.new({ 9, 9, 9, 9, 9, 9, 9, 9 })
		local vertices = overlap:getVertices()
		overlap:getTransformedVertices()
		assert.truthy(Intersector.intersectPolygons(p1, p2, overlap))
		assert.truthy(rawequal(overlap:getVertices(), vertices))
		assert.equal(overlap:getTransformedVertices(), { 9, 9, 9, 9, 9, 9, 9, 9 })
		overlap:dirty()
		local got = overlap:getTransformedVertices()
		assert.equal(#got, 8)
	end,

	-- The vectors only say that Java threw; these are its messages.
	["the errors"] = function()
		local Polygon = require("../../../../../src/core/arc/math/geom/Polygon")
		assert.errors(function()
			Intersector.intersectLinePolygon(Vec2.new(), Vec2.new(1, 1), Polygon.new())
		end, "Index -2 out of bounds for length 0")
		assert.errors(function()
			Intersector.intersectSegmentPolygon(Vec2.new(), Vec2.new(1, 1), Polygon.new())
		end, "Index -2 out of bounds for length 0")
	end,
}
