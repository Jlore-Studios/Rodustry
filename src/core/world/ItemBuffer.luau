--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/ItemBuffer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: each packed long is two 32-bit halves in a flat buffer array; write writes its bytes at once.

-- A fixed queue of items that come out one speed-ticks after they went in: junctions hold
-- items in one of these. Each entry is the @Struct long upstream's TimeItem packs (data in
-- bits 0..16, the item id in 16..32, the entry time's float bits in 32..64), laid out here
-- as LongSeq lays its longs out: buffer is a Luau array twice as long as Java's, every slot
-- set, Java's buffer[i] in buffer[2i + 1] (its low half) and buffer[2i + 2] (its high half),
-- so #buffer // 2 is Java's buffer.length.
--
-- The translation:
-- - accept(item) is accept(item, data) with data left out (-1 upstream). data is narrowed to
--   a short and the item id read as one, as Java's call sites pass them.
-- - accept past the end errors as Java's array store does, with index already moved past it,
--   as buffer[index++] leaves it. remove on an empty buffer errors as Java's arraycopy does
--   and moves nothing. index and buffer are fields here (private upstream), as the other
--   ports' backing arrays are.
-- Held to Java's by data/upstream/vectors/buffers.json: the packings and scripts that replay
-- accepts, polls, removes and the write/read pair snapshot by snapshot.
local Num = require("../java/Num")
local Time = require("../arc/util/Time")
local Vars = require("../Vars")

local f32 = Num.f32
local int16 = Num.int16

local ItemBuffer = {}
ItemBuffer.__index = ItemBuffer

type Fields = {
	buffer: { number },
	index: number,
}

export type ItemBuffer = typeof(setmetatable({} :: Fields, ItemBuffer))

-- TimeItem.get(data, item, time): the packed long as hi, lo.
local function timeItemGet(data: number, item: number, t: number): (number, number)
	local lo = (data % 65536) + (item % 65536) * 65536
	return Num.floatToIntBits(t) % 4294967296, lo
end

-- TimeItem.time(value) and TimeItem.item(value) over a packed long's halves.
local function timeItemTime(hi: number, _lo: number): number
	return Num.intBitsToFloat(hi)
end

local function timeItemItem(_hi: number, lo: number): number
	return int16(math.floor(lo / 65536) % 65536)
end

-- Java's buffer.length.
local function capacityOf(buffer: { number }): number
	return #buffer // 2
end

-- The two halves of Java's buffer[i].
local function getAt(buffer: { number }, i: number): (number, number)
	return buffer[2 * i + 2], buffer[2 * i + 1]
end

local function setAt(buffer: { number }, i: number, hi: number, lo: number)
	buffer[2 * i + 1] = lo
	buffer[2 * i + 2] = hi
end

function ItemBuffer.new(capacity: number): ItemBuffer
	if capacity < 0 then
		error(`NegativeArraySizeException: {capacity}`, 2)
	end
	local buffer: { number } = {}
	for i = 1, capacity * 2 do
		buffer[i] = 0
	end
	return setmetatable({ buffer = buffer, index = 0 } :: Fields, ItemBuffer)
end

function ItemBuffer.accepts(self: ItemBuffer): boolean
	return self.index < capacityOf(self.buffer)
end

-- accept(item, data): queue the item with its data byte-pair. accept(item) queues it with
-- data -1.
function ItemBuffer.accept(self: ItemBuffer, item: any, data: number?)
	local hi, lo = timeItemGet(int16(if data == nil then -1 else data), item.id, Time.time)
	local i = self.index
	self.index = i + 1
	local capacity = capacityOf(self.buffer)
	if i < 0 or i >= capacity then
		error(`Index {i} out of bounds for length {capacity}`, 2)
	end
	setAt(self.buffer, i, hi, lo)
end

function ItemBuffer.poll(self: ItemBuffer, speed: number): any?
	if self.index > 0 then
		local hi, lo = getAt(self.buffer, 0)
		local t = timeItemTime(hi, lo)
		if Time.time >= f32(t + f32(speed)) or Time.time < t then
			return Vars.content:item(timeItemItem(hi, lo))
		end
	end
	return nil
end

-- The item that poll gives in time, or nil if there is none.
function ItemBuffer.first(self: ItemBuffer): any?
	return if self.index > 0 then Vars.content:item(timeItemItem(getAt(self.buffer, 0))) else nil
end

function ItemBuffer.remove(self: ItemBuffer)
	-- System.arraycopy(buffer, 1, buffer, 0, index - 1), with its bounds checks first.
	local length = self.index - 1
	local capacity = capacityOf(self.buffer)
	if length < 0 then
		error(`arraycopy: length {length} is negative`, 2)
	end
	if 1 + length > capacity then
		error(`arraycopy: last source index {1 + length} out of bounds for length {capacity}`, 2)
	end
	if length > 0 then
		table.move(self.buffer, 3, 2 * self.index, 1, self.buffer)
	end
	self.index -= 1
end

-- What write makes.
local bytes = buffer.create(128)

function ItemBuffer.write(self: ItemBuffer, w: any)
	local held = self.buffer
	local capacity = capacityOf(held)
	-- two bytes and the longs, all at once
	local size = 2 + 8 * capacity
	if buffer.len(bytes) < size then
		bytes = buffer.create(size)
	end
	buffer.writeu8(bytes, 0, self.index)
	buffer.writeu8(bytes, 1, capacity)
	for i = 0, capacity - 1 do
		buffer.writeu32(bytes, 2 + 8 * i, bit32.byteswap(held[2 * i + 2]))
		buffer.writeu32(bytes, 6 + 8 * i, bit32.byteswap(held[2 * i + 1]))
	end
	w:b(bytes, 0, size)
end

function ItemBuffer.read(self: ItemBuffer, r: any)
	self.index = r:b()
	local length = r:b()
	local capacity = capacityOf(self.buffer)
	for i = 0, length - 1 do
		local hi, lo = r:l()
		if i < capacity then
			setAt(self.buffer, i, hi, lo)
		end
	end
	self.index = math.min(self.index, length - 1)
end

return ItemBuffer
