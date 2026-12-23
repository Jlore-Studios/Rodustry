--!strict
-- Rodustry: original file (GPL-3.0).
-- java.lang.StringBuilder: a growing run of a Java String's chars, its UTF-16 code units (JavaString.luau says how a
-- Luau string holds them), for upstream code that edits text by char index (the logic executor's text buffer). Only
-- the methods upstream calls are here.
--
-- append(CharSequence) and append(CharSequence, start, end) are one method, the range optional; append(char) is
-- appendChar, which takes the char as a number. A number or an object is appended as the string its caller makes of
-- it, since Java picks the text by the argument's type. Indices are Java's, from 0, and a bad one errors as Java's
-- throws. __tostring gives toString.
local JavaString = require("./JavaString")

local StringBuilder = {}
StringBuilder.__index = StringBuilder

type Fields = {
	-- The chars, each a u16 at byte 2 * i.
	chars: buffer,
	-- How many chars there are: length().
	count: number,
}

export type StringBuilder = typeof(setmetatable({} :: Fields, StringBuilder))

local scratch = buffer.create(256)

function StringBuilder.new(capacity: number?): StringBuilder
	return setmetatable({ chars = buffer.create(2 * (capacity or 16)), count = 0 } :: Fields, StringBuilder)
end

local function ensure(self: StringBuilder, size: number)
	if buffer.len(self.chars) < 2 * size then
		local grown = buffer.create(2 * math.max(size, buffer.len(self.chars) + 1))
		buffer.copy(grown, 0, self.chars, 0, 2 * self.count)
		self.chars = grown
	end
end

function StringBuilder.length(self: StringBuilder): number
	return self.count
end

function StringBuilder.charAt(self: StringBuilder, index: number): number
	if index < 0 or index >= self.count then
		error(`StringIndexOutOfBoundsException: index {index},length {self.count}`, 0)
	end
	return buffer.readu16(self.chars, 2 * index)
end

-- append(s), or append(s, from, to): its chars from `from` up to `to`.
function StringBuilder.append(self: StringBuilder, s: string, from: number?, to: number?): StringBuilder
	local chars, length = JavaString.toChars(s, scratch)
	scratch = chars
	local first = from or 0
	local last = to or length
	if first < 0 or first > last or last > length then
		error(`IndexOutOfBoundsException: start {first}, end {last}, length {length}`, 0)
	end
	local added = last - first
	ensure(self, self.count + added)
	buffer.copy(self.chars, 2 * self.count, chars, 2 * first, 2 * added)
	self.count += added
	return self
end

function StringBuilder.appendChar(self: StringBuilder, c: number): StringBuilder
	ensure(self, self.count + 1)
	buffer.writeu16(self.chars, 2 * self.count, c)
	self.count += 1
	return self
end

-- replace(from, to, s): the chars from `from` up to `to`, which stops at the length, become s's.
function StringBuilder.replace(self: StringBuilder, from: number, to: number, s: string): StringBuilder
	local last = math.min(to, self.count)
	if from < 0 or from > self.count or from > last then
		error(`StringIndexOutOfBoundsException: start {from}, end {last}, length {self.count}`, 0)
	end
	local chars, length = JavaString.toChars(s, scratch)
	scratch = chars
	local newCount = self.count + length - (last - from)
	ensure(self, newCount)
	-- buffer.copy moves overlapping ranges as memmove does.
	buffer.copy(self.chars, 2 * (from + length), self.chars, 2 * last, 2 * (self.count - last))
	buffer.copy(self.chars, 2 * from, chars, 0, 2 * length)
	self.count = newCount
	return self
end

-- setLength(length): cuts the text, or pads it with the char 0.
function StringBuilder.setLength(self: StringBuilder, length: number)
	if length < 0 then
		error(`StringIndexOutOfBoundsException: String index out of range: {length}`, 0)
	end
	if length > self.count then
		ensure(self, length)
		buffer.fill(self.chars, 2 * self.count, 0, 2 * (length - self.count))
	end
	self.count = length
end

function StringBuilder.toString(self: StringBuilder): string
	return JavaString.fromChars(self.chars, 0, self.count)
end

StringBuilder.__tostring = StringBuilder.toString

return StringBuilder
