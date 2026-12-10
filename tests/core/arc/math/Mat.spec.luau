--!strict
-- Rodustry: original file (GPL-3.0).
-- Mat (src/core/arc/math/Mat.luau). Arc has no test of its own for it, so: every method on a set of matrices, with
-- floats, Vec2s, Vec3s, an Affine2 and other matrices (data/upstream/vectors/mat.json, from tools/extract/Vectors.java),
-- replayed against the port, to the bit. Then what the vectors can't show: a matrix multiplied by itself, and the
-- errors' messages.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local calls = require("../../../calls")
local json = require("../../../../tools/json")
local Mat = require("../../../../src/core/arc/math/Mat")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")
local Vec3 = require("../../../../src/core/arc/math/geom/Vec3")

local vectors = json.decode(fs.readFile("data/upstream/vectors/mat.json"))

-- Affine2 isn't ported yet: Mat.set reads only its fields, so a table with those and a class of its own stands in.
local Affine2Stub = {}

local function floats(v: { any }): { number }
	local out = {}
	for i, bits in v do
		out[i] = calls.float(bits)
	end
	return out
end

-- Whether got is a value of class with the fields named, each the float want gives, to the bit.
local function fields(got: any, class: any, names: { string }, want: { any }): (boolean, string)
	local values = floats(want)
	local ok = type(got) == "table" and getmetatable(got) == class
	local shown = {}
	for i, name in names do
		ok = ok and calls.same(got[name], values[i])
		shown[i] = calls.show(values[i])
	end
	return ok, `({table.concat(shown, ", ")})`
end

local types: { [string]: calls.Type } = {
	M = {
		decode = function(v: any): any
			return Mat.new(floats(v))
		end,
		check = function(results: { any }, want: any): (boolean, string)
			local m = results[1]
			local values = floats(want)
			local ok = type(m) == "table" and getmetatable(m) == Mat and #m.val == 9
			local shown = {}
			for i, value in values do
				ok = ok and calls.same(m.val[i], value)
				shown[i] = calls.show(value)
			end
			return ok, `[{table.concat(shown, ", ")}]`
		end,
	},
	V = {
		decode = function(v: any): any
			return Vec2.new(calls.float(v[1]), calls.float(v[2]))
		end,
		check = function(results: { any }, want: any): (boolean, string)
			return fields(results[1], Vec2, { "x", "y" }, want)
		end,
	},
	T = {
		decode = function(v: any): any
			return Vec3.new(calls.float(v[1]), calls.float(v[2]), calls.float(v[3]))
		end,
	},
	X = {
		decode = function(v: any): any
			local f = floats(v)
			return setmetatable({ m00 = f[1], m01 = f[2], m02 = f[3], m10 = f[4], m11 = f[5], m12 = f[6] }, Affine2Stub)
		end,
	},
}

-- What the vectors don't call, and the test that covers each instead.
local ELSEWHERE = {
	__index = "the metatable",
	__tostring = "the errors test below",
}

return {
	["every method gives Java's result, bit for bit"] = function()
		local failures, covered = calls.replay(Mat, vectors.calls, { types = types })
		assert.equal(#failures, 0, calls.summary(failures))

		local missing = {}
		for name in Mat do
			if not covered[name] and not ELSEWHERE[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Mat names the vectors never call")
	end,

	["a matrix multiplied by itself is multiplied by its values before the call"] = function()
		local values = { 0.5, -1.25, 0, 2, 0.75, 0, 10, -3.5, 1 }
		local m = Mat.new(values)
		m:mul(m)
		assert.equal(m.val, Mat.new(values):mul(Mat.new(values)).val)
		m = Mat.new(values)
		m:mulLeft(m)
		assert.equal(m.val, Mat.new(values):mulLeft(Mat.new(values)).val)
	end,

	["the errors, and tostring"] = function()
		assert.errors(function()
			Mat.new({ 1, 2, 3, 4, 5, 6, 7, 8, 9 }):inv()
		end, "Can't invert a singular matrix")
		assert.errors(function()
			Mat.new():set({ 1, 2, 3 })
		end, "arraycopy: last source index 9 out of bounds for float[3]")
		local m = Mat.new()
		assert.equal(tostring(m), m:toString())
	end,
}
