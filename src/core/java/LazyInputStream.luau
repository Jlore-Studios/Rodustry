--!strict
-- Rodustry: original file (GPL-3.0).
-- An InputStream over bytes it gets when it's first used: what FileInputStream and ZipFile's streams have in common, since
-- Java's read, and find what's wrong, as they're read and not as they open. `load` gives the bytes or errors. InputStream's
-- header says how the stream modules translate Java.
local ByteArrayInputStream = require("./ByteArrayInputStream")

local LazyInputStream = setmetatable({}, ByteArrayInputStream)
LazyInputStream.__index = LazyInputStream

export type LazyInputStream = any

function LazyInputStream.new(load: () -> buffer): LazyInputStream
	local self: any = ByteArrayInputStream.new(buffer.create(0))
	self.load = load
	self.closed = false
	return setmetatable(self, LazyInputStream)
end

local function open(self: LazyInputStream)
	if self.closed then
		error("IOException: Stream Closed", 0)
	end
	local load = self.load
	if load ~= nil then
		self.buf = load()
		self.count = buffer.len(self.buf)
		self.load = nil
	end
end

function LazyInputStream.read(self: LazyInputStream, b: buffer?, off: number?, len: number?): number
	open(self)
	if b ~= nil and off ~= nil and len ~= nil then
		if off < 0 or len < 0 or off + len > buffer.len(b) then
			error("IndexOutOfBoundsException", 0) -- a native read gives no message
		elseif len == 0 then
			return 0 -- where a ByteArrayInputStream at its end gives -1
		end
	end
	return ByteArrayInputStream.read(self, b, off, len)
end

function LazyInputStream.readAllBytes(self: LazyInputStream): buffer
	open(self)
	return ByteArrayInputStream.readAllBytes(self)
end

function LazyInputStream.skip(self: LazyInputStream, n: number): number
	open(self)
	return ByteArrayInputStream.skip(self, n)
end

function LazyInputStream.available(self: LazyInputStream): number
	open(self)
	return ByteArrayInputStream.available(self)
end

function LazyInputStream.close(self: LazyInputStream)
	self.closed = true
end

return LazyInputStream
