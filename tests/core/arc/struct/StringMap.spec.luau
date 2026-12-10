--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's StringMap (src/core/arc/struct/StringMap.luau), which Arc doesn't test: what Java's does, by hand. Its parsing
-- is Strings', which strings.json holds to Java (tests/core/arc/util/Strings.spec.luau); its storage is ObjectMap's.

local assert = require("../../../assert")
local Long = require("../../../../src/core/java/Long")
local Num = require("../../../../src/core/java/Num")
local ObjectMap = require("../../../../src/core/arc/struct/ObjectMap")
local StringMap = require("../../../../src/core/arc/struct/StringMap")

return {
	["of writes each value as String.valueOf does, and drops an odd last value"] = function()
		local map = StringMap.of("a", 1, "b", true, "c", 1.5, "d", nil, "odd")
		assert.equal(map.size, 4)
		assert.equal(map:get("a"), "1")
		assert.equal(map:get("b"), "true")
		assert.equal(map:get("c"), "1.5")
		assert.equal(map:get("d"), "null")
		assert.truthy(not map:containsKey("odd"))
		assert.errors(function()
			StringMap.of(5, "x")
		end, "ClassCastException")
	end,

	['getBool is true only for "true"'] = function()
		local map = StringMap.of("yes", "true", "caps", "TRUE", "no", "false")
		assert.truthy(map:getBool("yes"))
		assert.truthy(not map:getBool("caps") and not map:getBool("no") and not map:getBool("missing"))
	end,

	["getInt, getFloat and getLong parse, or give the default, 0 if none is given"] = function()
		local map = StringMap.of("int", "42", "neg", "-7", "float", "0.1", "long", "9007199254740993", "bad", "x1")
		assert.equal(map:getInt("int"), 42)
		assert.equal(map:getInt("neg", 5), -7)
		assert.equal(map:getInt("bad"), 0)
		assert.equal(map:getInt("bad", 9), 9)
		assert.equal(map:getInt("missing", 3), 3)
		assert.equal(map:getFloat("float"), Num.f32(0.1))
		assert.equal(map:getFloat("int"), 42)
		assert.equal(map:getFloat("bad"), 0)
		assert.equal(map:getFloat("bad", 2.5), 2.5)
		assert.equal(Long.toHex(map:getLong("long")), "0020000000000001", "all 64 bits")
		assert.equal(Long.toHex(map:getLong("bad")), "0000000000000000")
		assert.equal(Long.toHex(map:getLong("missing", 0, 5)), "0000000000000005")
	end,

	["it is an ObjectMap: copies, iterates and prints as one"] = function()
		local map = StringMap.of("k", "v")
		local copy = StringMap.new(map)
		assert.truthy(copy:equals(map) and not rawequal(copy, map))
		assert.truthy(StringMap.instanceOf(copy) and ObjectMap.instanceOf(copy))
		assert.truthy(not StringMap.instanceOf(ObjectMap.new()) and not StringMap.instanceOf("k"))
		assert.equal(tostring(copy), "{k=v}")
		local seen = 0
		for _, entry in copy do
			assert.truthy(entry.key == "k" and entry.value == "v")
			seen += 1
		end
		assert.equal(seen, 1)
		copy:put("n", "3")
		assert.equal(copy:getInt("n"), 3)
		assert.truthy(not map:containsKey("n"), "the copy is its own")
	end,
}
