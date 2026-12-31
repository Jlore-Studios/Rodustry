--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/DirectionalItemBuffer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: each packed long is two 32-bit halves in flat buffer arrays; write writes its bytes at once.

-- ItemBuffer in four directions: one timed item queue per side, as junctions buffering per
-- direction use. Each entry is the @Struct long upstream's BufferItem packs (the item id in
-- bits 0..16, the entry time's float bits in 16..48; the generated get shifts the signed
-- float bits up unmasked, so a negative time sign-extends into the top bits, and this port
-- packs it the same way). The legacy read converts the older BufferItemLegacy packing (a
-- byte item in 0..8, the time in 8..40) the same way.
--
-- The translation, as ItemBuffer's:
-- - buffers is four Luau arrays, each twice as long as Java's: Java's buffers[b][i] is in
--   buffers[b + 1][2i + 1] (its low half) and buffers[b + 1][2i + 2] (its high half), so
--   #buffers[b + 1] // 2 is Java's buffers[b].length. indexes is Java's int[5], its fifth
--   slot unused upstream too. Every buffer index a method takes stays Java's, from 0.
-- - read(r) is read(r, legacy) with legacy left out. Unlike ItemBuffer's read, this one does
--   not clamp an index its bytes name past the buffer that reads them, as upstream's doesn't.
-- - An index into buffers or indexes past either array errors as Java's does, indexes read
--   first as Java reads it.
-- Held to Java's by data/upstream/vectors/buffers.json: both packings and a script of
-- accepts, polls, removes, the write/read pair and the legacy conversion, snapshot by
-- snapshot.
local Num = require("../java/Num")
local Time = require("../arc/util/Time")
local Vars = require("../Vars")

local f32 = Num.f32
local int8 = Num.int8
local int16 = Num.int16

local DirectionalItemBuffer = {}
DirectionalItemBuffer.__index = DirectionalItemBuffer

type Fields = {
	buffers: { { number } },
	indexes: { number },
}

export type DirectionalItemBuffer = typeof(setmetatable({} :: Fields, DirectionalItemBuffer))

-- BufferItem.get(item, time): the packed long as hi, lo. The time's signed bits shift up 16
-- unmasked, so a negative one fills the bits past 48.
local function bufferItemGet(item: number, t: number): (number, number)
	local bits = Num.floatToIntBits(t)
	local unsigned = bits % 4294967296
	local lo = (item % 65536) + (unsigned % 65536) * 65536
	local hi = math.floor(unsigned / 65536) + (if bits < 0 then 4294901760 else 0)
	return hi, lo
end

-- BufferItem.item(value), BufferItem.time(value), BufferItemLegacy.item(value) and
-- BufferItemLegacy.time(value) over a packed long's halves.
local function bufferItemItem(_hi: number, lo: number): number
	return int16(lo % 65536)
end

local function bufferItemTime(hi: number, lo: number): number
	return Num.intBitsToFloat(math.floor(lo / 65536) + (hi % 65536) * 65536)
end

local function legacyItem(_hi: number, lo: number): number
	return int8(lo % 256)
end

local function legacyTime(hi: number, lo: number): number
	return Num.intBitsToFloat(math.floor(lo / 256) + (hi % 256) * 16777216)
end

-- Java's buffers[b].length.
local function capacityOf(buffer: { number }): number
	return #buffer // 2
end

-- The two halves of Java's buffers[b][i].
local function getAt(buffer: { number }, i: number): (number, number)
	return buffer[2 * i + 2], buffer[2 * i + 1]
end

local function setAt(buffer: { number }, i: number, hi: number, lo: number)
	buffer[2 * i + 1] = lo
	buffer[2 * i + 2] = hi
end

-- Java's indexes[buffer], then buffers[buffer], with their bounds.
local function indexOf(self: DirectionalItemBuffer, buffer: number): number
	if buffer < 0 or buffer >= #self.indexes then
		error(`Index {buffer} out of bounds for length {#self.indexes}`, 3)
	end
	return self.indexes[buffer + 1]
end

local function bufferOf(self: DirectionalItemBuffer, buffer: number): { number }
	if buffer < 0 or buffer >= #self.buffers then
		error(`Index {buffer} out of bounds for length {#self.buffers}`, 3)
	end
	return self.buffers[buffer + 1]
end

function DirectionalItemBuffer.new(capacity: number): DirectionalItemBuffer
	if capacity < 0 then
		error(`NegativeArraySizeException: {capacity}`, 2)
	end
	local buffers: { { number } } = {}
	for b = 1, 4 do
		local buffer: { number } = {}
		for i = 1, capacity * 2 do
			buffer[i] = 0
		end
		buffers[b] = buffer
	end
	return setmetatable({ buffers = buffers, indexes = { 0, 0, 0, 0, 0 } } :: Fields, DirectionalItemBuffer)
end

function DirectionalItemBuffer.accepts(self: DirectionalItemBuffer, buffer: number): boolean
	local index = indexOf(self, buffer)
	return index < capacityOf(bufferOf(self, buffer))
end

function DirectionalItemBuffer.accept(self: DirectionalItemBuffer, buffer: number, item: any)
	if not self:accepts(buffer) then
		return
	end
	local hi, lo = bufferItemGet(item.id, Time.time)
	local i = self.indexes[buffer + 1]
	self.indexes[buffer + 1] = i + 1
	setAt(self.buffers[buffer + 1], i, hi, lo)
end

function DirectionalItemBuffer.poll(self: DirectionalItemBuffer, buffer: number, speed: number): any?
	if indexOf(self, buffer) > 0 then
		local hi, lo = getAt(bufferOf(self, buffer), 0)
		local t = bufferItemTime(hi, lo)
		if Time.time >= f32(t + f32(speed)) or Time.time < t then
			return Vars.content:item(bufferItemItem(hi, lo))
		end
	end
	return nil
end

-- The first entry of a buffer, its item and its entry time: what JunctionBuild unpacks from buffers[buffer][0] with
-- BufferItem.item and BufferItem.time, whose packing is this module's.
function DirectionalItemBuffer.first(self: DirectionalItemBuffer, buffer: number): (any?, number)
	local hi, lo = getAt(bufferOf(self, buffer), 0)
	return Vars.content:item(bufferItemItem(hi, lo)), bufferItemTime(hi, lo)
end

function DirectionalItemBuffer.remove(self: DirectionalItemBuffer, buffer: number)
	-- System.arraycopy(buffers[b], 1, buffers[b], 0, indexes[b] - 1), checks first: the
	-- arraycopy call reads buffers[buffer] before indexes[buffer].
	local target = bufferOf(self, buffer)
	local index = indexOf(self, buffer)
	local length = index - 1
	local capacity = capacityOf(target)
	if length < 0 then
		error(`arraycopy: length {length} is negative`, 2)
	end
	if 1 + length > capacity then
		error(`arraycopy: last source index {1 + length} out of bounds for length {capacity}`, 2)
	end
	if length > 0 then
		table.move(target, 3, 2 * index, 1, target)
	end
	self.indexes[buffer + 1] = index - 1
end

-- What write makes.
local bytes = buffer.create(256)

function DirectionalItemBuffer.write(self: DirectionalItemBuffer, w: any)
	local at = 0
	for b = 1, 4 do
		local held = self.buffers[b]
		local capacity = capacityOf(held)
		-- two bytes and the longs, all at once
		local size = at + 2 + 8 * capacity
		if buffer.len(bytes) < size then
			local grown = buffer.create(size * 2)
			buffer.copy(grown, 0, bytes, 0, at)
			bytes = grown
		end
		buffer.writeu8(bytes, at, self.indexes[b])
		buffer.writeu8(bytes, at + 1, capacity)
		for i = 0, capacity - 1 do
			buffer.writeu32(bytes, at + 2 + 8 * i, bit32.byteswap(held[2 * i + 2]))
			buffer.writeu32(bytes, at + 6 + 8 * i, bit32.byteswap(held[2 * i + 1]))
		end
		at = size
	end
	w:b(bytes, 0, at)
end

-- read(r): the current format. read(r, true): each value in the old 1-byte-item format,
-- converted as it is read.
function DirectionalItemBuffer.read(self: DirectionalItemBuffer, r: any, legacy: boolean?)
	for b = 0, 3 do
		local buffer = self.buffers[b + 1]
		local capacity = capacityOf(buffer)
		self.indexes[b + 1] = r:b()
		local length = r:b()
		for j = 0, length - 1 do
			local hi, lo = r:l()
			if legacy then
				hi, lo = bufferItemGet(legacyItem(hi, lo), legacyTime(hi, lo))
			end
			if j < capacity then
				setAt(buffer, j, hi, lo)
			end
		end
	end
end

return DirectionalItemBuffer
