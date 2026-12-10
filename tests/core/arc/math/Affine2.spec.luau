--!strict
-- Rodustry: original file (GPL-3.0).
-- Affine2 (src/core/arc/math/Affine2.luau). Arc has no test of its own for it, so: every method on a set of affine
-- matrices, with floats, Vec2s, a Mat and other affine matrices (data/upstream/vectors/affine2.json, from
-- tools/extract/Vectors.java), replayed against the port, to the bit. Products with the receiver on either side are
-- among them. Then the error's message and tostring.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local calls = require("../../../calls")
local json = require("../../../../tools/json")
local Affine2 = require("../../../../src/core/arc/math/Affine2")
local Mat = require("../../../../src/core/arc/math/Mat")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")

local vectors = json.decode(fs.readFile("data/upstream/vectors/affine2.json"))

local NAMES = { "m00", "m01", "m02", "m10", "m11", "m12" }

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
	X = {
		decode = function(v: any): any
			local f = floats(v)
			local a = Affine2.new()
			a.m00, a.m01, a.m02, a.m10, a.m11, a.m12 = f[1], f[2], f[3], f[4], f[5], f[6]
			return a
		end,
		check = function(results: { any }, want: any): (boolean, string)
			return fields(results[1], Affine2, NAMES, want)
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
	M = {
		decode = function(v: any): any
			return Mat.new(floats(v))
		end,
	},
}

-- Affine2, and the calls Vectors.java names for what it can't record as one method's result.
local module = setmetatable({
	applyTo = function(self: Affine2.Affine2, point: any): any
		self:applyTo(point)
		return point
	end,
	setToProductLeft = function(self: Affine2.Affine2, r: Affine2.Affine2): Affine2.Affine2
		return self:setToProduct(self, r)
	end,
	setToProductRight = function(self: Affine2.Affine2, l: Affine2.Affine2): Affine2.Affine2
		return self:setToProduct(l, self)
	end,
	mulSelf = function(self: Affine2.Affine2): Affine2.Affine2
		return self:mul(self)
	end,
	preMulSelf = function(self: Affine2.Affine2): Affine2.Affine2
		return self:preMul(self)
	end,
}, { __index = Affine2 })

-- What the vectors don't call, and the test that covers each instead.
local ELSEWHERE = {
	__index = "the metatable",
	__tostring = "the errors test below",
}

return {
	["every method gives Java's result, bit for bit"] = function()
		local failures, covered = calls.replay(module :: any, vectors.calls, { types = types })
		assert.equal(#failures, 0, calls.summary(failures))

		local missing = {}
		for name in Affine2 do
			if not covered[name] and not ELSEWHERE[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Affine2 names the vectors never call")
	end,

	["the error, and tostring"] = function()
		assert.errors(function()
			Affine2.new():setToScaling(0, 1):inv()
		end, "Can't invert a singular affine matrix")
		local a = Affine2.new()
		assert.equal(tostring(a), "[1.0|0.0|0.0]\n[0.0|1.0|0.0]\n[0.0|0.0|0.1]")
		assert.equal(tostring(a), a:toString())
	end,
}
