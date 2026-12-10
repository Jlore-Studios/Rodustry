--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/io/FastDeflaterOutputStream.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: write's forms are one method; a byte[] is a buffer.
--
-- A DeflaterOutputStream (src/core/java) whose write(int) reuses one byte's buffer instead of making one per call:
-- Mindustry's saves and world packets are written through it. write(int) and write(byte[], ...) are one method that
-- tells a number from a buffer (src/core/java/InputStream.luau's header).
local DeflaterOutputStream = require("../../../java/DeflaterOutputStream")

local FastDeflaterOutputStream = setmetatable({}, DeflaterOutputStream)
FastDeflaterOutputStream.__index = FastDeflaterOutputStream

export type FastDeflaterOutputStream = any

function FastDeflaterOutputStream.new(outputStream: any): FastDeflaterOutputStream
	local self: any = DeflaterOutputStream.new(outputStream)
	self.tmp = buffer.create(1)
	return setmetatable(self, FastDeflaterOutputStream)
end

function FastDeflaterOutputStream.write(
	self: FastDeflaterOutputStream,
	var1: number | buffer,
	off: number?,
	len: number?
)
	if type(var1) ~= "number" then
		DeflaterOutputStream.write(self, var1, off, len)
		return
	end
	buffer.writeu8(self.tmp, 0, bit32.band(var1, 255))
	self:write(self.tmp, 0, 1)
end

return FastDeflaterOutputStream
