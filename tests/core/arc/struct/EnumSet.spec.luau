--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's EnumSet (src/core/arc/struct/EnumSet.luau), which Arc doesn't test: what Java's does, by hand. The mask is
-- Java's int, 1 << ordinal, so an ordinal of 32 or more shares a lower one's bit.

local assert = require("../../../assert")
local EnumSet = require("../../../../src/core/arc/struct/EnumSet")
local JavaEnum = require("../../../../src/core/java/JavaEnum")

local Flag = table.freeze({
	core = JavaEnum.value("core", 0),
	storage = JavaEnum.value("storage", 1),
	turret = JavaEnum.value("turret", 2),
	top = JavaEnum.value("top", 31),
	wrapped = JavaEnum.value("wrapped", 32),
})

return {
	["of, contains and size"] = function()
		local set = EnumSet.of(Flag.core, Flag.turret)
		assert.equal(set.size, 2)
		assert.truthy(set:contains(Flag.core) and set:contains(Flag.turret) and not set:contains(Flag.storage))
		assert.truthy(rawequal(set.array[1], Flag.core) and rawequal(set.array[2], Flag.turret))
		local empty = EnumSet.of()
		assert.truthy(empty.size == 0 and #empty.array == 0 and not empty:contains(Flag.core))
	end,

	["with returns a new set with the constant, or this one if it has it"] = function()
		local set = EnumSet.of(Flag.storage)
		local more = set:with(Flag.core)
		assert.truthy(not rawequal(more, set))
		assert.truthy(more.size == 2 and more:contains(Flag.core) and more:contains(Flag.storage))
		assert.truthy(rawequal(more.array[2], Flag.core), "added at the end")
		assert.truthy(set.size == 1 and not set:contains(Flag.core), "the old set is unchanged")
		assert.truthy(rawequal(more:with(Flag.storage), more))
	end,

	["containsAny and containsAll compare masks"] = function()
		local a = EnumSet.of(Flag.core, Flag.storage, Flag.top)
		local b = EnumSet.of(Flag.storage, Flag.top)
		local c = EnumSet.of(Flag.turret)
		assert.truthy(a:containsAll(b) and not b:containsAll(a))
		assert.truthy(a:containsAny(b) and not a:containsAny(c))
		assert.truthy(a:containsAll(EnumSet.of()) and not a:containsAny(EnumSet.of()))
		assert.truthy(b:contains(Flag.top), "ordinal 31, Java's sign bit")
	end,

	["an ordinal of 32 shifts by 0, as Java's 1 << 32 does"] = function()
		local set = EnumSet.of(Flag.wrapped)
		assert.truthy(set:contains(Flag.core), "1 << 32 is 1 << 0")
		assert.truthy(rawequal(set:with(Flag.core), set), "so with(core) finds it there")
	end,

	["ofArray keeps the array it is given, and a nil in of errors"] = function()
		local array = { Flag.core, Flag.storage }
		local set = EnumSet.ofArray(array)
		assert.truthy(rawequal(set.array, array) and set.size == 2)
		assert.errors(function()
			EnumSet.of(Flag.core, nil :: any, Flag.turret)
		end, "NullPointerException: of's argument 1 is null")
	end,
}
