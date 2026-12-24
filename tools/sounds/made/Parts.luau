--!strict
-- Rodustry: original file (GPL-3.0).
-- What the families are built from, so that the game sounds of one piece: one way to make a gun, a blast, a beam, a thud, a
-- crackle. What differs between two guns is what they are told.
--
-- What has a tone is tuned to D minor without its sixth (Parts.NOTE), so that a base of many machines hums a chord.
local Kit = require("./Kit")

type Kit = Kit.Kit
type Signal = Kit.Signal
type Curve = Kit.Curve

local hit, glide, line, times = Kit.hit, Kit.glide, Kit.line, Kit.times

local Parts = {}

-- The notes, in Hz.
Parts.NOTE = {
	D1 = 36.708,
	F1 = 43.654,
	G1 = 48.999,
	A1 = 55,
	C2 = 65.406,
	D2 = 73.416,
	F2 = 87.307,
	G2 = 97.999,
	A2 = 110,
	C3 = 130.813,
	D3 = 146.832,
	E3 = 164.814,
	F3 = 174.614,
	G3 = 195.998,
	A3 = 220,
	C4 = 261.626,
	D4 = 293.665,
	E4 = 329.628,
	F4 = 349.228,
	G4 = 391.995,
	A4 = 440,
	C5 = 523.251,
	D5 = 587.330,
	E5 = 659.255,
	F5 = 698.456,
	G5 = 783.991,
	A5 = 880,
	C6 = 1046.502,
	D6 = 1174.659,
	F6 = 1396.913,
	A6 = 1760,
	D7 = 2349.318,
}

-- A thump: a low tone that falls from one frequency to another in `drop` seconds and is gone after `fall`.
function Parts.thump(kit: Kit, from: number, to: number, drop: number, fall: number, at: number?): Signal
	local start = at or 0
	return kit:shaped(
		kit:tone(glide({ start, from }, { start + drop * 0.35, from * 0.45 + to * 0.55 }, { start + drop, to })),
		hit(0.0015, fall, start)
	)
end

-- A burst of noise as loud as a tone, whose highs go first: from below one frequency to below another in `drop` seconds.
function Parts.burst(
	kit: Kit,
	from: number,
	to: number,
	drop: number,
	fall: number,
	at: number?,
	attack: number?
): Signal
	local start = at or 0
	return kit:full(
		kit:shaped(
			kit:low(kit:noise(), glide({ start, from }, { start + drop, to }), 0.8),
			hit(attack or 0.0008, fall, start)
		)
	)
end

-- A body (Kit.body): what it is, its lowest tone, how many seconds that rings, how dull it is.
export type Body = { of: string, tone: number, rings: number, dull: number }

local function tonesOf(kit: Kit, body: Body): { { number } }
	return kit:body(body.of, body.tone, body.rings, body.dull)
end

export type Gun = {
	-- The charge: noise that falls from one frequency to another in so many seconds, and is gone after so many.
	burst: { number },
	-- The recoil: a tone that does the same.
	thump: { number },
	-- How heavy it is: how loud the recoil is to the charge.
	weight: number,
	-- The barrel, and how loud it rings.
	barrel: Body?,
	ringing: number?,
	-- The bolt that goes back: how many seconds later, at what frequency, how loud.
	bolt: { number }?,
	-- What rolls away after it, and until when: only a great gun's shot does.
	tail: number?,
	-- How hard it is pushed together, 1 to 6.
	drive: number?,
	-- The yard around it: size and loudness.
	room: { number }?,
	-- Nothing above this many Hz.
	top: number?,
}

function Parts.gun(kit: Kit, gun: Gun): Signal
	local burst, thump = gun.burst, gun.thump
	local out = kit:mix(
		{ Parts.burst(kit, burst[1], burst[2], burst[3], burst[4]), 0.85 },
		{ Parts.thump(kit, thump[1], thump[2], thump[3], thump[4]), gun.weight * 0.72 },
		-- Its chest: what is left of a great gun in a small loudspeaker, which has no thump.
		{
			kit:full(
				kit:shaped(
					kit:band(kit:noise(), glide({ 0, 640 }, { burst[3] * 1.5, 300 }), 0.9),
					hit(0.0015, burst[4] * 1.15)
				)
			),
			gun.weight * 0.62,
		}
	)
	local barrel = gun.barrel
	if barrel ~= nil then
		local tones = tonesOf(kit, barrel)
		kit:add(out, kit:ring(kit:strike(0, 0.004), tones), gun.ringing or 0.3)
	end
	out = kit:driven(out, gun.drive or 2)
	if gun.tail ~= nil then
		local far = kit:low(kit:noise(), glide({ 0, 800 }, { gun.tail * 0.5, 260 }), 0.7)
		kit:add(out, kit:full(kit:shaped(far, hit(0.015, gun.tail))), 0.55)
	end
	local bolt = gun.bolt
	if bolt ~= nil then
		local tones = kit:body("plate", bolt[2], 0.05, 0.75)
		kit:add(out, kit:ring(kit:strike(bolt[1], 0.002), tones), bolt[3])
		kit:add(out, kit:ring(kit:strike(bolt[1] * 1.55, 0.002), tones), bolt[3] * 0.6)
	end
	if gun.top ~= nil then
		out = kit:low(out, gun.top, 0.6)
	end
	local room = gun.room or { 0.15, 0.35 }
	return kit:room(out, room[1], room[2])
end

export type Blast = {
	-- From 0, a shell, to 1, a reactor.
	size: number,
	-- Seconds until it is gone.
	fall: number,
	-- How much of the rest there is, each 1 if not said: the crack at the start, the ground's tone, what comes down after.
	crack: number?,
	ground: number?,
	debris: number?,
	-- What comes down: a kind of body and its frequency.
	of: string?,
	pitch: number?,
	-- Seconds until it is at its loudest.
	attack: number?,
}

function Parts.blast(kit: Kit, blast: Blast): Signal
	local size, fall = blast.size, blast.fall
	local function by(small: number, large: number): number
		return small * Kit.exp2(Kit.log2(large / small) * size)
	end
	local attack = blast.attack or by(0.0012, 0.006)
	-- The fire: a wall of noise that closes.
	local fire = kit:full(
		kit:shaped(
			kit:low(
				kit:noise(),
				glide(
					{ 0, by(4200, 3000) },
					{ fall * 0.12, by(1700, 1200) },
					{ fall * 0.5, by(420, 230) },
					{ fall, by(160, 70) }
				),
				0.7
			),
			hit(attack, fall * 0.85)
		)
	)
	-- It isn't even: it rolls.
	local roll = kit:low(kit:noise(), by(26, 9), 0.7)
	local rolled = kit:silence()
	local strength = by(1.2, 2.6)
	for i = 1, kit.n do
		rolled[i] = fire[i] * (1 + Kit.soft(roll[i] * by(18, 40)) * 0.24 * strength)
	end
	local out = kit:mix({ rolled, 0.95 }, {
		Parts.thump(kit, by(170, 95), by(52, 27), by(0.1, 0.35), fall * by(0.45, 0.6)),
		by(0.6, 0.95) * (blast.ground or 1),
	}, {
		kit:full(kit:shaped(kit:band(kit:noise(), by(2400, 1500), 0.6), hit(0.0006, by(0.045, 0.12)))),
		by(0.45, 0.55) * (blast.crack or 1),
	})
	-- What rolls away over the ground, and is there longest.
	local far = kit:shaped(kit:low(kit:noise(), by(420, 130), 0.8), hit(by(0.01, 0.06), fall * 1.35))
	kit:add(out, kit:full(far), by(0.2, 0.6))
	out = kit:driven(out, by(2.2, 3.6))
	local debris = (blast.debris or 1)
	if debris > 0 then
		-- Pieces, fewer and fewer, no two alike: each kind of them rings a little, somewhere else.
		local rate = by(300, 480) / 7
		local count = glide({ 0, rate }, { fall * 0.25, rate * 0.5 }, { fall * 0.9, 1.2 })
		local shape = line(
			{ 0, 0 },
			{ fall * 0.06, 0.5 },
			{ fall * 0.18, 1 },
			{ fall * 0.55, 0.45 },
			{ fall * 0.95, 0 }
		)
		local pitch = blast.pitch or by(900, 420)
		local rung = kit:silence()
		for _ = 1, 7 do
			local own = pitch * Kit.exp2(kit:random(-0.9, 1.3))
			local tones = kit:body(blast.of or "stone", own, by(0.018, 0.04), 0.75)
			kit:add(rung, kit:ring(kit:shaped(kit:specks(count), shape), tones), 1)
		end
		kit:add(out, kit:low(rung, 3600, 0.6), 0.5 * debris)
	end
	return kit:room(out, 0.2 + 0.75 * size, 0.3 + 0.25 * size)
end

-- What electricity does: bursts of needles that jump about, and the hum they ride on. `rate` is how many bursts there are a
-- second, `tone` where they are, in Hz.
function Parts.crackle(kit: Kit, rate: number, tone: Curve, burst: number): Signal
	local starts = kit:specks(rate)
	-- Each start opens a gate that falls shut.
	local shut = Kit.exp2(-9.965784284662087 / (burst * Kit.RATE))
	local open = 0
	local gates = kit:silence()
	for _ = 1, if kit.loop then 2 else 1 do
		for i = 1, kit.n do
			open = math.max(open * shut, math.min(math.abs(starts[i]) * 1.5, 1))
			gates[i] = open
		end
	end
	local needles = kit:specks(2600)
	return kit:product(kit:band(needles, tone, 1.1), gates)
end

-- A shot of light: a tone that falls fast, with a second beside it, and a hiss.
export type Laser = {
	-- From one frequency to another in so many seconds, gone after so many.
	tone: { number },
	-- The metal in it: another tone's ratio, and how far it pushes.
	ratio: number,
	index: number,
	-- How loud the hiss is, and where it begins, in Hz.
	hiss: number,
	from: number,
	-- The recoil, as a gun's, and how loud.
	thump: { number }?,
	weight: number?,
	top: number?,
	room: { number }?,
	attack: number?,
	drive: number?,
}

function Parts.laser(kit: Kit, laser: Laser): Signal
	local tone = laser.tone
	local fall = glide({ 0, tone[1] }, { tone[3] * 0.4, math.sqrt(tone[1] * tone[2]) * 0.9 }, { tone[3], tone[2] })
	local attack = laser.attack or 0.0015
	local push = times(hit(0.0005, tone[4] * 0.8), laser.index)
	local out = kit:mix(
		{ kit:shaped(kit:fm(fall, laser.ratio, push), hit(attack, tone[4])), 0.6 },
		{ kit:shaped(kit:fm(times(fall, 1.007), laser.ratio, push, 0.3), hit(attack, tone[4] * 0.9)), 0.45 },
		{
			kit:shaped(
				kit:band(kit:noise(), glide({ 0, laser.from }, { tone[3], laser.from * 0.3 }), 0.8),
				hit(attack, tone[4] * 0.55)
			),
			laser.hiss,
		}
	)
	local thump = laser.thump
	if thump ~= nil then
		kit:add(out, Parts.thump(kit, thump[1], thump[2], thump[3], thump[4]), laser.weight or 1)
	end
	out = kit:low(kit:driven(out, laser.drive or 1.6), laser.top or 6000, 0.6)
	local room = laser.room or { 0.2, 0.3 }
	return kit:room(out, room[1], room[2])
end

-- What gathers before a great shot: a tone that climbs, a second that beats against it faster and faster, and air drawn in.
-- It is at its height after `peak` seconds, when the shot leaves, and gives way to it.
export type Charge = {
	from: number,
	to: number,
	peak: number,
	-- How much is metal, and how much is air.
	index: number,
	air: number,
	top: number?,
}

function Parts.charge(kit: Kit, charge: Charge): Signal
	local peak = charge.peak
	local rise = glide({ 0, charge.from }, { peak * 0.6, charge.from * 0.6 + charge.to * 0.4 }, { peak, charge.to })
	local shape = glide(
		{ 0, 0.03 },
		{ peak * 0.5, 0.25 },
		{ peak * 0.96, 1 },
		{ peak + 0.06, 0.12 },
		{ peak + 0.35, 0.001 }
	)
	local out = kit:mix(
		{ kit:shaped(kit:fm(rise, 1.5, glide({ 0, 0.15 }, { peak, charge.index })), shape), 0.5 },
		{ kit:shaped(kit:tone(times(rise, glide({ 0, 1.004 }, { peak, 1.03 })), "triangle"), shape), 0.4 },
		{ kit:shaped(kit:tone(times(rise, 0.5), "sine"), shape), 0.45 },
		{
			kit:full(kit:shaped(kit:band(kit:noise(), times(rise, 3.2), 1.2), shape)),
			charge.air,
		}
	)
	local heard = kit:room(kit:low(kit:driven(out, 1.5), charge.top or 3800, 0.6), 0.35, 0.35)
	-- What is left of it doesn't outlive its file.
	return kit:shaped(heard, line({ kit.seconds - 0.1, 1 }, { kit.seconds - 0.022, 0 }))
end

-- A beam, as long as it burns: low saws that lean on each other, and a hiss that is never still. For loops.
export type Beam = {
	-- Its lowest tone, and which overtones of it there are, each { ratio, loudness }.
	tone: number,
	over: { { number } },
	-- How far the saws are opened, in Hz, and how much that moves, in octaves.
	open: number,
	moves: number,
	-- The hiss: where, how loud.
	hiss: number,
	hissing: number,
	-- What burns below: up to which Hz, how loud.
	burn: number,
	burning: number,
	drive: number?,
	top: number?,
}

function Parts.beam(kit: Kit, beam: Beam): Signal
	local slow, quick = kit:life(1, 5), kit:life(6, 23)
	local saws = kit:silence()
	for _, over in beam.over do
		for _, lean in { 0.996, 1.0045 } do
			kit:add(saws, kit:tone(beam.tone * over[1] * lean, "saw", kit:random(0, 1)), over[2] * 0.5)
		end
	end
	local opened = kit:low(saws, Kit.waver(beam.open, beam.moves, slow), 1.1)
	local hiss = kit:shaped(
		kit:band(kit:noise(), Kit.waver(beam.hiss, 0.25, slow), 0.9),
		function(seconds: number): number
			return 0.8 + 0.2 * quick(seconds)
		end
	)
	local out = kit:mix(
		{ opened, 0.6 },
		{ kit:full(hiss), beam.hissing },
		{ kit:full(kit:low(kit:noise(), beam.burn, 0.9)), beam.burning }
	)
	return kit:low(kit:driven(out, beam.drive or 1.8), beam.top or 4200, 0.6)
end

-- A rail that throws: all of its current at once, a crack, and the rails that ring on and sink.
export type Rail = {
	-- The ringing: from one tone to another, in seconds, gone after.
	ring: { number },
	thump: { number },
	crack: number,
	fall: number,
	room: { number },
}

function Parts.rail(kit: Kit, rail: Rail): Signal
	local ring, fall = rail.ring, rail.fall
	local sink = glide({ 0, ring[1] }, { ring[3], ring[2] })
	local out = kit:mix(
		{ Parts.burst(kit, 6000, 500, 0.12, fall * 0.65), rail.crack },
		{ Parts.thump(kit, rail.thump[1], rail.thump[2], rail.thump[3], rail.thump[4]), 0.85 },
		{ kit:shaped(kit:fm(sink, 1.41, times(hit(0.001, ring[4]), 3)), hit(0.002, ring[4])), 0.28 },
		{ kit:shaped(kit:fm(times(sink, 2.02), 0.5, 1.2), hit(0.002, ring[4] * 0.7)), 0.14 },
		{ kit:full(kit:shaped(kit:low(kit:noise(), 240, 0.8), hit(0.02, fall * 1.2))), 0.4 }
	)
	return kit:room(kit:low(kit:driven(out, 2.8), 5200, 0.6), rail.room[1], rail.room[2])
end

-- A rocket that leaves: a pop, then a rush that opens and closes as it goes away.
export type Rocket = {
	pop: number,
	-- The rush: where it begins, is highest and ends, in Hz; when it is loudest, and when it is gone.
	rush: { number },
	peak: number,
	fall: number,
	-- How deep its burning is, and how loud.
	burn: number,
	roar: number,
	top: number?,
	room: { number }?,
}

function Parts.rocket(kit: Kit, rocket: Rocket): Signal
	local rush, peak, fall = rocket.rush, rocket.peak, rocket.fall
	local shape = glide({ 0, 0.05 }, { peak, 1 }, { peak + (fall - peak) * 0.4, 0.25 }, { fall, 0.001 })
	local flutter = kit:low(kit:noise(), 34, 0.8)
	local wind = kit:band(kit:noise(), glide({ 0, rush[1] }, { peak, rush[2] }, { fall, rush[3] }), 0.55)
	for i = 1, kit.n do
		wind[i] *= 1 + Kit.soft(flutter[i] * 14) * 0.35
	end
	local out = kit:mix(
		{ kit:full(kit:shaped(wind, shape)), 0.8 },
		{ kit:full(kit:shaped(kit:low(kit:noise(), rocket.burn, 1.1), shape)), rocket.roar * 0.6 },
		{ Parts.burst(kit, 1900, 260, 0.05, 0.12), rocket.pop },
		{ Parts.thump(kit, 210, 75, 0.05, 0.13), rocket.pop }
	)
	out = kit:low(kit:driven(out, 1.8), rocket.top or 5200, 0.6)
	local room = rocket.room or { 0.3, 0.35 }
	return kit:room(out, room[1], room[2])
end

-- Something heavy that touches down: a knock on the ground, and a body that answers.
export type Knock = {
	-- A tone that falls: from, to, seconds, gone after.
	thump: { number },
	-- What it is made of, and how loud that rings.
	body: Body,
	ringing: number,
	-- How long the touch is, in seconds: longer is softer.
	touch: number,
	-- Dust and gravel: how loud, and until when.
	dust: number?,
	settle: number?,
	top: number?,
	at: number?,
}

function Parts.knock(kit: Kit, knock: Knock): Signal
	local thump, body, at = knock.thump, knock.body, knock.at or 0
	local out = kit:mix(
		{ Parts.thump(kit, thump[1], thump[2], thump[3], thump[4], at), 0.62 },
		{ kit:ring(kit:strike(at, knock.touch), tonesOf(kit, body)), knock.ringing }
	)
	local dust = knock.dust
	if dust ~= nil and dust > 0 then
		local settle = knock.settle or 0.15
		local grit = kit:band(kit:specks(glide({ at, 1800 }, { at + settle, 60 })), 1500, 0.7)
		kit:add(out, kit:full(kit:shaped(grit, hit(0.004, settle * 1.4, at))), dust * 0.5)
		kit:add(out, Parts.burst(kit, 1300, 300, settle, settle, at, 0.004), dust * 0.35)
	end
	return kit:low(out, knock.top or 4500, 0.6)
end

-- A tone with overtones, each quieter by `dull`, that lean a little away from where they should be: a motor, a transformer.
-- It is for loops. `sway` is how much each comes and goes.
function Parts.hum(kit: Kit, frequency: number, overtones: { number }, sway: number): Signal
	local out = kit:silence()
	for i, size in overtones do
		if size == 0 then
			continue
		end
		local tone = kit:tone(frequency * i * kit:random(0.9985, 1.0015), "sine", kit:random(0, 1))
		local slow = kit:life(1, 4)
		kit:add(
			out,
			kit:shaped(tone, function(seconds: number): number
				return 1 + sway * slow(seconds)
			end),
			size
		)
	end
	return out
end

-- A machine that runs, for loops: a hum, air that moves, a rumble, and small things that touch in it. Its turning is felt more
-- than heard: it never keeps quite the same time.
export type Works = {
	-- The motor's tone, the loudness of its overtones, and how loud all of it is.
	hum: { number },
	over: { number },
	-- Air: where, how far that moves in octaves, how wide (q), how loud.
	air: { number },
	-- What is under it: up to which Hz, how loud.
	low: { number },
	-- What touches: how often a second, how loud, and what of.
	grains: { number }?,
	body: Body?,
	-- Turns a second, and how much of the air and the grains goes with them.
	turn: { number }?,
	drive: number?,
	top: number?,
}

function Parts.works(kit: Kit, works: Works): Signal
	local air, low = works.air, works.low
	local slow, quick = kit:life(1, 5), kit:life(3, 13)
	local rate = works.turn or { 1, 0 }
	local deep = rate[2]
	local wheel = kit:turns(rate[1])
	local late = 0.12 / rate[1]
	local function turning(seconds: number): number
		return 1 - deep + deep * wheel(seconds + late * quick(seconds)) * (0.75 + 0.25 * slow(seconds))
	end
	local wind = kit:shaped(
		kit:band(kit:noise(), Kit.waver(air[1], air[2], slow), air[3]),
		function(seconds: number): number
			return turning(seconds) * (0.85 + 0.15 * quick(seconds))
		end
	)
	local out = kit:mix(
		{ kit:full(Parts.hum(kit, works.hum[1], works.over, 0.3)), works.hum[2] },
		{ kit:full(wind), air[4] },
		{ kit:full(kit:low(kit:noise(), low[1], 0.8)), low[2] }
	)
	local grains, body = works.grains, works.body
	if grains ~= nil and body ~= nil then
		local touches = kit:low(kit:shaped(kit:specks(grains[1]), turning), 2600, 0.6)
		kit:add(out, kit:full(kit:ring(touches, tonesOf(kit, body))), grains[2])
	end
	return kit:low(kit:driven(out, works.drive or 1.4), works.top or 2200, 0.6)
end

-- Bubbles: short tones that rise, each its own size, so many a second between two frequencies and as long as they say, in
-- seconds. They go round in a loop.
function Parts.bubbles(
	kit: Kit,
	rate: number,
	lowest: number,
	highest: number,
	shortest: number,
	longest: number
): Signal
	local out = kit:silence()
	local n = kit.n
	local octaves = Kit.log2(highest / lowest)
	for _ = 1, math.max(math.floor(rate * kit.seconds + 0.5), 1) do
		local from = math.floor(kit:random(0, n))
		local tone = lowest * Kit.exp2(octaves * kit:random(0, 1))
		local long = math.floor(kit:random(shortest, longest) * Kit.RATE)
		local size = kit:random(0.25, 1)
		size *= size
		local turns = 0
		for i = 0, long - 1 do
			if from + i >= n and not kit.loop then
				break
			end
			local t = i / long
			turns += tone * (1 + 0.7 * t * t) / Kit.RATE
			local up, down = math.min(t * 6, 1), 1 - t
			local at = (from + i) % n + 1
			out[at] += Kit.sine(turns) * size * up * down * down
		end
	end
	return out
end

return Parts
