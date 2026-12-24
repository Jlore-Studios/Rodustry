--!strict
--!native
--!optimize 2
-- Rodustry: original file (GPL-3.0).
-- How loud a sound is to an ear, after ITU-R BS.1770: through its K weighting (a shelf that lifts the highs, a filter that
-- takes the lowest away), then the mean of the squares, in LUFS.
--
--   Meter.loudness(signal, false)   the loudest 400 milliseconds of a sound that ends (BS.1770's momentary loudness). A
--                                   shorter one is taken with the silence after it, as an ear does.
--   Meter.loudness(signal, true)    the mean of a whole loop, which is heard without an end
--
-- The filters are BS.1770's own, worked out for 44100 samples a second. One channel is one channel: a sound in the middle of
-- two loudspeakers is 3 LU louder than what this says, as the standard has it.
local Kit = require("./Kit")

local Meter = {}

local RATE = Kit.RATE

local function weighting(): ({ number }, { number })
	local k = Kit.tangent(1681.974450955533 / RATE)
	local q = 0.7071752369554196
	local high = Kit.gain(3.999843853973347)
	local middle = Kit.exp2(Kit.log2(high) * 0.4996667741545416)
	local a0 = 1 + k / q + k * k
	local shelf = {
		(high + middle * k / q + k * k) / a0,
		2 * (k * k - high) / a0,
		(high - middle * k / q + k * k) / a0,
		2 * (k * k - 1) / a0,
		(1 - k / q + k * k) / a0,
	}
	k = Kit.tangent(38.13547087602444 / RATE)
	q = 0.5003270373238773
	a0 = 1 + k / q + k * k
	return shelf, { 1, -2, 1, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0 }
end

local SHELF, PASS = weighting()

local function filter(signal: { number }, c: { number }, round: boolean): { number }
	local n = #signal
	local out = table.create(n, 0)
	local b0, b1, b2, a1, a2 = c[1], c[2], c[3], c[4], c[5]
	local x1, x2, y1, y2 = 0, 0, 0, 0
	for _ = 1, if round then 2 else 1 do
		for i = 1, n do
			local x = signal[i]
			local y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
			x2, x1 = x1, x
			y2, y1 = y1, y
			out[i] = y
		end
	end
	return out
end

-- LUFS from a mean of squares.
function Meter.units(square: number): number
	return if square <= 1e-12 then -120 else -0.691 + 10 * Kit.log2(square) * 0.3010299956639812
end

-- The mean of the squares, weighted: of the loudest 400 milliseconds, or of a whole loop.
function Meter.square(signal: { number }, loop: boolean): number
	local n = #signal
	local heard = filter(filter(signal, SHELF, loop), PASS, loop)
	if loop then
		local sum = 0
		for i = 1, n do
			sum += heard[i] * heard[i]
		end
		return sum / n
	end
	local window = math.floor(0.4 * RATE)
	local sum, most = 0, 0
	for i = 1, n do
		sum += heard[i] * heard[i]
		if i > window then
			sum -= heard[i - window] * heard[i - window]
		end
		most = math.max(most, sum)
	end
	return most / window
end

function Meter.loudness(signal: { number }, loop: boolean): number
	return Meter.units(Meter.square(signal, loop))
end

-- How loud it is from a phone, whose loudspeaker has next to nothing below 250 Hz.
function Meter.phone(kit: Kit.Kit, signal: { number }): number
	return Meter.loudness(kit:high(kit:high(signal, 250, 0.54), 250, 1.31), kit.loop)
end

function Meter.peak(signal: { number }): number
	local most = 0
	for i = 1, #signal do
		most = math.max(most, math.abs(signal[i]))
	end
	return most
end

function Meter.mean(signal: { number }): number
	local sum = 0
	for i = 1, #signal do
		sum += signal[i]
	end
	return sum / #signal
end

-- How long a sound is heard, in seconds: until the last hundredth of a second that is within 30 decibels of its loudest.
function Meter.heard(signal: { number }): number
	local block = RATE // 100
	local levels, most = {}, 0
	for from = 1, #signal - block + 1, block do
		local sum = 0
		for i = from, from + block - 1 do
			sum += signal[i] * signal[i]
		end
		table.insert(levels, sum)
		most = math.max(most, sum)
	end
	for i = #levels, 1, -1 do
		if levels[i] > most / 1000 then
			return i / 100
		end
	end
	return 0
end

-- How far a loop's loudness goes up and down, in decibels, over tenths of a second: a beat that one notices swings.
function Meter.swing(signal: { number }): number
	local heard = filter(filter(signal, SHELF, true), PASS, true)
	local n = #heard
	local window, step = RATE // 10, RATE // 40
	local least, most = math.huge, 0
	for from = 0, n - 1, step do
		local sum = 0
		for i = from, from + window - 1 do
			local x = heard[i % n + 1]
			sum += x * x
		end
		least, most = math.min(least, sum), math.max(most, sum)
	end
	return if least == 0 then math.huge else Meter.units(most) - Meter.units(least)
end

-- For how many seconds a sound is within 10 decibels of its loudest tenth of a second: a horn holds, and a shot doesn't.
function Meter.holds(signal: { number }): number
	local window, step = RATE // 10, RATE // 20
	local sums, most = {}, 0
	for from = 1, #signal, step do
		local sum = 0
		for i = from, math.min(from + window - 1, #signal) do
			sum += signal[i] * signal[i]
		end
		table.insert(sums, sum)
		most = math.max(most, sum)
	end
	local count = 0
	for _, sum in sums do
		if sum > most / 10 then
			count += 1
		end
	end
	return count * step / RATE
end

-- How a sound's energy lies: the tone, in Hz, at which its middle is, by octaves, from what each of ten bands holds of it.
-- This tells dull from bright.
function Meter.middle(kit: Kit.Kit, signal: { number }): number
	local all, sum = 0, 0
	local tone = 31.25
	for band = 0, 9 do
		local through = kit:band(signal, tone, 1.4)
		local energy = 0
		for i = 1, #through do
			energy += through[i] * through[i]
		end
		all += energy
		sum += energy * band
		tone *= 2
	end
	return if all == 0 then 0 else 31.25 * Kit.exp2(sum / all)
end

return Meter
