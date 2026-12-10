--!strict
-- Rodustry: original file (GPL-3.0).
-- Vec3 (src/core/arc/math/geom/Vec3.luau) against what Arc answered (data/upstream/vectors/vec3.json, from
-- tools/extract/Vectors.java): every method and static, with Vec3s, a Vec2, a Mat, float[]s and numbers, to the bit.
-- Then what the vectors can't show: interpolate's Interp, equals and epsilonEquals with something that isn't a Vec3,
-- and the errors' messages. Arc's own Vector3Test is ported in tests/upstream/arc/math.

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local calls = require("../../../../calls")
local json = require("../../../../../tools/json")
local Interp = require("../../../../../src/core/arc/math/Interp")
local Mat = require("../../../../../src/core/arc/math/Mat")
local Mathf = require("../../../../../src/core/arc/math/Mathf")
local Rand = require("../../../../../src/core/arc/math/Rand")
local Vec2 = require("../../../../../src/core/arc/math/geom/Vec2")
local Vec3 = require("../../../../../src/core/arc/math/geom/Vec3")

local vectors = json.decode(fs.readFile("data/upstream/vectors/vec3.json"))

local function floats(v: { any }): { number }
	local out = {}
	for i, bits in v do
		out[i] = calls.float(bits)
	end
	return out
end

local types: { [string]: calls.Type } = {
	T = {
		decode = function(v: any): any
			return Vec3.new(calls.float(v[1]), calls.float(v[2]), calls.float(v[3]))
		end,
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
	V = {
		decode = function(v: any): any
			return Vec2.new(calls.float(v[1]), calls.float(v[2]))
		end,
	},
	M = {
		decode = function(v: any): any
			return Mat.new(floats(v))
		end,
	},
	R = {
		decode = function(seed: any): any
			return Rand.new(seed)
		end,
	},
}

local hooks = {
	["@seed"] = function(seed: number)
		Mathf.rand:setSeed(seed)
	end,
}

-- What the vectors don't call, and the test that covers each instead.
local ELSEWHERE = {
	interpolate = "the Interp test below",
	__index = "the metatable",
	__tostring = "the errors test below",
}

return {
	["every method gives Java's result, bit for bit"] = function()
		local failures, covered = calls.replay(Vec3, vectors.calls, { types = types, hooks = hooks })
		assert.equal(#failures, 0, calls.summary(failures))

		local missing = {}
		for name in Vec3 do
			if not covered[name] and not ELSEWHERE[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Vec3 names the vectors never call")
	end,

	["interpolate lerps by what the Interp makes of alpha"] = function()
		local v = Vec3.new(0, 0, 0):interpolate(Vec3.new(8, -4, 2), 0.5, Interp.pow2)
		local alpha = Interp.apply(Interp.pow2, 0, 1, 0.5)
		local want = Vec3.new(0, 0, 0):lerp(Vec3.new(8, -4, 2), alpha)
		assert.equal({ v.x, v.y, v.z }, { want.x, want.y, want.z })
		assert.equal({ v.x, v.y, v.z }, { 4, -2, 1 })
	end,

	["equals and epsilonEquals are false for anything that isn't a Vec3"] = function()
		local v = Vec3.new(1, 2, 3)
		assert.truthy(v:equals(v))
		assert.truthy(not v:equals(nil))
		assert.truthy(not v:equals({ x = 1, y = 2, z = 3 }))
		assert.truthy(not v:equals(Vec2.new(1, 2)))
		assert.truthy(not v:epsilonEquals(nil))
		assert.truthy(not v:epsilonEquals(nil, 1))
	end,

	["the errors, and tostring"] = function()
		local values = { 1, 2, 3, 4 }
		assert.errors(function()
			Vec3.new():set(values, 2)
		end, "Index 4 out of bounds for length 4")
		assert.errors(function()
			Vec3.new():set(values, 5)
		end, "Index 5 out of bounds for length 4")
		assert.errors(function()
			Vec3.new():set(values, -1)
		end, "Index -1 out of bounds for length 4")
		assert.errors(function()
			Vec3.new({ 1, 2 })
		end, "Index 2 out of bounds for length 2")
		assert.errors(function()
			Vec3.new():fromString("(1,2,x)")
		end, "Malformed Vec3: (1,2,x)")
		local v = Vec3.new(1, 0.5, -2)
		assert.equal(tostring(v), "(1.0,0.5,-2.0)")
	end,
}
