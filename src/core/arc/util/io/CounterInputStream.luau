--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/io/CounterInputStream.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: read's three forms are one method; count isn't wrapped.
--
-- A FilterInputStream that counts what it hands out: Mindustry's save and map readers check each region's length
-- against it. As in Java, count adds what each read and skip returns, so a read that meets the end (-1) takes one off,
-- and read() counts one even then. It is a number, not wrapped to 32 bits: no save comes near 2 GB.
--
-- The translation follows src/core/java/InputStream.luau's header: read(), read(b) and read(b, off, len) are one
-- method, and read(b) goes through read(b, 0, len) as FilterInputStream's does.
local FilterInputStream = require("../../../java/FilterInputStream")

local CounterInputStream = setmetatable({}, FilterInputStream)
CounterInputStream.__index = CounterInputStream

export type CounterInputStream = any

function CounterInputStream.new(inputStream: any): CounterInputStream
	local self: any = setmetatable({}, CounterInputStream)
	self.in_ = inputStream
	self.count = 0
	return self
end

function CounterInputStream.resetCount(self: CounterInputStream)
	self.count = 0
end

function CounterInputStream.skip(self: CounterInputStream, l: number): number
	local skipped = FilterInputStream.skip(self, l)
	self.count += skipped
	return skipped
end

function CounterInputStream.read(self: CounterInputStream, bytes: buffer?, offset: number?, length: number?): number
	if bytes == nil then
		self.count += 1
		return self.in_:read()
	end
	if offset == nil or length == nil then
		return FilterInputStream.read(self, bytes)
	end
	local total = self.in_:read(bytes, offset, length)
	self.count += total
	return total
end

return CounterInputStream
