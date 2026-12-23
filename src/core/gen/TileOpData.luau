--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/DrawOperation.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: what upstream generates from TileOpDataStruct.

-- A tile's three data bytes in an int: data lowest, then floorData and overlayData.
local TileOpData = {}

local function byte(value: number): number
	local unsigned = bit32.band(value, 255)
	return if unsigned >= 128 then unsigned - 256 else unsigned
end

function TileOpData.get(data: number, floorData: number, overlayData: number): number
	return bit32.band(data, 255) + bit32.band(floorData, 255) * 256 + bit32.band(overlayData, 255) * 65536
end

function TileOpData.data(op: number): number
	return byte(op)
end

function TileOpData.floorData(op: number): number
	return byte(bit32.rshift(op, 8))
end

function TileOpData.overlayData(op: number): number
	return byte(bit32.rshift(op, 16))
end

return TileOpData
