--!strict
-- Rodustry: original file (GPL-3.0).
-- What upstream generates from DrawOperation.java's TileOpStruct (@Struct).
--
-- One change to a tile, packed into a long: x in the lowest 14 bits, then y in 14, the type in 3 and the value in 32.
local Num = require("../java/Num")

local band, lshift, rshift = bit32.band, bit32.lshift, bit32.rshift

local TileOp = {}

function TileOp.get(x: number, y: number, type: number, value: number): (number, number)
	local unsigned = value % 4294967296
	local lo = band(x, 16383) + lshift(band(y, 16383), 14) + lshift(band(type, 7), 28) + lshift(band(unsigned, 1), 31)
	return rshift(unsigned, 1), lo
end

function TileOp.x(_hi: number, lo: number): number
	return band(lo, 16383)
end

function TileOp.y(_hi: number, lo: number): number
	return band(rshift(lo, 14), 16383)
end

function TileOp.type(_hi: number, lo: number): number
	return band(rshift(lo, 28), 7)
end

function TileOp.value(hi: number, lo: number): number
	return Num.int32(lshift(hi, 1) + rshift(lo, 31))
end

return TileOp
