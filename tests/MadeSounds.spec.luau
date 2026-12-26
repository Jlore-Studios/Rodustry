--!strict
-- Rodustry: original file (GPL-3.0).
-- The sounds that tools/sounds/made makes: that each name has one, how long and how loud each is, that none clicks, clips or
-- is silent, that loops close and keep still, and that the bytes are the same each time. And the tools they are measured by.
local assert = require("./assert")
local serde = require("@lune/serde")

local Kit = require("../tools/sounds/made/Kit")
local Master = require("../tools/sounds/made/Master")
local Meter = require("../tools/sounds/made/Meter")
local SoundData = require("../src/core/gen/SoundData")
local Sounds = require("../tools/sounds/made/Sounds")
local Wav = require("../tools/sounds/made/Wav")
local cleared: { string } = require("../tools/sounds/made/cleared") :: any
local hashes: { [string]: string } = require("../tools/sounds/made/hashes") :: any
local lengths: { [string]: number } = require("../tools/sounds/made/lengths") :: any
local pending: { string } = require("../tools/sounds/made/pending") :: any

-- All that is checked of each sound, in one pass over them, for the memory: a sound is an array of up to 1.2 million numbers, and what
-- makes and measures it leaves dozens of such arrays behind. Kept until every test had read them, or made again for each, they came to
-- 4 to 5 GB. So a sound is made once, every check hears it, only what they found stays, and the garbage goes on the way.
--
-- The collector lets a process grow to twice what stays in it, so this has to come first in its own: it is here and not in tests/tools
-- because specs run by name, capitals before small letters. After others, which leave 1.4 GB, it had 5.3 GB.
--
-- A sound is heard as its file is read again: what one hears.
type Check = (name: string, signal: { number }, made: Sounds.Made, file: buffer) -> string?
local checks: { { check: Check, wrong: { string } } } = {}

-- With more in use than `full`, in KB, the garbage goes before anything more is made: FULL, or twice what specs before this one left in
-- its process, since the collector doesn't begin again before that. What has to stay of one sound is under 60 MB.
local FULL = 256 * 1024
local full = FULL

-- Has the collector go through everything, once there is that much. Lune has no call for it, but it works while memory is asked for, and a
-- weak table tells when it has been round.
local function tidy()
	-- What was let go while it was under way may stay until the next time.
	for _ = 1, 2 do
		local seen: { { number }? } = setmetatable({ {} }, { __mode = "v" }) :: any
		local asked = 0
		while gcinfo() > full and seen[1] ~= nil do
			asked += 1
			assert.truthy(asked < 1e7, "the collector never comes round")
			local _ = table.create(16, 0)
		end
	end
end

local heard, fault = false, nil :: any
local function hearAll()
	if not heard then
		heard = true
		local ok, what = pcall(function()
			full = math.max(FULL, 2 * gcinfo())
			for _, name in Sounds.names do
				local made = Sounds.byName[name]
				tidy()
				local file = Wav.write(Sounds.make(name).signal)
				local signal = Wav.read(file)
				for _, one in checks do
					tidy()
					local wrong = one.check(name, signal, made, file)
					if wrong ~= nil then
						table.insert(one.wrong, `{name}: {wrong}`)
					end
				end
			end
		end)
		fault = if ok then nil else what
	end
	-- No test that needs the sounds passes if one of them couldn't be made or checked.
	if fault ~= nil then
		error(fault, 0)
	end
end

-- A check of every sound. What it returns says what is wrong, once all have been heard.
local function each(check: Check): () -> { string }
	local one = { check = check, wrong = {} }
	table.insert(checks, one)
	return function(): { string }
		hearAll()
		return one.wrong
	end
end

local tests = {}

function tests.everyNameHasItsSound()
	local wrong, isPending, known = {}, {}, {}
	for _, list in { pending, cleared } do
		for _, name in list do
			if isPending[name] then
				table.insert(wrong, `{name}, twice`)
			end
			isPending[name] = true
		end
	end
	for _, data in SoundData.sounds do
		known[data.name] = true
		local made = Sounds.byName[data.name] ~= nil
		if made == (isPending[data.name] == true) then
			table.insert(wrong, data.name)
		end
	end
	for _, name in Sounds.names do
		if not known[name] then
			table.insert(wrong, `{name}, which the game doesn't have`)
		end
	end
	for name in isPending do
		if not known[name] then
			table.insert(wrong, `{name}, which the game doesn't have`)
		end
	end
	assert.none(wrong, "neither made nor pending nor cleared, or two of them")
end

local ofLengths = each(function(name, signal, made)
	if math.abs(#signal - made.seconds * Kit.RATE) > 0.5 then
		return `{#signal} samples`
	end
	local whole = made.seconds / lengths[name]
	if made.loop then
		if made.seconds < Sounds.LEAST then
			return `a loop of {made.seconds} s`
		elseif made.entry.seconds == nil and math.abs(whole - math.round(whole)) > 1e-9 then
			return `{whole} times upstream's`
		end
	elseif made.entry.seconds == nil and whole ~= 1 then
		return `{whole} times upstream's`
	elseif made.seconds > lengths[name] then
		return "longer than upstream's"
	end
	return nil
end)
function tests.eachIsAsLongAsItShouldBe()
	assert.none(ofLengths(), "lengths")
end

local ofPeaks = each(function(_, signal)
	local peak = Meter.peak(signal)
	if peak < 0.02 then
		return `its loudest sample is {peak}`
	elseif peak > Master.CEILING then
		return `its loudest sample is {peak}`
	end
	-- No current that doesn't move, against how strong the sound is.
	local mean = math.abs(Meter.mean(signal))
	if mean > 0.002 or mean > peak * 0.01 then
		return `its mean is {mean}`
	end
	return nil
end)
function tests.noneIsSilentOrClipped()
	assert.none(ofPeaks(), "peaks")
end

local ofLoudness = each(function(_, signal, made)
	local entry, family = made.entry, made.family
	local played = Meter.loudness(signal, made.loop) + Kit.decibels(entry.volume)
	if math.abs(played - family.loudness - (entry.over or 0)) > 0.3 then
		return `{played} LUFS as played`
	elseif math.abs(entry.over or 0) > family.within then
		return `{entry.over} dB from its family`
	end
	return nil
end)
function tests.eachIsAsLoudAsItsFamily()
	assert.none(ofLoudness(), "loudness")
end

function tests.explosionsAreOverGunsOverMachinesOverWind()
	local of: { [string]: number } = {}
	for _, part in Sounds.FAMILIES do
		of[part.file] = part.family.loudness
	end
	local order = { "explosions", "heavyGuns", "mediumGuns", "smallGuns", "steps", "machines", "weather" }
	for i = 2, #order do
		if of[order[i]] ~= nil then
			assert.truthy(of[order[i - 1]] > of[order[i]], `{order[i - 1]} over {order[i]}`)
		end
	end
end

local ofClicks = each(function(_, signal, made)
	if made.loop then
		return nil
	end
	local n, peak = #signal, Meter.peak(signal)
	if math.abs(signal[1]) > peak * 0.01 or math.abs(signal[n]) > 0.001 then
		return `it begins at {signal[1]} and ends at {signal[n]}`
	end
	-- It has faded out by itself: the last 20 milliseconds are 40 decibels below the loudest.
	local last = 0
	for i = n - Kit.RATE // 50, n do
		last = math.max(last, math.abs(signal[i]))
	end
	return if last > peak * 0.01 then `it is still at {last / peak} of its loudest at its end` else nil
end)
function tests.noneClicksAtItsEnds()
	assert.none(ofClicks(), "clicks")
end

local ofLoops = each(function(_, signal, made)
	if not made.loop then
		return nil
	end
	-- Where the end meets the beginning, the signal moves and bends no more than it does elsewhere.
	local n = #signal
	local function at(i: number): number
		return signal[(i - 1) % n + 1]
	end
	local move, bend = 0, 0
	for i = 3, n do
		move = math.max(move, math.abs(at(i) - at(i - 1)))
		bend = math.max(bend, math.abs(at(i) - 2 * at(i - 1) + at(i - 2)))
	end
	for i = n + 1, n + 2 do
		if math.abs(at(i) - at(i - 1)) > move or math.abs(at(i) - 2 * at(i - 1) + at(i - 2)) > bend then
			return "a click where it comes round"
		end
	end
	-- Nor is there a gap: the 10 milliseconds around it are no quieter or louder than any others are.
	local window = Kit.RATE // 100
	local function strength(from: number): number
		local sum = 0
		for i = from, from + window - 1 do
			sum += at(i) * at(i)
		end
		return sum
	end
	local least, most = math.huge, 0
	for from = 1, n - window, window // 4 do
		local sum = strength(from)
		least, most = math.min(least, sum), math.max(most, sum)
	end
	for from = n - window + 1, n, window // 4 do
		local sum = strength(from)
		if sum < least * 0.7 or sum > most * 1.4 then
			return "a gap or a knock where it comes round"
		end
	end
	-- And nowhere does it swell or sink so that one waits for it.
	local swing = Meter.swing(signal)
	return if swing > (made.family.swing or 5) then `its loudness goes up and down by {swing} dB` else nil
end)
function tests.loopsClose()
	assert.none(ofLoops(), "loops")
end

local smallGuns: { [string]: any } = require("../tools/sounds/made/families/smallGuns").sounds
local heavyGuns: { [string]: any } = require("../tools/sounds/made/families/heavyGuns").sounds
-- By how low a gun is, and by how long it is heard.
local middles: { [string]: number }, longs: { [string]: number } = {}, {}
local ofGuns = each(function(name, signal, made)
	if smallGuns[name] ~= nil or heavyGuns[name] ~= nil then
		middles[name] = Meter.middle(Kit.new(name, made.seconds, false), signal)
		longs[name] = Meter.heard(signal)
	end
	return nil
end)
function tests.aHeavyGunIsToldFromASmallOne()
	assert.none(ofGuns(), "guns")
	local lowest, longest = math.huge, 0
	for name in smallGuns do
		lowest, longest = math.min(lowest, middles[name]), math.max(longest, longs[name])
	end
	local wrong = {}
	for name in heavyGuns do
		local middle, long = middles[name], longs[name]
		if middle > lowest or long < longest then
			table.insert(wrong, `{name}: around {middle} Hz for {long} s; small ones from {lowest} Hz, to {longest} s`)
		end
	end
	assert.none(wrong, "heavy guns like small ones")
end

local held: { [string]: number } = {}
local ofTones = each(function(name, signal, made)
	if name == "waveSpawn" or not (made.loop or made.file == "journeys") then
		held[name] = Meter.holds(signal)
	end
	return nil
end)
function tests.anAlarmIsToldFromAShot()
	assert.none(ofTones(), "tones")
	-- The horn before a wave holds its tone for longer than anything that shoots or blows up is loud.
	local horn = held.waveSpawn
	assert.truthy(horn > 1.5, `it holds for {horn} s`)
	local wrong = {}
	for _, name in Sounds.names do
		local made = Sounds.byName[name]
		if made.loop or name == "waveSpawn" or made.file == "journeys" then
			continue
		end
		local holds = held[name]
		local most = if string.find(made.file, "Guns") ~= nil then horn / 3 else horn - 0.25
		if holds > most then
			table.insert(wrong, `{name}: it holds for {holds} s, and the horn for {horn}`)
		end
	end
	assert.none(wrong, "like an alarm")
end

-- How loud each is from a phone.
local phones: { [string]: number } = {}
local ofPhones = each(function(name, signal, made)
	phones[name] = Meter.phone(Kit.new(name, made.seconds, made.loop), signal)
	local lost = Meter.loudness(signal, made.loop) - phones[name]
	return if lost > 11 then `{lost} dB quieter there` else nil
end)
function tests.aPhonePlaysThemToo()
	-- Its loudspeaker has no lows. No sound may live by them alone, and a heavy gun has to stay over a small one there.
	assert.none(ofPhones(), "what a phone leaves of them")
	local function mean(sounds: { [string]: any }): number
		local sum, count = 0, 0
		for name in sounds do
			sum += phones[name]
			count += 1
		end
		return sum / count
	end
	local heavy, small = mean(heavyGuns), mean(smallGuns)
	assert.truthy(heavy > small + 2, `heavy guns {heavy} LUFS, small ones {small}`)
end

local ofBytes = each(function(name, _, _, file)
	local hash = serde.hash("sha256", file)
	return if hash ~= hashes[name] then "its bytes changed: lune run tools/sounds/made hashes" else nil
end)
function tests.theBytesAreTheSame()
	assert.none(ofBytes(), "hashes")
	for name in hashes do
		assert.truthy(Sounds.byName[name] ~= nil, `{name} has a hash and no sound`)
	end
	-- And whichever was made before it.
	local again = Sounds.names[1]
	assert.equal(serde.hash("sha256", Wav.write(Sounds.make(again).signal)), hashes[again], again)
end

function tests.theMeterIsTheStandards()
	-- BS.1770: a sine of 997 Hz at full scale in one channel is -3.01 LUFS.
	local kit = Kit.new("sine", 2, false)
	local sine = kit:shaped(kit:tone(997), 0.1)
	assert.near(Meter.loudness(sine, true), -23.01, 0.05, "a loop")
	assert.near(Meter.loudness(sine, false), -23.01, 0.05, "the loudest 400 ms")
	-- And what it weighs: a low tone counts for less, a high one for more (its table's shelf is 4 decibels).
	assert.near(Meter.loudness(kit:shaped(kit:tone(10000), 0.1), true), -20.0 + 0.3, 0.4, "high")
	assert.truthy(Meter.loudness(kit:shaped(kit:tone(40), 0.1), true) < -27, "low")
	-- A tenth of a second of it is a quarter of 400 milliseconds: 6 decibels less.
	local short = kit:shaped(sine, function(seconds: number): number
		return if seconds >= 1 and seconds < 1.1 then 1 else 0
	end)
	assert.near(Meter.loudness(short, false), -29.03, 0.1, "short")
end

function tests.theKitsMathematics()
	for i = -40, 40 do
		local x = i * 0.37
		assert.near(Kit.exp2(x) / 2 ^ x, 1, 1e-13, `2 ^ {x}`)
		assert.near(Kit.sine(x), math.sin(2 * math.pi * x), 1e-13, `the sine of {x} turns`)
		assert.near(Kit.log2(2 ^ x), x, 1e-13, `the logarithm of 2 ^ {x}`)
		local half = (i + 40) / 81 * 0.49
		assert.near(Kit.tangent(half), math.tan(math.pi * half), 1e-11, `the tangent of {half} half turns`)
	end
end

function tests.theCeilingHolds()
	local kit = Kit.new("ceiling", 1, false)
	-- A tone with one spike in it, asked to be louder than there is room for.
	local signal = kit:add(kit:tone(220), kit:strike(0.5), 9)
	local result = Master.finish(kit, signal, -6)
	assert.truthy(Meter.peak(result.signal) <= Master.CEILING, "over the ceiling")
	assert.near(result.loudness, -6, 0.1, "loudness")
	assert.truthy(result.squeezed > 6, "squeezed")
	-- What needs no ceiling only has its size changed.
	local quiet = Master.finish(kit, kit:tone(220), -30)
	assert.equal(quiet.squeezed, 0, "nothing to squeeze")
	assert.near(quiet.loudness, -30, 0.05, "quiet")
end

function tests.aLoopsPartsGoRound()
	-- A filter, a body and the room go on over the seam as if the loop had always run: turned by a third, what comes out is
	-- what went in, turned by a third.
	local kit = Kit.new("round", 1, true)
	local noise = kit:noise()
	local n, third = kit.n, kit.n // 48 * 16
	local turned = table.create(n, 0)
	for i = 1, n do
		turned[i] = noise[(i - 1 + third) % n + 1]
	end
	local function done(signal: { number }): { number }
		return kit:room(kit:ring(kit:low(signal, 700), { { 300, 1, 0.2 } }), 0.4, 0.5)
	end
	local a, b = done(noise), done(turned)
	local worst = 0
	for i = 1, n do
		worst = math.max(worst, math.abs(b[i] - a[(i - 1 + third) % n + 1]))
	end
	assert.truthy(worst < Meter.peak(a) * 1e-4, `off by {worst}`)
	-- And a tone fits in a whole number of times.
	local tone = kit:tone(100.4)
	assert.near(tone[1], 0, 1e-9, "where it begins")
	assert.near(tone[n], Kit.sine(-100 / Kit.RATE), 1e-6, "where it ends")
end

return tests
