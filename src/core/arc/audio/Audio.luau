--!strict
-- Rodustry: derived from Arc arc-core/src/arc/audio/Audio.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads by class are one method; its engine is a host's.

-- High-level wrapper for the Soloud library, which here is a host's (audio/Soloud): the host sets that, then Core.audio =
-- Audio.new(). A headless game's is mock/MockAudio.
--
-- The initialized field is initializedField, as initialized() has its name.
local ApplicationListener = require("../ApplicationListener")
local AudioBus = require("./AudioBus")
local AudioFilter = require("./AudioFilter")
local AudioSource = require("./AudioSource")
local Core = require("../Core")
local Disposable = require("../util/Disposable")
local Log = require("../util/Log")
local Music = require("./Music")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local Soloud = require("./Soloud")
local Sound = require("./Sound")
local Throwable = require("../../java/Throwable")

type AudioFilter = AudioFilter.AudioFilter
type AudioSource = AudioSource.AudioSource

local f32 = Num.f32

local Audio = {}
Audio.__index = Audio
Audio.isDisposed = Disposable.isDisposed

export type Audio = any

local function isFinite(x: number): boolean
	return x == x and math.abs(x) ~= math.huge
end

function Audio.construct(self: Audio, enabled: boolean?)
	self.globalPitch = 1
	-- Falloff when playing audio.
	self.falloff = 16000
	-- Default value for maximum instances of a sound. Must be set before a sound is loaded.
	self.defaultSoundMaxConcurrent = 6
	self.initializedField = false
	self.sfxVolume = 0
	-- Global bus for all sounds.
	self.soundBus = AudioBus.new()
	-- Global bus for all music.
	self.musicBus = AudioBus.new()
	if enabled ~= false then
		self:initialize()
	end
end

-- Initializes Soloud audio, unless enabled is false. If that fails, logs the error and disables audio.
function Audio.new(enabled: boolean?): Audio
	local self: any = setmetatable({}, Audio)
	Audio.construct(self, enabled)
	return self
end

function Audio.initialized(self: Audio): boolean
	return self.initializedField
end

local function start(self: Audio)
	Soloud.init()

	Log.info(
		"[Audio] Initialized SoLoud @ using @ at @hz / @ samples / @ channels",
		{
			Soloud.version(),
			Soloud.backendString(),
			Soloud.backendSamplerate(),
			Soloud.backendBufferSize(),
			Soloud.backendChannels(),
		} :: { any }
	)
	self.initializedField = true
	self.soundBus = AudioBus.new():init()
	self.musicBus = AudioBus.new():init()

	local listener: any = setmetatable({}, ApplicationListener)
	function listener.update(_: any)
		self.sfxVolume = f32(Core.settings:getInt("sfxvol") / 100)
	end
	function listener.pause(_: any)
		if Core.app:isMobile() then
			Soloud.pauseAll(true)
		end
	end
	function listener.resume(_: any)
		if Core.app:isMobile() then
			Soloud.pauseAll(false)
		end
	end
	Core.app:addListener(listener)
end

-- Intializes Soloud audio. If this fails, prints an error and disables audio.
function Audio.initialize(self: Audio)
	local ok, e = pcall(start :: (any) -> any, self)
	if not ok then
		Log.errThrowable("Failed to initialize audio, disabling sound", Throwable.of(e))
	end
end

-- Loads a sound, logging an error and returning a dummy track upon failure.
function Audio.newSound(self: Audio, file: any): any
	if not self.initializedField then
		return Sound.new()
	end
	local ok, result = pcall(Sound.new :: (any) -> any, file)
	if not ok then
		Log.errThrowable("Error loading sound: " .. Obj.toString(file), Throwable.of(result))
		return Sound.new()
	end
	return result
end

-- Loads music, logging an error and returning a dummy track upon failure.
function Audio.newMusic(self: Audio, file: any): any
	if not self.initializedField then
		return Music.new()
	end
	local ok, result = pcall(Music.new :: (any) -> any, file)
	if not ok then
		Log.errThrowable("Error loading music: " .. Obj.toString(file), Throwable.of(result))
		return Music.new()
	end
	return result
end

function Audio.isPlaying(self: Audio, soundId: number): boolean
	if not self.initializedField then
		return false
	end
	return soundId > 0 and Soloud.idValid(soundId)
end

function Audio.protect(self: Audio, voice: number, protect: boolean)
	if not self.initializedField then
		return
	end
	Soloud.idProtected(voice, protect)
end

function Audio.play(self: Audio, source: AudioSource, volume: number, pitch: number, pan: number, loop: boolean): number
	if not self.initializedField or source.handle == 0 then
		return -1
	end
	return Soloud.sourcePlay(source.handle, volume, pitch, pan, loop)
end

-- Stops every instance of an AudioSource, or the one sound with this id.
function Audio.stop(self: Audio, a: AudioSource | number)
	if not self.initializedField then
		return
	end
	if type(a) == "number" then
		Soloud.idStop(a)
	elseif a.handle ~= 0 then
		Soloud.sourceStop(a.handle)
	end
end

function Audio.setPaused(self: Audio, soundId: number, paused: boolean)
	if not self.initializedField then
		return
	end
	Soloud.idPause(soundId, paused)
end

function Audio.setLooping(self: Audio, soundId: number, looping: boolean)
	if not self.initializedField then
		return
	end
	Soloud.idLooping(soundId, looping)
end

function Audio.setPitch(self: Audio, soundId: number, pitch: number)
	if not self.initializedField then
		return
	end
	if isFinite(pitch) then
		Soloud.idPitch(soundId, Num.max(pitch, f32(0.001)))
	end
end

function Audio.setVolume(self: Audio, soundId: number, volume: number)
	if not self.initializedField then
		return
	end
	if isFinite(volume) then
		Soloud.idVolume(soundId, volume)
	end
end

function Audio.set(self: Audio, soundId: number, pan: number, volume: number)
	if not self.initializedField then
		return
	end
	if isFinite(volume) then
		Soloud.idVolume(soundId, volume)
	end
	if isFinite(pan) then
		Soloud.idPan(soundId, pan)
	end
end

function Audio.fadeFilterParam(
	self: Audio,
	voice: number,
	filter: number,
	attribute: number,
	value: number,
	timeSec: number
)
	if not self.initializedField then
		return
	end
	Soloud.filterFade(voice, filter, attribute, value, timeSec)
end

function Audio.setFilterParam(self: Audio, voice: number, filter: number, attribute: number, value: number)
	if not self.initializedField then
		return
	end
	Soloud.filterSet(voice, filter, attribute, value)
end

function Audio.setFilter(self: Audio, index: number, filter: AudioFilter?)
	if not self.initializedField then
		return
	end
	Soloud.setGlobalFilter(index, if filter == nil then 0 else filter.handle)
end

function Audio.countPlaying(self: Audio, source: AudioSource): number
	if not self.initializedField or source.handle <= 0 then
		return 0
	end
	return Soloud.sourceCount(source.handle)
end

function Audio.countTotalPlaying(self: Audio): number
	if not self.initializedField then
		return 0
	end
	return Soloud.activeVoiceCount()
end

function Audio.dispose(self: Audio)
	if not self.initializedField then
		return
	end
	Soloud.stopAll()
	Soloud.deinit()
	self.initializedField = false
end

return Audio
