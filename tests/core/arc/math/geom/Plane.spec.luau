--!strict
-- Rodustry: original file (GPL-3.0).
-- Plane (src/core/arc/math/geom/Plane.luau) against what Arc answered (data/upstream/vectors/plane.json, from
-- tools/extract/Vectors.java): every constructor and method, with unit, raw and degenerate normals, to the bit.
-- A Y is a Plane by its [normal.x, normal.y, normal.z, d]; an S result is a string, or a PlaneSide by its name.

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local calls = require("../../../../calls")
local json = require("../../../../../tools/json")
local Plane = require("../../../../../src/core/arc/math/geom/Plane")
local Vec3 = require("../../../../../src/core/arc/math/geom/Vec3")

local vectors = json.decode(fs.readFile("data/upstream/vectors/plane.json"))

local types: { [string]: calls.Type } = {
	T = {
		decode = function(v: any): any
			return Vec3.new(calls.float(v[1]), calls.float(v[2]), calls.float(v[3]))
		end,
		check = function(results: { any }, want: any): (boolean, string)
			local v = results[1]
			local x, y, z = calls.float(want[1]), calls.float(want[2]), calls.float(want[3])
			local ok = type(v) == "table" and calls.same(v.x, x) and calls.same(v.y, y) and calls.same(v.z, z)
			return ok, `({calls.show(x)}, {calls.show(y)}, {calls.show(z)})`
		end,
	},
	Y = {
		decode = function(v: any): any
			local p = Plane.new()
			p.normal.x = calls.float(v[1])
			p.normal.y = calls.float(v[2])
			p.normal.z = calls.float(v[3])
			p.d = calls.float(v[4])
			return p
		end,
		check = function(results: { any }, want: any): (boolean, string)
			local p = results[1]
			local ok = type(p) == "table"
				and getmetatable(p) == Plane
				and calls.same(p.normal.x, calls.float(want[1]))
				and calls.same(p.normal.y, calls.float(want[2]))
				and calls.same(p.normal.z, calls.float(want[3]))
				and calls.same(p.d, calls.float(want[4]))
			return ok, `plane({calls.show(calls.float(want[4]))})`
		end,
	},
	S = {
		decode = function(v: any): any
			return v
		end,
		check = function(results: { any }, want: any): (boolean, string)
			local v = results[1]
			local got = if type(v) == "table" then v.name else v
			return got == want, tostring(want)
		end,
	},
}

local ELSEWHERE = {
	PlaneSide = "the constants test below",
	__index = "the metatable",
	__tostring = "the constants test below",
}

return {
	["every method gives Java's result, bit for bit"] = function()
		local failures, covered = calls.replay(Plane, vectors.calls, { types = types })
		assert.equal(#failures, 0, calls.summary(failures))

		local missing = {}
		for name in Plane do
			if not covered[name] and not ELSEWHERE[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Plane names the vectors never call")
	end,

	["PlaneSide's constants, and tostring"] = function()
		assert.equal(Plane.PlaneSide.onPlane.name, "onPlane")
		assert.equal(Plane.PlaneSide.onPlane.ordinal, 0)
		assert.equal(Plane.PlaneSide.back.ordinal, 1)
		assert.equal(Plane.PlaneSide.front.ordinal, 2)
		local p = Plane.new(Vec3.new(0, 1, 0), -2)
		assert.equal(tostring(p), p:toString())
		assert.equal(p:testPoint(Vec3.new(0, 2, 0)), Plane.PlaneSide.onPlane)
	end,
}
