--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/Select.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: Luau arrays, with Java's indices from 0.

-- This class is for selecting a ranked element (kth ordered statistic) from an unordered list in faster time than
-- sorting the whole array. Typical applications include finding the nearest enemy unit(s), and other operations which
-- are likely to run as often as every x frames. Certain values of k will result in a partial sorting of the Array.
--
-- The lowest ranking element starts at 1, not 0. 1 = first, 2 = second, 3 = third, etc. calling with a value of zero
-- will result in a ArcRuntimeException
--
-- This class uses very minimal extra memory, as it makes no copies of the array. The underlying algorithms used are a
-- naive single-pass for k=min and k=max, and Hoare's quickselect for values in between.
-- @author Jon Renner
--
-- The translation: every index is Java's, from 0, and the array is Luau's, from 1, so Java's items[i] is
-- items[i + 1]. A Comparator is a function of two values that returns an int.
local QuickSelect = require("./QuickSelect")

local Select = {}
Select.__index = Select

type Comparator = (any, any) -> number

type Fields = {
	quickSelect: QuickSelect.QuickSelect?,
}

export type Select = typeof(setmetatable({} :: Fields, Select))

local instance: Select? = nil

function Select.new(): Select
	return setmetatable({ quickSelect = nil } :: Fields, Select)
end

-- Provided for convenience
function Select.instance(): Select
	if instance == nil then
		instance = Select.new()
	end
	return instance :: Select
end

function Select.select(self: Select, items: { any }, comp: Comparator, kthLowest: number, size: number): any
	local idx = self:selectIndex(items, comp, kthLowest, size)
	return items[idx + 1]
end

-- The index, from 0, of the kthLowest of items' first size values.
function Select.selectIndex(self: Select, items: { any }, comp: Comparator, kthLowest: number, size: number): number
	if size < 1 then
		error("cannot select from empty array (size < 1)", 2)
	elseif kthLowest > size then
		error(`Kth rank is larger than size. k: {kthLowest}, size: {size}`, 2)
	end
	local idx
	-- naive partial selection sort almost certain to outperform quickselect where n is min or max
	if kthLowest == 1 then
		-- find min
		idx = self:fastMin(items, comp, size)
	elseif kthLowest == size then
		-- find max
		idx = self:fastMax(items, comp, size)
	else
		-- quickselect a better choice for cases of k between min and max
		if self.quickSelect == nil then
			self.quickSelect = QuickSelect.new()
		end
		idx = (self.quickSelect :: QuickSelect.QuickSelect):select(items, comp, kthLowest, size)
	end
	return idx
end

-- Faster than quickselect for n = min
function Select.fastMin(_self: Select, items: { any }, comp: Comparator, size: number): number
	local lowestIdx = 0
	for i = 1, size - 1 do
		local comparison = comp(items[i + 1], items[lowestIdx + 1])
		if comparison < 0 then
			lowestIdx = i
		end
	end
	return lowestIdx
end

-- Faster than quickselect for n = max
function Select.fastMax(_self: Select, items: { any }, comp: Comparator, size: number): number
	local highestIdx = 0
	for i = 1, size - 1 do
		local comparison = comp(items[i + 1], items[highestIdx + 1])
		if comparison > 0 then
			highestIdx = i
		end
	end
	return highestIdx
end

return Select
