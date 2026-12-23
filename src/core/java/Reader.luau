--!strict
-- Rodustry: original file (GPL-3.0).
-- java.io.Reader: the base of the port's character input streams (StringReader, InputStreamReader, BufferedReader), with
-- Java's default methods. InputStream's header says how the stream modules translate Java, and a char[] is a buffer of
-- u16s, as JavaString's is: Java's cbuf[i] is buffer.readu16(cbuf, 2 * i), and offsets and lengths count chars.
--
-- read() and read(cbuf, off?, len?) are one method. A subclass defines the one over a char[]; read() is made from it.
local JavaString = require("./JavaString")

local Reader = {}
Reader.__index = Reader

export type Reader = any

-- Whether x is an instance of class (Reader by default) or of a subclass of it: Java's instanceof.
function Reader.instanceOf(x: any, class: any?): boolean
	if type(x) ~= "table" then
		return false
	end
	local wanted = class or Reader
	local mt = getmetatable(x)
	while mt ~= nil do
		if rawequal(mt, wanted) then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- read(): the next char, 0 to 65535, or -1 at the end. read(cbuf) and read(cbuf, off, len): how many chars were read
-- into cbuf, or -1 at the end.
function Reader.read(self: Reader, cbuf: buffer?, off: number?, len: number?): number
	if cbuf == nil then
		local one = buffer.create(2)
		if self:read(one, 0, 1) == -1 then
			return -1
		end
		return buffer.readu16(one, 0)
	end
	if off == nil or len == nil then
		return self:read(cbuf, 0, buffer.len(cbuf) // 2)
	end
	error("AbstractMethodError: Reader.read(char[], int, int)", 0)
end

-- Every char left, as a string, which leaves none: what upstream does with a StringBuilder and a loop of reads.
function Reader.readAll(self: Reader): string
	local chunk = buffer.create(2 * 8192)
	local chars = buffer.create(2 * 8192)
	local count = 0
	while true do
		local n = self:read(chunk, 0, 8192)
		if n == -1 then
			break
		end
		if 2 * (count + n) > buffer.len(chars) then
			local grown = buffer.create(math.max(2 * buffer.len(chars), 2 * (count + n)))
			buffer.copy(grown, 0, chars, 0, 2 * count)
			chars = grown
		end
		buffer.copy(chars, 2 * count, chunk, 0, 2 * n)
		count += n
	end
	return JavaString.fromChars(chars, 0, count)
end

function Reader.close(_self: Reader) end

return Reader
