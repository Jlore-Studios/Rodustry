--!strict
-- Rodustry: original file (GPL-3.0).
-- JavaArray (src/core/java/JavaArray.luau): the types of tagged and plain arrays, and their lengths.

local assert = require("../../assert")
local JavaArray = require("../../../src/core/java/JavaArray")
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

return {
	["a tag gives an array its type and leaves the table as it was"] = function()
		local array = { 1, 2 }
		assert.truthy(rawequal(JavaArray.of("Object", array), array))
		assert.equal(JavaArray.kind(array), "Object")
		assert.equal(JavaArray.kind(JavaArray.of("int", {})), "int")
		assert.equal(#array, 2)
		local sum = 0
		for _, x in array do
			sum += x
		end
		assert.equal(sum, 3)
		array[3] = 4
		assert.equal(JavaArray.length(array), 3)
	end,

	["an array with nulls has the length it was given"] = function()
		local array = JavaArray.of("Object", { nil, "a", nil } :: { any }, 5)
		assert.equal(JavaArray.length(array), 5)
		assert.equal(JavaArray.length(JavaArray.of("Object", {}, 2)), 2)
		assert.equal(JavaArray.length(JavaArray.of("Object", { 1 }, 1)), 1)
		assert.equal(JavaArray.length({ 1, 2 }), 2)
	end,

	["an array without a tag is read by its elements"] = function()
		assert.equal(JavaArray.kind({ 1, 2 }), "int")
		assert.equal(JavaArray.kind({ true, false }), "boolean")
		assert.equal(JavaArray.kind({ Point2.new(1, 2) }), "Point2")
		assert.equal(JavaArray.kind({ Vec2.new(1, 2) }), "Vec2")
		for _, array in { { 1, 0.5 }, { 1, "a" }, { "a" }, { -0 }, { 2147483648 }, { {} } } :: { any } do
			assert.equal(JavaArray.kind(array), "Object")
		end
		assert.errors(function()
			JavaArray.kind({})
		end, "an empty array needs its type")
	end,

	["what isn't an array has no type"] = function()
		for _, x in { 5, "a", buffer.create(2), Point2.new(1, 2), { a = 1 } } :: { any } do
			assert.equal(JavaArray.kind(x), nil)
		end
	end,
}
