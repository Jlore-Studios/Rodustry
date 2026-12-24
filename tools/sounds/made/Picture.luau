--!strict
--!native
--!optimize 2
-- Rodustry: original file (GPL-3.0).
-- A sound as a picture, for whoever can't hear it: its samples above, and below how loud each tone is over time
-- (a spectrogram from 30 Hz at the bottom to 16 kHz at the top, by octaves, 72 decibels from black to white). Lines stand at
-- 100, 1000 and 10000 Hz, and at each second, or each tenth of one in a sound under a second and a half.
local serde = require("@lune/serde")

local Kit = require("./Kit")

local Picture = {}

local RATE = Kit.RATE
local WAVE, TONES = 44, 132
Picture.HEIGHT = WAVE + TONES
local LOWEST, HIGHEST = 30, 16000
local DEEP = 72

-- The turns that a transform of 4096 samples asks for, and a shorter one some of: cosines and sines from 0 to half a turn.
local LONGEST = 4096
local COS: { number }, SIN: { number } = table.create(LONGEST // 2, 0), table.create(LONGEST // 2, 0)
for i = 0, LONGEST // 2 - 1 do
	COS[i + 1], SIN[i + 1] = math.cos(2 * math.pi * i / LONGEST), -math.sin(2 * math.pi * i / LONGEST)
end

-- The Fourier transform of `size` samples (a power of 2), in place.
local function transform(re: { number }, im: { number }, size: number)
	local j = 0
	for i = 0, size - 2 do
		if i < j then
			re[i + 1], re[j + 1] = re[j + 1], re[i + 1]
			im[i + 1], im[j + 1] = im[j + 1], im[i + 1]
		end
		local bit = size // 2
		while bit <= j do
			j -= bit
			bit //= 2
		end
		j += bit
	end
	local half = 1
	while half < size do
		for k = 0, half - 1 do
			local turn = k * (LONGEST // 2 // half) + 1
			local c, s = COS[turn], SIN[turn]
			for i = k + 1, size, half * 2 do
				local m = i + half
				local x, y = re[m] * c - im[m] * s, re[m] * s + im[m] * c
				re[m], im[m] = re[i] - x, im[i] - y
				re[i] += x
				im[i] += y
			end
		end
		half *= 2
	end
end

-- How strong each tone is around two samples of a signal, as amplitudes from 0 Hz on. One transform does for both.
local function strengths(signal: { number }, first: number, second: number, size: number): ({ number }, { number })
	local re, im = table.create(size, 0), table.create(size, 0)
	for i = 1, size do
		local turn = (i - 1) * (LONGEST // size)
		local wave = if turn < LONGEST // 2 then COS[turn + 1] else -COS[turn - LONGEST // 2 + 1]
		local window = 0.5 - 0.5 * wave
		re[i] = (signal[first - size // 2 + i] or 0) * window
		im[i] = (signal[second - size // 2 + i] or 0) * window
	end
	transform(re, im, size)
	local a, b = table.create(size // 2, 0), table.create(size // 2, 0)
	a[1], b[1] = math.abs(re[1]) * 4 / size, math.abs(im[1]) * 4 / size
	for i = 2, size // 2 do
		local x, y, u, v = re[i], im[i], re[size + 2 - i], im[size + 2 - i]
		a[i] = math.sqrt((x + u) * (x + u) + (y - v) * (y - v)) * 2 / size
		b[i] = math.sqrt((y + v) * (y + v) + (u - x) * (u - x)) * 2 / size
	end
	return a, b
end

-- Black, violet, red, yellow, white.
local COLORS = { { 0, 0, 0 }, { 58, 16, 110 }, { 178, 44, 92 }, { 246, 142, 40 }, { 255, 246, 190 } }

local CRC: { number } = table.create(256, 0)
for i = 0, 255 do
	local value = i
	for _ = 1, 8 do
		value = if value % 2 == 1 then bit32.bxor(value // 2, 0xEDB88320) else value // 2
	end
	CRC[i + 1] = value
end

local function crc(data: buffer): number
	local value = 0xFFFFFFFF
	for i = 0, buffer.len(data) - 1 do
		value = bit32.bxor(CRC[bit32.band(bit32.bxor(value, buffer.readu8(data, i)), 0xFF) + 1], bit32.rshift(value, 8))
	end
	return bit32.bxor(value, 0xFFFFFFFF)
end

local function png(pixels: buffer, width: number, height: number): string
	local function chunk(kind: string, data: string): string
		local body = kind .. data
		return string.pack(">I4", #data) .. body .. string.pack(">I4", crc(buffer.fromstring(body)))
	end
	return "\137PNG\r\n\26\n"
		.. chunk("IHDR", string.pack(">I4I4BBBBB", width, height, 8, 2, 0, 0, 0))
		.. chunk("IDAT", serde.compress("zlib", buffer.tostring(pixels)))
		.. chunk("IEND", "")
end

-- The picture of a signal, so many pixels wide, as a PNG file.
function Picture.of(signal: { number }, width: number): string
	local n = #signal
	local height = Picture.HEIGHT
	local line = width * 3 + 1
	local pixels = buffer.create(line * height)
	local function put(x: number, y: number, r: number, g: number, b: number)
		local at = y * line + 1 + x * 3
		buffer.writeu8(pixels, at, r)
		buffer.writeu8(pixels, at + 1, g)
		buffer.writeu8(pixels, at + 2, b)
	end
	local seconds = n / RATE
	local every = if seconds < 1.5 then 0.1 else 1
	local octaves = math.log(HIGHEST / LOWEST, 2)
	local longs: { { number } }, shorts: { { number } } = {}, {}
	for x = 0, width - 1, 2 do
		-- A long look for the low tones, a short one for the high.
		local a, b = (2 * x + 1) * n // (2 * width) + 1, (2 * x + 3) * n // (2 * width) + 1
		longs[x + 1], longs[x + 2] = strengths(signal, a, b, 4096)
		shorts[x + 1], shorts[x + 2] = strengths(signal, a, b, 1024)
	end
	for x = 0, width - 1 do
		local from, to = n * x // width + 1, math.max(n * (x + 1) // width, n * x // width + 1)
		local least, most = 0, 0
		for i = from, to do
			least, most = math.min(least, signal[i]), math.max(most, signal[i])
		end
		local middle = (WAVE - 1) / 2
		for y = math.floor(middle - most * middle + 0.5), math.floor(middle - least * middle + 0.5) do
			put(x, y, 150, 205, 235)
		end
		local long, short = longs[x + 1], shorts[x + 1]
		local marked = x > 0 and seconds * x / width // every ~= seconds * (x - 1) / width // every
		for y = 0, TONES - 1 do
			local low = LOWEST * 2 ^ (octaves * (TONES - 1 - y) / TONES)
			local high = low * 2 ^ (octaves / TONES)
			local row, size = long, 4096
			if low > 700 then
				row, size = short, 1024
			end
			local a, b = low * size / RATE, high * size / RATE
			local strength = 0
			for bin = math.floor(a + 0.5), math.max(math.floor(b + 0.5), math.floor(a + 0.5)) do
				strength = math.max(strength, row[bin + 1] or 0)
			end
			local level = math.clamp(1 + (20 * math.log10(strength + 1e-9) + 14) / DEEP, 0, 1) * (#COLORS - 1)
			local step = math.min(level // 1, #COLORS - 2)
			local c, d = COLORS[step + 1], COLORS[step + 2]
			local t = level - step
			local shade = if marked then 26 else 0
			for _, tone in { 100, 1000, 10000 } do
				if low <= tone and high > tone then
					shade = 34
				end
			end
			put(
				x,
				WAVE + y,
				math.min(c[1] + (d[1] - c[1]) * t // 1 + shade, 255),
				math.min(c[2] + (d[2] - c[2]) * t // 1 + shade, 255),
				math.min(c[3] + (d[3] - c[3]) * t // 1 + shade, 255)
			)
		end
	end
	return png(pixels, width, height)
end

return Picture
