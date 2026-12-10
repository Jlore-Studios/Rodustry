--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/TimSort.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: Luau arrays, labeled breaks as flags, a length argument.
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

-- A stable, adaptive, iterative mergesort that requires far fewer than n lg(n) comparisons when running on partially
-- sorted arrays, while offering performance comparable to a traditional mergesort when run on random arrays. Like all
-- proper mergesorts, this sort is stable and runs O(n log n) time (worst case). In the worst case, this sort requires
-- temporary storage space for n/2 object references; in the best case, it requires only a small constant amount of
-- space.
--
-- This implementation was adapted from Tim Peters's list sort for Python, which is described in detail here:
-- http://svn.python.org/projects/python/trunk/Objects/listsort.txt
--
-- While the API to this class consists solely of static methods, it is (privately) instantiable; a TimSort instance
-- holds the state of an ongoing sort, assuming the input array is large enough to warrant the full-blown TimSort. Small
-- arrays are sorted in place, using a binary insertion sort.
--
-- The translation:
-- - Every index is Java's, from 0, and every array is Luau's, from 1: Java's a[i] is a[i + 1], and
--   System.arraycopy(src, s, dest, d, n) is table.move(src, s + 1, s + n, d + 1, dest).
-- - A Comparator is a function of two values that returns an int.
-- - Java's labeled break outer, from inside a do-while, sets breakOuter and breaks; the outer loop breaks on it.
-- - Java reads an array's length from the array, and #a stops at a nil, so doSort takes it as an optional last
--   argument: without it, doSort skips the check that hi is in the array (Sort passes a Seq's capacity). The static
--   sort takes #a.
-- - Offsets that can overflow an int wrap with Num.int32, as Java's do. The DEBUG asserts, off in Java, are left out.
local Num = require("../../java/Num")

local int32 = Num.int32
local bor, band, rshift = bit32.bor, bit32.band, bit32.rshift

local TimSort = {}
TimSort.__index = TimSort

-- This is the minimum sized sequence that will be merged. Shorter sequences will be lengthened by calling binarySort.
-- If the entire array is less than this length, no merges will be performed.
local MIN_MERGE = 32
-- When we get into galloping mode, we stay there until both runs win less often than MIN_GALLOP consecutive times.
local MIN_GALLOP = 7
-- Maximum initial size of tmp array, which is used for merging. The array can grow to accommodate demand.
local INITIAL_TMP_STORAGE_LENGTH = 256

export type Comparator = (any, any) -> number

type Fields = {
	-- A stack of pending runs yet to be merged. Run i starts at address base[i] and extends for len[i] elements.
	runBase: { number },
	runLen: { number },
	-- The array being sorted, its length, and the comparator for this sort.
	a: { any }?,
	aLength: number,
	c: Comparator?,
	-- This controls when we get *into* galloping mode. It is initialized to MIN_GALLOP. The mergeLo and mergeHi methods
	-- nudge it higher for random data, and lower for highly structured data.
	minGallop: number,
	-- Temp storage for merges, and its length (Java's tmp.length).
	tmp: { any },
	tmpLength: number,
	tmpCount: number,
	stackSize: number, -- Number of pending runs on stack
}

export type TimSort = typeof(setmetatable({} :: Fields, TimSort))

function TimSort.new(): TimSort
	return setmetatable(
		{
			runBase = table.create(40, 0),
			runLen = table.create(40, 0),
			a = nil,
			aLength = 0,
			c = nil,
			minGallop = MIN_GALLOP,
			tmp = {},
			tmpLength = INITIAL_TMP_STORAGE_LENGTH,
			tmpCount = 0,
			stackSize = 0,
		} :: Fields,
		TimSort
	)
end

-- Java's private TimSort(T[] a, Comparator c): an instance to sort the given array, for the static sort.
local function forArray(a: { any }, c: Comparator, len: number): TimSort
	local self = TimSort.new()
	self.a = a
	self.aLength = len
	self.c = c
	-- Allocate temp storage (which may be increased later if necessary)
	self.tmpLength = if len < 2 * INITIAL_TMP_STORAGE_LENGTH then rshift(len, 1) else INITIAL_TMP_STORAGE_LENGTH
	-- Allocate runs-to-be-merged stack (which cannot be expanded).
	local stackLen = if len < 120 then 5 elseif len < 1542 then 10 elseif len < 119151 then 19 else 40
	self.runBase = table.create(stackLen, 0)
	self.runLen = table.create(stackLen, 0)
	return self
end

-- Checks that fromIndex and toIndex are in range, and throws an appropriate exception if they aren't.
local function rangeCheck(arrayLen: number?, fromIndex: number, toIndex: number)
	if fromIndex > toIndex then
		error(`fromIndex({fromIndex}) > toIndex({toIndex})`, 3)
	end
	if fromIndex < 0 then
		error(`Array index out of range: {fromIndex}`, 3)
	end
	if arrayLen ~= nil and toIndex > arrayLen then
		error(`Array index out of range: {toIndex}`, 3)
	end
end

-- Sorts the specified portion of the specified array using a binary insertion sort. This is the best method for
-- sorting small numbers of elements. It requires O(n log n) compares, but O(n^2) data movement (worst case).
--
-- If the initial part of the specified range is already sorted, this method can take advantage of it: the method
-- assumes that the elements from index lo, inclusive, to start, exclusive are already sorted.
local function binarySort(a: { any }, lo: number, hi: number, start: number, c: Comparator)
	if start == lo then
		start += 1
	end
	while start < hi do
		local pivot = a[start + 1]
		-- Set left (and right) to the index where a[start] (pivot) belongs
		local left = lo
		local right = start
		-- Invariants: pivot >= all in [lo, left). pivot < all in [right, start).
		while left < right do
			local mid = rshift(left + right, 1)
			if c(pivot, a[mid + 1]) < 0 then
				right = mid
			else
				left = mid + 1
			end
		end
		-- The invariants still hold: pivot >= all in [lo, left) and pivot < all in [left, start), so pivot belongs at
		-- left. Note that if there are elements equal to pivot, left points to the first slot after them -- that's why
		-- this sort is stable. Slide elements over to make room to make room for pivot.
		local n = start - left -- The number of elements to move
		-- Switch is just an optimization for arraycopy in default case
		if n == 2 then
			a[left + 3] = a[left + 2]
			a[left + 2] = a[left + 1]
		elseif n == 1 then
			a[left + 2] = a[left + 1]
		else
			table.move(a, left + 1, left + n, left + 2)
		end
		a[left + 1] = pivot
		start += 1
	end
end

-- Reverse the specified range of the specified array.
local function reverseRange(a: { any }, lo: number, hi: number)
	hi -= 1
	while lo < hi do
		local t = a[lo + 1]
		a[lo + 1] = a[hi + 1]
		a[hi + 1] = t
		lo += 1
		hi -= 1
	end
end

-- Returns the length of the run beginning at the specified position in the specified array and reverses the run if it
-- is descending (ensuring that the run will always be ascending when the method returns).
--
-- A run is the longest ascending sequence with: a[lo] <= a[lo + 1] <= a[lo + 2] <= ... or the longest descending
-- sequence with: a[lo] > a[lo + 1] > a[lo + 2] > ... For its intended use in a stable mergesort, the strictness of the
-- definition of "descending" is needed so that the call can safely reverse a descending sequence without violating
-- stability.
local function countRunAndMakeAscending(a: { any }, lo: number, hi: number, c: Comparator): number
	local runHi = lo + 1
	if runHi == hi then
		return 1
	end
	-- Find end of run, and reverse range if descending
	local first = a[runHi + 1]
	runHi += 1
	if c(first, a[lo + 1]) < 0 then -- Descending
		while runHi < hi and c(a[runHi + 1], a[runHi]) < 0 do
			runHi += 1
		end
		reverseRange(a, lo, runHi)
	else -- Ascending
		while runHi < hi and c(a[runHi + 1], a[runHi]) >= 0 do
			runHi += 1
		end
	end
	return runHi - lo
end

-- Returns the minimum acceptable run length for an array of the specified length. Natural runs shorter than this will
-- be extended with binarySort.
--
-- Roughly speaking, the computation is: If n < MIN_MERGE, return n (it's too small to bother with fancy stuff). Else if
-- n is an exact power of 2, return MIN_MERGE/2. Else return an int k, MIN_MERGE/2 <= k <= MIN_MERGE, such that n/k is
-- close to, but strictly less than, an exact power of 2. For the rationale, see listsort.txt.
local function minRunLength(n: number): number
	local r = 0 -- Becomes 1 if any 1 bits are shifted off
	while n >= MIN_MERGE do
		r = bor(r, band(n, 1))
		n = rshift(n, 1)
	end
	return n + r
end

-- Locates the position at which to insert the specified key into the specified sorted range; if the range contains an
-- element equal to key, returns the index of the leftmost equal element.
-- @param key the key whose insertion point to search for
-- @param a the array in which to search
-- @param base the index of the first element in the range
-- @param len the length of the range; must be > 0
-- @param hint the index at which to begin the search, 0 <= hint < n. The closer hint is to the result, the faster
--   this method will run.
-- @return the int k, 0 <= k <= n such that a[b + k - 1] < key <= a[b + k], pretending that a[b - 1] is minus infinity
--   and a[b + n] is infinity. In other words, key belongs at index b + k; or in other words, the first k elements of a
--   should precede key, and the last n - k should follow it.
local function gallopLeft(key: any, a: { any }, base: number, len: number, hint: number, c: Comparator): number
	local lastOfs = 0
	local ofs = 1
	if c(key, a[base + hint + 1]) > 0 then
		-- Gallop right until a[base+hint+lastOfs] < key <= a[base+hint+ofs]
		local maxOfs = len - hint
		while ofs < maxOfs and c(key, a[base + hint + ofs + 1]) > 0 do
			lastOfs = ofs
			ofs = int32(ofs * 2 + 1)
			if ofs <= 0 then -- int overflow
				ofs = maxOfs
			end
		end
		if ofs > maxOfs then
			ofs = maxOfs
		end
		-- Make offsets relative to base
		lastOfs += hint
		ofs += hint
	else -- key <= a[base + hint]
		-- Gallop left until a[base+hint-ofs] < key <= a[base+hint-lastOfs]
		local maxOfs = hint + 1
		while ofs < maxOfs and c(key, a[base + hint - ofs + 1]) <= 0 do
			lastOfs = ofs
			ofs = int32(ofs * 2 + 1)
			if ofs <= 0 then -- int overflow
				ofs = maxOfs
			end
		end
		if ofs > maxOfs then
			ofs = maxOfs
		end
		-- Make offsets relative to base
		local tmp = lastOfs
		lastOfs = hint - ofs
		ofs = hint - tmp
	end

	-- Now a[base+lastOfs] < key <= a[base+ofs], so key belongs somewhere to the right of lastOfs but no farther right
	-- than ofs. Do a binary search, with invariant a[base + lastOfs - 1] < key <= a[base + ofs].
	lastOfs += 1
	while lastOfs < ofs do
		local m = lastOfs + rshift(ofs - lastOfs, 1)
		if c(key, a[base + m + 1]) > 0 then
			lastOfs = m + 1 -- a[base + m] < key
		else
			ofs = m -- key <= a[base + m]
		end
	end
	return ofs -- so a[base + ofs - 1] < key <= a[base + ofs]
end

-- Like gallopLeft, except that if the range contains an element equal to key, gallopRight returns the index after the
-- rightmost equal element.
-- @return the int k, 0 <= k <= n such that a[b + k - 1] <= key < a[b + k]
local function gallopRight(key: any, a: { any }, base: number, len: number, hint: number, c: Comparator): number
	local ofs = 1
	local lastOfs = 0
	if c(key, a[base + hint + 1]) < 0 then
		-- Gallop left until a[b+hint - ofs] <= key < a[b+hint - lastOfs]
		local maxOfs = hint + 1
		while ofs < maxOfs and c(key, a[base + hint - ofs + 1]) < 0 do
			lastOfs = ofs
			ofs = int32(ofs * 2 + 1)
			if ofs <= 0 then -- int overflow
				ofs = maxOfs
			end
		end
		if ofs > maxOfs then
			ofs = maxOfs
		end
		-- Make offsets relative to b
		local tmp = lastOfs
		lastOfs = hint - ofs
		ofs = hint - tmp
	else -- a[b + hint] <= key
		-- Gallop right until a[b+hint + lastOfs] <= key < a[b+hint + ofs]
		local maxOfs = len - hint
		while ofs < maxOfs and c(key, a[base + hint + ofs + 1]) >= 0 do
			lastOfs = ofs
			ofs = int32(ofs * 2 + 1)
			if ofs <= 0 then -- int overflow
				ofs = maxOfs
			end
		end
		if ofs > maxOfs then
			ofs = maxOfs
		end
		-- Make offsets relative to b
		lastOfs += hint
		ofs += hint
	end

	-- Now a[b + lastOfs] <= key < a[b + ofs], so key belongs somewhere to the right of lastOfs but no farther right than
	-- ofs. Do a binary search, with invariant a[b + lastOfs - 1] <= key < a[b + ofs].
	lastOfs += 1
	while lastOfs < ofs do
		local m = lastOfs + rshift(ofs - lastOfs, 1)
		if c(key, a[base + m + 1]) < 0 then
			ofs = m -- key < a[b + m]
		else
			lastOfs = m + 1 -- a[b + m] <= key
		end
	end
	return ofs -- so a[b + ofs - 1] <= key < a[b + ofs]
end

-- Sorts the given range, lo inclusive to hi exclusive, of a by c: Java's static sort(T[] a, Comparator c) is
-- sort(a, c), and sort(T[] a, int lo, int hi, Comparator c) is sort(a, lo, hi, c). Without c, it sorts by Comparable's
-- order, as Java's Arrays.sort does, with ComparableTimSort.
function TimSort.sort(a: { any }, ...: any)
	local lo: number, hi: number, c: Comparator?
	if select("#", ...) <= 1 then
		lo, hi, c = 0, #a, ...
	else
		lo, hi, c = ...
	end
	if c == nil then
		local ComparableTimSort = (require :: any)("./ComparableTimSort")
		ComparableTimSort.sort(a, lo, hi)
		return
	end
	local compare = c :: Comparator

	rangeCheck(#a, lo, hi)
	local nRemaining = hi - lo
	if nRemaining < 2 then
		return -- Arrays of size 0 and 1 are always sorted
	end

	-- If array is small, do a "mini-TimSort" with no merges
	if nRemaining < MIN_MERGE then
		local initRunLen = countRunAndMakeAscending(a, lo, hi, compare)
		binarySort(a, lo, hi, lo + initRunLen, compare)
		return
	end

	-- March over the array once, left to right, finding natural runs, extending short natural runs to minRun elements,
	-- and merging runs to maintain stack invariant.
	local ts = forArray(a, compare, #a)
	local minRun = minRunLength(nRemaining)
	repeat
		-- Identify next run
		local runLen = countRunAndMakeAscending(a, lo, hi, compare)

		-- If run is short, extend to min(minRun, nRemaining)
		if runLen < minRun then
			local force = if nRemaining <= minRun then nRemaining else minRun
			binarySort(a, lo, lo + force, lo + runLen, compare)
			runLen = force
		end

		-- Push run onto pending-run stack, and maybe merge
		ts:pushRun(lo, runLen)
		ts:mergeCollapse()

		-- Advance to find next run
		lo += runLen
		nRemaining -= runLen
	until nRemaining == 0

	-- Merge all remaining runs to complete sort
	ts:mergeForceCollapse()
end

-- Sorts a from lo, inclusive, to hi, exclusive, by c, reusing this instance's temp storage. length is Java's a.length.
function TimSort.doSort(self: TimSort, a: { any }, c: Comparator, lo: number, hi: number, length: number?)
	self.stackSize = 0
	rangeCheck(length, lo, hi)
	local nRemaining = hi - lo
	if nRemaining < 2 then
		return -- Arrays of size 0 and 1 are always sorted
	end

	-- If array is small, do a "mini-TimSort" with no merges
	if nRemaining < MIN_MERGE then
		local initRunLen = countRunAndMakeAscending(a, lo, hi, c)
		binarySort(a, lo, hi, lo + initRunLen, c)
		return
	end

	self.a = a
	self.aLength = length or hi
	self.c = c
	self.tmpCount = 0

	-- March over the array once, left to right, finding natural runs, extending short natural runs to minRun elements,
	-- and merging runs to maintain stack invariant.
	local minRun = minRunLength(nRemaining)
	repeat
		-- Identify next run
		local runLen = countRunAndMakeAscending(a, lo, hi, c)

		-- If run is short, extend to min(minRun, nRemaining)
		if runLen < minRun then
			local force = if nRemaining <= minRun then nRemaining else minRun
			binarySort(a, lo, lo + force, lo + runLen, c)
			runLen = force
		end

		-- Push run onto pending-run stack, and maybe merge
		self:pushRun(lo, runLen)
		self:mergeCollapse()

		-- Advance to find next run
		lo += runLen
		nRemaining -= runLen
	until nRemaining == 0

	-- Merge all remaining runs to complete sort
	self:mergeForceCollapse()

	self.a = nil
	self.c = nil
	local tmp = self.tmp
	for i = 1, self.tmpCount do
		tmp[i] = nil
	end
end

-- Pushes the specified run onto the pending-run stack.
function TimSort.pushRun(self: TimSort, runBase: number, runLen: number)
	self.runBase[self.stackSize + 1] = runBase
	self.runLen[self.stackSize + 1] = runLen
	self.stackSize += 1
end

-- Examines the stack of runs waiting to be merged and merges adjacent runs until the stack invariants are
-- reestablished:
-- 1. runLen[n - 2] > runLen[n - 1] + runLen[n]
-- 2. runLen[n - 1] > runLen[n]
-- where n is the index of the last run in runLen. This method has been formally verified to be correct after checking
-- the last 4 runs. Checking for 3 runs results in an exception for large arrays.
-- (Source: http://envisage-project.eu/proving-android-java-and-python-sorting-algorithm-is-broken-and-how-to-fix-it/)
--
-- This method is called each time a new run is pushed onto the stack, so the invariants are guaranteed to hold for i <
-- stackSize upon entry to the method.
function TimSort.mergeCollapse(self: TimSort)
	local runLen = self.runLen
	while self.stackSize > 1 do
		local n = self.stackSize - 2
		if
			(n >= 1 and runLen[n] <= runLen[n + 1] + runLen[n + 2])
			or (n >= 2 and runLen[n - 1] <= runLen[n + 1] + runLen[n])
		then
			if runLen[n] < runLen[n + 2] then
				n -= 1
			end
		elseif runLen[n + 1] > runLen[n + 2] then
			break -- Invariant is established
		end
		self:mergeAt(n)
	end
end

-- Merges all runs on the stack until only one remains. This method is called once, to complete the sort.
function TimSort.mergeForceCollapse(self: TimSort)
	local runLen = self.runLen
	while self.stackSize > 1 do
		local n = self.stackSize - 2
		if n > 0 and runLen[n] < runLen[n + 2] then
			n -= 1
		end
		self:mergeAt(n)
	end
end

-- Merges the two runs at stack indices i and i+1. Run i must be the penultimate or antepenultimate run on the stack. In
-- other words, i must be equal to stackSize-2 or stackSize-3.
function TimSort.mergeAt(self: TimSort, i: number)
	local a = self.a :: { any }
	local c = self.c :: Comparator
	local runBase, runLen = self.runBase, self.runLen
	local base1 = runBase[i + 1]
	local len1 = runLen[i + 1]
	local base2 = runBase[i + 2]
	local len2 = runLen[i + 2]

	-- Record the length of the combined runs; if i is the 3rd-last run now, also slide over the last run (which isn't
	-- involved in this merge). The current run (i+1) goes away in any case.
	runLen[i + 1] = len1 + len2
	if i == self.stackSize - 3 then
		runBase[i + 2] = runBase[i + 3]
		runLen[i + 2] = runLen[i + 3]
	end
	self.stackSize -= 1

	-- Find where the first element of run2 goes in run1. Prior elements in run1 can be ignored (because they're already
	-- in place).
	local k = gallopRight(a[base2 + 1], a, base1, len1, 0, c)
	base1 += k
	len1 -= k
	if len1 == 0 then
		return
	end

	-- Find where the last element of run1 goes in run2. Subsequent elements in run2 can be ignored (because they're
	-- already in place).
	len2 = gallopLeft(a[base1 + len1 - 1 + 1], a, base2, len2, len2 - 1, c)
	if len2 == 0 then
		return
	end

	-- Merge remaining runs, using tmp array with min(len1, len2) elements
	if len1 <= len2 then
		self:mergeLo(base1, len1, base2, len2)
	else
		self:mergeHi(base1, len1, base2, len2)
	end
end

-- Merges two adjacent runs in place, in a stable fashion. The first element of the first run must be greater than the
-- first element of the second run (a[base1] > a[base2]), and the last element of the first run (a[base1 + len1-1])
-- must be greater than all elements of the second run.
--
-- For performance, this method should be called only when len1 <= len2; its twin, mergeHi should be called if len1 >=
-- len2. (Either method may be called if len1 == len2.)
function TimSort.mergeLo(self: TimSort, base1: number, len1: number, base2: number, len2: number)
	-- Copy first run into temp array
	local a = self.a :: { any } -- For performance
	local tmp = self:ensureCapacity(len1)
	table.move(a, base1 + 1, base1 + len1, 1, tmp)

	local cursor1 = 0 -- Indexes into tmp array
	local cursor2 = base2 -- Indexes int a
	local dest = base1 -- Indexes int a

	-- Move first element of second run and deal with degenerate cases
	a[dest + 1] = a[cursor2 + 1]
	dest += 1
	cursor2 += 1
	len2 -= 1
	if len2 == 0 then
		table.move(tmp, cursor1 + 1, cursor1 + len1, dest + 1, a)
		return
	end
	if len1 == 1 then
		table.move(a, cursor2 + 1, cursor2 + len2, dest + 1)
		a[dest + len2 + 1] = tmp[cursor1 + 1] -- Last elt of run 1 to end of merge
		return
	end

	local c = self.c :: Comparator -- Use local variable for performance
	local minGallop = self.minGallop -- "    " "     " "
	while true do
		local count1 = 0 -- Number of times in a row that first run won
		local count2 = 0 -- Number of times in a row that second run won
		local breakOuter = false

		-- Do the straightforward thing until (if ever) one run starts winning consistently.
		repeat
			if c(a[cursor2 + 1], tmp[cursor1 + 1]) < 0 then
				a[dest + 1] = a[cursor2 + 1]
				dest += 1
				cursor2 += 1
				count2 += 1
				count1 = 0
				len2 -= 1
				if len2 == 0 then
					breakOuter = true
					break
				end
			else
				a[dest + 1] = tmp[cursor1 + 1]
				dest += 1
				cursor1 += 1
				count1 += 1
				count2 = 0
				len1 -= 1
				if len1 == 1 then
					breakOuter = true
					break
				end
			end
		until bor(count1, count2) >= minGallop
		if breakOuter then
			break
		end

		-- One run is winning so consistently that galloping may be a huge win. So try that, and continue galloping until
		-- (if ever) neither run appears to be winning consistently anymore.
		repeat
			count1 = gallopRight(a[cursor2 + 1], tmp, cursor1, len1, 0, c)
			if count1 ~= 0 then
				table.move(tmp, cursor1 + 1, cursor1 + count1, dest + 1, a)
				dest += count1
				cursor1 += count1
				len1 -= count1
				if len1 <= 1 then -- len1 == 1 || len1 == 0
					breakOuter = true
					break
				end
			end
			a[dest + 1] = a[cursor2 + 1]
			dest += 1
			cursor2 += 1
			len2 -= 1
			if len2 == 0 then
				breakOuter = true
				break
			end

			count2 = gallopLeft(tmp[cursor1 + 1], a, cursor2, len2, 0, c)
			if count2 ~= 0 then
				table.move(a, cursor2 + 1, cursor2 + count2, dest + 1)
				dest += count2
				cursor2 += count2
				len2 -= count2
				if len2 == 0 then
					breakOuter = true
					break
				end
			end
			a[dest + 1] = tmp[cursor1 + 1]
			dest += 1
			cursor1 += 1
			len1 -= 1
			if len1 == 1 then
				breakOuter = true
				break
			end
			minGallop -= 1
		until not (count1 >= MIN_GALLOP or count2 >= MIN_GALLOP)
		if breakOuter then
			break
		end
		if minGallop < 0 then
			minGallop = 0
		end
		minGallop += 2 -- Penalize for leaving gallop mode
	end -- End of "outer" loop
	self.minGallop = if minGallop < 1 then 1 else minGallop -- Write back to field

	if len1 == 1 then
		table.move(a, cursor2 + 1, cursor2 + len2, dest + 1)
		a[dest + len2 + 1] = tmp[cursor1 + 1] --  Last elt of run 1 to end of merge
	elseif len1 == 0 then
		error("Comparison method violates its general contract!", 2)
	else
		table.move(tmp, cursor1 + 1, cursor1 + len1, dest + 1, a)
	end
end

-- Like mergeLo, except that this method should be called only if len1 >= len2; mergeLo should be called if len1 <=
-- len2. (Either method may be called if len1 == len2.)
function TimSort.mergeHi(self: TimSort, base1: number, len1: number, base2: number, len2: number)
	-- Copy second run into temp array
	local a = self.a :: { any } -- For performance
	local tmp = self:ensureCapacity(len2)
	table.move(a, base2 + 1, base2 + len2, 1, tmp)

	local cursor1 = base1 + len1 - 1 -- Indexes into a
	local cursor2 = len2 - 1 -- Indexes into tmp array
	local dest = base2 + len2 - 1 -- Indexes into a

	-- Move last element of first run and deal with degenerate cases
	a[dest + 1] = a[cursor1 + 1]
	dest -= 1
	cursor1 -= 1
	len1 -= 1
	if len1 == 0 then
		table.move(tmp, 1, len2, dest - (len2 - 1) + 1, a)
		return
	end
	if len2 == 1 then
		dest -= len1
		cursor1 -= len1
		table.move(a, cursor1 + 2, cursor1 + 1 + len1, dest + 2)
		a[dest + 1] = tmp[cursor2 + 1]
		return
	end

	local c = self.c :: Comparator -- Use local variable for performance
	local minGallop = self.minGallop -- "    " "     " "
	while true do
		local count1 = 0 -- Number of times in a row that first run won
		local count2 = 0 -- Number of times in a row that second run won
		local breakOuter = false

		-- Do the straightforward thing until (if ever) one run appears to win consistently.
		repeat
			if c(tmp[cursor2 + 1], a[cursor1 + 1]) < 0 then
				a[dest + 1] = a[cursor1 + 1]
				dest -= 1
				cursor1 -= 1
				count1 += 1
				count2 = 0
				len1 -= 1
				if len1 == 0 then
					breakOuter = true
					break
				end
			else
				a[dest + 1] = tmp[cursor2 + 1]
				dest -= 1
				cursor2 -= 1
				count2 += 1
				count1 = 0
				len2 -= 1
				if len2 == 1 then
					breakOuter = true
					break
				end
			end
		until bor(count1, count2) >= minGallop
		if breakOuter then
			break
		end

		-- One run is winning so consistently that galloping may be a huge win. So try that, and continue galloping until
		-- (if ever) neither run appears to be winning consistently anymore.
		repeat
			count1 = len1 - gallopRight(tmp[cursor2 + 1], a, base1, len1, len1 - 1, c)
			if count1 ~= 0 then
				dest -= count1
				cursor1 -= count1
				len1 -= count1
				table.move(a, cursor1 + 2, cursor1 + 1 + count1, dest + 2)
				if len1 == 0 then
					breakOuter = true
					break
				end
			end
			a[dest + 1] = tmp[cursor2 + 1]
			dest -= 1
			cursor2 -= 1
			len2 -= 1
			if len2 == 1 then
				breakOuter = true
				break
			end

			count2 = len2 - gallopLeft(a[cursor1 + 1], tmp, 0, len2, len2 - 1, c)
			if count2 ~= 0 then
				dest -= count2
				cursor2 -= count2
				len2 -= count2
				table.move(tmp, cursor2 + 2, cursor2 + 1 + count2, dest + 2, a)
				if len2 <= 1 then -- len2 == 1 || len2 == 0
					breakOuter = true
					break
				end
			end
			a[dest + 1] = a[cursor1 + 1]
			dest -= 1
			cursor1 -= 1
			len1 -= 1
			if len1 == 0 then
				breakOuter = true
				break
			end
			minGallop -= 1
		until not (count1 >= MIN_GALLOP or count2 >= MIN_GALLOP)
		if breakOuter then
			break
		end
		if minGallop < 0 then
			minGallop = 0
		end
		minGallop += 2 -- Penalize for leaving gallop mode
	end -- End of "outer" loop
	self.minGallop = if minGallop < 1 then 1 else minGallop -- Write back to field

	if len2 == 1 then
		dest -= len1
		cursor1 -= len1
		table.move(a, cursor1 + 2, cursor1 + 1 + len1, dest + 2)
		a[dest + 1] = tmp[cursor2 + 1] -- Move first elt of run2 to front of merge
	elseif len2 == 0 then
		error("Comparison method violates its general contract!", 2)
	else
		table.move(tmp, 1, len2, dest - (len2 - 1) + 1, a)
	end
end

-- Ensures that the external array tmp has at least the specified number of elements, increasing its size if necessary.
-- The size increases exponentially to ensure amortized linear time complexity.
function TimSort.ensureCapacity(self: TimSort, minCapacity: number): { any }
	self.tmpCount = math.max(self.tmpCount, minCapacity)
	if self.tmpLength < minCapacity then
		-- Compute smallest power of 2 > minCapacity
		local newSize = minCapacity
		newSize = bor(newSize, rshift(newSize, 1))
		newSize = bor(newSize, rshift(newSize, 2))
		newSize = bor(newSize, rshift(newSize, 4))
		newSize = bor(newSize, rshift(newSize, 8))
		newSize = bor(newSize, rshift(newSize, 16))
		newSize = int32(newSize + 1)

		if newSize < 0 then -- Not bloody likely!
			newSize = minCapacity
		else
			newSize = math.min(newSize, rshift(self.aLength, 1))
		end

		self.tmp = {}
		self.tmpLength = newSize
	end
	return self.tmp
end

return TimSort
