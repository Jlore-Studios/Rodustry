--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Sound files: 16 bit WAV, 44100 samples a second, of one channel or two.
local Wav = {}

local RATE = 44100
-- The largest sample a file holds.
Wav.MOST = 32767

-- The samples as a file holds them: whole numbers of 16 bits. One over full scale is an error, since Master allows none.
function Wav.write(...: { number }): buffer
	local channels = { ... }
	local count, n = #channels, #channels[1]
	local size = n * count * 2
	local out = buffer.create(44 + size)
	buffer.writestring(out, 0, "RIFF")
	buffer.writeu32(out, 4, 36 + size)
	buffer.writestring(out, 8, "WAVEfmt ")
	buffer.writeu32(out, 16, 16)
	buffer.writeu16(out, 20, 1)
	buffer.writeu16(out, 22, count)
	buffer.writeu32(out, 24, RATE)
	buffer.writeu32(out, 28, RATE * count * 2)
	buffer.writeu16(out, 32, count * 2)
	buffer.writeu16(out, 34, 16)
	buffer.writestring(out, 36, "data")
	buffer.writeu32(out, 40, size)
	for channel, signal in channels do
		local at = 44 + (channel - 1) * 2
		for i = 1, n do
			local value = math.floor(signal[i] * Wav.MOST + 0.5)
			if value > Wav.MOST or value < -Wav.MOST or value ~= value then
				error("Wav: a sample over full scale")
			end
			buffer.writei16(out, at, value)
			at += count * 2
		end
	end
	return out
end

-- The samples of a file of one channel that write made.
function Wav.read(file: buffer): { number }
	local n = (buffer.len(file) - 44) // 2
	local out = table.create(n, 0)
	for i = 1, n do
		out[i] = buffer.readi16(file, 42 + i * 2) / Wav.MOST
	end
	return out
end

return Wav
