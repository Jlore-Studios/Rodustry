--!strict
-- Rodustry: original file (GPL-3.0).
-- java.io.StringReader: a Reader over a string's chars (its UTF-16 code units). Reader's header says how the character
-- streams translate Java.
local JavaString = require("./JavaString")
local Objects = require("./Objects")
local Reader = require("./Reader")

local StringReader = setmetatable({}, Reader)
StringReader.__index = StringReader

export type StringReader = any

function StringReader.new(s: string): StringReader
	local chars, count = JavaString.toChars(s)
	return setmetatable({ chars = chars, length = count, nextIndex = 0, closed = false }, StringReader) :: any
end

local function ensureOpen(self: StringReader)
	if self.closed then
		error("IOException: Stream closed", 0)
	end
end

function StringReader.read(self: StringReader, cbuf: buffer?, off: number?, len: number?): number
	ensureOpen(self)
	if cbuf == nil then
		if self.nextIndex >= self.length then
			return -1
		end
		local c = buffer.readu16(self.chars, 2 * self.nextIndex)
		self.nextIndex += 1
		return c
	end
	if off == nil or len == nil then
		return self:read(cbuf, 0, buffer.len(cbuf) // 2)
	end
	Objects.checkFromIndexSize(off, len, buffer.len(cbuf) // 2)
	if len == 0 then
		return 0
	elseif self.nextIndex >= self.length then
		return -1
	end
	local n = math.min(self.length - self.nextIndex, len)
	buffer.copy(cbuf, 2 * off, self.chars, 2 * self.nextIndex, 2 * n)
	self.nextIndex += n
	return n
end

function StringReader.close(self: StringReader)
	self.closed = true
end

return StringReader
