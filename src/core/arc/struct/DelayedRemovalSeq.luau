--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/DelayedRemovalSeq.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: end() is end_(); removeField and clearField.
--
-- A Seq that can be removed from while it is walked: between begin() and end(), a removal only notes the index, and
-- end() removes what was noted, highest index first, once the last end() closes. Changes that would move items in
-- between (set, insert, swap, pop, sort, reverse, shuffle, truncate, setSize) throw.
--
-- The translation:
-- - DelayedRemovalSeq's metatable is Seq, as a subclass's is; it copies Seq's __iter and __tostring. Its
--   constructors are Seq.new's, and with(...) is Seq.with's.
-- - end() is end_(), since end is a Luau keyword and it has no parameter to take a type suffix from.
-- - The private fields remove (the noted indices, ascending, in an IntSeq) and clear (how many items a clear() in
--   between covers) are removeField and clearField, since a Luau table can't have a field and a method of one name.
-- - Seq's overloads that Luau merges into one method are overridden only in the forms Java's are: set(index, value),
--   and pop() but not pop(constructor) on an empty Seq. removeAll(pred) isn't overridden: between begin() and end()
--   it loops forever, as Java's does, since its removals no longer shrink the Seq.
local IntSeq = require("./IntSeq")
local Seq = require("./Seq")

local DelayedRemovalSeq = setmetatable({}, Seq)
DelayedRemovalSeq.__index = DelayedRemovalSeq
DelayedRemovalSeq.__iter = Seq.__iter
DelayedRemovalSeq.__tostring = Seq.__tostring

export type DelayedRemovalSeq = any

-- Seq.new's forms: (), (capacity), (ordered), (ordered, capacity), (seq), (array), (ordered, array, start, count).
function DelayedRemovalSeq.new(a: any?, b: any?, c: number?, d: number?): DelayedRemovalSeq
	local self: any = Seq.new(a, b, c, d)
	self.iterating = 0
	self.removeField = IntSeq.new(0)
	self.clearField = 0
	return setmetatable(self, DelayedRemovalSeq)
end

-- An ordered DelayedRemovalSeq of the given values.
function DelayedRemovalSeq.with(...: any): DelayedRemovalSeq
	return DelayedRemovalSeq.new(true, { ... }, 0, select("#", ...))
end

local function checkNotIterating(self: DelayedRemovalSeq)
	if self.iterating > 0 then
		error("Invalid between begin/end.", 3)
	end
end

function DelayedRemovalSeq.begin(self: DelayedRemovalSeq)
	self.iterating += 1
end

function DelayedRemovalSeq.end_(self: DelayedRemovalSeq)
	if self.iterating == 0 then
		error("begin must be called before end.", 2)
	end
	self.iterating -= 1
	if self.iterating == 0 then
		if self.clearField > 0 and self.clearField == self.size then
			self.removeField:clear()
			self:clear()
		else
			for _ = 1, self.removeField.size do
				local index = self.removeField:pop()
				if index >= self.clearField then
					self:removeInt(index)
				end
			end
			for i = self.clearField - 1, 0, -1 do
				self:removeInt(i)
			end
		end
		self.clearField = 0
	end
end

-- Notes index for end_(), keeping the noted indices ascending and each once. A clear() in between already covers
-- the indices below clearField.
local function removeIntern(self: DelayedRemovalSeq, index: number)
	if index < self.clearField then
		return
	end
	local remove = self.removeField
	for i = 0, remove.size - 1 do
		local removeIndex = remove:get(i)
		if index == removeIndex then
			return
		end
		if index < removeIndex then
			remove:insert(i, index)
			return
		end
	end
	remove:add(index)
end

function DelayedRemovalSeq.remove(self: DelayedRemovalSeq, value: any, identity: boolean?): boolean
	if self.iterating > 0 then
		local index = self:indexOf(value, identity)
		if index == -1 then
			return false
		end
		removeIntern(self, index)
		return true
	end
	return Seq.remove(self, value, identity)
end

function DelayedRemovalSeq.removeInt(self: DelayedRemovalSeq, index: number): any
	if self.iterating > 0 then
		removeIntern(self, index)
		return self:get(index)
	end
	return Seq.removeInt(self, index)
end

function DelayedRemovalSeq.removeRange(self: DelayedRemovalSeq, start: number, finish: number)
	if self.iterating > 0 then
		for i = finish, start, -1 do
			removeIntern(self, i)
		end
	else
		Seq.removeRange(self, start, finish)
	end
end

function DelayedRemovalSeq.clear(self: DelayedRemovalSeq): DelayedRemovalSeq
	if self.iterating > 0 then
		self.clearField = self.size
		return self
	end
	return Seq.clear(self)
end

function DelayedRemovalSeq.set(self: DelayedRemovalSeq, ...: any)
	if select("#", ...) == 2 then
		checkNotIterating(self)
	end
	Seq.set(self, ...)
end

function DelayedRemovalSeq.insert(self: DelayedRemovalSeq, index: number, value: any)
	checkNotIterating(self)
	Seq.insert(self, index, value)
end

function DelayedRemovalSeq.swap(self: DelayedRemovalSeq, first: number, second: number)
	checkNotIterating(self)
	Seq.swap(self, first, second)
end

function DelayedRemovalSeq.pop(self: DelayedRemovalSeq, constructor: (() -> any)?): any
	if constructor ~= nil and self.size == 0 then
		return constructor()
	end
	checkNotIterating(self)
	return Seq.pop(self)
end

function DelayedRemovalSeq.sort(self: DelayedRemovalSeq, comparator: ((any, any) -> number)?): DelayedRemovalSeq
	checkNotIterating(self)
	return Seq.sort(self, comparator)
end

function DelayedRemovalSeq.reverse(self: DelayedRemovalSeq): DelayedRemovalSeq
	checkNotIterating(self)
	return Seq.reverse(self)
end

function DelayedRemovalSeq.shuffle(self: DelayedRemovalSeq): DelayedRemovalSeq
	checkNotIterating(self)
	return Seq.shuffle(self)
end

function DelayedRemovalSeq.truncate(self: DelayedRemovalSeq, newSize: number)
	checkNotIterating(self)
	Seq.truncate(self, newSize)
end

function DelayedRemovalSeq.setSize(self: DelayedRemovalSeq, newSize: number): { any }
	checkNotIterating(self)
	return Seq.setSize(self, newSize)
end

return DelayedRemovalSeq
