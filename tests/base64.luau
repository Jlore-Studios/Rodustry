--!strict
-- Rodustry: original file (GPL-3.0).
-- Base64 to a buffer, for test vectors that carry bytes.

local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local VALUE: { [number]: number } = {}
for i = 1, #ALPHABET do
	VALUE[string.byte(ALPHABET, i)] = i - 1
end

return function(text: string): buffer
	local clean = string.gsub(text, "=", "")
	local out = buffer.create(#clean * 3 // 4)
	local acc, bits, n = 0, 0, 0
	for i = 1, #clean do
		local v = VALUE[string.byte(clean, i)]
		if v == nil then
			error(`base64: bad character at {i}`, 2)
		end
		acc = acc * 64 + v
		bits += 6
		if bits >= 8 then
			bits -= 8
			buffer.writeu8(out, n, acc // 2 ^ bits)
			acc %= 2 ^ bits
			n += 1
		end
	end
	return out
end
