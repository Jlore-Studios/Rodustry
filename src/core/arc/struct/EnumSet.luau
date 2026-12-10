--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/EnumSet.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: of(T...) is of(...) for values and ofArray for an array.
--
-- A small array of enum constants with a bit mask for fast contains().
--
-- The translation:
-- - The constants are JavaEnum values. Java's 1 << ordinal shifts by the ordinal's low five bits, so ordinal 32 shares
--   ordinal 0's bit, as in Java. The mask is kept unsigned (bit32's), which no caller can see.
-- - Java's of(T... arr) keeps the array it is given: of(a, b) is EnumSet.of(a, b), and of(array) is
--   EnumSet.ofArray(array), which keeps that Luau array as its array, as Java's does.
local JavaEnum = require("../../java/JavaEnum")

local band, bor, lshift = bit32.band, bit32.bor, bit32.lshift

local EnumSet = {}
EnumSet.__index = EnumSet

type Fields = {
	mask: number,
	-- The constants, to iterate over. Don't change it.
	array: { JavaEnum.Value },
	size: number,
}

export type EnumSet = typeof(setmetatable({} :: Fields, EnumSet))

local function bitOf(t: JavaEnum.Value): number
	return lshift(1, band(t.ordinal, 31))
end

-- Java's of(T[] arr): a set of the array's constants, which keeps the array.
function EnumSet.ofArray(arr: { JavaEnum.Value }): EnumSet
	local set = setmetatable({ mask = 0, array = arr, size = #arr } :: Fields, EnumSet)
	for i = 1, #arr do
		set.mask = bor(set.mask, bitOf(arr[i]))
	end
	return set
end

-- Java's of(T... arr) with separate values. A nil among them errors, as Java's null does.
function EnumSet.of(...: JavaEnum.Value): EnumSet
	local arr = { ... }
	for i = 1, select("#", ...) do
		if arr[i] == nil then
			error(`NullPointerException: of's argument {i - 1} is null`, 2)
		end
	end
	return EnumSet.ofArray(arr)
end

-- A new set with add as well, or this one if it has add already.
function EnumSet.with(self: EnumSet, add: JavaEnum.Value): EnumSet
	if not self:contains(add) then
		local copy = table.clone(self.array)
		table.insert(copy, add)
		return EnumSet.ofArray(copy)
	end
	return self
end

function EnumSet.contains(self: EnumSet, t: JavaEnum.Value): boolean
	return band(self.mask, bitOf(t)) ~= 0
end

function EnumSet.containsAny(self: EnumSet, other: EnumSet): boolean
	return band(self.mask, other.mask) ~= 0
end

function EnumSet.containsAll(self: EnumSet, other: EnumSet): boolean
	return band(self.mask, other.mask) == other.mask
end

return EnumSet
