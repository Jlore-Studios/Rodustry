--!strict
-- Rodustry: original file (GPL-3.0).
-- java.util.zip.CRC32: the checksum of ISO 3309 that PNG chunks and zip entries carry.
local band, bxor, rshift, bnot = bit32.band, bit32.bxor, bit32.rshift, bit32.bnot
local readu8 = buffer.readu8

local CRC32 = {}

-- The remainder each byte leaves, by the reversed polynomial 0xedb88320, for bytes 0 to 255 at 1 to 256.
local remainders: { number } = table.create(256)
for byte = 0, 255 do
	local value = byte
	for _ = 1, 8 do
		value = if band(value, 1) == 1 then bxor(rshift(value, 1), 0xedb88320) else rshift(value, 1)
	end
	remainders[byte + 1] = value
end

-- The checksum of length bytes of data from offset, unsigned, as getValue() gives it after one update.
function CRC32.of(data: buffer, offset: number?, length: number?): number
	local from = offset or 0
	local crc = 0xffffffff
	for i = from, from + (length or (buffer.len(data) - from)) - 1 do
		crc = bxor(remainders[band(bxor(crc, readu8(data, i)), 0xff) + 1], rshift(crc, 8))
	end
	return bnot(crc)
end

return table.freeze(CRC32)
