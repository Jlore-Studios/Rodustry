--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/SnapshotSeq.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: end() is end_(); array lengths kept as fields.
--
-- A Seq whose items can be read safely while it changes: begin() returns the items array and promises that nothing
-- writes into it until end(). A change in between first copies the items to another array (the one end() last
-- recycled, if it is long enough, else a new one), and the reader keeps the old one. Adding past size writes nothing
-- the snapshot holds, so add and addAll don't copy.
--
-- The translation:
-- - SnapshotSeq's metatable is Seq, as a subclass's is; it copies Seq's __iter and __tostring. Its constructors are
--   Seq.new's, and with(...) is Seq.with's.
-- - end() is end_(), since end is a Luau keyword and it has no parameter to take a type suffix from.
-- - A Luau array has no length of its own, so snapshotCapacity and recycledCapacity are the Java lengths of the
--   snapshot and recycled arrays, as Seq's capacity is of items.
-- - Seq's overloads that Luau merges into one method are overridden only in the forms Java's are: set(index, value),
--   removeAll(seq, identity), and pop() but not pop(constructor) on an empty Seq. sortFloatf sorts in place without
--   a copy, as Java's sort(Floatf) does, since Java doesn't override it.
local Seq = require("./Seq")

local SnapshotSeq = setmetatable({}, Seq)
SnapshotSeq.__index = SnapshotSeq
SnapshotSeq.__iter = Seq.__iter
SnapshotSeq.__tostring = Seq.__tostring

export type SnapshotSeq = any

-- Seq.new's forms: (), (capacity), (ordered), (ordered, capacity), (seq), (array), (ordered, array, start, count).
function SnapshotSeq.new(a: any?, b: any?, c: number?, d: number?): SnapshotSeq
	local self: any = Seq.new(a, b, c, d)
	self.snapshot = nil
	self.recycled = nil
	self.snapshotCapacity = 0
	self.recycledCapacity = 0
	self.snapshots = 0
	return setmetatable(self, SnapshotSeq)
end

-- An ordered SnapshotSeq of the given values.
function SnapshotSeq.with(...: any): SnapshotSeq
	return SnapshotSeq.new(true, { ... }, 0, select("#", ...))
end

-- If a snapshot holds the items array, moves the items to the recycled array when it is long enough, or else to a
-- new array of the same length.
local function modified(self: SnapshotSeq)
	if self.snapshot == nil or not rawequal(self.snapshot, self.items) then
		return
	end
	local recycled = self.recycled
	if recycled ~= nil and self.recycledCapacity >= self.size then
		table.move(self.items, 1, self.size, 1, recycled)
		self.items = recycled
		self.capacity = self.recycledCapacity
		self.recycled = nil
	else
		self:resize(self.capacity)
	end
end

-- Returns the items array, which nothing writes into until end_().
function SnapshotSeq.begin(self: SnapshotSeq): { any }
	modified(self)
	self.snapshot = self.items
	self.snapshotCapacity = self.capacity
	self.snapshots += 1
	return self.items
end

-- Releases the promise begin() made. Once no snapshot is open, an array that was copied away from is emptied and kept
-- for the next copy.
function SnapshotSeq.end_(self: SnapshotSeq)
	self.snapshots = math.max(0, self.snapshots - 1)
	local snapshot = self.snapshot
	if snapshot == nil then
		return
	end
	if not rawequal(snapshot, self.items) and self.snapshots == 0 then
		-- The items were copied: keep the old array.
		self.recycled = snapshot
		self.recycledCapacity = self.snapshotCapacity
		table.clear(snapshot)
	end
	self.snapshot = nil
end

function SnapshotSeq.set(self: SnapshotSeq, ...: any)
	if select("#", ...) == 2 then
		modified(self)
	end
	Seq.set(self, ...)
end

function SnapshotSeq.insert(self: SnapshotSeq, index: number, value: any)
	modified(self)
	Seq.insert(self, index, value)
end

function SnapshotSeq.swap(self: SnapshotSeq, first: number, second: number)
	modified(self)
	Seq.swap(self, first, second)
end

function SnapshotSeq.remove(self: SnapshotSeq, value: any, identity: boolean?): boolean
	modified(self)
	return Seq.remove(self, value, identity)
end

function SnapshotSeq.removeInt(self: SnapshotSeq, index: number): any
	modified(self)
	return Seq.removeInt(self, index)
end

function SnapshotSeq.removeRange(self: SnapshotSeq, start: number, finish: number)
	modified(self)
	Seq.removeRange(self, start, finish)
end

function SnapshotSeq.removeAll(self: SnapshotSeq, array: any, identity: boolean?): any
	if type(array) ~= "function" then
		modified(self)
	end
	return Seq.removeAll(self, array, identity)
end

function SnapshotSeq.pop(self: SnapshotSeq, constructor: (() -> any)?): any
	if constructor ~= nil and self.size == 0 then
		return constructor()
	end
	modified(self)
	return Seq.pop(self)
end

function SnapshotSeq.clear(self: SnapshotSeq): SnapshotSeq
	modified(self)
	Seq.clear(self)
	return self
end

function SnapshotSeq.sort(self: SnapshotSeq, comparator: ((any, any) -> number)?): SnapshotSeq
	modified(self)
	return Seq.sort(self, comparator)
end

function SnapshotSeq.reverse(self: SnapshotSeq): SnapshotSeq
	modified(self)
	return Seq.reverse(self)
end

function SnapshotSeq.shuffle(self: SnapshotSeq): SnapshotSeq
	modified(self)
	return Seq.shuffle(self)
end

function SnapshotSeq.truncate(self: SnapshotSeq, newSize: number)
	modified(self)
	Seq.truncate(self, newSize)
end

function SnapshotSeq.setSize(self: SnapshotSeq, newSize: number): { any }
	modified(self)
	return Seq.setSize(self, newSize)
end

return SnapshotSeq
