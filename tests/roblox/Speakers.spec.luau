--!strict
-- Rodustry: original file (GPL-3.0).
-- The game's sounds on Roblox (roblox/client/audio): from a pack of uploaded ones, through the game's files and Arc's
-- audio, to Sounds that play. sounds.luau has those.
local assert = require("../assert")
local host = require("./host")
local keep = require("../keep")
local players = require("./players")
local sounds = require("./sounds")
local roblox: any = require("@lune/roblox")
local AssetManager = require("../../src/core/arc/assets/AssetManager") :: any
local Audio = require("../../src/core/arc/audio/Audio") :: any
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Fi = require("../../src/core/arc/files/Fi") :: any
local Files = require("../../src/core/arc/Files") :: any
local Filters = require("../../src/core/arc/audio/Filters") :: any
local Log = require("../../src/core/arc/util/Log") :: any
local MockApplication = require("../../src/core/arc/mock/MockApplication") :: any
local MockSettings = require("../../src/core/arc/mock/MockSettings") :: any
local Music = require("../../src/core/arc/audio/Music") :: any
local Musics = require("../../src/core/gen/Musics") :: any
local Soloud = require("../../src/core/arc/audio/Soloud") :: any
local Sound = require("../../src/core/arc/audio/Sound") :: any
local SoundEngine = require("../../src/view/SoundEngine")
local Sounds = require("../../src/core/gen/Sounds") :: any

local CLICK, SONG = "rbxassetid://1", "rbxassetid://2"

type Set = {
	heard: any,
	engine: any,
	files: any,
	-- Time goes by for the sounds and the engine.
	pass: (seconds: number) -> (),
	load: (class: any, path: string) -> any,
}

local function setup(): Set
	local world = host.new()
	local heard = sounds.use(world, { [CLICK] = 0.5, [SONG] = 60 })
	world.workspace = roblox.Instance.new("Folder")
	local pack = world.load("roblox/client/audio/SoundPack").new({
		["sounds/block/click"] = { sound = CLICK, seconds = 0.5 },
		["music/game1"] = { sound = SONG, seconds = 60 },
	})
	local files = world.load("roblox/client/host/HostFiles").new(
		nil,
		pack:files(function(path: string): buffer?
			return if path == "bundles/a" then buffer.fromstring("text") else nil
		end)
	)
	files:use()
	Log.level = Log.LogLevel.none
	Core.app = MockApplication.new()
	Core.app.addListener = function() end
	Core.settings = MockSettings.new()
	Core.settings:setDataDirectory(Fi.new("/data"))
	local engine = SoundEngine.new(world.load("roblox/client/audio/Speakers").new(), function(path: string): buffer?
		return if files.system.stat(path) == "file" then files.system.read(path) else nil
	end)
	engine:install()
	Core.audio = nil
	Core.audio = Audio.new()
	return {
		heard = heard,
		engine = engine,
		files = files,
		pass = function(seconds: number)
			heard.pass(seconds)
			engine:update(seconds)
		end,
		load = function(class: any, path: string): any
			return class.new(Core.files:get(path, Files.FileType.internal))
		end,
	}
end

local function groupOf(heard: any, volume: number): any
	for _, group in heard.service:GetChildren() do
		if group.ClassName == "SoundGroup" and math.abs(group.Volume - volume) < 1e-6 then
			return group
		end
	end
	return nil
end

local tests = {
	["a sound of the pack plays, as loud, high and far to a side as it's told, and its Sound is used again"] = function()
		local set = setup()
		local heard = set.heard
		local click = set.load(Sound, "sounds/block/click.ogg")
		assert.near(click:getLength(), 0.5, 1e-6)
		click:setMinInterval(-1)
		local id = click:play(0.25, 1.5, 0.6)
		local one = heard.playing()[1]
		assert.equal(one.SoundId, CLICK)
		assert.equal(one.Volume, 0.25)
		assert.equal(one.PlaybackSpeed, 1.5)
		assert.equal(one.SoundGroup.Parent, heard.service)
		-- To the right of the listener and before them, at the same distance whatever the side.
		local point = one.Parent
		assert.equal(point.ClassName, "Attachment")
		assert.equal(point.Parent.CFrame, heard.listener)
		assert.near(point.Position.X, 6, 1e-4)
		assert.near(point.Position.Z, -8, 1e-4)
		assert.truthy(one.RollOffMinDistance > 100)
		Core.audio:set(id, -1, 0.75)
		assert.near(point.Position.X, -10, 1e-4)
		assert.near(point.Position.Z, 0, 1e-4)
		assert.equal(one.Volume, 0.75)
		set.pass(0.5)
		assert.equal(#heard.playing(), 0)
		assert.equal(point.Parent, nil)
		-- In the middle it's flat.
		click:play(1, 1, 0)
		assert.equal(#heard.made, 1)
		assert.equal(one.Parent, heard.service)
		assert.equal(one.TimePosition, 0)
	end,

	["a sound that plays again makes nothing anew, and is told only what is another than it was"] = function()
		local world = host.new()
		local heard = sounds.use(world, { [CLICK] = 0.5 })
		world.workspace = roblox.Instance.new("Folder")
		local speakers = world.load("roblox/client/audio/Speakers").new()
		local one = speakers:start(CLICK, 1, 0.5, 1, 0.3, false, false)
		local sound, point = one.sound, one.point
		local told: { string } = {}
		local meta = getmetatable(sound)
		local write = meta.__newindex
		meta.__newindex = function(self: any, name: string, value: any)
			table.insert(told, name)
			write(self, name, value)
		end
		speakers:setVolume(one, 0.5)
		speakers:setPitch(one, 1)
		speakers:setLoop(one, false)
		assert.equal(told, {})
		speakers:stop(one)
		assert.equal(#heard.playing(), 0)
		assert.equal(point.Parent, nil)
		-- As it was, on the other side.
		local again = speakers:start(CLICK, 1, 0.5, 1, -1, false, false)
		assert.equal({ again.sound == sound, again.point == point }, { true, true })
		assert.equal(told, { "TimePosition" })
		assert.near(point.Position.X, -10, 1e-4)
		assert.equal(point.Parent.CFrame, heard.listener)
		assert.equal(sound.Parent, point)
		assert.equal(sound.IsPlaying, true)
		speakers:stop(again)
		-- Another in everything, and flat.
		table.clear(told)
		local flat = speakers:start(CLICK, 2, 0.25, 2, 0, true, false)
		table.sort(told)
		assert.equal(told, { "Looped", "Parent", "PlaybackSpeed", "SoundGroup", "TimePosition", "Volume" })
		assert.equal({ sound.Volume, sound.PlaybackSpeed, sound.Looped }, { 0.25, 2, true })
		assert.equal(sound.SoundGroup.Name, "Rodustry2")
		assert.equal(sound.Parent, heard.service)
		-- A flat one that goes to a side, and the same side after it was flat again.
		speakers:setPan(flat, -1)
		assert.near(sound.Parent.Position.X, -10, 1e-4)
		speakers:stop(flat)
		speakers:stop(speakers:start(CLICK, 2, 0.25, 2, 0, true, false))
		assert.equal(sound.Parent, nil)
		speakers:start(CLICK, 2, 0.25, 2, -1, true, false)
		assert.near(sound.Parent.Position.X, -10, 1e-4)
		assert.equal(#heard.made, 1)
	end,

	["a filter that stays as it is isn't told again, and one whose numbers change is"] = function()
		local world = host.new()
		sounds.use(world, {})
		local speakers = world.load("roblox/client/audio/Speakers").new()
		local filter = { kind = "biquad", params = { 0, 500, 1 } }
		speakers:setBusFilter(1, 0, filter, 1)
		local shown = speakers.effects["1 0"].shown
		local high = shown.HighGain
		assert.truthy(high < -40)
		-- Whoever tells it the same writes over this.
		shown.HighGain = 3
		speakers:setBusFilter(1, 0, filter, 1)
		assert.equal(shown.HighGain, 3)
		speakers:setBusFilter(1, 0, filter, 0.5)
		assert.truthy(shown.HighGain < -5 and shown.HighGain > high)
		filter.params[2] = 5000
		local before = shown.MidGain
		speakers:setBusFilter(1, 0, filter, 0.5)
		assert.truthy(shown.MidGain > before)
		speakers:setBusFilter(1, 0, filter, 0)
		assert.equal(shown.Enabled, false)
		speakers:setBusFilter(1, 0, nil, 0)
		assert.equal(speakers.effects["1 0"], nil)
		speakers:setBusFilter(1, 0, filter, 0)
		assert.truthy(speakers.effects["1 0"].shown ~= shown)
	end,

	["more Sounds than may wait are let go"] = function()
		local set = setup()
		local click = set.load(Sound, "sounds/block/click.ogg")
		click:setMinInterval(-1)
		click:setMaxConcurrent(10)
		for _ = 1, 10 do
			click:play(1)
		end
		assert.equal(#set.heard.made, 10)
		set.pass(1)
		for _ = 1, 10 do
			click:play(1)
		end
		assert.equal(#set.heard.made, 16)
	end,

	["music plays from the start to the end, pauses and moves, and its file isn't the player's to keep"] = function()
		local set = setup()
		local song = set.load(Music, "music/game1.ogg")
		song:setVolume(0.5)
		song:play()
		local sound = set.heard.playing()[1]
		assert.equal(sound.SoundId, SONG)
		assert.equal(sound.Parent, set.heard.service)
		set.pass(20)
		song:pause(true)
		assert.equal(#set.heard.playing(), 0)
		set.pass(5)
		song:pause(false)
		assert.equal(sound.TimePosition, 20)
		song:setPosition(50)
		song:setLooping(true)
		song:setVolume(1)
		set.pass(20)
		assert.near(sound.TimePosition, song:getPosition(), 1e-6)
		assert.equal(sound.Volume, 1)
		song:setLooping(false)
		set.pass(60)
		assert.equal(song:isPlaying(), false)
		assert.equal(#set.files:changes(), 0)
	end,

	["a track whose file comes late is heard to its end"] = function()
		local set = setup()
		local song = set.load(Music, "music/game1.ogg")
		set.heard.loading[SONG] = true
		song:play()
		local sound = set.heard.playing()[1]
		for _ = 1, 10 do
			set.pass(1)
		end
		assert.equal(sound.TimePosition, 0)
		set.heard.loading[SONG] = nil
		for second = 1, 59 do
			set.pass(1)
			assert.near(sound.TimePosition, second, 1e-6)
			assert.truthy(song:isPlaying(), `cut off after {second} of 60 seconds`)
		end
		set.pass(1)
		assert.equal(song:isPlaying(), false)
		assert.equal(#set.heard.playing(), 0)
	end,

	["a track that Roblox refuses is over at once, and is asked for again after a minute"] = function()
		local set = setup()
		local song = set.load(Music, "music/game1.ogg")
		set.heard.refused[SONG] = true
		song:play()
		assert.truthy(song:isPlaying())
		set.pass(0.1)
		assert.equal(song:isPlaying(), false)
		song:play()
		assert.equal(song:isPlaying(), false)
		-- It can be there by then.
		set.heard.refused = {}
		set.pass(59)
		song:play()
		assert.equal(song:isPlaying(), false)
		set.pass(1.1)
		song:play()
		set.pass(1)
		assert.truthy(song:isPlaying())
		assert.near(song:getPosition(), 1, 1e-6)
		-- All of it was one Sound.
		assert.equal(#set.heard.made, 1)
	end,

	["sounds that share a file play their own part of it, go round in it, and never reach the next"] = function()
		local world = host.new()
		local heard = sounds.use(world, { ["rbxassetid://7"] = 10 })
		local SoundPack = world.load("roblox/client/audio/SoundPack")
		local entries = SoundPack.parse(
			"sounds/block/click 7 0.25 0.5\nsounds/block/door 7 1.25 2 Someone, CC0\nmusic/menu 8 - 70.0604 Anuke, GPL-3.0\n"
		)
		assert.equal(entries, {
			["sounds/block/click"] = { sound = "rbxassetid://7", from = 0.25, seconds = 0.5 },
			["sounds/block/door"] = { sound = "rbxassetid://7", from = 1.25, seconds = 2, by = "Someone, CC0" },
			["music/menu"] = { sound = "rbxassetid://8", seconds = 70.0604, by = "Anuke, GPL-3.0" },
		})
		assert.errors(function()
			SoundPack.parse("sounds/block/click 7 0.25")
		end, "not a sound's line")
		local files = SoundPack.new(entries):files()
		local engine = SoundEngine.new(world.load("roblox/client/audio/Speakers").new(), files)
		engine:install()
		local click, door = Soloud.wavLoadFile("sounds/block/click.ogg"), Soloud.wavLoadFile("sounds/block/door.ogg")
		assert.equal(Soloud.wavLength(click), 0.5)
		Soloud.sourcePlay(click, 1, 1, 0, false)
		local one = heard.playing()[1]
		assert.equal(one.SoundId, "rbxassetid://7")
		assert.equal(one.TimePosition, 0.25)
		assert.equal(one.PlaybackRegion.Max, 0.75)
		heard.pass(0.49)
		assert.equal(#heard.playing(), 1)
		heard.pass(0.02)
		assert.equal(#heard.playing(), 0, "it ended with its part")
		engine:update(0.6)
		local id = Soloud.sourcePlay(door, 1, 1, 0, true)
		local two = heard.playing()[1]
		assert.equal(two.TimePosition, 1.25)
		heard.pass(2.5)
		engine:update(2.5)
		assert.near(two.TimePosition, 1.75, 1e-6)
		assert.near(Soloud.idPosition(id), 0.5, 1e-6)
		Soloud.idSeek(id, 1)
		assert.equal(two.TimePosition, 2.25)
		-- The same part again takes the Sound that is done, from its beginning.
		Soloud.sourcePlay(click, 1, 1, 0, false)
		assert.equal(one.TimePosition, 0.25)
		assert.equal(#heard.made, 2)
	end,

	["a sound that isn't in the pack is there, and silent, and other files are as they were"] = function()
		local set = setup()
		local door = set.load(Sound, "sounds/block/door.ogg")
		assert.truthy(door:valid())
		door:play(1)
		assert.equal(#set.heard.made, 0)
		assert.equal(Core.files:get("bundles/a", Files.FileType.internal):readString(), "text")
		assert.equal(FileSystem.current.resource("sounds/nothing.ogg"), nil)
	end,

	["every sound and piece of music of the game loads in the client, and what's in the pack is heard"] = function()
		local player = players.setup()
		local heard = sounds.use(player.world, { [CLICK] = 0.5 })
		player.world.workspace = roblox.Instance.new("Folder")
		Log.level = Log.LogLevel.none
		local pack = player.world.load("roblox/client/audio/SoundPack").new({
			["sounds/block/click"] = { sound = CLICK, seconds = 0.5 },
		})
		local files = player.world.load("roblox/client/host/HostFiles").new(nil, pack:files())
		local app = player.world.load("roblox/client/host/HostApplication").new(player.parent, player.assets, files)
		app:init()
		local wrong = 0
		Log.logger = function(level: any)
			wrong += if level == Log.LogLevel.err then 1 else 0
		end
		Log.level = Log.LogLevel.err
		Core.assets = AssetManager.new(function(name: string): any
			return Core.files:get(name, Files.FileType.internal)
		end)
		Sounds.load()
		Musics.load()
		Core.assets:finishLoading()
		assert.equal(wrong, 0)
		assert.truthy(Sounds.click:valid() and Sounds.door:valid() and Musics.menu:valid())
		Core.settings:put("sfxvol", 40)
		app:frame(1 / 60)
		Sounds.door:play()
		assert.equal(#heard.playing(), 0)
		Sounds.click:play()
		assert.near(heard.playing()[1].Volume, 0.4, 1e-6)
		for _ = 1, 40 do
			heard.pass(1 / 60)
			app:frame(1 / 60)
		end
		assert.equal(#heard.playing(), 0)
		assert.equal(Sounds.click:countPlaying(), 0)
		app:close()
	end,

	["a place without a pack has no credits for one"] = function()
		local world = host.new()
		sounds.use(world, {})
		assert.equal(world.load("roblox/client/audio/SoundPack").new():credits(), nil)
	end,

	["a pause muffles the sounds: the higher, the more"] = function()
		local set = setup()
		local bus = Core.audio.soundBus
		local filter = Filters.BiquadFilter.new()
		filter:set(0, 500, 1)
		bus:setVolume(0.7)
		bus:setFilter(0, filter)
		bus:setFilterParam(0, Filters.paramWet, 0)
		local group = groupOf(set.heard, 0.7)
		local equalizer = group:FindFirstChildOfClass("EqualizerSoundEffect")
		assert.equal(equalizer.Enabled, false)
		bus:fadeFilterParam(0, Filters.paramWet, 1, 0.4)
		set.pass(0.2)
		assert.equal(equalizer.Enabled, true)
		-- Half of it is as it was, so no band loses more than half.
		assert.truthy(equalizer.HighGain > -6.1 and equalizer.HighGain < -5.5)
		set.pass(0.3)
		-- 500 Hz of the second order: near nothing at 200 Hz, 16 times quieter two octaves up.
		assert.truthy(math.abs(equalizer.LowGain) < 1.5, tostring(equalizer.LowGain))
		assert.near(equalizer.MidGain, -15.4, 0.3)
		assert.near(equalizer.HighGain, -48.2, 0.2)
		-- A highpass is the other way around, and a bandpass is loudest at its frequency.
		filter:set(1, 1265, 1)
		assert.near(equalizer.LowGain, -32, 0.2)
		assert.near(equalizer.MidGain, 0, 0.1)
		assert.truthy(math.abs(equalizer.HighGain) < 0.2)
		filter:set(2, 1265, 2)
		assert.near(equalizer.LowGain, -21.8, 0.3)
		assert.near(equalizer.MidGain, 0, 0.1)
		assert.near(equalizer.HighGain, -21.8, 0.3)
		bus:setFilter(0, nil)
		assert.equal(group:FindFirstChildOfClass("EqualizerSoundEffect"), nil)
	end,

	["an echo is an echo, and a filter Roblox has none of changes nothing"] = function()
		local set = setup()
		local bus = Core.audio.musicBus
		bus:setVolume(0.3)
		local echo = Filters.EchoFilter.new()
		echo:set(0.25, 0.5, 0)
		bus:setFilter(0, echo)
		local group = groupOf(set.heard, 0.3)
		local effect = group:FindFirstChildOfClass("EchoSoundEffect")
		assert.equal(effect.Delay, 0.25)
		assert.equal(effect.Feedback, 0.5)
		assert.equal(effect.WetLevel, 0)
		bus:setFilterParam(0, Filters.paramWet, 0.1)
		assert.near(effect.WetLevel, -20, 1e-4)
		assert.equal(effect.DryLevel, 0)
		local lofi = Filters.LofiFilter.new()
		lofi:set(4000, 3)
		bus:setFilter(0, lofi)
		assert.equal(#group:GetChildren(), 0)
	end,
}

return keep({ Core, FileSystem, Log, Musics, Soloud, Sounds }, tests)
