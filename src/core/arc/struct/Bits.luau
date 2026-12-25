--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/Bits.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: a long word is two unsigned 32-bit halves; renames below.
--
-- Java's long[] bits is a Luau array twice as long, of unsigned 32-bit halves: Java's word w is bits[2w + 1] (its low
-- half) and bits[2w + 2] (its high half), so Java's bits.length is #bits // 2. It starts as one word, as Java's does.
-- Indices are Java's ints: a negative one shifts right unsigned (>>> 6), as Java's does, into a word far past the end.
-- Where Java reads past its array (set(from, to) with from's word past to's, and hashCode when the highest bit of the
-- last word is set), this errors as Java's array does.
--
-- Renames: set(Bits) is setBits and set(int, boolean) is setBool, while set(int) and set(int, int) are set(index, to?).
-- and(Bits) and or(Bits) are andBits and orBits, since and and or are Luau keywords.

local Num = require("../../java/Num")

local band, bor, bxor, bnot = bit32.band, bit32.bor, bit32.bxor, bit32.bnot
local lshift, rshift = bit32.lshift, bit32.rshift
local countlz, countrz = bit32.countlz, bit32.countrz

local ALL = 0xffffffff

local Bits = {}
Bits.__index = Bits

export type Bits = typeof(setmetatable({} :: { bits: { number } }, Bits))

-- Java's 1L << n for n in [0, 63], as its low and high halves.
local function bitOf(n: number): (number, number)
	if n < 32 then
		return lshift(1, n), 0
	end
	return 0, lshift(1, n - 32)
end

-- Java's bits.length.
local function wordCount(bits: { number }): number
	return #bits // 2
end

-- Java's array access bits[word], which throws past either end.
local function checkIndex(bits: { number }, word: number)
	local n = #bits // 2
	if word < 0 or word >= n then
		error(`Index {word} out of bounds for length {n}`, 3)
	end
end

local function checkCapacity(self: Bits, len: number)
	local bits = self.bits
	local n = #bits // 2
	if len >= n then
		for i = 2 * n + 1, 2 * (len + 1) do
			bits[i] = 0
		end
	end
end

-- Java's new Bits() (nbits nil) and new Bits(nbits).
function Bits.new(nbits: number?): Bits
	local self = setmetatable({ bits = { 0, 0 } }, Bits)
	if nbits ~= nil then
		checkCapacity(self, rshift(nbits, 6))
	end
	return self
end

function Bits.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == Bits
end

-- Java's set(Bits): copies as many words as both have.
function Bits.setBits(self: Bits, other: Bits)
	local length = math.min(wordCount(self.bits), wordCount(other.bits))
	table.move(other.bits, 1, 2 * length, 1, self.bits)
end

@native
function Bits.get(self: Bits, index: number): boolean
	local word = rshift(index, 6)
	local bits = self.bits
	if word >= wordCount(bits) then
		return false
	end
	local lo, hi = bitOf(band(index, 63))
	return band(bits[2 * word + 1], lo) ~= 0 or band(bits[2 * word + 2], hi) ~= 0
end

-- Clears the bit; returns whether it was set.
function Bits.getAndClear(self: Bits, index: number): boolean
	local word = rshift(index, 6)
	local bits = self.bits
	if word >= wordCount(bits) then
		return false
	end
	local lo, hi = bitOf(band(index, 63))
	local oldLo, oldHi = bits[2 * word + 1], bits[2 * word + 2]
	bits[2 * word + 1] = band(oldLo, bnot(lo))
	bits[2 * word + 2] = band(oldHi, bnot(hi))
	return bits[2 * word + 1] ~= oldLo or bits[2 * word + 2] ~= oldHi
end

-- Sets the bit; returns whether it was already set.
function Bits.getAndSet(self: Bits, index: number): boolean
	local word = rshift(index, 6)
	checkCapacity(self, word)
	local bits = self.bits
	local lo, hi = bitOf(band(index, 63))
	local oldLo, oldHi = bits[2 * word + 1], bits[2 * word + 2]
	bits[2 * word + 1] = bor(oldLo, lo)
	bits[2 * word + 2] = bor(oldHi, hi)
	return bits[2 * word + 1] == oldLo and bits[2 * word + 2] == oldHi
end

function Bits.setBool(self: Bits, index: number, value: boolean)
	if value then
		self:set(index)
	else
		self:clear(index)
	end
end

-- Java's set(index), and set(from, to) with to given: the bits from from (inclusive) to to (exclusive).
function Bits.set(self: Bits, index: number, to: number?)
	if to == nil then
		local word = rshift(index, 6)
		checkCapacity(self, word)
		local bits = self.bits
		local lo, hi = bitOf(band(index, 63))
		bits[2 * word + 1] = bor(bits[2 * word + 1], lo)
		bits[2 * word + 2] = bor(bits[2 * word + 2], hi)
		return
	end
	local from = index
	if from == to then
		return
	end

	local startWordIndex = rshift(from, 6)
	local endWordIndex = rshift(to - 1, 6)
	checkCapacity(self, endWordIndex)
	local bits = self.bits

	-- mask << from and mask >>> -to, each shift by its count's low six bits, as Java's long shifts take it.
	local firstHi, firstLo = ALL, ALL
	local from6 = band(from, 63)
	if from6 >= 32 then
		firstHi, firstLo = lshift(ALL, from6 - 32), 0
	else
		firstLo = lshift(ALL, from6)
	end
	local lastHi, lastLo = ALL, ALL
	local to6 = band(-to, 63)
	if to6 >= 32 then
		lastHi, lastLo = 0, rshift(ALL, to6 - 32)
	else
		lastHi = rshift(ALL, to6)
	end

	if startWordIndex == endWordIndex then
		bits[2 * startWordIndex + 1] = bor(bits[2 * startWordIndex + 1], band(firstLo, lastLo))
		bits[2 * startWordIndex + 2] = bor(bits[2 * startWordIndex + 2], band(firstHi, lastHi))
	else
		checkIndex(bits, startWordIndex)
		bits[2 * startWordIndex + 1] = bor(bits[2 * startWordIndex + 1], firstLo)
		bits[2 * startWordIndex + 2] = bor(bits[2 * startWordIndex + 2], firstHi)
		for i = startWordIndex + 1, endWordIndex - 1 do
			bits[2 * i + 1] = ALL
			bits[2 * i + 2] = ALL
		end
		bits[2 * endWordIndex + 1] = bor(bits[2 * endWordIndex + 1], lastLo)
		bits[2 * endWordIndex + 2] = bor(bits[2 * endWordIndex + 2], lastHi)
	end
end

function Bits.flip(self: Bits, index: number)
	local word = rshift(index, 6)
	checkCapacity(self, word)
	local bits = self.bits
	local lo, hi = bitOf(band(index, 63))
	bits[2 * word + 1] = bxor(bits[2 * word + 1], lo)
	bits[2 * word + 2] = bxor(bits[2 * word + 2], hi)
end

-- Java's clear(index), and clear() with no index: every bit.
@native
function Bits.clear(self: Bits, index: number?)
	local bits = self.bits
	if index == nil then
		for i = 1, #bits do
			bits[i] = 0
		end
		return
	end
	local word = rshift(index, 6)
	if word >= wordCount(bits) then
		return
	end
	local lo, hi = bitOf(band(index, 63))
	bits[2 * word + 1] = band(bits[2 * word + 1], bnot(lo))
	bits[2 * word + 2] = band(bits[2 * word + 2], bnot(hi))
end

-- The number of bits stored, not the highest set bit.
function Bits.numBits(self: Bits): number
	return Num.int32(wordCount(self.bits) * 64)
end

-- The index of the highest set bit plus one, or 0 if none is set.
function Bits.length(self: Bits): number
	local bits = self.bits
	for word = wordCount(bits) - 1, 0, -1 do
		local lo, hi = bits[2 * word + 1], bits[2 * word + 2]
		if hi ~= 0 then
			return Num.int32(word * 64 + 63 - countlz(hi) + 1)
		elseif lo ~= 0 then
			return Num.int32(word * 64 + 31 - countlz(lo) + 1)
		end
	end
	return 0
end

function Bits.isEmpty(self: Bits): boolean
	for _, half in self.bits do
		if half ~= 0 then
			return false
		end
	end
	return true
end

-- The lowest set bit in the word's halves at or above bit i of the word, or nil.
local function lowestFrom(lo: number, hi: number, i: number): number?
	if i < 32 then
		local masked = band(lo, lshift(ALL, i))
		if masked ~= 0 then
			return countrz(masked)
		end
		i = 32
	end
	local masked = band(hi, lshift(ALL, i - 32))
	if masked ~= 0 then
		return 32 + countrz(masked)
	end
	return nil
end

-- The first set bit at or after fromIndex, or -1.
function Bits.nextSetBit(self: Bits, fromIndex: number): number
	local bits = self.bits
	local word = rshift(fromIndex, 6)
	local bitsLength = wordCount(bits)
	if word >= bitsLength then
		return -1
	end
	local bit = lowestFrom(bits[2 * word + 1], bits[2 * word + 2], band(fromIndex, 63))
	if bit ~= nil then
		return Num.int32(word * 64 + bit)
	end
	for w = word + 1, bitsLength - 1 do
		bit = lowestFrom(bits[2 * w + 1], bits[2 * w + 2], 0)
		if bit ~= nil then
			return Num.int32(w * 64 + bit)
		end
	end
	return -1
end

-- The first clear bit at or after fromIndex: numBits() if every stored bit from there on is set.
function Bits.nextClearBit(self: Bits, fromIndex: number): number
	local bits = self.bits
	local word = rshift(fromIndex, 6)
	local bitsLength = wordCount(bits)
	if word >= bitsLength then
		return Num.int32(bitsLength * 64)
	end
	local bit = lowestFrom(bnot(bits[2 * word + 1]), bnot(bits[2 * word + 2]), band(fromIndex, 63))
	if bit ~= nil then
		return Num.int32(word * 64 + bit)
	end
	for w = word + 1, bitsLength - 1 do
		bit = lowestFrom(bnot(bits[2 * w + 1]), bnot(bits[2 * w + 2]), 0)
		if bit ~= nil then
			return Num.int32(w * 64 + bit)
		end
	end
	return Num.int32(bitsLength * 64)
end

-- Java's and(Bits): keeps the bits set in both; the words other doesn't have are cleared.
function Bits.andBits(self: Bits, other: Bits)
	local bits, otherBits = self.bits, other.bits
	local commonWords = math.min(wordCount(bits), wordCount(otherBits))
	for i = 1, 2 * commonWords do
		bits[i] = band(bits[i], otherBits[i])
	end
	for i = 2 * commonWords + 1, #bits do
		bits[i] = 0
	end
end

-- Clears the bits set in other.
function Bits.andNot(self: Bits, other: Bits)
	local bits, otherBits = self.bits, other.bits
	for i = 1, 2 * math.min(wordCount(bits), wordCount(otherBits)) do
		bits[i] = band(bits[i], bnot(otherBits[i]))
	end
end

-- Java's or and xor: combine the common words, then grow to one word past other's and copy the rest of its words.
local function combine(self: Bits, other: Bits, op: (number, number) -> number)
	local bits, otherBits = self.bits, other.bits
	local otherLength = wordCount(otherBits)
	local commonWords = math.min(wordCount(bits), otherLength)
	for i = 1, 2 * commonWords do
		bits[i] = op(bits[i], otherBits[i])
	end
	if commonWords < otherLength then
		checkCapacity(self, otherLength)
		table.move(otherBits, 2 * commonWords + 1, 2 * otherLength, 2 * commonWords + 1, self.bits)
	end
end

-- Java's or(Bits).
function Bits.orBits(self: Bits, other: Bits)
	combine(self, other, bor)
end

function Bits.xor(self: Bits, other: Bits)
	combine(self, other, bxor)
end

-- Whether any bit is set in both.
function Bits.intersects(self: Bits, other: Bits): boolean
	local bits, otherBits = self.bits, other.bits
	for i = 2 * math.min(wordCount(bits), wordCount(otherBits)), 1, -1 do
		if band(bits[i], otherBits[i]) ~= 0 then
			return true
		end
	end
	return false
end

-- Whether every bit set in other is set in this.
function Bits.containsAll(self: Bits, other: Bits): boolean
	local bits, otherBits = self.bits, other.bits
	for i = #bits + 1, #otherBits do
		if otherBits[i] ~= 0 then
			return false
		end
	end
	for i = 2 * math.min(wordCount(bits), wordCount(otherBits)), 1, -1 do
		if band(bits[i], otherBits[i]) ~= otherBits[i] then
			return false
		end
	end
	return true
end

function Bits.hashCode(self: Bits): number
	local bits = self.bits
	local word = rshift(self:length(), 6)
	local hash = 0
	for i = 0, word do
		checkIndex(bits, i)
		-- (int)(bits[i] ^ (bits[i] >>> 32)) is the low half xor the high half.
		hash = Num.int32(Num.imul(127, hash) + Num.int32(bxor(bits[2 * i + 1], bits[2 * i + 2])))
	end
	return hash
end

function Bits.equals(self: Bits, obj: any): boolean
	if rawequal(self, obj) then
		return true
	end
	if obj == nil or not Bits.instanceOf(obj) then
		return false
	end
	local bits, otherBits = self.bits, (obj :: Bits).bits
	local commonWords = math.min(wordCount(bits), wordCount(otherBits))
	for i = 1, 2 * commonWords do
		if bits[i] ~= otherBits[i] then
			return false
		end
	end
	if #bits == #otherBits then
		return true
	end
	return self:length() == (obj :: Bits):length()
end

return Bits
