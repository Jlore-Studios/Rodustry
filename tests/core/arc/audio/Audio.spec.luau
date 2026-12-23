--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.audio against Java's results in data/upstream/vectors/audio.json: scripts of sounds, music, buses and filters over an
-- engine that notes what it's asked, music's cached files, and the asset loaders. What depends on the clock has a test of
-- its own, by the simulation's.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Application = require("../../../../src/core/arc/Application")
local AssetManager = require("../../../../src/core/arc/assets/AssetManager")
local Audio = require("../../../../src/core/arc/audio/Audio")
local AudioBus = require("../../../../src/core/arc/audio/AudioBus")
local Camera = require("../../../../src/core/arc/graphics/Camera")
local Core = require("../../../../src/core/arc/Core")
local Fi = require("../../../../src/core/arc/files/Fi")
local Filters = require("../../../../src/core/arc/audio/Filters")
local Log = require("../../../../src/core/arc/util/Log")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local MockApplication = require("../../../../src/core/arc/mock/MockApplication")
local MockAudio = require("../../../../src/core/arc/mock/MockAudio")
local MockFiles = require("../../../../src/core/arc/mock/MockFiles")
local MockSettings = require("../../../../src/core/arc/mock/MockSettings")
local Music = require("../../../../src/core/arc/audio/Music")
local MusicLoader = require("../../../../src/core/arc/assets/loaders/MusicLoader")
local Obj = require("../../../../src/core/java/Obj")
local RandomSound = require("../../../../src/core/arc/audio/RandomSound")
local Soloud = require("../../../../src/core/arc/audio/Soloud")
local Sound = require("../../../../src/core/arc/audio/Sound")
local SoundLoader = require("../../../../src/core/arc/assets/loaders/SoundLoader")
local Throwable = require("../../../../src/core/java/Throwable")
local Time = require("../../../../src/core/arc/util/Time")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")

local vectors = json.decode(fs.readFile("data/upstream/vectors/audio.json"))

local scratch = buffer.create(4)
local function float(bits: number): number
	buffer.writeu32(scratch, 0, bits)
	return buffer.readf32(scratch, 0)
end
-- floatToRawIntBits, with every NaN Java's own.
local function bits(x: number): number
	if x ~= x then
		return 0x7fc00000
	end
	buffer.writef32(scratch, 0, x)
	return buffer.readu32(scratch, 0)
end

-- The engine of the vectors' AudioScripts: it notes each call, and its handles and voices count up. In calls, a float is
-- { its value }, so that it's compared as its bits.
local calls: { { any } } = {}
local handles, voices = 0, 0
local valid: { [number]: boolean } = {}
local paused: { [number]: boolean } = {}
local initFails = false
local folder = "\0"

-- The parameters that are floats, by position.
local FLOATS: { [string]: { number } } = {
	biquadSet = { 3, 4 },
	echoSet = { 2, 3, 4 },
	lofiSet = { 2, 3 },
	flangerSet = { 2, 3 },
	waveShaperSet = { 2 },
	bassBoostSet = { 2 },
	robotizeSet = { 2 },
	freeverbSet = { 2, 3, 4, 5 },
	filterFade = { 4, 5 },
	filterSet = { 4 },
	idSeek = { 2 },
	idVolume = { 2 },
	idPan = { 2 },
	idPitch = { 2 },
	sourcePlay = { 2, 3, 4 },
	sourcePlayBus = { 3, 4, 5 },
	sourcePriority = { 2 },
	sourceMinConcurrentInterrupt = { 2 },
}

local function engine(name: string, ...: any): any
	local args = table.pack(...)
	local call: { any } = { name }
	for i = 1, args.n do
		local a = args[i]
		if type(a) == "buffer" then
			a = buffer.len(a)
		elseif type(a) == "string" then
			local at, last = string.find(a, folder, 1, true)
			if at ~= nil then
				a = string.sub(a, 1, at - 1) .. "$" .. string.sub(a, last :: number + 1)
			end
		elseif FLOATS[name] ~= nil and table.find(FLOATS[name], i) then
			a = bits(a)
		end
		call[i + 1] = a
	end
	table.insert(calls, call)
	local first = args[1]
	if name == "init" and initFails then
		error("RuntimeException: no engine", 0)
	elseif string.find(name, "LoadBytes$") and buffer.len(first) == 0 then
		error("RuntimeException: no bytes", 0)
	elseif string.find(name, "LoadFile$") and string.find(first, "bad", 1, true) then
		error("RuntimeException: bad file", 0)
	elseif name == "backendString" then
		return "engine"
	elseif name == "sourcePlay" or name == "sourcePlayBus" then
		voices += 1
		valid[voices] = true
		return voices
	elseif name == "idValid" then
		return valid[first] == true
	elseif name == "idGetPause" then
		return paused[first] == true
	elseif name == "idStop" then
		valid[first] = nil
	elseif name == "idPause" then
		paused[first] = args[2]
	elseif name == "idPosition" then
		return float(bits(first * float(bits(0.3))))
	elseif name == "streamLength" or name == "wavLength" then
		return first / 3
	elseif name == "sourceCount" then
		return first + 5
	elseif string.find(name, "^backend") or name == "version" or name == "activeVoiceCount" then
		return #name
	elseif
		name == "busNew"
		or string.find(name, "Load", 1, true)
		or string.find(name, "^filter") and name ~= "filterFade" and name ~= "filterSet"
	then
		handles += 1
		return handles
	end
	return nil
end

local logged: { string } = {}
local listeners: { any } = {}
local audio: any
local app: any

local function start(fails: boolean, mock: boolean)
	calls, listeners, handles, voices = {}, {}, 0, 0
	table.clear(valid)
	table.clear(paused)
	initFails = fails
	app = setmetatable({}, { __index = MockApplication.new() })
	app.kind = Application.ApplicationType.desktop
	function app.getType(self: any): any
		return self.kind
	end
	function app.addListener(_self: any, listener: any)
		table.insert(listeners, listener)
	end
	local core = Core :: any
	core.app = app
	core.audio = nil
	core.settings = MockSettings.new()
	core.camera = Camera.new()
	core.camera.width = 400
	audio = if mock then MockAudio.new() else Audio.new()
	core.audio = audio
end

-- Runs with the engine above in Soloud, then puts back what start changed.
local function withEngine(run: () -> ())
	local core, soloud = Core :: any, Soloud :: any
	local fields, functions = {}, {}
	for _, name in { "app", "audio", "settings", "camera", "files" } do
		fields[name] = core[name] or false
	end
	for name, f in soloud do
		functions[name] = f
		soloud[name] = function(...: any): any
			return engine(name, ...)
		end
	end
	local logger = Log.logger
	Log.logger = function(level: any, text: string)
		table.insert(logged, `{level.name} {string.match(text, "^[^\n]*")};`)
	end
	local ok, e = pcall(run)
	Log.logger = logger
	for name, f in functions do
		soloud[name] = f
	end
	for name, value in fields do
		core[name] = value or nil
	end
	folder = "\0"
	if not ok then
		error(e, 0)
	end
end

-- Compares lists of lists of plain values, by their text.
local function listed(x: any): string
	if type(x) ~= "table" then
		return tostring(x)
	end
	local parts = {}
	for i, item in x do
		parts[i] = listed(item)
	end
	return "[" .. table.concat(parts, ", ") .. "]"
end
local function same(actual: any, expected: any, label: string?)
	assert.equal(listed(actual), listed(expected), label)
end

local function memory(name: string, size: number): any
	local file: any = Fi.new(name)
	function file.readBytes(_self: any): buffer
		return buffer.create(size)
	end
	return file
end

local sounds: { any }, musics: { any }, buses: { any }, filters: { any }

type Arg = {
	s: any,
	m: any,
	bus: any,
	source: any,
	filter: any,
	i: number,
	n: number,
	a: number,
	b: number,
	c: number,
	x: boolean,
	y: boolean,
}
-- A float result is { value }, for its bits.
local ops: { [string]: (v: Arg) -> any } = {
	play = function(v)
		return v.s:play()
	end,
	playVolume = function(v)
		return v.s:play(v.a)
	end,
	playPan = function(v)
		return v.s:play(v.a, v.b, v.c)
	end,
	playLoop = function(v)
		return v.s:play(v.a, v.b, v.c, v.x)
	end,
	playCheck = function(v)
		return v.s:play(v.a, v.b, v.c, v.x, v.y)
	end,
	playBus = function(v)
		return v.s:play(v.bus)
	end,
	playAll = function(v)
		return v.s:playAudioBus(v.a, v.b, v.c, v.x, v.y, if v.n == 7 then nil else v.bus)
	end,
	loop = function(v)
		return v.s:loop()
	end,
	loopVolume = function(v)
		return v.s:loop(v.a)
	end,
	loopPan = function(v)
		return v.s:loop(v.a, v.b, v.c)
	end,
	at = function(v)
		return v.s:at(float(bits(v.a * 500)), float(bits(v.b * 500)))
	end,
	atPitch = function(v)
		return v.s:at(float(bits(v.a * 500)), float(bits(v.b * 500)), v.c)
	end,
	atVolume = function(v)
		return v.s:at(float(bits(v.a * 500)), float(bits(v.b * 500)), v.c, v.n / 4)
	end,
	atCheck = function(v)
		return v.s:at(float(bits(v.a * 500)), float(bits(v.b * 500)), v.c, v.n / 4, v.x)
	end,
	atBus = function(v)
		return v.s:at(float(bits(v.a * 500)), float(bits(v.b * 500)), v.c, v.n / 4, v.bus)
	end,
	atPos = function(v)
		return v.s:at(Vec2.new(float(bits(v.a * 500)), float(bits(v.b * 500))))
	end,
	atPosPitch = function(v)
		return v.s:at(Vec2.new(float(bits(v.a * 500)), float(bits(v.b * 500))), v.c)
	end,
	atPosVolume = function(v)
		return v.s:at(Vec2.new(float(bits(v.a * 500)), float(bits(v.b * 500))), v.c, v.n / 4)
	end,
	calc = function(v)
		local x, y = float(bits(v.a * 500)), float(bits(v.b * 500))
		return `{bits(v.s:calcPan(x, y))} {bits(v.s:calcVolume(x, y))} {bits(v.s:calcFalloff(x, y))}`
	end,
	setBus = function(v)
		return v.s:setBus(if v.n == 7 then nil else v.bus)
	end,
	interval = function(v)
		return v.s:setMinInterval(if v.x then -1 else 1e15)
	end,
	falloffOffset = function(v)
		return v.s:setFalloffOffset(float(bits(v.a * 100)))
	end,
	length = function(v)
		return { v.s:getLength() }
	end,
	toString = function(v)
		return Obj.toString(v.s) .. " " .. Obj.toString(v.m)
	end,
	isLazy = function(v)
		return `{v.s:isLazy()} {v.bus:isLazy()}`
	end,
	check = function(v)
		return v.s:checkLazyLoad(function()
			table.insert(calls, { "complete" })
		end)
	end,
	load = function(v)
		return v.s:load(memory("sound" .. v.n, v.n))
	end,
	loadStream = function(v)
		return v.s:load(buffer.create(v.n), v.x)
	end,
	loadLazy = function(v)
		return v.s:loadLazy(memory("lazy" .. v.n, v.n))
	end,
	newSound = function(v)
		sounds[v.i % 3 + 1] = if v.x
			then audio:newSound(memory("new" .. v.n, v.n))
			elseif v.y then Sound.createLazy(memory("lazy" .. v.n, v.n))
			else Sound.createStream(memory(if v.n < 3 then "bad" else "stream" .. v.n, v.n))
		sounds[v.i % 3 + 1]:setMinInterval(-1)
	end,
	priority = function(v)
		return v.source:setPriority(v.a)
	end,
	maxConcurrent = function(v)
		return v.source:setMaxConcurrent(v.n)
	end,
	group = function(v)
		return v.source:setConcurrentGroup(v.n)
	end,
	interrupt = function(v)
		return v.source:setMinConcurrentInterrupt(v.a)
	end,
	interruptFraction = function(v)
		return v.source:setMinConcurrentInterruptFraction(v.a, v.b)
	end,
	single = function(v)
		return v.source:setSingleInstance(v.x)
	end,
	sourceFilter = function(v)
		return v.source:setFilter(v.n, v.filter)
	end,
	sourceFilterOff = function(v)
		return v.source:setFilter(nil)
	end,
	count = function(v)
		return v.source:countPlaying()
	end,
	valid = function(v)
		return v.source:valid()
	end,
	stop = function(v)
		return v.source:stop()
	end,
	dispose = function(v)
		return v.source:dispose()
	end,
	after = function(v)
		return v.source:setParamsAfterLoad()
	end,
	audioPlay = function(v)
		return audio:play(v.source, v.a, v.b, v.c, v.x)
	end,
	audioStop = function(v)
		return audio:stop(v.source)
	end,
	audioStopId = function(v)
		return audio:stop(v.n)
	end,
	audioPlaying = function(v)
		return audio:isPlaying(v.n)
	end,
	audioProtect = function(v)
		return audio:protect(v.n, v.x)
	end,
	audioPaused = function(v)
		return audio:setPaused(v.n, v.x)
	end,
	audioLooping = function(v)
		return audio:setLooping(v.n, v.x)
	end,
	audioPitch = function(v)
		return audio:setPitch(v.n, v.a)
	end,
	audioVolume = function(v)
		return audio:setVolume(v.n, v.a)
	end,
	audioSet = function(v)
		return audio:set(v.n, v.a, v.b)
	end,
	audioFade = function(v)
		return audio:fadeFilterParam(v.n, v.i, 1, v.a, v.b)
	end,
	audioParam = function(v)
		return audio:setFilterParam(v.n, v.i, 1, v.a)
	end,
	audioFilter = function(v)
		return audio:setFilter(v.i, v.filter)
	end,
	audioFilterOff = function(v)
		return audio:setFilter(v.i, nil)
	end,
	audioCount = function(v)
		return audio:countPlaying(v.source)
	end,
	audioTotal = function(_v)
		return audio:countTotalPlaying()
	end,
	globals = function(v)
		audio.globalPitch = v.n / 4
		audio.falloff = 1000 + v.n * 5000
		audio.defaultSoundMaxConcurrent = v.i
	end,
	camera = function(v)
		Core.camera.position:set(float(bits(v.n * float(bits(13.7)))), float(bits(v.i * float(bits(-7.3)))))
		Core.camera.width = 100 + v.n * 90
	end,
	update = function(v)
		Core.settings:put("sfxvol", v.n * 14)
		for _, l in listeners do
			l:update()
		end
	end,
	pauseApp = function(_v)
		for _, l in listeners do
			l:pause()
		end
	end,
	resumeApp = function(_v)
		for _, l in listeners do
			l:resume()
		end
	end,
	app = function(v)
		local types = Application.ApplicationType
		app.kind = if v.n < 2 then types.headless elseif v.n < 4 then types.android else types.desktop
	end,
	valid1 = function(v)
		valid[v.n] = v.x
	end,
	musicPlay = function(v)
		return v.m:play()
	end,
	musicPause = function(v)
		return v.m:pause(v.x)
	end,
	musicStop = function(v)
		return v.m:stop()
	end,
	musicPlaying = function(v)
		return v.m:isPlaying()
	end,
	musicLooping = function(v)
		v.m:setLooping(v.x)
		return v.m:isLooping()
	end,
	musicVolume = function(v)
		v.m:setVolume(v.a)
		return { v.m:getVolume() }
	end,
	musicSet = function(v)
		return v.m:set(v.a, v.b)
	end,
	musicPosition = function(v)
		return { v.m:getPosition() }
	end,
	musicSeek = function(v)
		return v.m:setPosition(v.a)
	end,
	musicLength = function(v)
		return { v.m:getLength() }
	end,
	musicLoad = function(v)
		return v.m:load(buffer.create(v.n))
	end,
	musicState = function(v)
		return `{v.m:isPlaying()} {v.m:isLooping()} {bits(v.m:getVolume())}`
	end,
	newMusic = function(v)
		musics[v.i % 2 + 1] = Music.create(Fi.new(if v.n < 3 then "bad" else "music" .. v.n))
	end,
	busPlay = function(v)
		return v.bus:play()
	end,
	busStop = function(v)
		return v.bus:stop()
	end,
	busPlaying = function(v)
		return v.bus:playing()
	end,
	busVolume = function(v)
		return v.bus:setVolume(v.a)
	end,
	busFade = function(v)
		return v.bus:fadeFilterParam(v.n, v.i, v.a, v.b)
	end,
	busParam = function(v)
		return v.bus:setFilterParam(v.n, v.i, v.a)
	end,
	busNew = function(v)
		buses[3] = AudioBus.new()
		return { v.bus:getLength() }
	end,
	filterSet = function(v)
		local arguments: { { number } } = {
			{ v.n, v.a, v.b },
			{ v.a, v.b, v.c },
			{ v.a, v.b },
			{ v.a, v.b },
			{ v.a },
			{ v.a },
			{ v.a, v.n },
			{ v.a, v.b, v.c, v.n },
		}
		return v.filter:set(table.unpack(arguments[v.n % 8 + 1]))
	end,
}

local function message(e: any): string
	return Throwable.toString(Throwable.of(e))
end

local tests: { [string]: () -> () } = {}

tests["sounds, music, buses and filters ask the engine for what Java's do"] = function()
	withEngine(function()
		for i, script in vectors.scripts do
			logged = {}
			start(script.fails, script.mock)
			Mathf.rand:setSeed(script.seed)
			local a, b, c = Sound.new(), Sound.new(), Sound.new()
			for _, sound in { a, b, c } do
				sound:setMinInterval(-1)
			end
			sounds = { a, b, c, RandomSound.new({ a, b, c }), RandomSound.new() }
			musics = { Music.new(), Music.new() }
			buses = { audio.soundBus, audio.musicBus, AudioBus.new() }
			filters = {
				Filters.BiquadFilter.new(),
				Filters.EchoFilter.new(),
				Filters.LofiFilter.new(),
				Filters.FlangerFilter.new(),
				Filters.WaveShaperFilter.new(),
				Filters.BassBoostFilter.new(),
				Filters.RobotizeFilter.new(),
				Filters.FreeverbFilter.new(),
			}
			same({ calls, table.concat(logged), audio:initialized() }, script.made, `script {i}`)
			for j, op in script.ops do
				local at, n = op[2], op[3]
				local where = `script {i}, op {j}, {op[1]} {at} {n}`
				calls, logged = {}, {}
				local v: Arg = {
					s = sounds[at % 5 + 1],
					m = musics[at % 2 + 1],
					bus = buses[n % 3 + 1],
					source = nil,
					filter = filters[n % 8 + 1],
					i = at,
					n = n,
					a = float(op[4]),
					b = float(op[5]),
					c = float(op[6]),
					x = op[7],
					y = op[8],
				}
				v.source = if at % 3 == 0 then v.m elseif at % 3 == 1 then v.s else v.bus
				local ok, out = pcall(ops[op[1]], v)
				if not ok then
					assert.equal(message(out), type(op[9]) == "table" and op[9].error, where)
				else
					local result = if out == nil then json.null elseif type(out) == "table" then bits(out[1]) else out
					assert.equal(result, op[9], where)
				end
				same(calls, op[10], where .. ": calls")
				assert.equal(table.concat(logged), op[11], where .. ": log")
			end
			calls = {}
			audio:dispose()
			same(calls, script.dispose, `script {i}: dispose`)
			assert.equal(audio:initialized(), script.after)
		end
	end)
end

tests["music is copied to the first folder the engine can read it from"] = function()
	withEngine(function()
		local root = Fi.tempDirectory("arcmusic")
		for i, case in vectors.files do
			start(false, false)
			app.kind = Application.ApplicationType[case[3]]
			local files: any = setmetatable({}, { __index = MockFiles.new() })
			function files.cache(_self: any, path: string): any
				return root:child("cache"):child(path)
			end
			function files.absolute(_self: any, path: string): any
				assert.equal(path, "/tmp")
				return root:child("tmp")
			end
			local core = Core :: any
			core.files = files
			Core.settings:setDataDirectory(root:child("data"))
			local file = root:child("in"):child(case[1])
			file:writeString("music of " .. case[1])
			local cached = root:child("data")
				:child("cache")
				:child(`{file:nameWithoutExtension()}__{file:length()}.{file:extension()}`)
			if case[2] == "copy" then
				cached:writeString("MUSIC OF " .. case[1])
			elseif case[2] == "old" then
				cached:writeString("another length")
			end
			calls, logged = {}, {}
			folder = root:file():getCanonicalPath()
			local function hide(text: string): string
				return (string.gsub(text, (string.gsub(folder, "%p", "%%%0")), "$"))
			end
			local music = Music.new()
			local ok, e = pcall(music.load, music, file)
			assert.equal(if ok then music:valid() else hide(message(e)), case[4], `case {i}`)
			assert.equal(audio:newMusic(file):valid(), case[5], `case {i}`)
			same(calls, case[6], `case {i}: calls`)
			assert.equal(hide(table.concat(logged)), case[7], `case {i}: log`)
			local found: { string } = {}
			root:walk(function(f: any)
				table.insert(found, hide(f:file():getAbsolutePath()) .. " " .. f:readString())
			end)
			table.sort(found)
			same(found, case[8], `case {i}: files`)
			root:emptyDirectory()
		end
		root:deleteDirectory()
	end)
end

tests["the default loaders load sounds, into one that's given and with a callback"] = function()
	withEngine(function()
		start(false, false)
		local expected = vectors.loaders
		local m = AssetManager.new(function(name: string): any
			return memory(name, #name - 1)
		end)
		calls, logged = {}, {}
		local into = Sound.new()
		local SoundParameter = SoundLoader.SoundParameter
		m:load("ab", Sound)
		m:load("abc", Sound, SoundParameter.new(into))
		m:load(
			"abcd",
			Sound,
			SoundParameter.new(function(_am: any, file: string, type_: any)
				assert.equal(type_, Sound)
				table.insert(logged, `callback {file};`)
			end)
		)
		m:finishLoading()
		m:load("x", Sound)
		m:finishLoading()
		assert.equal(m:getLoader(Sound):getLoadedSound(), nil)
		m:load("y", Sound, SoundParameter.new(Sound.new()))
		local ok, e = pcall(m.finishLoading, m)
		assert.equal(ok, false)
		local causes = {}
		while e ~= nil do
			table.insert(causes, message(e))
			e = e.cause
		end
		assert.equal(table.concat(causes, " < "), expected[1])
		assert.equal(m:get("abc", Sound) == into, expected[2])
		assert.equal(Obj.toString(m:get("ab", Sound)), expected[3])
		assert.equal(m:get("x", Sound):valid(), expected[4])
		assert.equal(m:isLoaded("y"), expected[5])
		assert.equal(table.concat(logged), expected[6])
		same(calls, expected[7])
	end)
end

tests["music loads into one that's given, whose error is only logged"] = function()
	withEngine(function()
		start(false, false)
		local m = AssetManager.new(Fi.new)
		local music: any = Music.new()
		function music.load(_self: any, file: any)
			error("RuntimeException: bad " .. file:path(), 0)
		end
		logged = {}
		m:load("song", Music, MusicLoader.MusicParameter.new(music))
		m:finishLoading()
		assert.equal(m:get("song"), music)
		assert.equal(table.concat(logged), "err java.lang.RuntimeException: bad song;")
		local loader = m:getLoader(Music)
		assert.equal(loader:getLoadedMusic(), nil)
	end)
end

tests["a sound that loads late keeps the last interruption it was set"] = function()
	withEngine(function()
		start(false, false)
		local sound = Sound.new()
		sound:setMinConcurrentInterruptFraction(0.5, 0.25)
		sound:setMinConcurrentInterrupt(2)
		sound:load(buffer.create(1))
		calls = {}
		sound:setParamsAfterLoad()
		same(calls, {
			{ "sourceMaxConcurrent", sound.handle, 6 },
			{ "sourceMinConcurrentInterrupt", sound.handle, bits(2) },
		})
	end)
end

tests["a random sound with one sound plays it, and one without any doesn't play"] = function()
	withEngine(function()
		start(false, false)
		local sound = Sound.new()
		sound:load(buffer.create(1))
		assert.equal(RandomSound.new({ sound }):play(0.5) > 0, true)
		assert.equal(RandomSound.new():play(0.5), -1)
	end)
end

tests["a sound played again within its interval raises the volume of the voice it has"] = function()
	withEngine(function()
		start(false, false)
		local sound = Sound.new()
		sound:load(buffer.create(1))
		local voice = sound:play(0.5)
		calls = {}
		assert.equal(sound:play(0.25), -1)
		same(calls, {})
		assert.equal(sound:play(0.75), -1)
		-- min(0.5 + 0.75, 0.75 * 1.25)
		same(calls, { { "idVolume", voice, bits(0.9375) }, { "idPan", voice, 0 } })
		assert.equal(sound:play(0.75, 1, 0, false, false), voice + 1)
		-- lastVolume + volume, as a float
		sound:play(float(bits(0.1)), 1, 0, false, false)
		sound:play(float(bits(0.7)))
		assert.equal(sound.lastVolume, float(bits(float(bits(0.1)) + float(bits(0.7)))))
		-- The interval is 16 ms, and still holds at 16.
		sound:setMinInterval(Time.timeSinceMillis(sound.lastTimePlayed))
		assert.equal(sound:play(0.1), -1)
		sound:setMinInterval(Time.timeSinceMillis(sound.lastTimePlayed) - 1)
		assert.equal(sound:play(0.1), voice + 3)
	end)
end

tests["a lazy sound loads and plays where it's first played, once"] = function()
	withEngine(function()
		start(false, false)
		local sound = Sound.createLazy(memory("lazy", 2))
		assert.equal(sound:isLazy(), true)
		calls = {}
		assert.equal(sound:play(0.5, 1, 0, false, false), -1)
		assert.equal(sound:isLazy(), false)
		assert.equal(calls[1][1], "wavLoadBytes")
		assert.equal(calls[#calls][1], "sourcePlayBus")
		local played = 0
		for _, call in calls do
			played += if call[1] == "sourcePlayBus" then 1 else 0
		end
		assert.equal(played, 1)
	end)
end

tests["without an engine, a sound errors by name"] = function()
	local ok, e = pcall(Soloud.busNew)
	assert.equal(ok, false)
	assert.equal(e, "UnsatisfiedLinkError: Soloud.busNew: the host has no sound engine")
end

return tests
