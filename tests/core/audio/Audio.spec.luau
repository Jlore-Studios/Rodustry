--!strict
-- Rodustry: original file (GPL-3.0).
-- mindustry.audio, Sounds and Musics against upstream's own (tools/extract/VectorsAudio.java, sounds.json): the ids, the
-- priorities, and a long random script of what a client's SoundControl and SoundLoops do, over an engine that notes what
-- it's asked.
local assert = require("../../assert")
local Audio = require("../../../src/core/arc/audio/Audio")
local Core: any = require("../../../src/core/arc/Core")
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType")
local fs = require("@lune/fs")
local FileTree: any = require("../../../src/core/core/FileTree")
local GameState = require("../../../src/core/core/GameState")
local json = require("../../../tools/json")
local keep = require("../../keep")
local Mathf = require("../../../src/core/arc/math/Mathf")
local MockApplication = require("../../../src/core/arc/mock/MockApplication")
local MockSettings = require("../../../src/core/arc/mock/MockSettings")
local Log = require("../../../src/core/arc/util/Log")
local Music = require("../../../src/core/arc/audio/Music")
local MusicContainer = require("../../../src/core/audio/MusicContainer")
local Musics = require("../../../src/core/gen/Musics")
local Rand = require("../../../src/core/arc/math/Rand")
local Seq = require("../../../src/core/arc/struct/Seq")
local Soloud: any = require("../../../src/core/arc/audio/Soloud")
local Sound = require("../../../src/core/arc/audio/Sound")
local SoundControl: any = require("../../../src/core/audio/SoundControl")
local SoundData = require("../../../src/core/gen/SoundData")
local SoundLoop = require("../../../src/core/audio/SoundLoop")
local SoundPriority = require("../../../src/core/audio/SoundPriority")
local Sounds = require("../../../src/core/gen/Sounds")
local SpawnGroup: any = require("../../../src/core/game/SpawnGroup")
local StatusEffects: any = require("../../../src/core/content/StatusEffects")
local Team = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

local vectors = json.decode(fs.readFile("data/upstream/vectors/sounds.json"))

local scratch = buffer.create(4)

local function f(x: number): string
	if x ~= x then
		return "nan"
	end
	buffer.writef32(scratch, 0, x)
	return string.format("%08x", buffer.readu32(scratch, 0))
end

local function float(text: string): number
	buffer.writeu32(scratch, 0, tonumber(text, 16) :: number)
	return buffer.readf32(scratch, 0)
end

-- A module's sounds or music, by name.
local function fields(module: any): { string }
	local out: { string } = {}
	for name, value in module do
		if type(value) == "table" then
			table.insert(out, name)
		end
	end
	table.sort(out)
	return out
end

-- The engine: it notes each call, and its handles and voices count up.
local calls: { string } = {}
local valid: { [number]: boolean } = {}
local handles, voices = 0, 0
-- The parameters that are floats, by position.
local FLOATS: { [string]: { [number]: boolean } } = {
	biquadSet = { [3] = true, [4] = true },
	filterFade = { [4] = true, [5] = true },
	filterSet = { [4] = true },
	idVolume = { [2] = true },
	idPan = { [2] = true, [3] = true },
	idPitch = { [2] = true },
	sourcePlay = {},
	sourcePlayBus = { [3] = true, [4] = true, [5] = true },
	sourcePriority = { [2] = true },
	sourceMinConcurrentInterrupt = { [2] = true },
}

local function note(name: string, ...: any): string
	local line = { name }
	for i = 1, select("#", ...) do
		local v = select(i, ...)
		table.insert(line, if FLOATS[name] ~= nil and FLOATS[name][i] then f(v) else tostring(v))
	end
	return table.concat(line, " ")
end

local ANSWERS: { [string]: any } = {
	backendString = "engine",
	streamLength = 2,
	wavLength = 2,
	sourceCount = 0,
	idPosition = 0,
	version = 1,
	activeVoiceCount = 1,
	backendId = 1,
	backendChannels = 1,
	backendSamplerate = 1,
	backendBufferSize = 1,
}

local engine = setmetatable({}, {
	__index = function(_: any, name: string): any
		return function(...: any): any
			if name == "idValid" then
				return valid[...] == true
			elseif name == "idGetPause" or name == "idGetLooping" then
				return false
			end
			local line = note(name, ...)
			if name == "sourcePlay" or name == "sourcePlayBus" then
				voices += 1
				valid[voices] = true
				table.insert(calls, `{line} -> {voices}`)
				return voices
			end
			table.insert(calls, line)
			if name == "idStop" then
				valid[...] = nil
			end
			if name == "busNew" or string.find(name, "^filter[A-Z]") ~= nil then
				if name ~= "filterFade" and name ~= "filterSet" then
					handles += 1
					return handles
				end
			end
			return ANSWERS[name]
		end
	end,
})

local names: { [any]: string } = {}

local function name(o: any): string
	return if o == nil then "null" else names[o] or "?"
end

-- The game that the script plays: enough of a client for SoundControl.
local function play(run: (control: any, script: { [string]: any }) -> ())
	local vars, core, soloud = table.clone(Vars), table.clone(Core), table.clone(Soloud)
	local delta, rand, level = Time.delta, Mathf.rand, Log.level
	local time, internal = Time.time, Time.getInternalTime()
	Time.time = 0
	Time.setInternalTime(0)
	Log.level = Log.LogLevel.none
	local kept: { [any]: any } = {}
	for _, module: any in { Sounds, Musics } do
		for _, field in fields(module) do
			kept[module[field]] = table.clone(module[field])
		end
	end
	for key in table.clone(Soloud) do
		Soloud[key] = nil
	end
	setmetatable(Soloud, getmetatable(engine :: any))
	table.clear(calls)
	table.clear(valid)
	table.clear(names)
	handles, voices = 0, 0

	local dropListeners: () -> () = function() end
	local ok, err = pcall(function()
		local script: { [string]: any } = { posted = {} }
		Core.settings = MockSettings.new()
		Core.app = MockApplication.new()
		Core.app.isHeadless = function()
			return false
		end
		Core.app.addListener = function() end
		Core.app.post = function(_: any, action: () -> ())
			table.insert(script.posted, action)
		end
		Core.settings:put("musicvol", 60)
		Core.settings:put("sfxvol", 80)
		Core.settings:put("ambientvol", 70)
		Core.camera = { position = Vec2.new(), width = 400, height = 300 }
		Core.audio = Audio.new()
		Core.audio.sfxVolume = float("3f4ccccd")
		Time.clear()
		script.delta = 1
		Time.setDeltaProvider(function()
			return script.delta
		end)

		for _, module: any in { Sounds, Musics } do
			for _, field in fields(module) do
				local o = module[field]
				names[o] = field
				if field ~= "none" and field ~= "unset" then
					handles += 1
					o.handle = handles
				end
				-- Java's are made once there is a bus.
				if module == Sounds then
					o:setBus(Core.audio.soundBus)
					-- How soon one can sound again goes by the machine's clock in Java.
					o:setMinInterval(-1)
				end
			end
		end
		local paths: { [any]: string } = {}
		for _, data in SoundData.sounds do
			paths[Sounds[data.name]] = data.path
		end
		local files: { [string]: any } =
			{ ["music/game4.ogg"] = Musics.game4, ["land.mp3"] = Musics.land, fine = Musics.fine }
		Core.assets = {
			-- No content is loaded through it.
			getLoader = function(): any
				return nil
			end,
			getAll = function(_: any, _type: any, out: any)
				for _, data in SoundData.sounds do
					out:add(Sounds[data.name])
				end
				return out
			end,
			getAssetFileName = function(_: any, asset: any)
				return paths[asset]
			end,
			getOrNull = function(_: any, file: string)
				return files[file]
			end,
		}

		Vars.init()
		Vars.headless = false
		Vars.content:createBaseContent()
		Vars.state = GameState.new()
		script.dialog, script.planet, script.editor = false, false, false
		Core.scene = {
			hasDialog = function()
				return script.dialog
			end,
		}
		Vars.ui = {
			planet = {
				isShown = function()
					return script.planet
				end,
				state = { planet = { launchMusic = Musics.launch } },
			},
			editor = {
				isShown = function()
					return script.editor
				end,
			},
		}
		Vars.player = { team = Team.sharded }

		Mathf.rand = Rand.new(21)
		dropListeners = Events.collect(function()
			Vars.control = { sound = SoundControl.new() }
		end)
		-- The loops by their sounds' names, as VectorsAudio.ByName takes them: a map's own order is by identity hash.
		local loops: any = Vars.control.sound.sounds
		loops.each = function(self: any, cons: (any, any) -> ())
			local sounds = {}
			for _, sound in self:keys() do
				table.insert(sounds, sound)
			end
			table.sort(sounds, function(x, y)
				return name(x) < name(y)
			end)
			for _, sound in sounds do
				cons(sound, self:get(sound))
			end
		end
		run(Vars.control.sound, script)
	end)

	dropListeners()
	setmetatable(Soloud, nil)
	for key, value in soloud do
		Soloud[key] = value
	end
	for o, was in kept do
		for key in table.clone(o) do
			o[key] = was[key]
		end
		for key, value in was do
			o[key] = value
		end
	end
	for key in table.clone(Core) do
		Core[key] = core[key]
	end
	for key in table.clone(Vars) do
		Vars[key] = vars[key]
	end
	for key, value in vars do
		Vars[key] = value
	end
	SoundPriority.lastGroup = 1
	Mathf.rand, Log.level = rand, level
	Time.clear()
	Time.delta, Time.time = delta, time
	Time.setInternalTime(internal)
	if not ok then
		error(err, 0)
	end
end

local DATA = { "volume", "pitch", "total", "sumX", "sumY", "curVolume", "totalVolume" }

-- VectorsAudio.java's step(): what this step's calls and SoundControl's state read as.
local function held(control: any): { string }
	local out = {
		`{name(control:getCurrent())} {f(control.fade)} {control.silenced} {name(control.lastRandomPlayed)} {control:isPlaying()} {string.format(
			"%08x",
			(select(2, Mathf.rand:getState(0)))
		)}`,
	}
	table.sort(calls)
	local i = 1
	while i <= #calls do
		local n = 1
		while calls[i + n] == calls[i] do
			n += 1
		end
		table.insert(out, calls[i] .. (if n > 1 then ` x{n}` else ""))
		i += n
	end
	table.clear(calls)
	local loops: { string } = {}
	control.sounds:each(function(sound: any, data: any)
		local t = { name(sound) }
		for _, field in DATA do
			table.insert(t, f(data[field]))
		end
		table.insert(t, tostring(data.soundID))
		table.insert(loops, table.concat(t, " "))
	end)
	table.sort(loops)
	return table.move(loops, 1, #loops, #out + 1, out)
end

local function bool(text: string): boolean
	return text == "true"
end

return keep({}, {
	["each sound has upstream's id, and each file's name its music"] = function()
		local ids: { string } = {}
		for _, field in fields(Sounds) do
			table.insert(ids, `{field} {Sounds.getSoundId(Sounds[field])}`)
		end
		assert.equal(ids, vectors.ids)
		assert.equal(fields(Musics), vectors.musics)
	end,

	["an id gives its sound once that has loaded, and a mod's can be registered"] = function()
		local core, was = Core.assets, table.clone(Sounds)
		local loaded: { [string]: any } = {}
		Core.assets = {
			load = function(_: any, path: string)
				loaded[path] = {}
				return loaded[path]
			end,
		}
		local ok, err = pcall(function()
			assert.equal(Sounds.getSound(5) == Sounds.none, true)
			Sounds.load()
			local own = Sound.new()
			loaded["sounds/beams/beamHeal.ogg"].loaded(own)
			assert.equal(Sounds.beamHeal == own, true)
			assert.equal(Sounds.getSound(5) == own, true)
			assert.equal(Sounds.getSoundId(own), 5)
			assert.equal(Sounds.getSoundId(was.beamHeal), 5)

			local modded = Sound.new()
			Sounds.registerSound(modded, 900)
			assert.equal(Sounds.getSound(900) == modded, true)
			Sounds.unregisterSound(modded)
			assert.equal(Sounds.getSound(900) == Sounds.none, true)
			assert.equal(Sounds.getSoundId(modded), -1)
			Sounds.unregisterSound(own)

			Musics.load()
			local menu, piece = Musics.menu, {}
			loaded["music/menu.ogg"].loaded(piece)
			assert.equal(Musics.menu == piece, true)
			Musics.menu = menu
		end)
		Core.assets = core
		for key, value in was do
			Sounds[key] = value
		end
		if not ok then
			error(err, 0)
		end
	end,

	["SoundPriority sets what upstream's does"] = function()
		play(function(control)
			SoundPriority.init()
			local out: { string } = {}
			for _, field in fields(Sounds) do
				local s = Sounds[field]
				local bus = if s.bus == nil
					then "none"
					elseif s.bus == control.uiBus then "ui"
					elseif s.bus == Core.audio.soundBus then "sound"
					else "none"
				table.insert(
					out,
					`{field} {f(s.priority)} {s.maxConcurrent} {s.concurrentGroup} {f(s.minInterruptAbsolute)} {f(
						s.minInterruptFraction
					)} {f(s.falloffOffset)} {bus}`
				)
			end
			assert.equal(table.concat(out, "\n"), table.concat(vectors.priority, "\n"))
		end)
	end,

	["a client's music, loops and ambience, step by step"] = function()
		play(function(control, script)
			SoundPriority.init()
			table.clear(calls)
			local sources: { any } = {}
			local loops = {
				SoundLoop.new(Sounds.loopSpray, 0.8),
				SoundLoop.new(Sounds.beamMeltdown, 1),
				SoundLoop.new(Sounds.loopHum, 0),
			}
			local state = Vars.state

			local ops: { [string]: (...string) -> () } = {
				new = function() end,
				clientLoad = function()
					Events.fire(EventType.ClientLoadEvent.new())
					local ui: { string } = {}
					for _, field in fields(Sounds) do
						if Sounds[field].bus == control.uiBus then
							table.insert(ui, field)
						end
					end
					assert.equal(ui, vectors.ui)
				end,
				state = function(to)
					state.state = GameState.State[to]
				end,
				dialog = function(on)
					script.dialog = bool(on)
				end,
				ui = function(planet, editor)
					script.planet, script.editor = bool(planet), bool(editor)
				end,
				rule = function(rule, on)
					state.rules[rule] = bool(on)
				end,
				musicVolume = function(volume)
					state.rules.musicVolume = float(volume)
				end,
				setting = function(key, volume)
					Core.settings:put(key, tonumber(volume))
				end,
				alwaysmusic = function(on)
					Core.settings:put("alwaysmusic", bool(on))
				end,
				finished = function()
					if control:getCurrent() ~= nil then
						valid[control:getCurrent().voice] = nil
					end
				end,
				keepSilent = function()
					control:keepSilent()
				end,
				playMusic = function(music, interrupt)
					control:playMusic(Musics[music], bool(interrupt))
				end,
				stop = function()
					control:stop()
				end,
				reset = function()
					Events.fire(EventType.ResetEvent.new())
					table.clear(sources)
					table.clear(script.posted)
				end,
				wave = function(wave, enemies)
					state.wave, state.enemies = tonumber(wave), tonumber(enemies)
				end,
				boss = function(on)
					state.teams.bosses:clear()
					if bool(on) then
						state.teams.bosses:add({})
					end
				end,
				waveEvent = function(with)
					state.rules.spawns:clear()
					if with ~= "0" then
						local group = SpawnGroup.new()
						group.effect = if with == "1" then StatusEffects.boss else StatusEffects.none
						group.begin = 0
						group.unitScaling = SpawnGroup.never
						state.rules.spawns:add(group)
					end
					Events.fire(EventType.WaveEvent.new())
					for _ = 1, 901 do
						Time.update()
					end
				end,
				ambientMusic = function(which)
					state.rules.ambientMusic = script.containers(which)
				end,
				darkMusic = function(which)
					state.rules.darkMusic = script.containers(which)
				end,
				lastPlayed = function(ago)
					control.lastPlayed = Time.millis() - tonumber(ago) :: number
				end,
				delta = function(to)
					script.delta = float(to)
				end,
				planet = function(which)
					local own = which == "2" or which == "3"
					state.rules.planet = if which == "0"
						then nil
						else {
							alwaysPlayMusic = which == "3",
							ambientMusic = if own then Seq.with(Musics.game2, Musics.game3) else nil,
							darkMusic = if own then Seq.with(Musics.game5, Musics.game6) else nil,
						} :: any
				end,
				camera = function(x, y)
					Core.camera.position:set(float(x), float(y))
				end,
				loop = function(sound, volume)
					control:loop(Sounds[sound], float(volume))
				end,
				loopAt = function(sound, x, y, volume, pitch)
					control:loop(Sounds[sound], Vec2.new(float(x), float(y)), float(volume), float(pitch))
				end,
				source = function(sound, x, y, volume)
					local source = {
						valid = true,
						on = true,
						getX = function()
							return float(x)
						end,
						getY = function()
							return float(y)
						end,
						isValid = function(self: any)
							return self.valid
						end,
						shouldAmbientSound = function(self: any)
							return self.on
						end,
						getAmbientVolume = function()
							return float(volume)
						end,
						getAmbientSound = function()
							return Sounds[sound]
						end,
					}
					table.insert(sources, source)
					control:addAmbientSource(source)
				end,
				change = function(n, on, isValid)
					local source = sources[tonumber(n) :: number + 1]
					source.on, source.valid = bool(on), bool(isValid)
				end,
				-- The thread's start is posted; its turns are taken by hand.
				pass = function()
					if #script.posted > 0 then
						table.clear(script.posted)
						control.launchingAmbientThread = false
					end
					control.ambientThread:doLoop()
				end,
				soundLoop = function(n, x, y, on, scale, times)
					local volume = float(scale)
					for _ = 1, tonumber(times) :: number do
						loops[tonumber(n) :: number + 1]:update(
							float(x),
							float(y),
							bool(on),
							if volume == -1 then nil else volume
						)
					end
				end,
				soundLoopStop = function(n)
					loops[tonumber(n) :: number + 1]:stop()
				end,
				frames = function(count)
					for _ = 1, tonumber(count) :: number do
						Time.update()
						control:update()
					end
				end,
			}
			function script.containers(which: string): any
				local n = tonumber(which) :: number
				if n == 0 then
					return nil
				end
				local out = Seq.with(
					MusicContainer.new("game4"),
					MusicContainer.new("nothing"),
					MusicContainer.new("land"),
					MusicContainer.new("fine"),
					MusicContainer.new()
				)
				out:truncate(n + 1)
				return out
			end

			for i, step in vectors.steps do
				local words = string.split(step[1], " ")
				ops[words[1]](table.unpack(words, 2))
				local want = table.move(step, 2, #step, 1, {})
				assert.equal(table.concat(held(control), "\n"), table.concat(want, "\n"), `step {i} ({step[1]})`)
			end
		end)
	end,

	["a mod's music is loaded from its files, when there are mods"] = function()
		play(function()
			assert.truthy(rawequal(SoundControl.findMusic("game4"), Musics.game4))
			assert.equal(SoundControl.findMusic(nil), nil)
			assert.equal(SoundControl.findMusic("another"), nil)
			local any = false
			Vars.mods = {
				orderedMods = function()
					return {
						any = function()
							return any
						end,
					}
				end,
			}
			assert.equal(SoundControl.findMusic("another"), nil)
			any = true
			assert.truthy(rawequal(SoundControl.findMusic("game4"), Musics.game4))
			local asked = {}
			local tree: any = FileTree.new()
			Vars.tree = tree
			tree.get = function(_: any, path: string)
				table.insert(asked, path)
				return {
					exists = function()
						return path == "music/another.mp3"
					end,
				}
			end
			local loaded: any
			Core.assets.load = function(_: any, path: string, kind: any, parameter: any)
				assert.equal({ path, kind == Music } :: { any }, { "music/another.mp3", true } :: { any })
				loaded = parameter.music
				return {}
			end
			local music = SoundControl.findMusic("another")
			assert.truthy(music ~= nil and rawequal(music, loaded))
			assert.truthy(rawequal(SoundControl.findMusic("another"), music), "the same one again")
			assert.equal(SoundControl.findMusic("neither"), nil)
			assert.equal(asked[#asked], "music/neither.mp3")
		end)
	end,

	["a sound without a file hums for nobody until it has one, and holds no source that is gone"] = function()
		play(function(control, script)
			Vars.state.state = GameState.State.playing
			local asked, stands = 0, true
			local sound = Sound.new()
			local source = {
				isValid = function()
					return stands
				end,
				getAmbientSound = function()
					return sound
				end,
				shouldAmbientSound = function()
					asked += 1
					return true
				end,
				getAmbientVolume = function()
					return 1
				end,
				getX = function()
					return Core.camera.position.x
				end,
				getY = function()
					return Core.camera.position.y
				end,
			}
			-- upstream's: the first one starts the thread, and isn't heard
			control:addAmbientSource(source)
			control:addAmbientSource(source)
			script.posted[1]()
			local function frames(count: number)
				for _ = 1, count do
					Time.updateGlobal()
					control:loop(sound, source, 1)
					control:update()
				end
			end
			frames(30)
			assert.equal({ asked, control.sounds.size }, { 0, 0 }, "no file")
			sound.handle = 1
			frames(30)
			assert.truthy(asked > 0, "it has one")
			assert.truthy(control.sounds:get(sound).curVolume > 0)
			sound.handle, asked = 0, 0
			sound.lazyLoad = true
			frames(30)
			assert.truthy(asked > 0, "one that is loaded when it is first played")
			sound.lazyLoad = false
			sound:load(buffer.create(0))
			assert.truthy(sound:valid())
			control.sounds:clear()
			asked = 0
			frames(30)
			assert.equal({ asked, control.sounds.size }, { 0, 0 }, "its file is empty")
			assert.equal(control.ambientThread.sources.size, 1)
			stands = false
			frames(30)
			assert.equal(control.ambientThread.sources.size, 0)
		end)
	end,

	["the ambient thread takes a turn 20 times a second, and stops in the menu"] = function()
		play(function(control, script)
			local state = Vars.state
			state.state = GameState.State.playing
			local passes = 0
			local source = {
				isValid = function()
					passes += 1
					return true
				end,
				getAmbientSound = function()
					return Sounds.loopHum
				end,
				shouldAmbientSound = function()
					return false
				end,
			}
			control:addAmbientSource(source)
			control:addAmbientSource(source)
			local function frames(count: number): number
				passes = 0
				for _ = 1, count do
					Time.updateGlobal()
					control:update()
				end
				return passes
			end
			assert.equal(frames(60), 0, "it isn't started yet")
			script.posted[1]()
			assert.equal(frames(60), 20)
			state.state = GameState.State.paused
			assert.equal(frames(60), 0, "paused")
		end)
	end,
})
