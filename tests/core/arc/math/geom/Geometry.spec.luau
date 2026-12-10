--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Geometry (src/core/arc/math/geom/Geometry.luau). Arc has no test of its own for it, so: the calls Arc's
-- Geometry answered (data/upstream/vectors/geometry.json, from tools/extract/Vectors.java), replayed against the port
-- in order, as they share Geometry's temporaries: each result the same float bits, int, boolean, point or vector, and
-- an error where Java threw. A method that takes a callback is also checked by what the callback was given. Then the
-- arrays and what the calls don't reach.

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local calls = require("../../../../calls")
local json = require("../../../../../tools/json")
local FloatSeq = require("../../../../../src/core/arc/struct/FloatSeq")
local Geometry = require("../../../../../src/core/arc/math/geom/Geometry")
local Num = require("../../../../../src/core/java/Num")
local Point2 = require("../../../../../src/core/arc/math/geom/Point2")
local Rect = require("../../../../../src/core/arc/math/geom/Rect")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local Vec2 = require("../../../../../src/core/arc/math/geom/Vec2")

local vectors = json.decode(fs.readFile("data/upstream/vectors/geometry.json"))

local float, same, show = calls.float, calls.same, calls.show
local f32 = Num.f32

-- What the calls don't cover: the arrays and their getters, and vectorsToFloats, tested below.
local ELSEWHERE = {
	d4Field = true,
	d4c = true,
	d4xField = true,
	d4yField = true,
	d8Field = true,
	d8edgeField = true,
	getD4Points = true,
	getD8Points = true,
	getD8EdgePoints = true,
	vectorsToFloats = true,
}

local function vec(v: any): any
	return Vec2.new(float(v[1]), float(v[2]))
end

local function isVec(v: any, want: any): boolean
	return type(v) == "table" and getmetatable(v) == Vec2 and same(v.x, float(want[1])) and same(v.y, float(want[2]))
end

local types: { [string]: calls.Type } = {
	Q = {
		decode = function(v: any): any
			return Point2.new(v[1], v[2])
		end,
		check = function(results: { any }, want: any): (boolean, string)
			local p = results[1]
			return type(p) == "table" and p.x == want[1] and p.y == want[2], `({want[1]}, {want[2]})`
		end,
	},
	V = {
		decode = vec,
		check = function(results: { any }, want: any): (boolean, string)
			if want == nil then
				return results[1] == nil, "null"
			end
			return isVec(results[1], want), `({show(float(want[1]))}, {show(float(want[2]))})`
		end,
	},
	W = {
		decode = function(v: any): any
			local list = {}
			for i, p in v do
				list[i] = vec(p)
			end
			return list
		end,
		check = function(results: { any }, want: any): (boolean, string)
			local got = results[1]
			local ok = type(got) == "table" and #got == #want
			for i, p in want do
				ok = ok and isVec(got[i], p)
			end
			return ok, `{#want} vectors`
		end,
	},
	B = {
		decode = function(v: any): any
			return Rect.new(float(v[1]), float(v[2]), float(v[3]), float(v[4]))
		end,
	},
}

-- The index of o in list by identity, or -1.
local function indexIn(list: { any }, o: any): number
	for i, item in list do
		if rawequal(item, o) then
			return i - 1
		end
	end
	return -1
end

local function positive(v: any): boolean
	return v.x > 0
end

-- Calls fn with its arguments and a callback that collects what it is given, and returns what it collected.
local function collect(fn: (...any) -> ...any, ...: any): { number }
	local got = {}
	local args = table.pack(...)
	args[args.n + 1] = function(...)
		for _, v in { ... } do
			table.insert(got, v)
		end
		return false
	end
	fn(table.unpack(args, 1, args.n + 1))
	return got
end

local module: { [string]: any } = setmetatable({
	circle = function(...): { number }
		return collect(Geometry.circle, ...)
	end,
	findClosest = function(x: number, y: number, list: { any }): number
		return indexIn(list, Geometry.findClosest(x, y, list))
	end,
	findFurthest = function(x: number, y: number, list: { any }): number
		return indexIn(list, Geometry.findFurthest(x, y, Seq.new(list)))
	end,
	findClosestSeq = function(x: number, y: number, list: { any }): number
		return indexIn(list, Geometry.findClosest(x, y, Seq.new(list)))
	end,
	findClosestIf = function(x: number, y: number, list: { any }): number
		return indexIn(list, Geometry.findClosest(x, y, Seq.new(list), positive))
	end,
	findFurthestIf = function(x: number, y: number, list: { any }): number
		return indexIn(list, Geometry.findFurthest(x, y, Seq.new(list), positive))
	end,
	pixelCircleSquare = function(index: number): { any }
		return Geometry.pixelCircle(index, function(i: number, x: number, y: number): boolean
			local edge = f32(f32(i * 2) - 1)
			return x >= 0 and y >= 0 and x < edge and y < edge
		end)
	end,
	pixelCircleDiamond = function(index: number): { any }
		return Geometry.pixelCircle(index, function(i: number, x: number, y: number): boolean
			return math.abs(x) + math.abs(y) < i
		end)
	end,
	pixelCircleCorner = function(index: number): { any }
		return Geometry.pixelCircle(index, function(_i: number, x: number, y: number): boolean
			return x == -1 and y == -1
		end)
	end,
	iterateLine = function(start: number, x1: number, y1: number, x2: number, y2: number, segment: number): number
		return Geometry.iterateLine(start, x1, y1, x2, y2, segment, function() end)
	end,
	iterateLinePoints = function(...): { number }
		return collect(Geometry.iterateLine, ...)
	end,
	iteratePolySegments = function(vertices: { number }): { number }
		-- Java's vectors call it only on a polygon of a point or more.
		if #vertices < 2 then
			return {}
		end
		return collect(Geometry.iteratePolySegments, vertices)
	end,
	iteratePolygon = function(vertices: { number }): { number }
		local got = {}
		Geometry.iteratePolygon(function(x: number, y: number)
			table.insert(got, x)
			table.insert(got, y)
		end, vertices)
		return got
	end,
	ensureCCW = function(polygon: { number }, offset: number?, count: number?): { number }
		Geometry.ensureCCW(polygon, offset, count)
		return polygon
	end,
	raycast = function(x0: number, y0: number, x1: number, y1: number, sx: number, sy: number): boolean
		return Geometry.raycast(x0, y0, x1, y1, function(x: number, y: number): boolean
			return x == sx and y == sy
		end)
	end,
	raycastPoints = function(x0: number, y0: number, x1: number, y1: number, sx: number, sy: number): { number }
		local got = {}
		Geometry.raycast(x0, y0, x1, y1, function(x: number, y: number): boolean
			table.insert(got, x)
			table.insert(got, y)
			return x == sx and y == sy
		end)
		return got
	end,
}, { __index = Geometry }) :: any

return {
	["every method gives Java's result, in order"] = function()
		local failures, covered = calls.replay(module, vectors.calls, { types = types })
		assert.equal(#failures, 0, calls.summary(failures))
		local missing = {}
		for name in Geometry do
			if not covered[name] and not ELSEWHERE[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Geometry names the vectors never call")
	end,

	["the direction arrays, their getters and the methods that index them"] = function()
		local function points(list: { any }): string
			local shown = {}
			for i, p in list do
				shown[i] = tostring(p)
			end
			return table.concat(shown, " ")
		end
		assert.equal(points(Geometry.d4Field), "(1, 0) (0, 1) (-1, 0) (0, -1)")
		assert.equal(points(Geometry.d4c), "(1, 0) (0, 1) (-1, 0) (0, -1) (0, 0)")
		assert.equal(points(Geometry.d8Field), "(1, 0) (1, 1) (0, 1) (-1, 1) (-1, 0) (-1, -1) (0, -1) (1, -1)")
		assert.equal(points(Geometry.d8edgeField), "(1, 1) (-1, 1) (-1, -1) (1, -1)")
		assert.equal(table.concat(Geometry.d4xField, " "), "1 0 -1 0")
		assert.equal(table.concat(Geometry.d4yField, " "), "0 1 0 -1")
		assert.truthy(Geometry.getD4Points() == Geometry.d4Field and Geometry.getD8Points() == Geometry.d8Field)
		assert.truthy(Geometry.getD8EdgePoints() == Geometry.d8edgeField)
		assert.truthy(Geometry.d4(5) == Geometry.d4Field[2], "d4 returns the array's own point")
	end,

	["vectorsToFloats"] = function()
		local out = Geometry.vectorsToFloats(Seq.with(Vec2.new(1, 2), Vec2.new(f32(0.1), -3)))
		assert.truthy(getmetatable(out) == FloatSeq and out.size == 4)
		assert.equal(table.concat(out:toArray(), " "), `1 2 {f32(0.1)} -3`)
		assert.equal(Geometry.vectorsToFloats(Seq.new()).size, 0)
	end,

	["the errors Java's checks throw"] = function()
		assert.errors(function()
			Geometry.triangleCircumcenter(0, 0, 1, 1, 2, 2, Vec2.new())
		end, "Triangle points must not be colinear.")
		assert.errors(function()
			Geometry.polygonCentroid({ 0, 0, 1, 0 }, 0, 4, Vec2.new())
		end, "A polygon must have 3 or more coordinate pairs.")
		assert.errors(function()
			Geometry.regPoly(-1, 1)
		end, "NegativeArraySizeException: -2")
	end,
}
