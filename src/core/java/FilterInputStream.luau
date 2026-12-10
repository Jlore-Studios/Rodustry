--!strict
-- Rodustry: original file (GPL-3.0).
-- java.io.FilterInputStream: an InputStream that hands every call to the one it wraps, the field in_ (Java's
-- protected `in`; InputStream's header says how the stream modules translate Java). read(b) goes through this
-- stream's own read(b, 0, len), so a subclass that overrides read(b, off, len) sees it.
local InputStream = require("./InputStream")

local FilterInputStream = setmetatable({}, InputStream)
FilterInputStream.__index = FilterInputStream

export type FilterInputStream = any

function FilterInputStream.new(input: any): FilterInputStream
	local self: any = setmetatable({}, FilterInputStream)
	self.in_ = input
	return self
end

function FilterInputStream.read(self: FilterInputStream, b: buffer?, off: number?, len: number?): number
	if b == nil then
		return self.in_:read()
	end
	if off == nil or len == nil then
		return self:read(b, 0, buffer.len(b))
	end
	return self.in_:read(b, off, len)
end

function FilterInputStream.skip(self: FilterInputStream, n: number): number
	return self.in_:skip(n)
end

function FilterInputStream.available(self: FilterInputStream): number
	return self.in_:available()
end

function FilterInputStream.close(self: FilterInputStream)
	self.in_:close()
end

function FilterInputStream.mark(self: FilterInputStream, readlimit: number)
	self.in_:mark(readlimit)
end

function FilterInputStream.reset(self: FilterInputStream)
	self.in_:reset()
end

function FilterInputStream.markSupported(self: FilterInputStream): boolean
	return self.in_:markSupported()
end

return FilterInputStream
