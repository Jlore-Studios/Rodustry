--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/Align.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: none beyond the translation.

-- Provides bit flag constants for alignment. (Nathan Sweet)
local Align = {}

local band, bor = bit32.band, bit32.bor

Align.center = 1
Align.top = 2
Align.bottom = 4
Align.left = 8
Align.right = 16
Align.topLeft = bor(Align.top, Align.left)
Align.topRight = bor(Align.top, Align.right)
Align.bottomLeft = bor(Align.bottom, Align.left)
Align.bottomRight = bor(Align.bottom, Align.right)

function Align.isLeft(align: number): boolean
	return band(align, Align.left) ~= 0
end

function Align.isRight(align: number): boolean
	return band(align, Align.right) ~= 0
end

function Align.isTop(align: number): boolean
	return band(align, Align.top) ~= 0
end

function Align.isBottom(align: number): boolean
	return band(align, Align.bottom) ~= 0
end

function Align.isCenterVertical(align: number): boolean
	return band(align, Align.top) == 0 and band(align, Align.bottom) == 0
end

function Align.isCenterHorizontal(align: number): boolean
	return band(align, Align.left) == 0 and band(align, Align.right) == 0
end

function Align.toString(align: number): string
	local vertical = if band(align, Align.top) ~= 0
		then "top,"
		elseif band(align, Align.bottom) ~= 0 then "bottom,"
		else "center,"
	local horizontal = if band(align, Align.left) ~= 0
		then "left"
		elseif band(align, Align.right) ~= 0 then "right"
		else "center"
	return vertical .. horizontal
end

return table.freeze(Align)
