--!strict
-- Rodustry: original file (GPL-3.0).
-- Bezier (src/core/arc/math/geom/Bezier.luau): its static curves and derivatives with Vec2s and Vec3s, and curves of 2
-- to 4 points at t in and out of 0..1 (data/upstream/vectors/bezier.json, from tools/extract/Vectors.java), replayed
-- against the port, to the bit. A curve's calls take its points (a Vec2[] or a Vec3[]) and make it fresh, under the
-- names below (module); "linearTmp" and the like return the tmp a static left behind. Arc's own BezierTest is
-- tests/upstream/arc/math/BezierTest.spec.luau.

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local calls = require("../../../../calls")
local json = require("../../../../../tools/json")
local Bezier = require("../../../../../src/core/arc/math/geom/Bezier")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local Vec2 = require("../../../../../src/core/arc/math/geom/Vec2")
local Vec3 = require("../../../../../src/core/arc/math/geom/Vec3")

local vectors = json.decode(fs.readFile("data/upstream/vectors/bezier.json"))

local function vec(v: any): Vec2.Vec2
	return Vec2.new(calls.float(v[1]), calls.float(v[2]))
end

local function vec3(v: any): Vec3.Vec3
	return Vec3.new(calls.float(v[1]), calls.float(v[2]), calls.float(v[3]))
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
		decode = vec3,
		check = function(results: { any }, want: any): (boolean, string)
			local v = results[1]
			local x, y, z = calls.float(want[1]), calls.float(want[2]), calls.float(want[3])
			local ok = type(v) == "table"
				and getmetatable(v) == Vec3
				and calls.same(v.x, x)
				and calls.same(v.y, y)
				and calls.same(v.z, z)
			return ok, `({calls.show(x)}, {calls.show(y)}, {calls.show(z)})`
		end,
	},
	W = {
		decode = function(v: any): any
			local out = {}
			for i, p in v do
				out[i] = vec(p)
			end
			return out
		end,
	},
	U = {
		decode = function(v: any): any
			local out = {}
			for i, p in v do
				out[i] = vec3(p)
			end
			return out
		end,
	},
}

-- What a static leaves in its tmp, which starts at 7s.
local function tmpOf(curve: (...any) -> any): (...any) -> any
	return function(t: number, ...: any): any
		local tmp = Vec2.new(7, 7)
		local points = { ... }
		local args = { Vec2.new(7, 7), t }
		for _, p in points do
			table.insert(args, p)
		end
		table.insert(args, tmp)
		curve(table.unpack(args))
		return tmp
	end
end

local module = setmetatable({
	linearTmp = tmpOf(Bezier.linear),
	quadraticTmp = tmpOf(Bezier.quadratic),
	quadraticDerivativeTmp = tmpOf(Bezier.quadraticDerivative),
	cubicTmp = tmpOf(Bezier.cubic),
	cubicDerivativeTmp = tmpOf(Bezier.cubicDerivative),
	new = function(points: { any }): boolean
		return Bezier.new(points) ~= nil
	end,
	valueAt = function(points: { any }, out: any, t: number): any
		return Bezier.new(points):valueAt(out, t)
	end,
	derivativeAt = function(points: { any }, out: any, t: number): any
		return Bezier.new(points):derivativeAt(out, t)
	end,
	approximate = function(points: { any }, v: any): number
		return Bezier.new(points):approximate(v)
	end,
	locate = function(points: { any }, v: any): number
		return Bezier.new(points):locate(v)
	end,
	approxLength = function(points: { any }, samples: number): number
		return Bezier.new(points):approxLength(samples)
	end,
}, { __index = Bezier })

-- What the vectors don't call, and the test that covers each instead.
local ELSEWHERE = {
	set = "every form is BezierTest's, and the three-point form is below",
}

return {
	["every function gives Java's result, bit for bit"] = function()
		local failures, covered = calls.replay(module :: any, vectors.calls, { types = types })
		assert.equal(#failures, 0, calls.summary(failures))

		local missing = {}
		for name in Bezier do
			if not covered[name] and not ELSEWHERE[name] and name ~= "__index" then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Bezier names the vectors never call")
	end,

	["set takes three points, a Seq, or a slice of either"] = function()
		local a, b, c, d = Vec2.new(0, 0), Vec2.new(1, 2), Vec2.new(3, 2), Vec2.new(4, 0)
		local curve = Bezier.new():set(a, b, c)
		assert.equal(curve.points.size, 3)
		assert.truthy(rawequal(curve.points:get(2), c))
		local out = curve:valueAt(Vec2.new(), 0.5)
		assert.equal(out.x, 1.25)
		assert.equal(out.y, 1.5)

		curve:set(Seq.new({ d, a, b, c }), 1, 2)
		assert.equal(curve.points.size, 2)
		assert.truthy(rawequal(curve.points:get(0), a))
		curve:set({ d, a, b, c }, 1, 3)
		assert.equal(curve.points.size, 3)
		assert.truthy(rawequal(curve.points:get(2), c))
		curve:set(Seq.new({ d, a, b, c }))
		assert.equal(curve.points.size, 4)
		assert.truthy(rawequal(curve.points:get(0), d))
	end,

	["the errors"] = function()
		assert.errors(function()
			Bezier.new({ Vec2.new() })
		end, "Only first, second and third degree Bezier curves are supported.")
		assert.errors(function()
			Bezier.new(Seq.new(), 0, 5)
		end, "Only first, second and third degree Bezier curves are supported.")
		assert.errors(function()
			Bezier.new({}, 0, 2)
		end, "Index 0 out of bounds for length 0")
		assert.errors(function()
			Bezier.new():approxLength(2)
		end)
	end,
}
