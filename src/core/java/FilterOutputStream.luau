--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- java.io.FilterOutputStream: an OutputStream that hands every call to the one it wraps, the field out (InputStream's
-- header says how the stream modules translate Java). write(b, off, len) writes byte by byte through this stream's
-- own write(int), as Java's does, so subclasses override it; write(b) goes through write(b, 0, len).
local Objects = require("./Objects")
local OutputStream = require("./OutputStream")

local FilterOutputStream = setmetatable({}, OutputStream)
FilterOutputStream.__index = FilterOutputStream

export type FilterOutputStream = any

function FilterOutputStream.new(out: any): FilterOutputStream
	local self: any = setmetatable({}, FilterOutputStream)
	self.out = out
	self.closed = false
	return self
end

function FilterOutputStream.write(self: FilterOutputStream, b: number | buffer, off: number?, len: number?)
	if type(b) == "number" then
		self.out:write(b)
		return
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

function FilterOutputStream.flush(self: FilterOutputStream)
	self.out:flush()
end

-- Flushes, then closes the stream it wraps, once: a second close does nothing. A flush that fails still closes it,
-- and its error is the one raised, unless the close fails too: then the close's is, as in Java.
function FilterOutputStream.close(self: FilterOutputStream)
	if self.closed then
		return
	end
	self.closed = true
	local ok, err = pcall(self.flush, self)
	if ok then
		self.out:close()
		return
	end
	local closedOk, closeErr = pcall(self.out.close, self.out)
	if not closedOk then
		error(closeErr, 0)
	end
	error(err, 0)
end

return FilterOutputStream
