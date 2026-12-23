--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/Sort.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: one instance for the one thread, overloads as one sort.
--[[
 * Copyright (C) 2008 The Android Open Source Project
 *
 * Licensed under the Apache License, Version 2.0 (the "License"); you may not use this file except in compliance with the
 * License. You may obtain a copy of the License at
 *
 * http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software distributed under the License is distributed on an "AS IS"
 * BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the License for the specific language
 * governing permissions and limitations under the License.
 */
]]

-- Provides methods to sort arrays of objects. Sorting requires working memory and this class allows that memory to be
-- reused to avoid allocation. The sorting is otherwise identical to the Arrays.sort methods (uses timsort).
--
-- Note that sorting primitive arrays with the Arrays.sort methods does not allocate memory (unless sorting large
-- arrays of char, short, or byte).
-- @author Nathan Sweet
--
-- The translation:
-- - Java keeps one instance per thread (Threads.local). Rodustry's core runs on one thread, so instance() is one Sort.
-- - Java's six sort overloads are one sort(a, c?, fromIndex?, toIndex?), which tells them apart as it runs: a is a Seq
--   or a Luau array, and c a comparator function, or nil for Comparable's order (Obj.compareTo). sort(T[] a, int
--   fromIndex, int toIndex) is sort(a, nil, fromIndex, toIndex).
-- - A Seq passes its capacity as Java's a.length; an array, #a.
local ComparableTimSort = require("./ComparableTimSort")
local TimSort = require("./TimSort")

local Sort = {}
Sort.__index = Sort

type Fields = {
	timSort: TimSort.TimSort?,
	comparableTimSort: ComparableTimSort.ComparableTimSort?,
}

export type Sort = typeof(setmetatable({} :: Fields, Sort))

local instance: Sort? = nil

function Sort.new(): Sort
	return setmetatable({ timSort = nil, comparableTimSort = nil } :: Fields, Sort)
end

-- Returns a Sort instance for convenience. Multiple threads must not use this instance at the same time.
function Sort.instance(): Sort
	if instance == nil then
		instance = Sort.new()
	end
	return instance :: Sort
end

-- Sorts a Seq's items, or a Luau array (whose n, if set, counts its nils) from fromIndex, inclusive, to toIndex, exclusive (all of it by default), by c,
-- or by Comparable's order without one.
function Sort.sort(self: Sort, a: any, c: TimSort.Comparator?, fromIndex: number?, toIndex: number?)
	local items: { any }, lo: number, hi: number, length: number
	if type(a) == "table" and getmetatable(a) ~= nil and type(a.items) == "table" and type(a.size) == "number" then
		-- A Seq. Sort can't require Seq, which requires Sort, and every Seq has items, size and capacity.
		items, lo, hi, length = a.items, 0, a.size, a.capacity
	else
		items = a
		length = (items :: any).n or #items
		lo, hi = fromIndex or 0, toIndex or length
	end
	if c == nil then
		if self.comparableTimSort == nil then
			self.comparableTimSort = ComparableTimSort.new()
		end
		(self.comparableTimSort :: ComparableTimSort.ComparableTimSort):doSort(items, lo, hi, length)
	else
		if self.timSort == nil then
			self.timSort = TimSort.new()
		end
		(self.timSort :: TimSort.TimSort):doSort(items, c, lo, hi, length)
	end
end

return Sort
