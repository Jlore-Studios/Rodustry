--!strict
-- Rodustry: original file (GPL-3.0).
-- For the image specs: the images tools/extract/VectorsView.java makes, and how it writes what became of one.
local CRC32 = require("../src/core/java/CRC32")
local Pixmap = require("../src/core/arc/graphics/Pixmap")

local images = {}

-- VectorsView.image: noise from a seed, a quarter of it clear and a quarter opaque. Kind 1 is in blocks of 3 pixels,
-- clear or opaque.
function images.image(width: number, height: number, seed: number, kind: number): any
	local out = Pixmap.new(width, height)
	local pixels = out.pixels
	local s = seed + 1
	local at = 0
	for y = 0, height - 1 do
		for x = 0, width - 1 do
			s = s * 16807 % 2147483647
			local high = s % 65536
			s = s * 16807 % 2147483647
			local low = s % 65536
			local r, g, b, a = high // 256, high % 256, low // 256, low % 256
			if kind == 1 then
				if (x // 3 * 5 + y // 3 * 3 + seed) % 4 < 2 then
					r, g, b, a = 0, 0, 0, 0
				else
					a = 255
				end
			elseif b % 4 == 0 then
				a = 0
			elseif b % 4 == 1 then
				a = 255
			end
			buffer.writeu32(pixels, at, r + g * 0x100 + b * 0x10000 + a * 0x1000000)
			at += 4
		end
	end
	return out
end

-- VectorsView.result: a pixmap's size and the CRC-32 of its pixels.
function images.result(pixmap: any): string
	return `{pixmap.width}, {pixmap.height}, {CRC32.of(pixmap.pixels)}`
end

-- VectorsView.seed: a seed for a sprite's pixels, from its name.
function images.seed(name: string): number
	local seed = 0
	for i = 1, #name do
		seed = (seed * 31 + string.byte(name, i)) % 9973
	end
	return seed
end

function images.fromHex(text: string): buffer
	local out = buffer.create(#text // 2)
	for i = 0, buffer.len(out) - 1 do
		buffer.writeu8(out, i, tonumber(string.sub(text, i * 2 + 1, i * 2 + 2), 16) :: number)
	end
	return out
end

return images
