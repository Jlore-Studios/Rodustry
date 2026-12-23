--!strict
-- Rodustry: original file (GPL-3.0).
-- java.io.BufferedReader: a Reader that reads another a chunk at a time, and reads lines. Reader's header says how the
-- character streams translate Java. new(in, size?) takes the chunk's size in chars, 8192 by default.
local JavaString = require("./JavaString")
local Objects = require("./Objects")
local Reader = require("./Reader")

local BufferedReader = setmetatable({}, Reader)
BufferedReader.__index = BufferedReader

export type BufferedReader = any

local CHAR_LF, CHAR_CR = 0x0a, 0x0d

function BufferedReader.new(in_: any, size: number?): BufferedReader
	local sz = size or 8192
	if sz <= 0 then
		error("IllegalArgumentException: Buffer size <= 0", 0)
	end
	return setmetatable(
		{ in_ = in_, cb = buffer.create(2 * sz), nChars = 0, nextChar = 0, skipLF = false },
		BufferedReader
	) :: any
end

-- Reads the next chunk; false at the end.
local function fill(self: BufferedReader): boolean
	if self.in_ == nil then
		error("IOException: Stream closed", 0)
	end
	local n
	repeat
		n = self.in_:read(self.cb, 0, buffer.len(self.cb) // 2)
	until n ~= 0
	if n < 0 then
		return false
	end
	self.nChars = n
	self.nextChar = 0
	return true
end

-- The next char without taking it, past the "\n" of a "\r\n" that readLine ended at the "\r"; -1 at the end.
local function peek(self: BufferedReader): number
	while true do
		if self.nextChar >= self.nChars and not fill(self) then
			return -1
		end
		local c = buffer.readu16(self.cb, 2 * self.nextChar)
		if self.skipLF then
			self.skipLF = false
			if c == CHAR_LF then
				self.nextChar += 1
				continue
			end
		end
		return c
	end
end

function BufferedReader.read(self: BufferedReader, cbuf: buffer?, off: number?, len: number?): number
	if self.in_ == nil then
		error("IOException: Stream closed", 0)
	end
	if cbuf == nil then
		local c = peek(self)
		if c ~= -1 then
			self.nextChar += 1
		end
		return c
	end
	if off == nil or len == nil then
		return self:read(cbuf, 0, buffer.len(cbuf) // 2)
	end
	Objects.checkFromIndexSize(off, len, buffer.len(cbuf) // 2)
	if len == 0 then
		return 0
	end
	-- Java goes on to the next chunks only while the stream under it is ready; every stream here is, until its end.
	local total = 0
	while total < len and peek(self) ~= -1 do
		local n = math.min(len - total, self.nChars - self.nextChar)
		buffer.copy(cbuf, 2 * (off + total), self.cb, 2 * self.nextChar, 2 * n)
		self.nextChar += n
		total += n
	end
	return if total == 0 then -1 else total
end

-- The next line, without what ended it ("\n", "\r" or "\r\n"), or nil at the end.
function BufferedReader.readLine(self: BufferedReader): string?
	if self.in_ == nil then
		error("IOException: Stream closed", 0)
	end
	if peek(self) == -1 then
		return nil
	end
	local chars = buffer.create(0)
	local count = 0
	while true do
		local start = self.nextChar
		local i = start
		local c = -1
		while i < self.nChars do
			c = buffer.readu16(self.cb, 2 * i)
			if c == CHAR_LF or c == CHAR_CR then
				break
			end
			c = -1
			i += 1
		end
		local grown = buffer.create(2 * (count + i - start))
		buffer.copy(grown, 0, chars, 0, 2 * count)
		buffer.copy(grown, 2 * count, self.cb, 2 * start, 2 * (i - start))
		chars = grown
		count += i - start
		self.nextChar = i
		if c ~= -1 then
			self.nextChar += 1
			self.skipLF = c == CHAR_CR
			break
		elseif not fill(self) then
			break
		end
	end
	return JavaString.fromChars(chars, 0, count)
end

function BufferedReader.close(self: BufferedReader)
	if self.in_ ~= nil then
		self.in_:close()
		self.in_ = nil
	end
end

return BufferedReader
