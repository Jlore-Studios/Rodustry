--!strict
-- Rodustry: original file (GPL-3.0).
-- java.util.Objects' range check, which Java's streams make before they touch an array, with Java's message.

local Objects = {}

-- Objects.checkFromIndexSize: errors IndexOutOfBoundsException unless [fromIndex, fromIndex + size) lies in an array of
-- `length`. Returns fromIndex.
function Objects.checkFromIndexSize(fromIndex: number, size: number, length: number): number
	if fromIndex < 0 or size < 0 or length < 0 or size > length - fromIndex then
		error(
			`IndexOutOfBoundsException: Range [{fromIndex}, {fromIndex} + {size}) out of bounds for length {length}`,
			0
		)
	end
	return fromIndex
end

return table.freeze(Objects)
