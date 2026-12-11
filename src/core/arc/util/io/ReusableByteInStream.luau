--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/io/ReusableByteInStream.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: setBytes' two forms are one method; a byte[] is a buffer.
--
-- A ByteArrayInputStream (src/core/java) whose bytes can be swapped for others: Mindustry's packets read through one.
-- setBytes(bytes) and setBytes(bytes, offset, length) are one method with optional arguments. Java's protected field
-- mark is ByteArrayInputStream's markField.
local ByteArrayInputStream = require("../../../java/ByteArrayInputStream")

local ReusableByteInStream = setmetatable({}, ByteArrayInputStream)
ReusableByteInStream.__index = ReusableByteInStream

export type ReusableByteInStream = any

-- setBytes must be called before this stream can be used.
function ReusableByteInStream.new(): ReusableByteInStream
	local self: any = ByteArrayInputStream.new(buffer.create(0))
	return setmetatable(self, ReusableByteInStream)
end

function ReusableByteInStream.position(self: ReusableByteInStream): number
	return self.pos
end

function ReusableByteInStream.setBytes(self: ReusableByteInStream, bytes: buffer, offset: number?, length: number?)
	if offset == nil or length == nil then
		self.pos = 0
		self.count = buffer.len(bytes)
		self.markField = 0
		self.buf = bytes
		return
	end
	self.buf = bytes
	self.pos = offset
	self.count = math.min(offset + length, buffer.len(bytes))
	self.markField = offset
end

return ReusableByteInStream
