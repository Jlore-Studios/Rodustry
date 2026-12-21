--!strict
-- Rodustry: original file (GPL-3.0).
-- Longs as the vectors write them (16 hex digits) and as the buffer ports keep them (two unsigned
-- 32-bit halves, low first in a flat array), for the ItemBuffer and DirectionalItemBuffer specs.

local longhex = {}

-- "0123456789abcdef" -> hi, lo.
function longhex.halves(hex: string): (number, number)
	return tonumber(string.sub(hex, 1, 8), 16) :: number, tonumber(string.sub(hex, 9, 16), 16) :: number
end

-- hi, lo -> "0123456789abcdef".
function longhex.hex(hi: number, lo: number): string
	return string.format("%08x%08x", hi, lo)
end

-- A flat halves array (Java's long[i] in slots 2i + 1 and 2i + 2) as hex strings.
function longhex.snapshot(buffer: { number }): { string }
	local out: { string } = {}
	for i = 0, #buffer // 2 - 1 do
		out[i + 1] = longhex.hex(buffer[2 * i + 2], buffer[2 * i + 1])
	end
	return out
end

-- A byte string as the vectors write one: two hex digits a byte.
function longhex.bytesToHex(bytes: buffer): string
	local parts: { string } = {}
	for i = 0, buffer.len(bytes) - 1 do
		parts[i + 1] = string.format("%02x", buffer.readu8(bytes, i))
	end
	return table.concat(parts)
end

function longhex.hexToBytes(hex: string): buffer
	local bytes = buffer.create(#hex // 2)
	for i = 0, #hex // 2 - 1 do
		buffer.writeu8(bytes, i, tonumber(string.sub(hex, 2 * i + 1, 2 * i + 2), 16) :: number)
	end
	return bytes
end

return longhex
