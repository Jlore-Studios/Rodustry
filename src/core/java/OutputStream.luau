--!strict
-- Rodustry: original file (GPL-3.0).
-- java.io.OutputStream: the base of the port's byte output streams (ByteArrayOutputStream, FilterOutputStream and
-- theirs), with Java's default methods. InputStream's header says how the stream modules translate Java.
--
-- write(int) and write(byte[]) are one method, write(b, off?, len?), that tells a number (a byte, of which only the
-- low 8 bits count) from a buffer.
local Objects = require("./Objects")

local OutputStream = {}
OutputStream.__index = OutputStream

export type OutputStream = any

-- Whether x is an instance of class (OutputStream by default) or of a subclass of it: Java's instanceof.
function OutputStream.instanceOf(x: any, class: any?): boolean
	if type(x) ~= "table" then
		return false
	end
	local wanted = class or OutputStream
	local mt = getmetatable(x)
	while mt ~= nil do
		if rawequal(mt, wanted) then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- write(int) is abstract: a subclass defines it. write(b) writes all of b and write(b, off, len) b[off, off + len),
-- one write(int) per byte, each byte as Java's signed byte.
function OutputStream.write(self: OutputStream, b: number | buffer, off: number?, len: number?)
	if type(b) == "number" then
		error("AbstractMethodError: OutputStream.write(int)", 0)
	end
	if off == nil or len == nil then
		self:write(b, 0, buffer.len(b))
		return
	end
	Objects.checkFromIndexSize(off, len, buffer.len(b))
	for i = 0, len - 1 do
		self:write(buffer.readi8(b, off + i))
	end
end

function OutputStream.flush(_self: OutputStream) end

function OutputStream.close(_self: OutputStream) end

return OutputStream
