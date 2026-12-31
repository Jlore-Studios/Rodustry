--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/audio/SoundControl.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: its thread is a pass in update(), and a host can have music all the time.

-- Controls playback of multiple audio tracks.
--
-- It is a client's (Vars.control.sound): it plays through Core.audio, whose engine a host gives (arc/audio/Soloud).
--
-- The translation:
--   - The ambient thread has no thread. Its passes, 20 a second by Time.nanos, run in updateLoops, before what they found
--     is read. One over more than SLICE sources goes on in the next frames, and what the pass before found holds until it ends.
--     With AudioThread.CELL, which a host sets, Hums does a pass: each source by turns, and those farther off a cell at a time.
--   - loop(sound, volume), loop(sound, pos, volume) and loop(sound, pos, volume, pitch) are one method. The static one, on
--     a SoundData, is loopData.
--   - The port ships no sounds (gen/Sounds), and a place may have few. One that is never heard is asked for nothing: neither what
--     loops it nor those that hum with it add up their volumes. One that gets a file later begins from silence, as when
--     somebody comes near.
--   - findMusic does without Vars.mods, where Java's fails.
--   - SoundControl.always, which a host sets, has music all the time: what plays goes on until what comes after it has loaded (goOn in a world, and
--     play in the menu). Nothing here changes without it.
--   - goesOnWith takes over a track that a host has begun before there was a game to play it.
local AudioBus = require("../arc/audio/AudioBus")
local Core = require("../arc/Core")
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local Fi = require("../arc/files/Fi")
local FileTree = require("../core/FileTree")
local Filters = require("../arc/audio/Filters")
local Hums = require("./Hums")
local Interval = require("../arc/util/Interval")
local Mathf = require("../arc/math/Mathf")
local Music = require("../arc/audio/Music")
local MusicContainer = require("./MusicContainer")
local Musics = require("../gen/Musics")
local Num = require("../java/Num")
local ObjectMap = require("../arc/struct/ObjectMap")
local Seq = require("../arc/struct/Seq")
local Sound = require("../arc/audio/Sound")
local Sounds = require("../gen/Sounds")
local StatusEffects = require("../content/StatusEffects")
local Threads = require("../arc/util/Threads")
local Time = require("../arc/util/Time")
local Vars: any = require("../Vars")

local f32 = Num.f32

-- Whether a sound can be heard when it is asked to play: it is loaded and its file isn't empty, or it loads when it is first played.
local function plays(sound: any): boolean
	return not sound.silent and (sound:valid() or sound:isLazy())
end

local SoundControl = {}
SoundControl.__index = SoundControl

export type SoundControl = any

-- What a host sets for a game that is to have music all the time. prepare: has a track load, and says whether it is "here", "comes" or is "never"
-- to come. ahead: how many seconds before the end of a track the next is chosen. After patience ticks one that still comes makes way for another,
-- and if there was none at all they are tried again after `again`. level: how loud a world's are, from 0 to 1. Upstream's tracks are some ten
-- decibels louder than a shot, which matters little while there is hardly ever one.
export type Always = {
	prepare: (music: any) -> string,
	ahead: number,
	patience: number,
	again: number,
	level: number,
}
SoundControl.always = nil :: Always?

local SoundData = {}
SoundData.__index = SoundData

function SoundData.new(): any
	return setmetatable({
		volume = 0,
		pitch = 0,
		total = 0,
		sumX = 0,
		sumY = 0,
		soundID = 0,
		curVolume = 0,
		totalVolume = 0,
		sound = nil,
	}, SoundData)
end

function SoundData.clone(self: any): any
	return setmetatable(table.clone(self), SoundData)
end

local function resetData(data: any)
	data.pitch = 0
	data.volume = 0
	data.total = 0
	data.totalVolume = 0
	data.sumX = 0
	data.sumY = 0
end

SoundControl.SoundData = SoundData

local AudioThread = {}
AudioThread.__index = AudioThread

local targetFps = 20
local targetNanos = Num.idiv(Time.millisToNanos(1000), targetFps)

-- How many sources a frame asks at most. A sector with a large base has a thousand.
AudioThread.SLICE = 250
-- How many units wide the cells are that Hums has them in, or nil for upstream's way, which asks each in every pass.
AudioThread.CELL = nil :: number?

function AudioThread.new(): any
	return setmetatable({
		running = true,
		-- Whether it has been started.
		started = false,
		-- Time.nanos when the last pass ran.
		lastPass = -math.huge,
		sources = Seq.new(false, 16),
		-- The source that the pass goes on with, and how many it asks. None goes on while the first is 0.
		at = 0,
		size = 0,
		inputSources = {} :: { any },
		sounds = ObjectMap.new(),
		--buffer that is built up on the audio thread
		localData = Seq.new(),
		--buffer for output sound data
		outputData = Seq.new(),
		hums = nil,
	}, AudioThread)
end

-- A pass by Hums.
function AudioThread.hum(self: any, cell: number)
	local hums = self.hums
	if hums == nil then
		hums = Hums.new(cell)
		self.hums = hums
	end
	for _, source in self.sources do
		hums:add(source)
	end
	self.sources:clear()
	for _, source in self.inputSources do
		hums:add(source)
	end
	table.clear(self.inputSources)
	self.outputData:clear()
	for _, data in hums:pass(plays, SoundData.new) do
		self.outputData:add(data)
	end
end

-- A pass, or as much of it as one frame does.
function AudioThread.doLoop(self: any)
	local sources = self.sources
	if self.at == 0 then
		-- Taken before the new ones are added, as upstream does: they are heard from the next pass.
		self.size = sources.size
		self.localData:clear()

		for _, source in self.inputSources do
			sources:add(source)
		end
		table.clear(self.inputSources)
	end

	local i, size = self.at, self.size
	local asked = 0
	while i < size do
		if asked == AudioThread.SLICE then
			self.at, self.size = i, size
			return
		end
		asked += 1
		local item = sources:get(i)
		if item:isValid() then
			local sound = item:getAmbientSound()
			if plays(sound) and item:shouldAmbientSound() then
				local volume = item:getAmbientVolume()
				if volume > f32(0.00001) then
					local data = self.sounds:getProv(sound, SoundData.new)
					data.sound = sound

					local silent = data.volume == 0

					SoundControl.loopData(data, sound, item, volume, 1)

					if silent and data.volume > 0 then
						self.localData:add(data)
					end
				end
			end
		else
			sources:removeInt(i) --unordered swap
			i -= 1
			size -= 1
		end
		i += 1
	end
	self.at = 0

	--copy built-up data to output buffer
	self.outputData:clear()
	for _, data in self.localData do
		self.outputData:add(data:clone())
	end

	--reset data for next iteration
	self.sounds:each(function(_sound: any, data: any)
		resetData(data)
	end)
end

function AudioThread.start(self: any)
	self.started = true
end

-- One turn of upstream's run(), once a pass is due.
function AudioThread.run(self: any)
	if not self.started or not self.running then
		return
	end
	if self.at == 0 then
		if Time.nanos() - self.lastPass < targetNanos then
			return
		end
		self.lastPass = Time.nanos()
	end

	if Vars.state:isMenu() then
		self.running = false
	elseif Vars.state:isPlaying() then
		if AudioThread.CELL ~= nil then
			self:hum(AudioThread.CELL)
		else
			self:doLoop()
		end
	end
end

SoundControl.AudioThread = AudioThread

function SoundControl.new(): SoundControl
	-- Upstream's order: the engine numbers what it makes.
	local uiBus = AudioBus.new()
	local filter = Filters.BiquadFilter.new()
	filter:set(0, 500, 1)

	local self: any = setmetatable({
		finTime = 120,
		foutTime = 120,
		musicInterval = f32(3 * Time.toMinutes),
		musicChance = f32(0.8),
		musicWaveChance = f32(0.46),

		-- normal, ambient music, plays at any time
		ambientMusic = Seq.new(),
		-- darker music, used in times of conflict
		darkMusic = Seq.new(),
		-- music used explicitly after boss spawns
		bossMusic = Seq.new(),

		uiBus = uiBus,

		lastRandomPlayed = nil,
		timer = Interval.new(4),
		lastPlayed = 0,
		current = nil,
		fade = 0,
		silenced = false,
		keepSilentField = false,

		ambientThread = nil,
		launchingAmbientThread = false,
		localData = Seq.new(),

		wasPlaying = false,
		filter = filter,

		sounds = ObjectMap.new(),

		-- With always: for how many ticks the track has been awaited, and whether it has been heard. The tracks that never were, and the last one that
		-- was. The one that comes next, for how long it has been awaited, and how many ticks there are until one is chosen again. The boss's that comes
		-- once the one that plays has faded out, and whether a processor asked for that one. And what a world begins with, unless it is in trouble.
		awaited = 0,
		heard = false,
		unheard = {} :: { [any]: boolean },
		last = nil,
		following = nil,
		followingAwaited = 0,
		waits = 0,
		level = 1,
		boss = nil,
		asked = false,
		first = nil,
	}, SoundControl)

	Events.on(EventType.ClientLoadEvent, function()
		self:reload()
	end)

	--only run music 10 seconds after a wave spawns
	Events.on(EventType.WaveEvent, function()
		Time.run(f32(Mathf.random(8, 15) * 60), function()
			local state = Vars.state
			if state.rules.disableMusic then
				return
			end

			local boss = state.rules.spawns:containsBoolf(function(group: any): boolean
				return group:getSpawned(state.wave - 2) > 0 and group.effect == (StatusEffects :: any).boss
			end)

			if SoundControl.always ~= nil then
				-- Something plays already, and makes way for a boss's.
				if boss and not self.asked and not self:getBossMusic():contains(self.current) then
					self.boss = self:choose(self:getBossMusic())
				end
			elseif boss then
				self:playOnce(self:choose(self:getBossMusic()))
			elseif Mathf.chance(self.musicWaveChance) then
				self:playRandom()
			end
		end)
	end)

	self:setupFilters()

	Events.on(EventType.ResetEvent, function()
		self.lastPlayed = Time.millis()
		self.following, self.waits, self.boss = nil, 0, nil
		if SoundControl.always ~= nil and self.current ~= nil then
			-- Until the next world's first track is there.
			self.silenced = false
			self.current:setLooping(true)
		end

		--stop all in-game voices
		Core.audio.soundBus:stop()
		Core.audio.soundBus:play()

		self.launchingAmbientThread = false
		if self.ambientThread ~= nil then
			self.ambientThread.running = false
			self.ambientThread = nil
		end
	end)

	return self
end

function SoundControl.setupFilters(self: SoundControl)
	Core.audio.soundBus:setFilter(0, self.filter)
	Core.audio.soundBus:setFilterParam(0, Filters.paramWet, 0)
end

function SoundControl.reload(self: SoundControl)
	self.current = nil
	self.fade = 0
	self.ambientMusic = Seq.with(Musics.game1, Musics.game3, Musics.game6, Musics.game8, Musics.game9, Musics.fine)
	self.darkMusic = Seq.with(Musics.game2, Musics.game5, Musics.game7, Musics.game4)
	self.bossMusic = Seq.with(Musics.boss1, Musics.boss2, Musics.game2, Musics.game5)

	--setup UI bus for all sounds that are in the UI folder
	for _, sound in Core.assets:getAll(Sound, Seq.new()) do
		-- Each is looked for among all assets.
		Threads.rest()
		local file = Fi.get(Core.assets:getAssetFileName(sound))
		if file:parent():name() == "ui" then
			sound:setBus(self.uiBus)
		end
	end

	Events.fire(EventType.MusicRegisterEvent.new())
end

function SoundControl.stop(self: SoundControl)
	self.silenced = true
	if self.current ~= nil then
		self.current:stop()
		self.current = nil
		self.fade = 0
	end
end

-- Update and play the right music track.
function SoundControl.update(self: SoundControl)
	local state, ui = Vars.state, Vars.ui
	local paused = state:isGame() and Core.scene:hasDialog()
	local playing = state:isGame()

	if SoundControl.always ~= nil and self.current ~= nil and self.current:getPosition() > 0 then
		self.heard = true
	end

	--check if current track is finished
	if self.current ~= nil and not self.current:isPlaying() then
		self:ended()
		self.current = nil
		self.fade = 0
	end

	--fade the lowpass filter in/out, poll every 30 ticks just in case performance is an issue
	if self.timer:get(1, 30) then
		Core.audio.soundBus:fadeFilterParam(0, Filters.paramWet, if paused then 1 else 0, f32(0.4))
	end

	--play/stop ordinary effects
	if playing ~= self.wasPlaying then
		self.wasPlaying = playing

		if playing then
			Core.audio.soundBus:play()
			self:setupFilters()
		else
			--stopping a single audio bus stops everything else, yay!
			Core.audio.soundBus:stop()
			--play music bus again, as it was stopped above
			Core.audio.musicBus:play()

			Core.audio.soundBus:play()
		end
	end

	Core.audio:setPaused(Core.audio.soundBus.id, state:isPaused())

	if self.keepSilentField then
		self.keepSilentField = false
		self:stop()
	elseif state:isMenu() then
		self.silenced = false
		if ui.planet:isShown() then
			self:play(self:stands(ui.planet.state.planet.launchMusic))
		elseif ui.editor:isShown() then
			self:play(Musics.editor)
		elseif SoundControl.always ~= nil and Vars.net:active() and self.current ~= nil then
			-- on the way from one of a server's worlds to its next, which has its own in a moment
			self:play(self.current)
		else
			self:play(self:stands(Musics.menu))
		end
	elseif state.rules.editor then
		self.silenced = false
		self:play(Musics.editor)
	elseif SoundControl.always ~= nil and not state.rules.disableMusic then
		self:goOn(SoundControl.always)
	else
		--this just fades out the last track to make way for ingame music
		self:silence()

		if not state.rules.disableMusic then
			if self:alwaysPlayMusic() then
				if self.current == nil then
					self:playRandom()
				end
			elseif Time.timeSinceMillis(self.lastPlayed) > f32(f32(1000 * self.musicInterval) / 60) then
				--chance to play it per interval
				if Mathf.chance(self.musicChance) then
					self.lastPlayed = Time.millis()
					self:playRandom()
				end
			end
		end
	end

	self:updateLoops()
end

-- The track is over, or never began. One that nobody has, or that the host can't get, is passed over from here on.
function SoundControl.ended(self: SoundControl)
	if self.heard then
		self.last = self.current
	elseif SoundControl.always ~= nil and Vars.state:isGame() then
		self.unheard[self.current] = true
	end
	self.heard, self.awaited, self.asked = false, 0, false
end

-- With always: has a world's first track on its way while the game still loads. A host calls it once what plays meanwhile is there, until it
-- returns true: the tracks' files are read one after another.
function SoundControl.beginAhead(self: SoundControl): boolean
	local always = SoundControl.always
	if always == nil or Core.settings:getInt("musicvol", 100) == 0 then
		return true
	end
	local calm = Seq.with(Musics.game1, Musics.game3, Musics.game6, Musics.game8, Musics.game9, Musics.fine)
	self.first = calm:random()
	return always.prepare(self.first) ~= "never"
end

-- The world's next track, once it has loaded, or nil.
function SoundControl.follows(self: SoundControl, always: Always): any?
	if self.following == nil then
		if self.waits > 0 then
			self.waits -= Time.delta
			return nil
		end
		self.following, self.followingAwaited = self:pick(), 0
		if self.following == nil then
			return nil
		end
	end
	local how = always.prepare(self.following)
	if how == "here" then
		return self.following
	end
	self.followingAwaited += Time.delta
	if how == "never" or self.followingAwaited > always.patience then
		self.unheard[self.following] = true
		self.following = nil
	end
	return nil
end

-- A frame of a world that has music all the time. What plays, be it the menu's or the last world's, goes on until its own is there, and is
-- followed at once.
function SoundControl.goOn(self: SoundControl, always: Always)
	local current = self.current
	if not self:shouldPlay() then
		if current ~= nil then
			current:setVolume(0)
		end
		self.fade = 0
		return
	end

	local comes: any? = nil
	if self.boss ~= nil then
		local how = always.prepare(self.boss)
		if how == "here" then
			comes = self.boss
		elseif how == "never" then
			self.boss = nil
		end
	end
	if comes == nil then
		if current == nil or not self.silenced or current:getLength() - current:getPosition() < always.ahead then
			comes = self:follows(always)
		end
		if current == nil and comes == nil and self.last ~= nil and always.prepare(self.last) == "here" then
			-- Rather the same again than none.
			comes = self.last
		end
	end

	if current ~= nil then
		local leaves = comes ~= nil and (not self.silenced or comes == self.boss)
		self.fade = Mathf.clamp(
			f32(self.fade + (if leaves then -f32(Time.delta / self.foutTime) else f32(Time.delta / self.finTime)))
		)
		if not leaves or self.fade > f32(0.01) then
			current:setVolume(f32(f32(self.fade * self:volumeMultiplier()) * self.level))
			if self.heard then
				return
			end
			self.awaited += Time.delta
			if self.awaited <= always.patience then
				return
			end
		end
		current:stop()
		self:ended()
		self.current = nil
	end
	if comes ~= nil then
		self.heard, self.awaited, self.asked, self.silenced = false, 0, false, true
		self.following, self.boss = nil, if comes == self.boss then nil else self.boss
		self:playOnce(comes)
	end
end

-- The track for a menu, or another if the host never gets that one.
function SoundControl.stands(self: SoundControl, music: any?): any?
	local always = SoundControl.always
	-- For a player who has it off none is even loaded.
	if always == nil or music == nil or music == self.current or not self:shouldPlay() then
		return music
	elseif always.prepare(music) ~= "never" then
		return music
	end
	for _, other in { Musics.menu, Musics.launch } do
		if other == self.current or always.prepare(other) ~= "never" then
			return other
		end
	end
	return music
end

-- Goes on with a track that a host has begun, as loud as it is.
function SoundControl.goesOnWith(self: SoundControl, music: any, fade: number)
	self.current, self.fade, self.level = music, fade, 1
end

function SoundControl.keepSilent(self: SoundControl)
	self.keepSilentField = true
end

function SoundControl.playMusic(self: SoundControl, music: any?, interrupt: boolean)
	if interrupt and self.current ~= nil then
		self.current:stop()
		self.current = nil
	end
	self:playOnce(music)
	if self.current == music then
		self.silenced = true --music played successfully, don't fade it out
		self.asked, self.boss = music ~= nil, nil
		self.heard, self.awaited = false, 0
	end
end

function SoundControl.isPlaying(self: SoundControl): boolean
	return self.current ~= nil and self.current:isPlaying()
end

function SoundControl.getCurrent(self: SoundControl): any?
	return self.current
end

-- One of these at random, but not the last one again. With always, none that was never heard either: then one of the ambient ones, and if there
-- is no other the last one.
function SoundControl.choose(self: SoundControl, list: any): any?
	if SoundControl.always == nil then
		return list:randomExclude(self.lastRandomPlayed)
	end
	local first = self.first
	if first ~= nil and list:contains(first) then
		self.first = nil
		return first
	end
	for _, from in { list, self:getAmbientMusic() } do
		local left = Seq.new()
		for _, music in from do
			if music ~= self.lastRandomPlayed and not self.unheard[music] then
				left:add(music)
			end
		end
		if left.size > 0 then
			return left:random()
		end
	end
	local last = self.lastRandomPlayed
	if last ~= nil and not self.unheard[last] and (list:contains(last) or self:getAmbientMusic():contains(last)) then
		return last
	end
	-- There is none. Some may only have come too late, so all have another chance, though not at once.
	table.clear(self.unheard)
	self.waits = SoundControl.always.again
	return nil
end

-- Plays a random track.
function SoundControl.playRandom(self: SoundControl)
	self:playOnce(self:pick())
end

-- One for how the world is now.
function SoundControl.pick(self: SoundControl): any?
	if Vars.state:boss() ~= nil then
		return self:choose(self:getBossMusic())
	elseif self:isDark() then
		return self:choose(self:getDarkMusic())
	else
		return self:choose(self:getAmbientMusic())
	end
end

function SoundControl.alwaysPlayMusic(_self: SoundControl): boolean
	local state = Vars.state
	return state.rules.alwaysPlayMusic
		or Core.settings:getBool("alwaysmusic")
		or (state:getPlanet() ~= nil and state:getPlanet().alwaysPlayMusic)
end

local function fromRules(containers: any): any
	local out = Seq.new()
	for _, container in containers do
		local music = MusicContainer.get(container)
		if music ~= nil then
			out:add(music)
		end
	end
	return out
end

function SoundControl.getBossMusic(self: SoundControl): any
	local state = Vars.state
	if state.rules.darkMusic ~= nil then
		return fromRules(state.rules.darkMusic)
	end
	local planet = state:getPlanet()
	return if planet ~= nil and planet.darkMusic ~= nil then planet.darkMusic else self.bossMusic
end

function SoundControl.getAmbientMusic(self: SoundControl): any
	local state = Vars.state
	if state.rules.ambientMusic ~= nil then
		return fromRules(state.rules.ambientMusic)
	end
	local planet = state:getPlanet()
	return if planet ~= nil and planet.ambientMusic ~= nil then planet.ambientMusic else self.ambientMusic
end

function SoundControl.getDarkMusic(self: SoundControl): any
	local state = Vars.state
	if state.rules.darkMusic ~= nil then
		return fromRules(state.rules.darkMusic)
	end
	local planet = state:getPlanet()
	return if planet ~= nil and planet.darkMusic ~= nil then planet.darkMusic else self.darkMusic
end

-- Whether to play dark music.
function SoundControl.isDark(_self: SoundControl): boolean
	local state = Vars.state
	local data = Vars.player.team:data()
	if data:hasCore() and data:core():healthf() < f32(0.85) then
		--core damaged -> dark
		return true
	end

	--it may be dark based on wave
	if Mathf.chance(f32(f32(math.log10(f32((state.wave - 17) / 19)) + 1) / 4)) then
		return true
	end

	--dark based on enemies
	return Mathf.chance(f32(f32(state.enemies / 70) + f32(0.1)))
end

function SoundControl.volumeMultiplier(_self: SoundControl): number
	return f32(f32(Core.settings:getInt("musicvol") / 100) * Mathf.clamp(Vars.state.rules.musicVolume))
end

-- Plays and fades in a music track. This must be called every frame.
-- If something is already playing, fades out that track and fades in this new music.
function SoundControl.play(self: SoundControl, music: any?)
	if not self:shouldPlay() then
		if self.current ~= nil then
			self.current:setVolume(0)
		end

		self.fade = 0
		return
	end

	if SoundControl.always ~= nil and music ~= nil and self.current ~= nil and music ~= self.current then
		-- What plays goes on until the other is there.
		if SoundControl.always.prepare(music) ~= "here" then
			music = self.current
		end
	end

	--update volume of current track
	if self.current ~= nil then
		self.current:setVolume(f32(f32(self.fade * self:volumeMultiplier()) * self.level))
	end

	--do not update once the track has faded out completely, just stop
	if self.silenced then
		return
	end

	if self.current == nil and music ~= nil then
		--begin playing in a new track
		self.current = music
		self.current:setLooping(true)
		self.fade, self.level = 0, 1
		self.current:setVolume(self.fade)
		self.current:play()
		self.silenced = false
	elseif self.current == music and music ~= nil then
		--fade in the playing track
		self.fade = Mathf.clamp(f32(self.fade + f32(Time.delta / self.finTime)))
	elseif self.current ~= nil then
		--fade out the current track
		self.fade = Mathf.clamp(f32(self.fade - f32(Time.delta / self.foutTime)))

		if self.fade <= f32(0.01) then
			--stop current track when it hits 0 volume
			self.current:stop()
			self.current = nil
			self.silenced = true
			if music ~= nil then
				--play newly scheduled track
				self.current = music
				self.fade, self.level = 0, 1
				self.current:setVolume(self.fade)
				self.current:setLooping(true)
				self.current:play()
				self.silenced = false
			end
		end
	end
end

-- Plays a music track once and only once. If something is already playing, does nothing.
function SoundControl.playOnce(self: SoundControl, music: any?)
	if self.current ~= nil or music == nil or not self:shouldPlay() then
		return --do not interrupt already-playing tracks
	end

	--save last random track played to prevent duplicates
	self.lastRandomPlayed = music

	--set fade to 1 and play it, stopping the current when it's done
	self.fade, self.level = 1, if SoundControl.always ~= nil then SoundControl.always.level else 1
	self.current = music
	self.current:setVolume(f32(self:volumeMultiplier() * self.level))
	self.current:setLooping(false)
	self.current:play()
end

function SoundControl.shouldPlay(_self: SoundControl): boolean
	return Core.settings:getInt("musicvol") > 0
end

-- Fades out the current track, unless it has already been silenced.
function SoundControl.silence(self: SoundControl)
	self:play(nil)
end

function SoundControl.findMusic(name: string?): any?
	if name == nil then
		return nil
	end
	local assets = Core.assets
	local cached = assets:getOrNull(name, Music)
		or assets:getOrNull(name .. ".ogg", Music)
		or assets:getOrNull(name .. ".mp3", Music)
		or assets:getOrNull("music/" .. name .. ".ogg", Music)
		or assets:getOrNull("music/" .. name .. ".mp3", Music)
	if cached == nil and Vars.mods ~= nil and Vars.mods:orderedMods():any() then
		--try loading a modded file
		if FileTree.getAudioPath("music/" .. name) == nil then
			return nil
		end
		return Vars.tree:loadMusic(name)
	end
	return cached
end

--loop system

function SoundControl.loop(self: SoundControl, sound: any, a: any, b: number?, c: number?)
	if Vars.headless then
		return
	end

	local pos, volume, pitch = a, b, c or 1
	if type(a) == "number" then
		pos, volume, pitch = Core.camera.position, a, 1
	end
	if sound == Sounds.none or volume :: number <= f32(0.00001) or not plays(sound) then
		return
	end

	SoundControl.loopData(self.sounds:getProv(sound, SoundData.new), sound, pos, volume :: number, pitch)
end

function SoundControl.loopData(data: any, sound: any, pos: any, volume: number, pitch: number)
	local baseVol = sound:calcFalloff(pos:getX(), pos:getY())
	local vol = f32(baseVol * volume)

	data.volume = f32(data.volume + vol)
	data.pitch = f32(data.pitch + f32(pitch * vol))
	data.volume = Mathf.clamp(data.volume, 0, 1)
	data.total = f32(data.total + baseVol)
	data.totalVolume = f32(data.totalVolume + vol)
	data.sumX = f32(data.sumX + f32(pos:getX() * baseVol))
	data.sumY = f32(data.sumY + f32(pos:getY() * baseVol))
end

function SoundControl.addAmbientSource(self: SoundControl, source: any)
	if Vars.headless then
		return
	end

	if self.launchingAmbientThread and self.ambientThread ~= nil then
		--directly add to buffer while thread is launching; this prevents a million add calls to the queue during map load
		self.ambientThread.sources:add(source)
	elseif self.ambientThread ~= nil then
		table.insert(self.ambientThread.inputSources, source)
	else
		self.launchingAmbientThread = true
		local thread = AudioThread.new()
		self.ambientThread = thread

		--start thread with all the sources that were added during launch
		Core.app:post(function()
			--only start if this is still the active thread, and only ever once
			if self.ambientThread == thread then
				thread:start()
				self.launchingAmbientThread = false
			end
		end)
	end
end

function SoundControl.updateLoops(self: SoundControl)
	local state = Vars.state
	--clear loops when in menu
	if not state:isGame() then
		self.sounds:clear()
		return
	end

	if state:isPaused() then
		return
	end

	local avol = f32(Core.settings:getInt("ambientvol", 100) / 100)

	self.sounds:each(function(sound: any, data: any)
		if data.soundID <= 0 and not plays(sound) then
			-- it turned out to have no file, or lost it
			data.curVolume = 0
			resetData(data)
			return
		end
		data.curVolume = Mathf.lerpDelta(data.curVolume, f32(data.volume * avol), f32(0.11))

		local play = data.curVolume > f32(0.01)
		local pan = if Mathf.zero(data.total, f32(0.0001))
			then 0
			else sound:calcPan(f32(data.sumX / data.total), f32(data.sumY / data.total))
		local pitch = if Mathf.zero(data.totalVolume, f32(0.0001)) then 1 else f32(data.pitch / data.totalVolume)
		if data.soundID <= 0 or not Core.audio:isPlaying(data.soundID) then
			if play then
				data.soundID = sound:loop(data.curVolume, pitch, pan)
				Core.audio:protect(data.soundID, true)
			end
		else
			if data.curVolume <= f32(0.001) then
				sound:stop()
				data.soundID = -1
				return
			end
			Core.audio:set(data.soundID, pan, data.curVolume)
			if not Mathf.equal(pitch, 1, f32(0.001)) then
				Core.audio:setPitch(data.soundID, pitch)
			end
		end

		resetData(data)
	end)

	--grab data from ambient thread
	local ambientThread = self.ambientThread
	if ambientThread ~= nil then
		ambientThread:run()
		self.localData:set(ambientThread.outputData)

		for _, data in self.localData do
			local target = self.sounds:getProv(data.sound, SoundData.new)

			target.pitch = data.pitch
			target.volume = data.volume
			target.total = data.total
			target.totalVolume = data.totalVolume
			target.sumX = data.sumX
			target.sumY = data.sumY
		end
	end
end

return SoundControl
