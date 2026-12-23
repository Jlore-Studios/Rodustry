--!strict
-- Rodustry: original file (GPL-3.0).
-- JavaNumber (src/core/java/JavaNumber.luau) against JDK 21's Long, Float and Double: which number a plain one is, and
-- the boxed ones' values, equality, hashes and text.

local assert = require("../../assert")
local JavaNumber = require("../../../src/core/java/JavaNumber")
local Obj = require("../../../src/core/java/Obj")

return {
	["a plain number is the type upstream most often boxes"] = function()
		for _, case in
			{
				{ 0, "Integer" },
				{ -2147483648, "Integer" },
				{ 2147483647, "Integer" },
				{ 2147483648, "Long" },
				{ -2147483649, "Long" },
				{ 2 ^ 53, "Float" },
				{ -0, "Float" },
				{ 0.5, "Float" },
				{ 0 / 0, "Float" },
				{ math.huge, "Float" },
				{ 0.1, "Double" },
				{ 1e300, "Double" },
			} :: { { any } }
		do
			assert.equal(JavaNumber.kind(case[1]), case[2], tostring(case[1]))
			assert.truthy(JavaNumber.instanceOf(case[1]))
		end
		for _, x in { "5", true, {}, buffer.create(1) } :: { any } do
			assert.equal(JavaNumber.kind(x), nil)
			assert.truthy(not JavaNumber.instanceOf(x))
		end
	end,

	["a boxed one keeps its type, and gives its value"] = function()
		local long, float, double = JavaNumber.long(0, 5), JavaNumber.float(0.1), JavaNumber.double(2)
		assert.equal(JavaNumber.kind(long), "Long")
		assert.equal(JavaNumber.kind(float), "Float")
		assert.equal(JavaNumber.kind(double), "Double")
		assert.truthy(JavaNumber.instanceOf(long))
		assert.equal(JavaNumber.toDouble(long), 5)
		assert.equal(JavaNumber.toDouble(float), 0.10000000149011612)
		assert.equal(JavaNumber.toDouble(double), 2)
		assert.equal(JavaNumber.toDouble(7), 7)
		assert.equal({ JavaNumber.toLong(JavaNumber.long(0xffffffff, 1)) }, { 0xffffffff, 1 })
		assert.equal({ JavaNumber.toLong(-2) }, { 0xffffffff, 0xfffffffe })
	end,

	["equals takes the class and the value"] = function()
		local five = JavaNumber.long(0, 5)
		assert.truthy(Obj.equals(five, JavaNumber.long(0, 5)))
		assert.truthy(not Obj.equals(five, JavaNumber.long(1, 5)))
		assert.truthy(not Obj.equals(five, 5), "an Integer")
		assert.truthy(not Obj.equals(five, JavaNumber.double(5)))
		assert.truthy(Obj.equals(JavaNumber.long(1, 0), 4294967296), "a plain Long")
		assert.truthy(Obj.equals(JavaNumber.float(0.5), 0.5))
		assert.truthy(Obj.equals(JavaNumber.double(0 / 0), JavaNumber.double(0 / 0)))
		assert.truthy(not Obj.equals(JavaNumber.double(0), JavaNumber.double(-0)))
	end,

	["hashCode and toString are Java's"] = function()
		assert.equal(Obj.hashCode(JavaNumber.long(0, 5)), 5)
		assert.equal(Obj.hashCode(JavaNumber.long(0xffffffff, 0xffffffff)), 0)
		assert.equal(Obj.hashCode(JavaNumber.float(1.5)), 1069547520)
		assert.equal(Obj.hashCode(JavaNumber.double(1.5)), 1073217536)
		assert.equal(Obj.hashCode(JavaNumber.double(0.1)), -1507852285)
		assert.equal(Obj.toString(JavaNumber.long(0x80000000, 0)), "-9223372036854775808")
		assert.equal(Obj.toString(JavaNumber.float(2)), "2.0")
		assert.equal(Obj.toString(JavaNumber.double(0.1)), "0.1")
		assert.equal(tostring(JavaNumber.double(1e300)), "1.0E300")
	end,
}
