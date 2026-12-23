--!strict
-- Rodustry: derived from Arc arc-core/src/arc/audio/Music.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads by class are one method.

-- A Music instance represents a streamed audio file. The interface supports pausing, resuming and so on. When you are done
-- with using the Music instance you have to dispose it via the dispose() method.
--
-- Music instances are created via Core.audio:newMusic(file).
--
-- Note: any values provided will not be clamped, it is the developer's responsibility to do so
-- @author mzechner
--
-- load(bytes) and load(file) are one method, told apart by the argument. The machine's temporary folder is /tmp, as Java's
-- is on the server the port is.
local AudioSource = require("./AudioSource")
local Core = require("../Core")
local Files = require("../Files")
local Log = require("../util/Log")
local Num = require("../../java/Num")
local OS = require("../util/OS")
local Obj = require("../../java/Obj")
local Soloud = require("./Soloud")
local Throwable = require("../../java/Throwable")

local TMPDIR = "/tmp"

local Music: any = setmetatable({}, AudioSource :: any)
Music.__index = Music

export type Music = any

-- Loads music from a file, or, without one, creates an empty music instance. This instance cannot be played until loaded.
function Music.new(file: any?): Music
	local self: any = setmetatable({
		file = nil,
		voice = -1,
		looping = false,
		volume = 1,
		pitch = 1,
		pan = 0,
	}, Music)
	AudioSource.construct(self)
	if file ~= nil then
		self:load(file)
	end
	return self
end

-- Creates music from an external file without copying it.
function Music.create(file: any): Music
	local music = Music.new()
	local ok, e = pcall(function(): any
		music.file = file
		music.handle = Soloud.streamLoadFile(file:path())
		return nil
	end)
	if not ok then
		Log.errThrowable("Failed loading music from " .. Obj.toString(file), Throwable.of(e))
	end
	return music
end

local function caches(name: string): { any }
	local tmp = Core.files:absolute(TMPDIR):child(name)
	local data = Core.settings:getDataDirectory():child("cache"):child(name)
	--prefer cache dir on android
	if Core.app:isAndroid() then
		return { Core.files:cache(name), data, tmp }
	else
		return { data, Core.files:cache(name), tmp }
	end
end

function Music.load(self: Music, a: any)
	if type(a) == "buffer" then
		self.handle = Soloud.streamLoadBytes(a, buffer.len(a))
		return
	end
	local file = a
	self.file = file

	--on iOS, try to load from internal storage instead, as that prevents unnecessary copies
	if OS.isIos and file:type() == Files.FileType.internal then
		local ok = pcall(function(): any
			local path = Core.files:getInternalStoragePath()
			self.handle =
				Soloud.streamLoadFile((if string.sub(path, -1) == "/" then path else path .. "/") .. file:path())
			return nil
		end)
		if ok then
			return
		end
	end

	local last: string? = nil

	for _, result in caches(`{file:nameWithoutExtension()}__{file:length()}.{file:extension()}`) do
		--check if file already exists (use length as "hash")
		if not (result:exists() and not result:isDirectory() and result:length() == file:length()) then
			--save to the cached file
			file:copyTo(result)
		end

		for _, path in { result:file():getCanonicalPath(), result:file():getAbsolutePath() } do
			local ok, handle = pcall(Soloud.streamLoadFile, path)
			if ok then
				self.handle = handle
				return
			end
		end
		last = "Error loading music: " .. result:file():getCanonicalPath()
	end

	if last ~= nil then
		error("ArcRuntimeException: " .. last, 0)
	end
end

function Music.play(self: Music)
	if self.handle == 0 or not Core.audio:initialized() then
		return
	end

	if Soloud.idValid(self.voice) and Soloud.idGetPause(self.voice) then
		self:pause(false)
	else
		self.voice = Soloud.sourcePlayBus(
			self.handle,
			Core.audio.musicBus.handle,
			self.volume,
			self.pitch,
			self.pan,
			self.looping
		)
		Soloud.idProtected(self.voice, true)
	end
end

function Music.pause(self: Music, pause: boolean)
	if self.handle == 0 or self.voice <= 0 then
		return
	end
	Soloud.idPause(self.voice, pause)
end

function Music.stop(self: Music)
	AudioSource.stop(self)
	self.voice = 0
end

function Music.isPlaying(self: Music): boolean
	if self.handle == 0 or self.voice <= 0 then
		return false
	end
	return Soloud.idValid(self.voice) and not Soloud.idGetPause(self.voice)
end

function Music.isLooping(self: Music): boolean
	return self.looping
end

function Music.setLooping(self: Music, isLooping: boolean)
	self.looping = isLooping
	if self.handle == 0 or self.voice <= 0 then
		return
	end
	Soloud.idLooping(self.voice, isLooping)
end

function Music.getVolume(self: Music): number
	return self.volume
end

function Music.setVolume(self: Music, volume: number)
	self.volume = volume
	if self.handle == 0 or self.voice <= 0 then
		return
	end
	Soloud.idVolume(self.voice, volume)
end

function Music.set(self: Music, pan: number, volume: number)
	self.volume = volume
	self.pan = pan
	if self.handle == 0 or self.voice <= 0 then
		return
	end
	Soloud.idVolume(self.voice, volume)
	Soloud.idPan(self.voice, pan)
end

function Music.getPosition(self: Music): number
	if self.handle == 0 then
		return 0
	end
	return Soloud.idPosition(self.voice)
end

function Music.setPosition(self: Music, position: number)
	if self.handle == 0 or self.voice <= 0 then
		return
	end
	Soloud.idSeek(self.voice, position)
end

-- The length in seconds
function Music.getLength(self: Music): number
	if self.handle == 0 or not Core.audio:initialized() then
		return 0
	end
	return Num.f32(Soloud.streamLength(self.handle))
end

function Music.toString(self: Music): string
	return "SoloudMusic: " .. Obj.toString(self.file)
end

return Music
