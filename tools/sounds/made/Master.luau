--!strict
--!native
--!optimize 2
-- Rodustry: original file (GPL-3.0).
-- The last thing done to each sound: nothing below what a loudspeaker plays, no click at its ends, as loud as it should be,
-- and no sample over the ceiling.
local Kit = require("./Kit")
local Meter = require("./Meter")

local Master = {}

local RATE = Kit.RATE
-- The highest that a sample gets: a decibel below full scale, so that a lossy format has room.
Master.CEILING = 0.89
-- Seconds of fading in and out.
local IN, OUT = 0.0006, 0.012
-- How many samples to each side a peak is turned down over: 3 milliseconds.
local REACH = 132

-- Turns down what is over the ceiling, gently before and after it. How much of the signal is left at each sample is the
-- least that any sample nearby allows, and then the mean of these, so no sample is let over.
local function limited(signal: { number }, ceiling: number, loop: boolean): { number }
	local n = #signal
	local over = false
	local allowed = table.create(n + 4 * REACH, 1)
	-- allowed[i + 2 * REACH] is that of sample i. In a loop the ends see each other.
	for i = 1 - 2 * REACH, n + 2 * REACH do
		local at = i
		if at < 1 or at > n then
			if not loop then
				continue
			end
			at = (at - 1) % n + 1
		end
		local size = math.abs(signal[at])
		if size > ceiling then
			allowed[i + 2 * REACH] = ceiling / size
			over = true
		end
	end
	if not over then
		return signal
	end
	-- The least within REACH of each, by a queue of candidates.
	local count = n + 4 * REACH
	local least = table.create(count, 1)
	local queue = table.create(count, 0)
	local head, tail = 1, 0
	for i = 1, count + REACH do
		if i <= count then
			while tail >= head and allowed[queue[tail]] >= allowed[i] do
				tail -= 1
			end
			tail += 1
			queue[tail] = i
		end
		local at = i - REACH
		if at >= 1 then
			while queue[head] < at - REACH do
				head += 1
			end
			least[at] = allowed[queue[head]]
		end
	end
	local out = table.create(n, 0)
	local sum = 0
	for i = 1, 2 * REACH + 1 do
		sum += least[i + REACH]
	end
	for i = 1, n do
		-- The mean over sample i - REACH to i + REACH.
		out[i] = signal[i] * math.min(sum / (2 * REACH + 1), 1)
		sum += least[i + 3 * REACH + 1] - least[i + REACH]
	end
	return out
end

export type Result = {
	signal: { number },
	-- As measured in the end, in LUFS.
	loudness: number,
	-- How many decibels the ceiling took from its loudest sample.
	squeezed: number,
}

function Master.finish(kit: Kit.Kit, signal: { number }, target: number): Result
	local n = kit.n
	signal = kit:high(kit:high(signal, 28, 0.7), 18, 0.7)
	signal = kit:low(signal, 15000, 0.7)
	if not kit.loop then
		local rise, fall = math.floor(IN * RATE), math.min(math.floor(OUT * RATE), n // 4)
		for i = 0, rise - 1 do
			signal[i + 1] *= 0.5 - 0.5 * Kit.sine(i / rise / 2 + 0.25)
		end
		for i = 0, fall - 1 do
			signal[n - i] *= 0.5 - 0.5 * Kit.sine(i / fall / 2 + 0.25)
		end
	end
	-- What the ceiling takes off makes it quieter, so it is asked for more until it is right.
	local size = Kit.gain(target - Meter.loudness(signal, kit.loop))
	local out, loudness = signal, 0
	local ceiling = Master.CEILING * 0.9999
	for _ = 1, 8 do
		local raised = table.create(n, 0)
		for i = 1, n do
			raised[i] = signal[i] * size
		end
		out = limited(raised, ceiling, kit.loop)
		loudness = Meter.loudness(out, kit.loop)
		if math.abs(loudness - target) < 0.05 then
			break
		end
		size *= Kit.gain(target - loudness)
	end
	return {
		signal = out,
		loudness = loudness,
		squeezed = math.max(Kit.decibels(Meter.peak(signal) * size / ceiling), 0),
	}
end

return Master
