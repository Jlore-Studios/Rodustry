--!strict
-- Rodustry: original file (GPL-3.0).
-- Java's Object methods on Luau values (src/core/java/Obj.luau), against values JDK 21 gives.

local assert = require("../../assert")
local keep = require("../../keep")
local Obj = require("../../../src/core/java/Obj")

local NAN = 0 / 0

return keep({}, {
	["stringHashCode is String.hashCode over UTF-16 code units"] = function()
		local cases: { { any } } = {
			{ "", 0 },
			{ "hello", 99162322 },
			{ "Aa", 2112 },
			{ "BB", 2112 },
			{ "polygenelubricants", -2147483648 },
			{ "été", 227742 },
			{ "€10", 8039371 },
			{ "a😀b", 57849694 }, -- a surrogate pair is two units
			{ "Mindustry", -1607883477 },
		}
		for _, case in cases do
			assert.equal(Obj.stringHashCode(case[1]), case[2], case[1])
			assert.equal(Obj.hashCode(case[1]), case[2], case[1])
		end
	end,

	["hashCode reads numbers as Integer, Long or Float"] = function()
		assert.equal(Obj.hashCode(-7), -7, "Integer")
		assert.equal(Obj.hashCode(-2147483648), -2147483648, "Integer.MIN_VALUE")
		assert.equal(Obj.hashCode(4294967296), 1, "Long")
		assert.equal(Obj.hashCode(-4294967297), 1, "Long")
		assert.equal(Obj.hashCode(123456789012), -1097262584, "Long")
		assert.equal(Obj.hashCode(-2147483649), -2147483648, "Long just below int range")
		assert.equal(Obj.hashCode(1.5), 1069547520, "Float")
		assert.equal(Obj.hashCode(-0), -2147483648, "-0 is a Float")
		assert.equal(Obj.hashCode(NAN), 2143289344, "Float.NaN")
		assert.equal(Obj.hashCode(0.1), 1036831949, "0.1f")
		assert.equal(Obj.hashCode(true), 1231)
		assert.equal(Obj.hashCode(false), 1237)
		assert.equal(Obj.hashCode(nil), 0, "Objects.hashCode(null)")
	end,

	["hashCode uses a class's own, else an identity counted from the first hash"] = function()
		local Point = {}
		Point.__index = Point
		function Point.hashCode(self: any): number
			return self.x * 31 + self.y
		end
		assert.equal(Obj.hashCode(setmetatable({ x = 2, y = 3 }, Point)), 65)

		Obj.resetIdentities()
		local a, b = {}, {}
		assert.equal(Obj.hashCode(a), 1)
		assert.equal(Obj.hashCode(b), 2)
		assert.equal(Obj.hashCode(a), 1, "the same object hashes the same")
		assert.equal(Obj.identityHashCode(setmetatable({ x = 0, y = 0 }, Point)), 3, "identity ignores the class's")
		Obj.resetIdentities()
		assert.equal(Obj.hashCode(b), 1, "reset starts again")
	end,

	["an object can be given its identity hash, once"] = function()
		local a, b = {}, {}
		local hash = Obj.identityHashCode(b)
		assert.equal(Obj.giveIdentityHashCode(a, -7), -7)
		assert.equal(Obj.identityHashCode(a), -7)
		assert.equal(Obj.giveIdentityHashCode(a, 3), -7, "it has one")
		assert.equal(Obj.giveIdentityHashCode(b, 3), hash, "it was hashed before")
	end,

	["equals: Float's for numbers, the class's or identity for tables"] = function()
		assert.truthy(Obj.equals(NAN, NAN), "Float.NaN equals itself")
		assert.truthy(not Obj.equals(0, -0), "0 is not -0")
		assert.truthy(Obj.equals(1.5, 1.5))
		assert.truthy(not Obj.equals(1, "1"))
		assert.truthy(Obj.equals("ab", "a" .. "b"))
		assert.truthy(not Obj.equals({}, {}), "identity")

		local Point = {}
		Point.__index = Point
		function Point.equals(self: any, o: any): boolean
			return type(o) == "table" and getmetatable(o) == Point and o.x == self.x
		end
		assert.truthy(Obj.equals(setmetatable({ x = 1 }, Point), setmetatable({ x = 1 }, Point)))
		assert.truthy(not Obj.equals(setmetatable({ x = 1 }, Point), setmetatable({ x = 2 }, Point)))
	end,

	["toString is String.valueOf"] = function()
		assert.equal(Obj.toString(nil), "null")
		assert.equal(Obj.toString("s"), "s")
		assert.equal(Obj.toString(7), "7")
		assert.equal(Obj.toString(-0), "-0.0")
		assert.equal(Obj.toString(1.5), "1.5")
		assert.equal(Obj.toString(0.1), "0.1", "a float prints as Float.toString does")
		assert.equal(Obj.toString(true), "true")
		local Named = {}
		Named.__index = Named
		function Named.toString(_self: any): string
			return "named"
		end
		assert.equal(Obj.toString(setmetatable({}, Named)), "named")
		Obj.resetIdentities()
		assert.equal(Obj.toString({}), "Object@1")
	end,

	["compareTo is Comparable's natural order"] = function()
		assert.equal(Obj.compareTo("apple", "apricot"), -2)
		assert.equal(Obj.compareTo("ab", "abcd"), -2)
		assert.equal(Obj.compareTo("b", "a"), 1)
		assert.equal(Obj.compareTo("Ａ", "😀"), 9956, "UTF-16 units, not code points")
		assert.equal(Obj.compareTo("é", "e"), 132)
		assert.equal(Obj.compareTo(-0, 0), -1, "Float.compare")
		assert.equal(Obj.compareTo(NAN, math.huge), 1)
		assert.equal(Obj.compareTo(NAN, NAN), 0)
		assert.equal(Obj.compareTo(1, 2), -1)
		assert.equal(Obj.compareTo(false, true), -1)
		assert.errors(function()
			Obj.compareTo({}, {})
		end, "is not Comparable")
	end,
})
