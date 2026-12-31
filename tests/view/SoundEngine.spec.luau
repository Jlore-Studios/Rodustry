--!strict
-- Rodustry: original file (GPL-3.0).
-- The sound engine (src/view/SoundEngine) behind Arc's audio: Sound, Music and AudioBus play through it, on speakers that
-- note what they are told.
local assert = require("../assert")
local keep = require("../keep")
local Audio = require("../../src/core/arc/audio/Audio") :: any
local AudioBus = require("../../src/core/arc/audio/AudioBus") :: any
local Core = require("../../src/core/arc/Core") :: any
local Filters = require("../../src/core/arc/audio/Filters") :: any
local MockApplication = require("../../src/core/arc/mock/MockApplication") :: any
local Log = require("../../src/core/arc/util/Log") :: any
local Music = require("../../src/core/arc/audio/Music") :: any
local Soloud = require("../../src/core/arc/audio/Soloud") :: any
local Sound = require("../../src/core/arc/audio/Sound") :: any
local SoundEngine = require("../../src/view/SoundEngine")

type Set = {
	engine: any,
	-- What the speakers were told, as text, since the last look.
	told: () -> { string },
	-- A sound of so many seconds.
	sound: (name: string, seconds: number) -> any,
	-- The channels that play, by the name of their sound, in the order they started.
	playing: () -> string,
	-- Whether the speakers still hear a sound that is past its end.
	late: { [string]: boolean },
	-- Whether they still wait for its file.
	loading: { [string]: boolean },
}

local function setup(files: { [string]: buffer }?): Set
	local lines: { string } = {}
	local channels: { any } = {}
	local late: { [string]: boolean } = {}
	local loading: { [string]: boolean } = {}
	local function round(x: any): string
		return if type(x) == "number" then tostring(math.round(x * 1000) / 1000) else tostring(x)
	end
	local speakers: any = setmetatable({
		start = function(_: any, name: string, ...: any): any
			local parts = { "start", name }
			for _, x in { ... } :: { any } do
				table.insert(parts, round(x))
			end
			table.insert(lines, table.concat(parts, " "))
			local channel = { name = name }
			table.insert(channels, channel)
			return channel
		end,
		sounding = function(_: any, channel: any): boolean
			return late[channel.name] == true
		end,
		ready = function(_: any, channel: any): boolean
			return loading[channel.name] ~= true
		end,
		stopped = function(): boolean
			return false
		end,
		stop = function(_: any, channel: any)
			table.insert(lines, `stop {channel.name}`)
			table.remove(channels, table.find(channels, channel))
		end,
		setBusFilter = function(_: any, bus: number, index: number, filter: any, wet: number)
			local what = if filter == nil then "none" else `{filter.kind}({table.concat(filter.params, ",")})`
			table.insert(lines, `filter {bus} {index} {what} {round(wet)}`)
		end,
		setBusVolume = function(_: any, bus: number, volume: number)
			table.insert(lines, `bus {bus} {round(volume)}`)
		end,
	}, {
		__index = function(_: any, name: string): any
			return function(_: any, channel: any, value: any)
				table.insert(lines, `{name} {channel.name} {round(value)}`)
			end
		end,
	})
	local engine = SoundEngine.new(speakers, function(path: string): buffer?
		return if files ~= nil then files[path] else nil
	end)
	engine:install()
	Core.app = MockApplication.new()
	Core.app.addListener = function() end
	Log.level = Log.LogLevel.none
	Core.audio = nil
	Core.audio = Audio.new()
	assert.truthy(Core.audio:initialized())
	-- None that it sets by itself.
	Core.audio.defaultSoundMaxConcurrent = 0
	table.clear(lines)
	return {
		engine = engine,
		late = late,
		loading = loading,
		told = function(): { string }
			local out = table.clone(lines)
			table.clear(lines)
			return out
		end,
		sound = function(name: string, seconds: number): any
			local sound = Sound.new()
			sound:load(SoundEngine.reference(name, seconds))
			sound:setMinInterval(-1)
			return sound
		end,
		playing = function(): string
			local names = {}
			for _, channel in channels do
				table.insert(names, channel.name)
			end
			return table.concat(names, " ")
		end,
	}
end

local tests = {
	["a sound plays on its bus until its length has gone by, faster at a higher pitch"] = function()
		local set = setup()
		local a, b = set.sound("a", 1), set.sound("b", 1)
		assert.equal(a:getLength(), 1)
		local one = a:play(0.5, 1, -0.25)
		local two = b:play(1, 2, 0)
		local bus = Core.audio.soundBus.handle
		assert.equal(set.told(), { `start a {bus} 0.5 1 -0.25 false false`, `start b {bus} 1 2 0 false false` })
		assert.equal(Core.audio:countTotalPlaying(), 4, "with the two buses")
		set.engine:update(0.6)
		assert.equal(set.playing(), "a")
		assert.truthy(Core.audio:isPlaying(one))
		assert.truthy(not Core.audio:isPlaying(two))
		assert.equal(a:countPlaying(), 1)
		set.engine:update(0.6)
		assert.equal(set.playing(), "")
		assert.truthy(not Core.audio:isPlaying(one))
		-- A voice that is gone hears nothing.
		set.told()
		Core.audio:setVolume(one, 1)
		Core.audio:setPitch(one, 2)
		Core.audio:stop(one)
		assert.equal(set.told(), {})
	end,

	["a sound that came late is heard to its end, but not forever"] = function()
		local set = setup()
		set.late.a = true
		set.sound("a", 1):play(1)
		set.engine:update(1.5)
		assert.equal(set.playing(), "a")
		set.late.a = nil
		set.engine:update(0.1)
		assert.equal(set.playing(), "")
		set.late.a = true
		set.sound("a", 1):play(1)
		set.engine:update(3.9)
		assert.equal(set.playing(), "a")
		set.engine:update(0.2)
		assert.equal(set.playing(), "")
	end,

	["what is still on its way hasn't begun: music waits a minute for it, and a sound three seconds"] = function()
		local set = setup({ ["/m"] = SoundEngine.reference("m", 100) })
		local music = Music.create({
			path = function()
				return "/m"
			end,
		} :: any)
		set.loading.m, set.loading.a = true, true
		music:play()
		set.sound("a", 1):play(1)
		set.engine:update(2)
		assert.equal(set.playing(), "m a")
		set.engine:update(1.1)
		assert.equal(set.playing(), "m")
		set.engine:update(20)
		assert.equal(music:getPosition(), 0)
		set.loading.m = nil
		set.engine:update(99)
		assert.near(music:getPosition(), 99, 1e-6)
		assert.truthy(music:isPlaying())
		set.engine:update(1)
		assert.truthy(not music:isPlaying())
		-- One that never comes makes way for another.
		set.loading.m = true
		music:play()
		set.engine:update(59)
		assert.truthy(music:isPlaying())
		set.engine:update(2)
		assert.truthy(not music:isPlaying())
		-- A loop is there once its file is, however late.
		local id = set.sound("a", 1):loop(1)
		Core.audio:protect(id, true)
		set.engine:update(100)
		assert.truthy(Core.audio:isPlaying(id))
	end,

	["a loop goes on, and changes as it plays, telling only what changed"] = function()
		local set = setup()
		local a = set.sound("a", 2)
		local id = a:loop(0.5)
		set.told()
		set.engine:update(5)
		assert.near(Soloud.idPosition(id), 1, 1e-9)
		Core.audio:set(id, 0.5, 0.5)
		Core.audio:set(id, 0.5, 0.25)
		Core.audio:setPitch(id, 1.5)
		Core.audio:setPitch(id, 1.5)
		assert.equal(set.told(), { "setPan a 0.5", "setVolume a 0.25", "setPitch a 1.5" })
		assert.equal(Soloud.idGetVolume(id), 0.25)
		Core.audio:setLooping(id, false)
		assert.truthy(not Soloud.idGetLooping(id))
		set.engine:update(1)
		assert.equal(set.told(), { "setLoop a false", "stop a" })
	end,

	["one more than a sound may have takes the place of its oldest"] = function()
		local set = setup()
		local a, b = set.sound("a", 10), set.sound("b", 10)
		a:setMaxConcurrent(2)
		local first = a:play(1)
		set.engine:update(0.1)
		b:play(1)
		local second = a:play(1)
		local third = a:play(1)
		assert.truthy(not Core.audio:isPlaying(first))
		assert.truthy(Core.audio:isPlaying(second) and Core.audio:isPlaying(third))
		assert.equal(set.playing(), "b a a")
	end,

	["a sound that has only begun isn't cut off for another of its group"] = function()
		local set = setup()
		local a, b = set.sound("a", 10), set.sound("b", 10)
		for _, sound in { a, b } do
			sound:setMaxConcurrent(1)
			sound:setConcurrentGroup(1)
			sound:setMinConcurrentInterruptFraction(0.25, 0.5)
		end
		a:play(1)
		set.engine:update(0.2)
		assert.equal(b:play(1), 0)
		assert.equal(set.playing(), "a")
		set.engine:update(0.1)
		assert.truthy(b:play(1) > 0)
		assert.equal(set.playing(), "b")
	end,

	["in a group the oldest goes, however important it is, by the time and the number of the one that comes"] = function()
		-- What Arc's own library does (docs/lanes/sounds.md).
		local set = setup()
		local high, low = set.sound("high", 10), set.sound("low", 10)
		for _, sound in { high, low } do
			sound:setMaxConcurrent(2)
			sound:setConcurrentGroup(1)
		end
		high:setPriority(2)
		low:setPriority(1)
		local first = high:play(1)
		set.engine:update(0.1)
		high:play(1)
		set.engine:update(0.1)
		assert.truthy(low:play(1) > 0)
		assert.truthy(not Core.audio:isPlaying(first))
		assert.equal(set.playing(), "high low")
		-- One that is held to a time takes none that is younger, and one that isn't takes it.
		high:setMinConcurrentInterrupt(5)
		assert.equal(high:play(1), 0)
		assert.truthy(low:play(1) > 0)
		assert.equal(set.playing(), "low low")
		-- A protected one stays, and the next oldest goes.
		local kept = low:play(1)
		Core.audio:protect(kept, true)
		low:play(1)
		low:play(1)
		assert.truthy(Core.audio:isPlaying(kept))
		assert.equal(low:countPlaying(), 2)
	end,

	["when every voice is taken, the oldest of the least important goes, and music never"] = function()
		local set = setup({ ["/m"] = SoundEngine.reference("m", 100) })
		local file: any = {
			path = function()
				return "/m"
			end,
		}
		local music = Music.create(file)
		music:play()
		local low, high, more = set.sound("low", 50), set.sound("high", 50), set.sound("more", 50)
		low:setPriority(-1)
		high:setPriority(2)
		high:play(1)
		set.engine:update(0.1)
		local first = low:play(1)
		for _ = 4, SoundEngine.MOST_VOICES do
			low:play(1)
		end
		assert.truthy(Core.audio:isPlaying(first))
		more:play(1)
		assert.truthy(not Core.audio:isPlaying(first))
		for _ = 4, SoundEngine.MOST_VOICES do
			more:play(1)
		end
		assert.equal(low:countPlaying(), 0)
		assert.equal(more:countPlaying(), SoundEngine.MOST_VOICES - 2)
		assert.equal(low:play(1), 0, "it is less important than any")
		for _ = 1, SoundEngine.MOST_VOICES do
			high:play(1)
		end
		assert.equal(high:countPlaying(), SoundEngine.MOST_VOICES - 1)
		assert.truthy(music:isPlaying())
	end,

	["music that the host has stopped is over after half a second, and a pause or a breath isn't that"] = function()
		local set = setup({ ["/m"] = SoundEngine.reference("m", 100) })
		local music = Music.create({
			path = function()
				return "/m"
			end,
		} :: any)
		local stopped = false
		set.engine.speakers.stopped = function(): boolean
			return stopped
		end
		music:setLooping(true)
		music:play()
		set.engine:update(10)
		stopped = true
		set.engine:update(0.3)
		stopped = false
		set.engine:update(0.1)
		stopped = true
		set.engine:update(0.3)
		assert.truthy(music:isPlaying())
		music:pause(true)
		set.engine:update(5)
		music:play()
		assert.equal(set.playing(), "m")
		set.engine:update(0.3)
		assert.truthy(not music:isPlaying())
		assert.equal(set.playing(), "")
	end,

	["music is on its way before it plays, and one that the host is refused isn't asked for again for a minute"] = function()
		local set = setup({ ["/m"] = SoundEngine.reference("m", 100) })
		local music = Music.create({
			path = function()
				return "/m"
			end,
		} :: any)
		local asked, here: any = 0, false
		set.engine.speakers.prepare = function(_: any, name: string): boolean?
			assert.equal(name, "m")
			asked += 1
			return here
		end
		assert.equal(set.engine:prepare(music.handle), "comes")
		here = true
		assert.equal(set.engine:prepare(music.handle), "here")
		here = nil
		assert.equal(set.engine:prepare(music.handle), "never")
		here = true
		set.engine:update(59)
		assert.equal(set.engine:prepare(music.handle), "never")
		assert.equal(asked, 3)
		set.engine:update(2)
		assert.equal(set.engine:prepare(music.handle), "here")
		assert.equal(set.playing(), "")
		assert.equal(set.engine:prepare(-1), "never")
	end,

	["music pauses, goes on where it was, and moves"] = function()
		local set = setup({ ["/m"] = SoundEngine.reference("m", 100) })
		local music = Music.create({
			path = function()
				return "/m"
			end,
		})
		assert.equal(music:getLength(), 100)
		music:setVolume(0.5)
		music:setLooping(true)
		music:play()
		assert.equal(set.told(), { `start m {Core.audio.musicBus.handle} 0.5 1 0 true false` })
		set.engine:update(10)
		music:pause(true)
		assert.truthy(not music:isPlaying())
		set.engine:update(10)
		assert.equal(music:getPosition(), 10)
		music:play()
		assert.truthy(music:isPlaying())
		music:setPosition(95)
		set.engine:update(10)
		assert.near(music:getPosition(), 5, 1e-9)
		assert.equal(set.told(), { "setPaused m true", "setPaused m false", "seek m 95" })
		music:stop()
		assert.truthy(not music:isPlaying())
		assert.equal(set.playing(), "")
	end,

	["a bus holds and stops all that plays on it, and takes nothing until it plays again"] = function()
		local set = setup()
		local a = set.sound("a", 10)
		local ui = AudioBus.new()
		set.told()
		local mine, other = a:play(1), a:play(ui)
		assert.truthy(mine > 0 and other > 0)
		Core.audio:setPaused(ui.id, true)
		assert.equal(set.told()[3], "setPaused a true")
		set.engine:update(4)
		assert.equal(Soloud.idPosition(other), 0)
		assert.equal(Soloud.idPosition(mine), 4)
		-- One that is held by itself too stays so.
		Core.audio:setPaused(other, true)
		Core.audio:setPaused(ui.id, false)
		assert.equal(set.told(), {})
		Core.audio:setPaused(other, false)
		assert.equal(set.told(), { "setPaused a false" })

		ui:setVolume(0.25)
		assert.equal(set.told(), { `bus {ui.handle} 0.25` })
		ui:stop()
		assert.truthy(not ui:playing())
		assert.truthy(not Core.audio:isPlaying(other))
		assert.truthy(Core.audio:isPlaying(mine))
		assert.equal(a:play(ui), 0)
		ui:play()
		assert.truthy(ui:playing())
		assert.equal(set.told(), { "stop a", `bus {ui.handle} 1` })
		assert.truthy(a:play(ui) > 0)
	end,

	["a bus's filter fades, and is whole again once the bus is"] = function()
		local set = setup()
		local bus = Core.audio.soundBus
		local filter = Filters.BiquadFilter.new()
		filter:set(0, 500, 1)
		bus:setFilter(0, filter)
		bus:setFilterParam(0, Filters.paramWet, 0)
		assert.equal(
			set.told(),
			{ `filter {bus.handle} 0 biquad(0,500,1) 1`, `filter {bus.handle} 0 biquad(0,500,1) 0` }
		)
		bus:fadeFilterParam(0, Filters.paramWet, 1, 0.4)
		set.engine:update(0.1)
		set.engine:update(0.2)
		set.engine:update(0.2)
		set.engine:update(0.2)
		local line = `filter {bus.handle} 0 biquad(0,500,1)`
		assert.equal(set.told(), { `{line} 0.25`, `{line} 0.75`, `{line} 1` })
		bus:setFilterParam(0, Filters.paramWet, 0)
		bus:stop()
		bus:play()
		assert.equal(set.told(), { `{line} 0`, `bus {bus.handle} 1`, `{line} 1` })
		filter:set(1, 800, 2)
		bus:setFilter(0, nil)
		assert.equal(set.told(), { `filter {bus.handle} 0 biquad(1,800,2) 1`, `filter {bus.handle} 0 none 1` })
	end,

	["a sound that nobody has loads and plays nothing, and a file that is something else doesn't load"] = function()
		local set = setup()
		local none = Sound.new()
		none:load(buffer.create(0))
		assert.truthy(none:valid())
		assert.equal(none:play(1), 0)
		assert.equal(none:getLength(), 0)
		assert.equal(set.told(), {})
		assert.truthy(not pcall(none.load, none, buffer.fromstring("OggS")))
		local music = Music.create({
			path = function()
				return "/nowhere"
			end,
		})
		assert.truthy(not music:valid())
	end,

	["a sound plays on no bus too, and a filter's other parameters and a voice that is gone change nothing"] = function()
		local set = setup()
		local a = set.sound("a", 1)
		assert.truthy(Soloud.sourcePlay(a.handle) > 0)
		assert.truthy(Core.audio:play(a, 0.5, 2, 1, true) > 0)
		assert.equal(set.told(), { "start a 0 1 1 0 false false", "start a 0 0.5 2 1 true false" })
		local bus = Core.audio.musicBus
		local filter = Filters.BiquadFilter.new()
		filter:set(0, 500, 1)
		bus:setFilter(0, filter)
		set.told()
		bus:setFilterParam(0, 2, 0.5)
		bus:fadeFilterParam(0, 2, 0.5, 1)
		Core.audio:setFilterParam(999, 0, 0, 0.5)
		Core.audio:fadeFilterParam(999, 0, 0, 0.5, 1)
		set.engine:update(0.1)
		assert.equal(set.told(), {})
		-- A fade that takes no time is there at once.
		bus:fadeFilterParam(0, Filters.paramWet, 0.5, 0)
		set.engine:update(0.1)
		assert.equal(set.told(), { `filter {bus.handle} 0 biquad(0,500,1) 0.5` })
		Soloud.stopAll()
		local first = a:play(1)
		assert.equal(first, 0)
		assert.truthy(Soloud.sourcePlay(a.handle) > 0)
		a:stop()
		assert.equal(set.playing(), "")
	end,

	["what goes away stops, and stopping all stops the buses"] = function()
		local set = setup()
		local a, b = set.sound("a", 10), set.sound("b", 10)
		a:play(1)
		a:play(1)
		b:play(1)
		a:setSingleInstance(true)
		local last = a:play(1)
		assert.equal(set.playing(), "b a")
		b:dispose()
		assert.equal(set.playing(), "a")
		Soloud.pauseAll(true)
		assert.truthy(Soloud.idGetPause(last))
		Soloud.stopAll()
		assert.equal(set.playing(), "")
		assert.equal(Core.audio:countTotalPlaying(), 0)
		assert.truthy(not Core.audio.soundBus:playing())
	end,
}

return keep({ Core, Soloud, Log }, tests)
