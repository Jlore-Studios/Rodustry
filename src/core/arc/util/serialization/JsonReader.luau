--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/serialization/JsonReader.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial (text parsing only; see below).
--
-- Lightweight JSON parser. The Ragel machine is translated line by line: its tables are copied verbatim (Luau
-- arrays hold them, so every 0-based read adds one), and its gotos are a target variable in one loop. Text is read
-- as UTF-16 units, as Jval reads it, and a Java char[] is those units in an array.
--
-- The translation:
-- - parse(text) parses text; parseUnits(units, offset?, length?) parses units from offset for length, as
--   parse(char[], int, int) does. Reading from a Reader, an InputStream or a Fi waits for those ports.
-- - number(name, value, stringValue) is numberDouble for a double and numberLong for a long, hi and lo.
-- - startObject, startArray, pop, string, numberDouble, numberLong and bool are methods, so a subclass overrides
--   them for event-driven parsing, as Java's does; the parse methods then return nil.
-- - A long parses as Java's Long.parseLong does, and a double as Strings.parseDouble does through the same grammar
--   JsonValue's conversions check; hexadecimal floats error (Num.parseFloat, which it uses, doesn't read those).
-- - Errors are SerializationException tables (src/core/arc/util/serialization/SerializationException.luau).
local Character = require("../../../java/Character")
local Integer = require("../../../java/Integer")
local Long = require("../../../java/Long")
local Seq = require("../../struct/Seq")
local SerializationException = require("./SerializationException")
local Strings = require("../../util/Strings")
local JsonValue = require("./JsonValue")

local ValueType = JsonValue.ValueType

local JsonReader = {}
JsonReader.__index = JsonReader

export type JsonReader = typeof(setmetatable(
	{} :: {
		elements: Seq.Seq,
		lastChild: Seq.Seq,
		root: JsonValue.JsonValue?,
		current: JsonValue.JsonValue?,
	},
	JsonReader
))

-- The Ragel tables, copied verbatim from JsonReader.java. Every 0-based read adds one.
local actions = {
	0,
	1,
	1,
	1,
	2,
	1,
	3,
	1,
	4,
	1,
	5,
	1,
	6,
	1,
	7,
	1,
	8,
	2,
	0,
	7,
	2,
	0,
	8,
	2,
	1,
	3,
	2,
	1,
	5,
}
local keyOffsets = {
	0,
	0,
	11,
	13,
	14,
	16,
	25,
	31,
	37,
	39,
	50,
	57,
	64,
	73,
	74,
	83,
	85,
	87,
	96,
	98,
	100,
	101,
	103,
	105,
	116,
	123,
	130,
	141,
	142,
	153,
	155,
	157,
	168,
	170,
	172,
	174,
	179,
	184,
	184,
}
local transKeys = {
	13,
	32,
	34,
	44,
	47,
	58,
	91,
	93,
	123,
	9,
	10,
	42,
	47,
	34,
	42,
	47,
	13,
	32,
	34,
	44,
	47,
	58,
	125,
	9,
	10,
	13,
	32,
	47,
	58,
	9,
	10,
	13,
	32,
	47,
	58,
	9,
	10,
	42,
	47,
	13,
	32,
	34,
	44,
	47,
	58,
	91,
	93,
	123,
	9,
	10,
	9,
	10,
	13,
	32,
	44,
	47,
	125,
	9,
	10,
	13,
	32,
	44,
	47,
	125,
	13,
	32,
	34,
	44,
	47,
	58,
	125,
	9,
	10,
	34,
	13,
	32,
	34,
	44,
	47,
	58,
	125,
	9,
	10,
	42,
	47,
	42,
	47,
	13,
	32,
	34,
	44,
	47,
	58,
	125,
	9,
	10,
	42,
	47,
	42,
	47,
	34,
	42,
	47,
	42,
	47,
	13,
	32,
	34,
	44,
	47,
	58,
	91,
	93,
	123,
	9,
	10,
	9,
	10,
	13,
	32,
	44,
	47,
	93,
	9,
	10,
	13,
	32,
	44,
	47,
	93,
	13,
	32,
	34,
	44,
	47,
	58,
	91,
	93,
	123,
	9,
	10,
	34,
	13,
	32,
	34,
	44,
	47,
	58,
	91,
	93,
	123,
	9,
	10,
	42,
	47,
	42,
	47,
	13,
	32,
	34,
	44,
	47,
	58,
	91,
	93,
	123,
	9,
	10,
	42,
	47,
	42,
	47,
	42,
	47,
	13,
	32,
	47,
	9,
	10,
	13,
	32,
	47,
	9,
	10,
	0,
}
local singleLengths = {
	0,
	9,
	2,
	1,
	2,
	7,
	4,
	4,
	2,
	9,
	7,
	7,
	7,
	1,
	7,
	2,
	2,
	7,
	2,
	2,
	1,
	2,
	2,
	9,
	7,
	7,
	9,
	1,
	9,
	2,
	2,
	9,
	2,
	2,
	2,
	3,
	3,
	0,
	0,
}
local rangeLengths = {
	0,
	1,
	0,
	0,
	0,
	1,
	1,
	1,
	0,
	1,
	0,
	0,
	1,
	0,
	1,
	0,
	0,
	1,
	0,
	0,
	0,
	0,
	0,
	1,
	0,
	0,
	1,
	0,
	1,
	0,
	0,
	1,
	0,
	0,
	0,
	1,
	1,
	0,
	0,
}
local indexOffsets = {
	0,
	0,
	11,
	14,
	16,
	19,
	28,
	34,
	40,
	43,
	54,
	62,
	70,
	79,
	81,
	90,
	93,
	96,
	105,
	108,
	111,
	113,
	116,
	119,
	130,
	138,
	146,
	157,
	159,
	170,
	173,
	176,
	187,
	190,
	193,
	196,
	201,
	206,
	207,
}
local indicies = {
	1,
	1,
	2,
	3,
	4,
	3,
	5,
	3,
	6,
	1,
	0,
	7,
	7,
	3,
	8,
	3,
	9,
	9,
	3,
	11,
	11,
	12,
	13,
	14,
	3,
	15,
	11,
	10,
	16,
	16,
	17,
	18,
	16,
	3,
	19,
	19,
	20,
	21,
	19,
	3,
	22,
	22,
	3,
	21,
	21,
	24,
	3,
	25,
	3,
	26,
	3,
	27,
	21,
	23,
	28,
	29,
	29,
	28,
	30,
	31,
	32,
	3,
	33,
	34,
	34,
	33,
	13,
	35,
	15,
	3,
	34,
	34,
	12,
	36,
	37,
	3,
	15,
	34,
	10,
	16,
	3,
	36,
	36,
	12,
	3,
	38,
	3,
	3,
	36,
	10,
	39,
	39,
	3,
	40,
	40,
	3,
	13,
	13,
	12,
	3,
	41,
	3,
	15,
	13,
	10,
	42,
	42,
	3,
	43,
	43,
	3,
	28,
	3,
	44,
	44,
	3,
	45,
	45,
	3,
	47,
	47,
	48,
	49,
	50,
	3,
	51,
	52,
	53,
	47,
	46,
	54,
	55,
	55,
	54,
	56,
	57,
	58,
	3,
	59,
	60,
	60,
	59,
	49,
	61,
	52,
	3,
	60,
	60,
	48,
	62,
	63,
	3,
	51,
	52,
	53,
	60,
	46,
	54,
	3,
	62,
	62,
	48,
	3,
	64,
	3,
	51,
	3,
	53,
	62,
	46,
	65,
	65,
	3,
	66,
	66,
	3,
	49,
	49,
	48,
	3,
	67,
	3,
	51,
	52,
	53,
	49,
	46,
	68,
	68,
	3,
	69,
	69,
	3,
	70,
	70,
	3,
	8,
	8,
	71,
	8,
	3,
	72,
	72,
	73,
	72,
	3,
	3,
	3,
	0,
}
local transTargs = {
	35,
	1,
	3,
	0,
	4,
	36,
	36,
	36,
	36,
	1,
	6,
	5,
	13,
	17,
	22,
	37,
	7,
	8,
	9,
	7,
	8,
	9,
	7,
	10,
	20,
	21,
	11,
	11,
	11,
	12,
	17,
	19,
	37,
	11,
	12,
	19,
	14,
	16,
	15,
	14,
	12,
	18,
	17,
	11,
	9,
	5,
	24,
	23,
	27,
	31,
	34,
	25,
	38,
	25,
	25,
	26,
	31,
	33,
	38,
	25,
	26,
	33,
	28,
	30,
	29,
	28,
	26,
	32,
	31,
	25,
	23,
	2,
	36,
	2,
}
local transActions = {
	13,
	0,
	15,
	0,
	0,
	7,
	3,
	11,
	1,
	11,
	17,
	0,
	20,
	0,
	0,
	5,
	1,
	1,
	1,
	0,
	0,
	0,
	11,
	13,
	15,
	0,
	7,
	3,
	1,
	1,
	1,
	1,
	23,
	0,
	0,
	0,
	0,
	0,
	0,
	11,
	11,
	0,
	11,
	11,
	11,
	11,
	13,
	0,
	15,
	0,
	0,
	7,
	9,
	3,
	1,
	1,
	1,
	1,
	26,
	0,
	0,
	0,
	0,
	0,
	0,
	11,
	11,
	0,
	11,
	11,
	11,
	1,
	0,
	0,
}
local eofActions = {
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	0,
	1,
	0,
	0,
	0,
}

-- The string's UTF-16 units, as Jval reads them: valid UTF-8 decodes, and text that isn't UTF-8 is a unit per byte.
local function toUnits(s: string): { number }
	local n = #s
	local units = table.create(n)
	local function isContinuation(b: number?): boolean
		return b ~= nil and b >= 0x80 and b < 0xc0
	end
	local function ascii(): { number }?
		for i = 1, n do
			local b = string.byte(s, i)
			if b >= 128 then
				return nil
			end
			units[i] = b
		end
		return units
	end
	if ascii() then
		return units
	end
	local i, count = 1, 0
	while i <= n do
		local b = string.byte(s, i)
		local cp = -1
		local width = 1
		if b < 0x80 then
			cp = b
		elseif b >= 0xc2 and b < 0xe0 then
			local b2 = string.byte(s, i + 1)
			if isContinuation(b2) then
				cp, width = (b - 0xc0) * 64 + (b2 :: number - 0x80), 2
			end
		elseif b >= 0xe0 and b < 0xf0 then
			local b2, b3 = string.byte(s, i + 1, i + 2)
			if isContinuation(b2) and isContinuation(b3) then
				cp, width = (b - 0xe0) * 4096 + (b2 :: number - 0x80) * 64 + (b3 :: number - 0x80), 3
				if cp < 0x800 then
					cp = -1
				end
			end
		elseif b >= 0xf0 and b < 0xf5 then
			local b2, b3, b4 = string.byte(s, i + 1, i + 3)
			if isContinuation(b2) and isContinuation(b3) and isContinuation(b4) then
				cp = (b - 0xf0) * 262144
					+ (b2 :: number - 0x80) * 4096
					+ (b3 :: number - 0x80) * 64
					+ (b4 :: number - 0x80)
				width = 4
				if cp < 0x10000 or cp > 0x10ffff then
					cp = -1
				end
			end
		end
		if cp < 0 then
			table.clear(units)
			for j = 1, n do
				units[j] = string.byte(s, j)
			end
			return units
		end
		if cp >= 0x10000 then
			cp -= 0x10000
			units[count + 1] = 0xd800 + cp // 0x400
			units[count + 2] = 0xdc00 + cp % 0x400
			count += 2
		else
			units[count + 1] = cp
			count += 1
		end
		i += width
	end
	return units
end

-- The Java String of units from index from up to to (both from 0, to excluded), as a Luau string: a surrogate pair
-- is the code point it makes, and a surrogate on its own is written as utf8.char writes it.
local function fromUnits(units: { number }, from: number, to: number): string
	local parts = {}
	local i = from + 1
	while i <= to do
		local u = units[i]
		if u >= 0xd800 and u < 0xdc00 and i < to then
			local v = units[i + 1]
			if v >= 0xdc00 and v < 0xe000 then
				table.insert(parts, utf8.char(0x10000 + (u - 0xd800) * 0x400 + (v - 0xdc00)))
				i += 2
				continue
			end
		end
		table.insert(parts, utf8.char(u))
		i += 1
	end
	return table.concat(parts)
end

-- Java's Character.isWhitespace on a BMP unit: the ASCII controls and space, the separators, and the spaces Java
-- counts (Ogham, the wide spaces, the line and paragraph separators, the ideographic space).
local function isWhitespace(unit: number): boolean
	return unit == 9
		or unit == 10
		or unit == 11
		or unit == 12
		or unit == 32
		or unit == 13
		or (unit >= 0x1c and unit <= 0x1f)
		or unit == 0x1680
		or (unit >= 0x2000 and unit <= 0x200a)
		or unit == 0x2028
		or unit == 0x2029
		or unit == 0x3000
end

-- Java's Long.parseLong(s), with its message: the long s writes, hi and lo. It accumulates negative, as Java
-- does, so the minimum fits, and checks each multiply and subtract against the limit first.
local function parseLongThrow(s: string): (number, number)
	local units = toUnits(s)
	local len = #units
	if len == 0 then
		error(`For input string: "{s}"`, 0)
	end
	local negative = false
	local i = 1
	local first = units[1]
	if first == 45 then
		negative, i = true, 2
	elseif first == 43 then
		i = 2
	end
	if i > len then
		error(`For input string: "{s}"`, 0)
	end
	local limitHi = 0x80000000
	local limitLo = if negative then 0 else 1
	local multHi, multLo = Long.div(limitHi, limitLo, 0, 10)
	local hi, lo = 0, 0
	while i <= len do
		local digit = Character.digit(units[i], 10)
		i += 1
		if digit < 0 or Long.compare(hi, lo, multHi, multLo) < 0 then
			error(`For input string: "{s}"`, 0)
		end
		hi, lo = Long.mul(hi, lo, 0, 10)
		local boundHi, boundLo = Long.add(limitHi, limitLo, 0, digit)
		if Long.compare(hi, lo, boundHi, boundLo) < 0 then
			error(`For input string: "{s}"`, 0)
		end
		hi, lo = Long.sub(hi, lo, 0, digit)
	end
	if not negative then
		hi, lo = Long.neg(hi, lo)
	end
	return hi, lo
end

-- Java's Double.parseDouble(s), with its message, through Strings.parseDouble (Num.parseFloat's exactness, without
-- hexadecimal floats yet). Anything Strings won't take errors first.
local function parseDoubleThrow(s: string): number
	if #s == 0 then
		error(`For input string: "{s}"`, 0)
	end
	local sign = 1
	local rest = s
	local first = string.sub(s, 1, 1)
	if first == "+" or first == "-" then
		sign = if first == "-" then -1 else 1
		rest = string.sub(s, 2)
	end
	if rest == "NaN" then
		return 0 / 0
	end
	if rest == "Infinity" then
		return sign * math.huge
	end
	local stripped = rest
	local last = string.sub(stripped, -1)
	if last == "f" or last == "F" or last == "d" or last == "D" then
		stripped = string.sub(stripped, 1, -2)
	end
	if not string.find(stripped, "^%.?%d", 1) and not string.find(stripped, "^%d", 1) then
		error(`For input string: "{s}"`, 0)
	end
	local seenDot, seenExp, seenDigit = false, false, false
	local i = 1
	while i <= #stripped do
		local c = string.sub(stripped, i, i)
		if c >= "0" and c <= "9" then
			seenDigit = true
		elseif c == "." and not seenDot and not seenExp then
			seenDot = true
		elseif (c == "e" or c == "E") and not seenExp and seenDigit then
			seenExp, seenDigit = true, false
			local n = string.sub(stripped, i + 1, i + 1)
			if n == "+" or n == "-" then
				i += 1
			end
		else
			error(`For input string: "{s}"`, 0)
		end
		i += 1
	end
	if not seenDigit then
		error(`For input string: "{s}"`, 0)
	end
	local unsigned = (if sign < 0 then "-" else "") .. stripped
	return Strings.parseDouble(unsigned, 0)
end

function JsonReader.new(): JsonReader
	return setmetatable({
		elements = Seq.new(8),
		lastChild = Seq.new(8),
		root = nil,
		current = nil,
	}, JsonReader)
end

local function addChild(self: JsonReader, name: string?, child: JsonValue.JsonValue)
	child:setName(name)
	local current = self.current
	if current == nil then
		self.current = child
		self.root = child
	elseif current:isArray() or current:isObject() then
		child.parentField = current
		if current.size == 0 then
			current.childField = child
		else
			local last = self.lastChild:pop()
			last.nextField = child
			child.prevField = last
		end
		self.lastChild:add(child)
		current.size += 1
	else
		self.root = current
	end
end

function JsonReader.startObject(self: JsonReader, name: string?)
	local value = JsonValue.new(ValueType.object)
	if self.current ~= nil then
		addChild(self, name, value)
	end
	self.elements:add(value)
	self.current = value
end

function JsonReader.startArray(self: JsonReader, name: string?)
	local value = JsonValue.new(ValueType.array)
	if self.current ~= nil then
		addChild(self, name, value)
	end
	self.elements:add(value)
	self.current = value
end

function JsonReader.pop(self: JsonReader)
	self.root = self.elements:pop()
	local current = self.current :: JsonValue.JsonValue
	if current.size > 0 then
		self.lastChild:pop()
	end
	self.current = if self.elements.size > 0 then self.elements:peek() else nil
end

function JsonReader.string(self: JsonReader, name: string?, value: string?)
	addChild(self, name, JsonValue.newString(value))
end

function JsonReader.numberDouble(self: JsonReader, name: string?, value: number, stringValue: string?)
	addChild(self, name, JsonValue.newDouble(value, stringValue))
end

function JsonReader.numberLong(self: JsonReader, name: string?, hi: number, lo: number, stringValue: string?)
	addChild(self, name, JsonValue.newLong(hi, lo, stringValue))
end

function JsonReader.bool(self: JsonReader, name: string?, value: boolean)
	addChild(self, name, JsonValue.newBool(value))
end

local function unescape(value: string): string
	local units = toUnits(value)
	local out = {}
	local i = 1
	local length = #units
	while i <= length do
		local c = units[i]
		i += 1
		if c ~= 92 then
			table.insert(out, c)
			continue
		end
		if i > length then
			break
		end
		c = units[i]
		i += 1
		if c == 117 then
			table.insert(out, Integer.parseInt(fromUnits(units, i - 1, i + 3), 16))
			i += 4
			continue
		end
		if c == 98 then
			c = 8
		elseif c == 102 then
			c = 12
		elseif c == 110 then
			c = 10
		elseif c == 114 then
			c = 13
		elseif c == 116 then
			c = 9
		elseif c ~= 34 and c ~= 92 and c ~= 47 then
			-- Anything but the quote, the backslash and the slash errors.
			error(SerializationException.new(`Illegal escaped character: \{utf8.char(c)}`))
		end
		table.insert(out, c)
	end
	return fromUnits(out, 0, #out)
end

-- Java's parse(char[], int, int): the units from offset for length. The machine below is Ragel's, with p from 0
-- and every table read one past its 0-based index.
function JsonReader.parseUnits(
	self: JsonReader,
	units: { number },
	offset: number?,
	length: number?
): JsonValue.JsonValue?
	local off = if offset == nil then 0 else offset
	local len = if length == nil then #units - off else length
	local cs, p, top = 1, off, 0
	local stack = { 0, 0, 0, 0 }
	local s = off
	local names = Seq.new(8)
	local needsUnescape, stringIsName, stringIsUnquoted = false, false, false
	local parseRuntimeEx: any = nil
	-- Set when unescape fails, to abandon the parse as Java's catch does.
	local failed = false

	-- The machine in a closure, so a read past the input (which throws on Java's arrays) lands in parseRuntimeEx,
	-- as Java's catch of RuntimeException does.
	local function run(): any
		local targ = 0
		while true do
			if targ == 0 then
				if p == len then
					targ = 4
				elseif cs == 0 then
					targ = 5
				else
					targ = 1
				end
			end
			local restarted = false
			if targ == 1 then
				local keys = keyOffsets[cs + 1]
				local trans = indexOffsets[cs + 1]
				local klen = singleLengths[cs + 1]
				local matched = false
				if klen > 0 then
					local lower = keys
					local upper = keys + klen - 1
					while true do
						if upper < lower then
							break
						end
						local mid = lower + ((upper - lower) // 2)
						if units[p + 1] < transKeys[mid + 1] then
							upper = mid - 1
						elseif units[p + 1] > transKeys[mid + 1] then
							lower = mid + 1
						else
							trans += mid - keys
							matched = true
							break
						end
					end
					if not matched then
						keys += klen
						trans += klen
					end
				end
				if not matched then
					klen = rangeLengths[cs + 1]
					if klen > 0 then
						local lower = keys
						local upper = keys + (klen * 2) - 2
						while true do
							if upper < lower then
								break
							end
							local mid = lower + bit32.band((upper - lower) // 2, -2)
							if units[p + 1] < transKeys[mid + 1] then
								upper = mid - 2
							elseif units[p + 1] > transKeys[mid + 2] then
								lower = mid + 2
							else
								trans += (mid - keys) // 2
								matched = true
								break
							end
						end
						if not matched then
							trans += klen
						end
					end
				end
				trans = indicies[trans + 1]
				cs = transTargs[trans + 1]
				if transActions[trans + 1] ~= 0 then
					local cursor = transActions[trans + 1]
					local nacts = actions[cursor + 1]
					cursor += 1
					while nacts > 0 do
						nacts -= 1
						local action = actions[cursor + 1]
						cursor += 1
						if action == 0 then
							stringIsName = true
						elseif action == 1 then
							local value = fromUnits(units, s, p)
							if needsUnescape then
								local okU, unescaped = pcall(unescape, value)
								if okU then
									value = unescaped
								else
									parseRuntimeEx = unescaped
									failed = true
									break
								end
							end
							if stringIsName then
								stringIsName = false
								names:add(value)
							else
								local name: string? = if names.size > 0 then names:pop() else nil
								local handled = false
								if stringIsUnquoted then
									if value == "true" then
										self:bool(name, true)
										handled = true
									elseif value == "false" then
										self:bool(name, false)
										handled = true
									elseif value == "null" then
										self:string(name, nil)
										handled = true
									else
										local couldBeDouble, couldBeLong = false, true
										local aborted = false
										local i = s
										while i < p and not aborted do
											local c = units[i + 1]
											if c == 46 or c == 101 or c == 69 then
												couldBeDouble = true
												couldBeLong = false
											elseif not ((c >= 48 and c <= 57) or c == 45 or c == 43) then
												-- Anything else is a string.
												couldBeDouble = false
												couldBeLong = false
												aborted = true
											end
											i += 1
										end
										if couldBeDouble then
											local ok, d = pcall(parseDoubleThrow, value)
											if ok then
												self:numberDouble(name, d :: number, value)
												handled = true
											end
										elseif couldBeLong then
											local ok, hi, lo = pcall(parseLongThrow, value)
											if ok then
												self:numberLong(name, hi :: number, lo :: number, value)
												handled = true
											end
										end
									end
								end
								if not handled then
									self:string(name, value)
								end
							end
							stringIsUnquoted = false
							s = p
						elseif action == 2 then
							local name: string? = if names.size > 0 then names:pop() else nil
							self:startObject(name)
							if top + 1 > #stack then
								for _ = 1, #stack do
									table.insert(stack, 0)
								end
							end
							stack[top + 1] = cs
							top += 1
							cs = 5
							targ, restarted = 2, true
							break
						elseif action == 3 or action == 5 then
							-- endObject and endArray both pop back to the enclosing state.
							self:pop()
							top -= 1
							cs = stack[top + 1]
							targ, restarted = 2, true
							break
						elseif action == 4 then
							local name: string? = if names.size > 0 then names:pop() else nil
							self:startArray(name)
							if top + 1 > #stack then
								for _ = 1, #stack do
									table.insert(stack, 0)
								end
							end
							stack[top + 1] = cs
							top += 1
							cs = 23
							targ, restarted = 2, true
							break
						elseif action == 6 then
							-- A comment: to the newline, or to the star and the slash. The action runs with p at
							-- the comment's second character, as Java's data[p++] reads it there. Running past the
							-- end seeking the star and the slash throws on Java's arrays, so it abandons the parse.
							if units[p + 1] == 47 then
								p += 1
								while p ~= len and units[p + 1] ~= 10 do
									p += 1
								end
								p -= 1
							else
								while true do
									if p + 1 >= len then
										parseRuntimeEx = `ArrayIndexOutOfBoundsException: Index {p + 1} out of bounds`
										failed = true
										break
									end
									if units[p + 1] == 42 and p + 2 <= len and units[p + 2] == 47 then
										break
									end
									p += 1
								end
								if not failed then
									p += 1
								end
							end
						elseif action == 7 then
							s = p
							needsUnescape = false
							stringIsUnquoted = true
							if stringIsName then
								local done = false
								while not done do
									local c = units[p + 1]
									if c == 92 then
										needsUnescape = true
									elseif c == 47 then
										if p + 1 < len then
											local c2 = units[p + 2]
											if c2 == 47 or c2 == 42 then
												done = true
											end
										end
									elseif c == 58 or c == 13 or c == 10 then
										done = true
									end
									if not done then
										p += 1
										if p == len then
											done = true
										end
									end
								end
							else
								local done = false
								while not done do
									local c = units[p + 1]
									if c == 92 then
										needsUnescape = true
									elseif c == 47 then
										if p + 1 < len then
											local c2 = units[p + 2]
											if c2 == 47 or c2 == 42 then
												done = true
											end
										end
									elseif c == 125 or c == 93 or c == 44 or c == 13 or c == 10 then
										done = true
									end
									if not done then
										p += 1
										if p == len then
											done = true
										end
									end
								end
							end
							p -= 1
							while isWhitespace(units[p + 1]) do
								p -= 1
							end
							if p < 0 then
								-- Reading past the start throws on Java's arrays, so it abandons the parse too.
								parseRuntimeEx = "ArrayIndexOutOfBoundsException: Index -1 out of bounds"
								failed = true
								break
							end
						elseif action == 8 then
							-- Java's s = ++p: the quote is consumed, and the text starts past it.
							p += 1
							s = p
							needsUnescape = false
							local done = false
							while not done do
								local c = units[p + 1]
								if c == 92 then
									needsUnescape = true
									p += 1
								elseif c == 34 then
									done = true
								end
								if not done then
									p += 1
									if p == len then
										done = true
									end
								end
							end
							p -= 1
						end
					end
				end
				if not restarted then
					targ = 2
				end
				if failed then
					break
				end
			end
			if not restarted then
				if targ == 2 then
					if cs == 0 then
						targ = 5
					else
						p += 1
						targ = if p ~= len then 1 else 4
					end
				end
				if targ == 4 then
					if p == len then
						-- Only action 1 runs at the end of input.
						local cursor = eofActions[cs + 1]
						local nacts = actions[cursor + 1]
						cursor += 1
						while nacts > 0 do
							nacts -= 1
							local eofAction = actions[cursor + 1]
							cursor += 1
							if eofAction ~= 1 then
								continue
							end
							local value = fromUnits(units, s, p)
							if needsUnescape then
								local okU, unescaped = pcall(unescape, value)
								if okU then
									value = unescaped
								else
									parseRuntimeEx = unescaped
									break
								end
							end
							if stringIsName then
								stringIsName = false
								names:add(value)
							else
								local name: string? = if names.size > 0 then names:pop() else nil
								local handled = false
								if stringIsUnquoted then
									if value == "true" then
										self:bool(name, true)
										handled = true
									elseif value == "false" then
										self:bool(name, false)
										handled = true
									elseif value == "null" then
										self:string(name, nil)
										handled = true
									else
										local couldBeDouble, couldBeLong = false, true
										local aborted = false
										local i = s
										while i < p and not aborted do
											local c = units[i + 1]
											if c == 46 or c == 101 or c == 69 then
												couldBeDouble = true
												couldBeLong = false
											elseif not ((c >= 48 and c <= 57) or c == 45 or c == 43) then
												-- Anything else is a string.
												couldBeDouble = false
												couldBeLong = false
												aborted = true
											end
											i += 1
										end
										if couldBeDouble then
											local ok, d = pcall(parseDoubleThrow, value)
											if ok then
												self:numberDouble(name, d :: number, value)
												handled = true
											end
										elseif couldBeLong then
											local ok, hi, lo = pcall(parseLongThrow, value)
											if ok then
												self:numberLong(name, hi :: number, lo :: number, value)
												handled = true
											end
										end
									end
								end
								if not handled then
									self:string(name, value)
								end
							end
							stringIsUnquoted = false
							s = p
						end
					end
					targ = 5
				end
				if targ == 5 then
					break
				end
				if failed then
					break
				end
			end
		end
		return nil
	end

	local machined, machineErr = pcall(run)
	if not machined then
		parseRuntimeEx = machineErr
	end

	local root = self.root
	self.root = nil
	self.current = nil
	self.lastChild:clear()

	if p < len then
		local lineNumber = 1
		for i = 0, p - 1 do
			if units[i + 1] == 10 then
				lineNumber += 1
			end
		end
		-- A failed trim can leave p past the start, which Java's message building would throw on.
		local at = math.max(p, 0)
		local start = math.max(0, at - 32)
		error(
			SerializationException.new(
				"Error parsing JSON on line "
					.. lineNumber
					.. " near: "
					.. fromUnits(units, start, at)
					.. "*ERROR*"
					.. fromUnits(units, at, at + math.min(64, len - at)),
				parseRuntimeEx
			)
		)
	elseif self.elements.size ~= 0 then
		local element = self.elements:peek()
		self.elements:clear()
		if element ~= nil and (element :: JsonValue.JsonValue):isObject() then
			error(SerializationException.new("Error parsing JSON, unmatched brace.", parseRuntimeEx))
		else
			error(SerializationException.new("Error parsing JSON, unmatched bracket.", parseRuntimeEx))
		end
	elseif parseRuntimeEx ~= nil then
		error(SerializationException.new("Error parsing JSON: " .. fromUnits(units, 0, #units), parseRuntimeEx))
	end
	return root
end

-- Java's parse(String): the value the text holds.
function JsonReader.parse(self: JsonReader, text: string): JsonValue.JsonValue?
	local units = toUnits(text)
	return self:parseUnits(units, 0, #units)
end

return table.freeze(JsonReader)
