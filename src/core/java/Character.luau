--!strict
-- Rodustry: original file (GPL-3.0).
-- Java's Character, for what the port needs of it: digit(ch, radix) on a char, a UTF-16 code unit (0 to 0xffff), as
-- Java reads chars out of a String (Obj.utf16 gives a string's units).
--
-- digit accepts what Java's does: Unicode's decimal digits in every script (U+0660 to U+0669 are 0 to 9, as are the
-- fullwidth U+FF10 to U+FF19), and Latin letters, ASCII and fullwidth, as 10 to 35. RUNS holds them as Java 21 reads
-- them, from tools/extract/Vectors.java (data/upstream/vectors/character.json, which the spec holds this table to):
-- each run is { first char, last char, value of the first }, each char worth one more than the one before.
local Character = {}

Character.MIN_RADIX = 2
Character.MAX_RADIX = 36

-- Sorted by first char.
Character.RUNS = table.freeze({
	{ 48, 57, 0 },
	{ 65, 90, 10 },
	{ 97, 122, 10 },
	{ 1632, 1641, 0 },
	{ 1776, 1785, 0 },
	{ 1984, 1993, 0 },
	{ 2406, 2415, 0 },
	{ 2534, 2543, 0 },
	{ 2662, 2671, 0 },
	{ 2790, 2799, 0 },
	{ 2918, 2927, 0 },
	{ 3046, 3055, 0 },
	{ 3174, 3183, 0 },
	{ 3302, 3311, 0 },
	{ 3430, 3439, 0 },
	{ 3558, 3567, 0 },
	{ 3664, 3673, 0 },
	{ 3792, 3801, 0 },
	{ 3872, 3881, 0 },
	{ 4160, 4169, 0 },
	{ 4240, 4249, 0 },
	{ 6112, 6121, 0 },
	{ 6160, 6169, 0 },
	{ 6470, 6479, 0 },
	{ 6608, 6617, 0 },
	{ 6784, 6793, 0 },
	{ 6800, 6809, 0 },
	{ 6992, 7001, 0 },
	{ 7088, 7097, 0 },
	{ 7232, 7241, 0 },
	{ 7248, 7257, 0 },
	{ 42528, 42537, 0 },
	{ 43216, 43225, 0 },
	{ 43264, 43273, 0 },
	{ 43472, 43481, 0 },
	{ 43504, 43513, 0 },
	{ 43600, 43609, 0 },
	{ 44016, 44025, 0 },
	{ 65296, 65305, 0 },
	{ 65313, 65338, 10 },
	{ 65345, 65370, 10 },
})

local RUNS = Character.RUNS

-- Java's Character.digit(char, radix): the char's value in radix, or -1 if it isn't a digit there or the radix is
-- outside 2 to 36.
function Character.digit(ch: number, radix: number): number
	if radix < Character.MIN_RADIX or radix > Character.MAX_RADIX then
		return -1
	end
	-- The last run that starts at or before ch.
	local low, high = 1, #RUNS
	while low <= high do
		local mid = (low + high) // 2
		local run = RUNS[mid]
		if ch < run[1] then
			high = mid - 1
		elseif ch > run[2] then
			low = mid + 1
		else
			local value = run[3] + ch - run[1]
			return if value < radix then value else -1
		end
	end
	return -1
end

return table.freeze(Character)
