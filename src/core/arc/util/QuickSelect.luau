--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/QuickSelect.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: Luau arrays, with Java's indices from 0.

-- Implementation of Tony Hoare's quickselect algorithm. Running time is generally O(n), but worst case is O(n^2) Pivot
-- choice is median of three method, providing better performance than a random pivot for partially sorted data.
-- http://en.wikipedia.org/wiki/Quickselect
-- @author Jon Renner
--
-- The translation: every index is Java's, from 0, and the array is Luau's, from 1, so Java's array[i] is
-- array[i + 1]. A Comparator is a function of two values that returns an int.
local QuickSelect = {}
QuickSelect.__index = QuickSelect

type Comparator = (any, any) -> number

type Fields = {
	array: { any }?,
	comp: Comparator?,
}

export type QuickSelect = typeof(setmetatable({} :: Fields, QuickSelect))

function QuickSelect.new(): QuickSelect
	return setmetatable({ array = nil, comp = nil } :: Fields, QuickSelect)
end

-- The index, from 0, of the nth lowest of items' first size values, which this partly sorts.
function QuickSelect.select(self: QuickSelect, items: { any }, comp: Comparator, n: number, size: number): number
	self.array = items
	self.comp = comp
	return self:recursiveSelect(0, size - 1, n)
end

function QuickSelect.partition(self: QuickSelect, left: number, right: number, pivot: number): number
	local array = self.array :: { any }
	local comp = self.comp :: Comparator
	local pivotValue = array[pivot + 1]
	self:swap(right, pivot)
	local storage = left
	for i = left, right - 1 do
		if comp(array[i + 1], pivotValue) < 0 then
			self:swap(storage, i)
			storage += 1
		end
	end
	self:swap(right, storage)
	return storage
end

function QuickSelect.recursiveSelect(self: QuickSelect, left: number, right: number, k: number): number
	if left == right then
		return left
	end
	local pivotIndex = self:medianOfThreePivot(left, right)
	local pivotNewIndex = self:partition(left, right, pivotIndex)
	local pivotDist = (pivotNewIndex - left) + 1
	local result
	if pivotDist == k then
		result = pivotNewIndex
	elseif k < pivotDist then
		result = self:recursiveSelect(left, pivotNewIndex - 1, k)
	else
		result = self:recursiveSelect(pivotNewIndex + 1, right, k - pivotDist)
	end
	return result
end

-- Median of Three has the potential to outperform a random pivot, especially for partially sorted arrays
function QuickSelect.medianOfThreePivot(self: QuickSelect, leftIdx: number, rightIdx: number): number
	local array = self.array :: { any }
	local comp = self.comp :: Comparator
	local left = array[leftIdx + 1]
	local midIdx = (leftIdx + rightIdx) // 2 -- both from 0, so Java's / is //
	local mid = array[midIdx + 1]
	local right = array[rightIdx + 1]

	-- spaghetti median of three algorithm
	-- does at most 3 comparisons
	if comp(left, mid) > 0 then
		if comp(mid, right) > 0 then
			return midIdx
		elseif comp(left, right) > 0 then
			return rightIdx
		else
			return leftIdx
		end
	else
		if comp(left, right) > 0 then
			return leftIdx
		elseif comp(mid, right) > 0 then
			return rightIdx
		else
			return midIdx
		end
	end
end

function QuickSelect.swap(self: QuickSelect, left: number, right: number)
	local array = self.array :: { any }
	local tmp = array[left + 1]
	array[left + 1] = array[right + 1]
	array[right + 1] = tmp
end

return QuickSelect
