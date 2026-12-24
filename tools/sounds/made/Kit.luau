--!strict
--!native
--!optimize 2
-- Rodustry: original file (GPL-3.0).
-- What the sounds are made with: noise, tones, filters that move, bodies that ring, a short room, and curves.
--
-- A signal is an array of samples, 44100 a second, about -1 to 1 but free to go over until Master sets its level. Every
-- function returns a new signal of the kit's length, and changes none that it is given (but for add and mix, which say so).
--
--   local kit = Kit.new("shootDuo", 0.37, false)
--   local crack = kit:low(kit:noise(), Kit.glide({ 0, 6000 }, { 0.06, 500 }), 0.8)
--
-- A curve is a number, or a function of the seconds since the sound began. It is asked once every STEP samples and drawn
-- straight in between.
--
-- A kit for a loop makes everything go round: a tone fits into it a whole number of times, noise goes on where it began,
-- and whatever has a memory (a filter, a body, the room) hears the loop once before the time that counts. So a loop closes
-- by itself, with nothing faded over. Its curves have to go round too: kit:life() and kit:turns() do.
--
-- Bytes that are the same on each machine: only + - * /, floor, sqrt and ldexp are asked of the machine, which are exact
-- everywhere. sin, exp, log and tan aren't, so they are made here.
local Kit = {}
Kit.__index = Kit

export type Signal = { number }
export type Curve = number | (seconds: number) -> number

export type Kit = typeof(setmetatable(
	{} :: {
		name: string,
		-- How many samples.
		n: number,
		seconds: number,
		loop: boolean,
		-- The state of its random numbers.
		state: number,
	},
	Kit
))

local RATE = 44100
Kit.RATE = RATE

-- How many samples a curve is drawn straight over.
local STEP = 16

local LN2 = 0.6931471805599453
local PI = 3.141592653589793

-- Mathematics ---------------------------------------------------------------------------------------------------------

-- 2 to the power of x.
local function exp2(x: number): number
	if x < -1000 then
		return 0
	end
	local whole = math.floor(x + 0.5)
	local f = (x - whole) * LN2
	local sum, term = 1, 1
	for i = 1, 13 do
		term *= f / i
		sum += term
	end
	return math.ldexp(sum, whole)
end
Kit.exp2 = exp2

-- The logarithm of x (above 0) to the base of 2.
local function log2(x: number): number
	local whole = 0
	while x >= 1.5 do
		x /= 2
		whole += 1
	end
	while x < 0.75 do
		x *= 2
		whole -= 1
	end
	-- 2 atanh((x - 1) / (x + 1)).
	local z = (x - 1) / (x + 1)
	local square, power, sum = z * z, z, 0
	for i = 1, 27, 2 do
		sum += power / i
		power *= square
	end
	return whole + 2 * sum / LN2
end
Kit.log2 = log2

-- The sine of so many turns: 0.25 gives 1.
local function sine(turns: number): number
	local x = turns - math.floor(turns + 0.5)
	-- Folded into a quarter on either side of 0.
	if x > 0.25 then
		x = 0.5 - x
	elseif x < -0.25 then
		x = -0.5 - x
	end
	local y = 2 * PI * x
	local square, term, sum = y * y, y, y
	for i = 2, 20, 2 do
		term *= -square / (i * (i + 1))
		sum += term
	end
	return sum
end
Kit.sine = sine

-- The tangent of so many half turns, below 0.5.
local function tangent(x: number): number
	return sine(x / 2) / sine(x / 2 + 0.25)
end
Kit.tangent = tangent

-- A gain from decibels, and back.
local function gain(decibels: number): number
	return exp2(decibels / 6.020599913279624)
end
Kit.gain = gain

function Kit.decibels(amplitude: number): number
	return if amplitude <= 0 then -math.huge else log2(amplitude) * 6.020599913279624
end

-- A sine to read from, which is far quicker. SINES is a power of 2.
local SINES = 8192
local SINE: { number } = table.create(SINES + 1, 0)
for i = 0, SINES do
	SINE[i + 1] = sine(i / SINES)
end

-- Bends x softly into -1 to 1.
local function soft(x: number): number
	if x >= 3 then
		return 1
	elseif x <= -3 then
		return -1
	end
	return x * (27 + x * x) / (27 + 9 * x * x)
end
Kit.soft = soft

-- Curves --------------------------------------------------------------------------------------------------------------

local function between(points: { { number } }, seconds: number): (number, number, number)
	local last = #points
	if seconds <= points[1][1] then
		return points[1][2], points[1][2], 0
	end
	for i = 2, last do
		if seconds < points[i][1] then
			local a, b = points[i - 1], points[i]
			return a[2], b[2], (seconds - a[1]) / (b[1] - a[1])
		end
	end
	return points[last][2], points[last][2], 0
end

-- Straight from point to point, each { seconds, value }.
function Kit.line(...: { number }): Curve
	local points = { ... }
	return function(seconds: number): number
		local a, b, t = between(points, seconds)
		return a + (b - a) * t
	end
end

-- By equal ratios from point to point, for tones and loudness: each { seconds, value above 0 }.
function Kit.glide(...: { number }): Curve
	local points = {}
	for i, point in { ... } do
		points[i] = { point[1], log2(point[2]) }
	end
	return function(seconds: number): number
		local a, b, t = between(points, seconds)
		return exp2(a + (b - a) * t)
	end
end

-- Up in a straight line in `attack` seconds, then down so fast that it is 60 decibels quieter `fall` seconds later. It
-- begins at `at`, and holds its height for `hold`.
function Kit.hit(attack: number, fall: number, at: number?, hold: number?): Curve
	local from, held = at or 0, hold or 0
	return function(seconds: number): number
		local t = seconds - from
		if t < 0 then
			return 0
		elseif t < attack then
			return t / attack
		elseif t < attack + held then
			return 1
		end
		return exp2(-9.965784284662087 * (t - attack - held) / fall)
	end
end

-- One curve times another.
function Kit.times(a: Curve, b: Curve): Curve
	return function(seconds: number): number
		return (if type(a) == "number" then a else a(seconds)) * (if type(b) == "number" then b else b(seconds))
	end
end

-- A curve that wavers: value * 2 ^ (depth * wave), where a wave is anything between -1 and 1.
function Kit.waver(value: Curve, depth: number, wave: (seconds: number) -> number): Curve
	return function(seconds: number): number
		return (if type(value) == "number" then value else value(seconds)) * exp2(depth * wave(seconds))
	end
end

-- The values of a curve every STEP samples, from the first sample on.
local function steps(n: number, curve: Curve): { number }
	local count = math.floor((n - 1) / STEP) + 2
	if type(curve) == "number" then
		return table.create(count, curve)
	end
	local out = table.create(count, 0)
	for i = 1, count do
		out[i] = curve((i - 1) * STEP / RATE)
	end
	return out
end

-- Kits ----------------------------------------------------------------------------------------------------------------

-- A number from a text, never 0.
local function seedOf(text: string): number
	local hash = 2166136261
	for i = 1, #text do
		hash = bit32.bxor(hash, string.byte(text, i))
		-- Times 16777619, modulo 2^32, in two halves.
		local low, high = bit32.band(hash, 0xFFFF), bit32.rshift(hash, 16)
		hash = bit32.band(low * 16777619 + bit32.lshift(bit32.band(high * 16777619, 0xFFFF), 16), 0xFFFFFFFF)
	end
	return if hash == 0 then 1 else hash
end

-- The kit of one sound. All that is random in it goes by its name.
function Kit.new(name: string, seconds: number, loop: boolean): Kit
	local n = math.floor(seconds * RATE + 0.5)
	return setmetatable({
		name = name,
		n = n,
		seconds = n / RATE,
		loop = loop,
		state = seedOf(name),
	}, Kit)
end

local function nextState(x: number): number
	x = bit32.bxor(x, bit32.lshift(x, 13))
	x = bit32.bxor(x, bit32.rshift(x, 17))
	return bit32.bxor(x, bit32.lshift(x, 5))
end

-- A random number from a to b.
function Kit.random(self: Kit, a: number, b: number): number
	self.state = nextState(self.state)
	return a + (b - a) * (self.state / 4294967296)
end

function Kit.silence(self: Kit): Signal
	return table.create(self.n, 0)
end

-- Slow and never quite the same: between -1 and 1, from `slowest` to `fastest` turns of the whole sound. It goes round.
function Kit.life(self: Kit, slowest: number, fastest: number): (seconds: number) -> number
	local parts, sum = {}, 0
	for turns = slowest, fastest do
		local size = self:random(0.5, 1)
		table.insert(parts, { turns / self.seconds, self:random(0, 1), size })
		sum += size
	end
	-- Never beyond 1, and most of the way there at times.
	local scale = 1.6 / sum
	return function(seconds: number): number
		local value = 0
		for _, part in parts do
			value += part[3] * sine(part[1] * seconds + part[2])
		end
		return math.clamp(value * scale, -1, 1)
	end
end

-- A wave between -1 and 1, about so many times a second. In a loop it goes round a whole number of times.
function Kit.turns(self: Kit, rate: number, phase: number?): (seconds: number) -> number
	local exact = if self.loop then math.max(math.floor(rate * self.seconds + 0.5), 1) / self.seconds else rate
	local from = phase or 0
	return function(seconds: number): number
		return sine(exact * seconds + from)
	end
end

-- What makes a sound --------------------------------------------------------------------------------------------------

-- White noise.
function Kit.noise(self: Kit): Signal
	local n, state = self.n, self.state
	local out = table.create(n, 0)
	for i = 1, n do
		state = bit32.bxor(state, bit32.lshift(state, 13))
		state = bit32.bxor(state, bit32.rshift(state, 17))
		state = bit32.bxor(state, bit32.lshift(state, 5))
		out[i] = state / 2147483648 - 1
	end
	self.state = state
	return out
end

-- Single samples at random times, `rate` of them a second, up to 1 high and mostly smaller: rain, sparks, gravel.
function Kit.specks(self: Kit, rate: Curve): Signal
	local n = self.n
	local out = table.create(n, 0)
	local rates = steps(n, rate)
	for i = 1, n do
		if self:random(0, 1) < rates[(i - 1) // STEP + 1] / RATE then
			local size = self:random(0, 1)
			out[i] = size * size * (if self:random(0, 1) < 0.5 then -1 else 1)
		end
	end
	return out
end

export type Shape = "sine" | "triangle" | "saw" | "square"

-- The turns that a tone has made at each sample. In a loop they come out whole.
local function phases(self: Kit, frequency: Curve, from: number): Signal
	local n = self.n
	local out = table.create(n, 0)
	local values = steps(n, frequency)
	local phase = 0
	for i = 0, n - 1 do
		out[i + 1] = phase
		local at = i // STEP
		local a, b = values[at + 1], values[at + 2]
		phase += (a + (b - a) * ((i - at * STEP) / STEP)) / RATE
	end
	local scale = if self.loop and phase > 0 then math.max(math.floor(phase + 0.5), 1) / phase else 1
	for i = 1, n do
		out[i] = out[i] * scale + from
	end
	return out
end

-- A tone. The saw and the square are rounded at their corners, so that they don't whistle.
function Kit.tone(self: Kit, frequency: Curve, shape: Shape?, phase: number?): Signal
	local out = phases(self, frequency, phase or 0)
	local n = self.n
	if shape == nil or shape == "sine" then
		for i = 1, n do
			local turns = out[i]
			local x = (turns - math.floor(turns)) * SINES
			local at = math.floor(x)
			local a = SINE[at + 1]
			out[i] = a + (SINE[at + 2] - a) * (x - at)
		end
	elseif shape == "triangle" then
		for i = 1, n do
			local turns = out[i] + 0.25
			out[i] = 1 - 4 * math.abs(turns - math.floor(turns) - 0.5)
		end
	else
		local before = out[1]
		for i = 1, n do
			local turns = out[i]
			local step = if i == 1 then out[2] - turns else turns - before
			before = turns
			local function corner(x: number): number
				if x < step then
					local t = x / step
					return t + t - t * t - 1
				elseif x > 1 - step then
					local t = (x - 1) / step
					return t * t + t + t + 1
				end
				return 0
			end
			local x = turns - math.floor(turns)
			if shape == "saw" then
				out[i] = 2 * x - 1 - corner(x)
			else
				local y = turns + 0.5 - math.floor(turns + 0.5)
				out[i] = (if x < 0.5 then 1 else -1) + corner(x) - corner(y)
			end
		end
	end
	return out
end

-- A sine whose phase another sine pushes about: ratio is the other's frequency to its own, and index how far it pushes, in
-- radians. A ratio that isn't a simple one sounds of metal.
function Kit.fm(self: Kit, frequency: Curve, ratio: number, index: Curve, phase: number?): Signal
	local n = self.n
	local own = phases(self, frequency, phase or 0)
	local other = phases(self, Kit.times(frequency, ratio), 0)
	local values = steps(n, index)
	for i = 1, n do
		local at = (i - 1) // STEP
		local a, b = values[at + 1], values[at + 2]
		local depth = (a + (b - a) * ((i - 1 - at * STEP) / STEP)) / (2 * PI)
		local turns = other[i]
		local x = (turns - math.floor(turns)) * SINES
		local k = math.floor(x)
		local pushed = SINE[k + 1] + (SINE[k + 2] - SINE[k + 1]) * (x - k)
		turns = own[i] + depth * pushed
		x = (turns - math.floor(turns)) * SINES
		k = math.floor(x)
		own[i] = SINE[k + 1] + (SINE[k + 2] - SINE[k + 1]) * (x - k)
	end
	return own
end

-- What changes a sound ------------------------------------------------------------------------------------------------

-- Times a curve.
function Kit.shaped(self: Kit, signal: Signal, curve: Curve): Signal
	local n = self.n
	local out = table.create(n, 0)
	local values = steps(n, curve)
	for i = 0, n - 1 do
		local at = i // STEP
		local a, b = values[at + 1], values[at + 2]
		out[i + 1] = signal[i + 1] * (a + (b - a) * ((i - at * STEP) / STEP))
	end
	return out
end

-- One signal times another.
function Kit.product(_self: Kit, a: Signal, b: Signal): Signal
	local out = table.create(#a, 0)
	for i = 1, #a do
		out[i] = a[i] * b[i]
	end
	return out
end

-- Pushed into a soft ceiling: at an amount of 1 hardly at all, at 5 a lot.
function Kit.driven(_self: Kit, signal: Signal, amount: number): Signal
	local out = table.create(#signal, 0)
	local scale = 1 / soft(amount)
	for i = 1, #signal do
		out[i] = soft(signal[i] * amount) * scale
	end
	return out
end

local LOW, BAND, HIGH = 1, 2, 3

-- A filter of the second order (Zavalishin's, in Simper's form), whose frequency may move at any speed.
local function filtered(self: Kit, signal: Signal, kind: number, frequency: Curve, q: number): Signal
	local n = self.n
	local out = table.create(n, 0)
	local values = steps(n, frequency)
	for i = 1, #values do
		values[i] = tangent(math.clamp(values[i], 5, 20000) / RATE)
	end
	local k = 1 / q
	local first, second = 0, 0
	for _ = 1, if self.loop then 2 else 1 do
		for i = 1, n do
			local at = (i - 1) // STEP
			local a, b = values[at + 1], values[at + 2]
			local g = a + (b - a) * ((i - 1 - at * STEP) / STEP)
			local x = signal[i]
			local a1 = 1 / (1 + g * (g + k))
			local a2 = g * a1
			local v3 = x - second
			local v1 = a1 * first + a2 * v3
			local v2 = second + a2 * first + g * a2 * v3
			first = 2 * v1 - first
			second = 2 * v2 - second
			out[i] = if kind == LOW then v2 elseif kind == BAND then k * v1 else x - k * v1 - v2
		end
	end
	return out
end

-- Only what is below a frequency, with a peak there if q is over 0.7.
function Kit.low(self: Kit, signal: Signal, frequency: Curve, q: number?): Signal
	return filtered(self, signal, LOW, frequency, q or 0.7)
end

-- Only what is above it.
function Kit.high(self: Kit, signal: Signal, frequency: Curve, q: number?): Signal
	return filtered(self, signal, HIGH, frequency, q or 0.7)
end

-- Only what is around it: the higher q, the less.
function Kit.band(self: Kit, signal: Signal, frequency: Curve, q: number?): Signal
	return filtered(self, signal, BAND, frequency, q or 0.7)
end

-- A body that is struck or rubbed by a signal and rings: each of its tones is { frequency, loudness, seconds until it is 60
-- decibels quieter }. A single sample of 1 makes a tone as loud as it says.
function Kit.ring(self: Kit, signal: Signal, tones: { { number } }): Signal
	local n = self.n
	local out = table.create(n, 0)
	for _, tone in tones do
		if tone[1] >= RATE * 0.45 then
			continue
		end
		local r = exp2(-9.965784284662087 / (tone[3] * RATE))
		local turns = tone[1] / RATE
		local b1, b2 = 2 * r * sine(turns + 0.25), -r * r
		local scale = tone[2] * sine(turns)
		local y1, y2 = 0, 0
		if self.loop then
			for i = 1, n do
				local y = signal[i] * scale + b1 * y1 + b2 * y2
				y2 = y1
				y1 = y
			end
		end
		for i = 1, n do
			local y = signal[i] * scale + b1 * y1 + b2 * y2
			y2 = y1
			y1 = y
			out[i] += y
		end
	end
	return out
end

-- The tones of a struck thing, for ring: how its frequencies lie to the lowest one.
local BODIES: { [string]: { number } } = {
	-- A free bar, a plate, a bell, a block of stone, a hollow box.
	bar = { 1, 2.756, 5.404, 8.933, 13.34 },
	plate = { 1, 1.59, 2.14, 2.65, 3.16, 3.65, 4.15, 5.13, 6.21 },
	bell = { 1, 2, 2.4, 3, 4, 5.33, 6.7 },
	stone = { 1, 1.37, 1.93, 2.71, 3.3, 4.6 },
	box = { 1, 1.51, 1.99, 2.44, 2.92, 3.61 },
}

-- Such a body, whose lowest tone is `frequency` and rings for `seconds`. The higher ones are each `dull` times as loud as the
-- one before, ring shorter by the same, and lie a little beside where they should, as things do.
function Kit.body(self: Kit, kind: string, frequency: number, seconds: number, dull: number): { { number } }
	local tones = {}
	local size, length = 1, seconds
	for i, ratio in BODIES[kind] do
		tones[i] = { frequency * ratio * self:random(0.98, 1.02), size, length }
		size *= dull
		length *= 0.35 + 0.65 * dull
	end
	return tones
end

-- One sample of 1 at a time: what strikes a body. With a length, that many seconds of noise instead, which strikes softer.
function Kit.strike(self: Kit, at: number?, length: number?): Signal
	local out = self:silence()
	local from = math.floor((at or 0) * RATE + 0.5)
	local long = math.max(math.floor((length or 0) * RATE + 0.5), 1)
	if long == 1 then
		out[from % self.n + 1] = 1
		return out
	end
	local scale = 1 / math.sqrt(long)
	for i = 0, long - 1 do
		if self.loop or from + i < self.n then
			-- As a half sine is.
			out[(from + i) % self.n + 1] = self:random(-1, 1) * sine((i + 0.5) / long / 2) * scale * 2
		end
	end
	return out
end

-- Adds a signal, times a gain, into another one, and `at` seconds later. What is over the end is lost, or goes round in a
-- loop. It changes `into`, and returns it.
function Kit.add(self: Kit, into: Signal, signal: Signal, size: number, at: number?): Signal
	local n = self.n
	local shift = math.floor((at or 0) * RATE + 0.5)
	if self.loop then
		shift %= n
	end
	if shift < 0 then
		error(`{self.name}: nothing can begin before the sound`, 2)
	end
	for i = 1, n - shift do
		into[i + shift] += signal[i] * size
	end
	if self.loop then
		for i = n - shift + 1, n do
			into[i + shift - n] += signal[i] * size
		end
	end
	return into
end

-- All of them together, each { signal, gain, seconds later }.
function Kit.mix(self: Kit, ...: { any }): Signal
	local out = self:silence()
	for _, part in { ... } do
		self:add(out, part[1], part[2] or 1, part[3])
	end
	return out
end

-- As if it were made in a yard of plates and dust, the same for the whole game: a few early echoes and a short, dark tail.
-- `size` from 0 to 1, `wet` how loud it is to the sound itself.
function Kit.room(self: Kit, signal: Signal, size: number, wet: number): Signal
	local n = self.n
	local out = table.create(n, 0)
	local dark = self:low(signal, 3800 - 1800 * size, 0.6)
	local stretch = 0.45 + 0.85 * size
	-- Early ones: seconds and loudness.
	for _, tap in { { 0.0113, 0.5 }, { 0.0191, -0.42 }, { 0.0297, 0.36 }, { 0.0411, -0.27 }, { 0.0573, 0.2 } } do
		self:add(out, dark, tap[2], tap[1] * stretch)
	end
	-- Then combs, each with a lowpass in its circle.
	local seconds = 0.16 + 0.75 * size
	for _, delay in { 0.0297, 0.0371, 0.0411, 0.0437 } do
		local length = math.floor(delay * stretch * RATE)
		local back = exp2(-9.965784284662087 * length / RATE / seconds)
		local line = table.create(length, 0)
		local at, smooth = 1, 0
		for pass = 1, if self.loop then 2 else 1 do
			for i = 1, n do
				local heard = line[at]
				smooth += (heard - smooth) * 0.42
				line[at] = dark[i] + smooth * back
				at = if at == length then 1 else at + 1
				if pass == 2 or not self.loop then
					out[i] += heard * 0.22
				end
			end
		end
	end
	-- And two that smear it.
	for _, delay in { 0.0067, 0.0021 } do
		local length = math.floor(delay * RATE)
		local line = table.create(length, 0)
		local at = 1
		local smeared = table.create(n, 0)
		for _ = 1, if self.loop then 2 else 1 do
			for i = 1, n do
				local heard = line[at]
				local x = out[i] - 0.6 * heard
				line[at] = x
				smeared[i] = heard + 0.6 * x
				at = if at == length then 1 else at + 1
			end
		end
		out = smeared
	end
	for i = 1, n do
		out[i] = signal[i] + out[i] * wet
	end
	return out
end

-- Its loudest sample is 1. For a layer, before it is mixed.
function Kit.full(_self: Kit, signal: Signal): Signal
	local most = 0
	for i = 1, #signal do
		most = math.max(most, math.abs(signal[i]))
	end
	local out = table.create(#signal, 0)
	if most > 0 then
		for i = 1, #signal do
			out[i] = signal[i] / most
		end
	end
	return out
end

return Kit
