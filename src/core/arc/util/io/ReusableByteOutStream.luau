--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/io/ReusableByteOutStream.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: the constructors are one; a byte[] is a buffer.
--
-- A ByteArrayOutputStream (src/core/java) that hands out its buffer itself, uncopied: Mindustry's save writer and net
-- server write chunks into one, then copy size() bytes of getBytes() out. new() and new(capacity) are one constructor.
local ByteArrayOutputStream = require("../../../java/ByteArrayOutputStream")

local ReusableByteOutStream = setmetatable({}, ByteArrayOutputStream)
ReusableByteOutStream.__index = ReusableByteOutStream

export type ReusableByteOutStream = any

function ReusableByteOutStream.new(capacity: number?): ReusableByteOutStream
	local self: any = ByteArrayOutputStream.new(capacity)
	return setmetatable(self, ReusableByteOutStream)
end

-- The stream's buffer: its first size() bytes are what was written.
function ReusableByteOutStream.getBytes(self: ReusableByteOutStream): buffer
	return self.buf
end

return ReusableByteOutStream
