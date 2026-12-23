--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/logic/LogicDisplay.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: DisplayCmd, the packed command upstream generates from DisplayCmdStruct.

-- A draw command packed into a long: type [0..4), then x, y, p1, p2, p3 and p4, 10 bits each. Upstream's annotation
-- processor makes this class from LogicDisplay's DisplayCmdStruct. A long is hi, lo (Long).
local DisplayCmd = {}

local band, bor, extract, lshift, rshift = bit32.band, bit32.bor, bit32.extract, bit32.lshift, bit32.rshift

-- The long with these fields, each cut to its bits.
function DisplayCmd.get(
	type: number,
	x: number,
	y: number,
	p1: number,
	p2: number,
	p3: number,
	p4: number
): (number, number)
	local p1_ = band(p1, 0x3ff)
	local hi = bor(rshift(p1_, 8), lshift(band(p2, 0x3ff), 2), lshift(band(p3, 0x3ff), 12), lshift(band(p4, 0x3ff), 22))
	local lo = bor(band(type, 0xf), lshift(band(x, 0x3ff), 4), lshift(band(y, 0x3ff), 14), lshift(p1_, 24))
	return hi, lo
end

function DisplayCmd.type(_hi: number, lo: number): number
	return band(lo, 0xf)
end

function DisplayCmd.x(_hi: number, lo: number): number
	return extract(lo, 4, 10)
end

function DisplayCmd.y(_hi: number, lo: number): number
	return extract(lo, 14, 10)
end

function DisplayCmd.p1(hi: number, lo: number): number
	return bor(rshift(lo, 24), lshift(band(hi, 0x3), 8))
end

function DisplayCmd.p2(hi: number, _lo: number): number
	return extract(hi, 2, 10)
end

function DisplayCmd.p3(hi: number, _lo: number): number
	return extract(hi, 12, 10)
end

function DisplayCmd.p4(hi: number, _lo: number): number
	return extract(hi, 22, 10)
end

return table.freeze(DisplayCmd)
