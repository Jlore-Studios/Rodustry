--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/util/io/FastDeflaterOutputStream.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: DeflaterOutputStream's write(int) needs no byte's buffer here, so it is this one's too.
--
-- A DeflaterOutputStream (src/core/java) whose write(int) makes no array of one byte: Mindustry's saves and world packets
-- are written through it.
local DeflaterOutputStream = require("../../../java/DeflaterOutputStream")

local FastDeflaterOutputStream = setmetatable({}, DeflaterOutputStream)
FastDeflaterOutputStream.__index = FastDeflaterOutputStream

export type FastDeflaterOutputStream = any

function FastDeflaterOutputStream.new(outputStream: any): FastDeflaterOutputStream
	return setmetatable(DeflaterOutputStream.new(outputStream), FastDeflaterOutputStream) :: any
end

FastDeflaterOutputStream.write = DeflaterOutputStream.write

return FastDeflaterOutputStream
