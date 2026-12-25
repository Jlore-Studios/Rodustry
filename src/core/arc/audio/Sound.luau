--!strict
-- Rodustry: derived from Arc arc-core/src/arc/audio/Sound.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads by class are one method; lazy sounds load where they're played; `at` works out the volume in place.

-- A Sound is a short audio clip that can be played numerous times in parallel. It's completely loaded into memory, so only
-- load small audio files.
--
-- Sound instances are created via a call to Core.audio:newSound(file).
--
-- Calling play() returns an id to that instance of the sound. You can use this id to modify the playback of that sound
-- instance.
--
-- The translation:
-- - Java's play with an AudioBus after its other arguments, the one a subclass overrides, is playAudioBus. play takes the
--   rest: play(), play(bus), play(volume) and play(volume, pitch, pan, loop?, checkFrame?).
-- - at takes a position or its x and y, then pitch and volume, both 1 by default, and after x, y, pitch and volume, either
--   checkFrame or an AudioBus.
-- - load(bytes, stream) and load(file) are one method, told apart by the first argument.
-- - Java loads a lazy sound on another thread, and plays it once it has. Here it loads at once, and plays, but the play()
--   that loaded it still returns -1.
-- - Without a Core.audio or a Core.app, as in a headless game that has set none, nothing plays. Java's headless game has
--   both, and a volume of 0.
local AudioBus = require("./AudioBus")
local AudioSource = require("./AudioSource")
local Core = require("../Core")
local Log = require("../util/Log")
local Mathf = require("../math/Mathf")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local Soloud = require("./Soloud")
local Throwable = require("../../java/Throwable")
local Time = require("../util/Time")

type AudioBus = AudioBus.AudioBus

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local Sound: any = setmetatable({}, AudioSource :: any)
Sound.__index = Sound

export type Sound = any

function Sound.construct(self: Sound)
	AudioSource.construct(self)
	self.bus = if Core.audio == nil then nil else Core.audio.soundBus
	self.file = nil
	self.falloffOffset = 0
	self.minInterval = 16
	self.lastTimePlayed = 0
	self.lastVoice = 0
	self.lastVolume = 0
	self.stream = false
	self.lazyLoad = false
	self.currentlyLoading = false
	-- Not upstream's: whether its file is empty, as that of a sound which a host doesn't have. It loads, and is never heard.
	self.silent = false
end

-- Loads a sound from a file, or, without one, creates an empty sound. This sound cannot be played until it is loaded.
function Sound.new(file: any?): Sound
	local self: any = setmetatable({}, Sound)
	Sound.construct(self)
	if file ~= nil then
		self:load(file)
	end
	return self
end

-- Creates music from an external file without copying it.
function Sound.createStream(file: any): Sound
	local sound = Sound.new()
	local ok, e = pcall(function(): any
		sound.file = file
		sound.stream = true
		sound.handle = Soloud.streamLoadFile(file:path())
		return nil
	end)
	if not ok then
		Log.errThrowable("Failed loading sound from " .. Obj.toString(file), Throwable.of(e))
	end
	return sound
end

-- Creates a sound that only loads itself once played.
function Sound.createLazy(file: any): Sound
	local sound = Sound.new()
	sound:loadLazy(file)
	return sound
end

function Sound.load(self: Sound, a: any, stream: boolean?)
	if type(a) ~= "buffer" then
		self.file = a
		self:load(a:readBytes(), false)
		return
	end
	self.stream = stream == true
	self.silent = buffer.len(a) == 0
	self.handle = if stream then Soloud.streamLoadBytes(a, buffer.len(a)) else Soloud.wavLoadBytes(a, buffer.len(a))

	if Core.audio ~= nil and Core.audio.defaultSoundMaxConcurrent > 0 then
		self:setMaxConcurrent(Core.audio.defaultSoundMaxConcurrent)
	end
end

function Sound.loadLazy(self: Sound, file: any)
	self.file = file
	self.lazyLoad = true
end

function Sound.isLazy(self: Sound): boolean
	return self.lazyLoad or self.currentlyLoading
end

function Sound.checkLazyLoad(self: Sound, complete: () -> ())
	if self.handle == 0 and self.lazyLoad and not self.currentlyLoading and self.file ~= nil then
		self.currentlyLoading = true
		Core.executor:submit(function(): any
			local ok, e = pcall(function(): any
				--make sure it doesn't attempt lazy loading again
				self.lazyLoad = false
				self:load(self.file)
				self:setParamsAfterLoad()
				self.currentlyLoading = false
				complete()
				return nil
			end)
			if not ok then
				self.currentlyLoading = false
				Log.errThrowable("Error loading sound: " .. Obj.toString(self.file), Throwable.of(e))
			end
			return nil
		end)
	end
end

local function finite(x: number, otherwise: number): number
	return if x ~= x or math.abs(x) == math.huge then otherwise else x
end

-- Plays the sound. If the sound is already playing, it will be played again, concurrently.
-- volume: the volume in the range [0,1]
-- pitch: the pitch multiplier, 1 == default, >1 == faster, <1 == slower, the value has to be between 0.5 and 2.0
-- pan: panning in the range -1 (full left) to 1 (full right). 0 is center position.
-- checkFrame: if true, this sound will not be able to be played twice in the same frame.
-- Returns the id of the sound instance if successful, or -1 on failure.
function Sound.playAudioBus(
	self: Sound,
	volume: number,
	pitch: number,
	pan: number,
	loop: boolean,
	checkFrame: boolean,
	bus: AudioBus?
): number
	if Core.audio == nil or not Core.audio:initialized() or self.currentlyLoading then
		return -1
	end
	if self.handle == 0 and self.lazyLoad then
		self:checkLazyLoad(function()
			if not loop then
				self:playAudioBus(volume, pitch, pan, loop, checkFrame, bus)
			end
		end)
		return -1
	end
	if self.handle == 0 or bus == nil then
		return -1
	end

	if checkFrame and Time.timeSinceMillis(self.lastTimePlayed) <= self.minInterval then
		--when a sound was already played this frame, intensify the volume of the last played voice instead of playing a new one
		if volume > self.lastVolume then
			self.lastVolume = Num.max(self.lastVolume, Num.min(f32(self.lastVolume + volume), f32(volume * 1.25)))
			Core.audio:set(self.lastVoice, pan, self.lastVolume)
		end
		return -1
	end

	volume = finite(volume, 0)
	pan = finite(pan, 0)
	pitch = finite(pitch, 1)

	self.lastVolume = volume
	self.lastTimePlayed = Time.millis()
	self.lastVoice = Soloud.sourcePlayBus(
		self.handle,
		bus.handle,
		volume,
		Mathf.clamp(f32(pitch * Core.audio.globalPitch), f32(0.0001), 10),
		Mathf.clamp(pan, -1, 1),
		loop
	)
	return self.lastVoice
end

-- play(volume, pitch, pan, loop, checkFrame) plays the sound at its bus. play() automatically uses the "sfxvolume"
-- setting, and so does play(bus). play(volume) ignores it.
function Sound.play(
	self: Sound,
	a: (number | AudioBus)?,
	pitch: number?,
	pan: number?,
	loop: boolean?,
	checkFrame: boolean?
): number
	if Core.audio == nil then
		return -1
	end
	if AudioBus.instanceOf(a) then
		return self:playAudioBus(Core.audio.sfxVolume, 1, 0, false, true, a)
	end
	return self:playAudioBus(
		if a == nil then Core.audio.sfxVolume else a,
		pitch or 1,
		pan or 0,
		loop == true,
		checkFrame ~= false,
		self.bus
	)
end

-- Sets the bus that will be used for the next play of this SFX.
function Sound.setBus(self: Sound, bus: AudioBus?)
	self.bus = bus
end

function Sound.calcPan(_self: Sound, x: number, _y: number): number
	if Core.app == nil or Core.app:isHeadless() then
		return 0
	end

	local camera = Core.camera
	return Mathf.clamp(f32(f32(x - camera.position.x) / f32(camera.width / 2)), f32(-0.9), f32(0.9))
end

function Sound.calcVolume(self: Sound, x: number, y: number): number
	return if Core.audio == nil then 0 else f32(self:calcFalloff(x, y) * Core.audio.sfxVolume)
end

function Sound.calcFalloff(self: Sound, x: number, y: number): number
	if Core.app == nil or Core.app:isHeadless() then
		return 1
	end

	local position = Core.camera.position
	local dst2 =
		Num.max(f32(Mathf.dst2(x, y, position.x, position.y) - f32(self.falloffOffset * self.falloffOffset)), 0)
	return Mathf.clamp(f32(1 / f32(dst2 / Core.audio.falloff)))
end

-- Plays this sound at a certain position, with correct panning and volume applied. Automatically uses the "sfxvolume"
-- setting. at(x, y, pitch?, volume?, checkFrame?), at(x, y, pitch, volume, bus) or at(pos, pitch?, volume?).
function Sound.at(self: Sound, a: any, b: number?, c: number?, d: number?, e: (boolean | AudioBus)?): number
	if type(a) ~= "number" then
		return self:at(a:getX(), a:getY(), b, c)
	end
	if Core.audio == nil then
		return -1
	end
	local x, y = a, b :: number
	local pitch, volume = c or 1, d or 1
	-- calcVolume, in place: a crowd on foot is heard by dozens of steps a frame, and most are too far off.
	local app, vol = Core.app, 1
	if app ~= nil and not app:isHeadless() then
		local position, offset = Core.camera.position, self.falloffOffset
		local dx, dy = f32(position.x - x), f32(position.y - y)
		local dst2 = f32(f32(f32(dx * dx) + f32(dy * dy)) - f32(offset * offset))
		if dst2 > 0 then
			vol = f32(1 / f32(dst2 / Core.audio.falloff))
			vol = if vol > 1 then 1 else vol
		elseif dst2 ~= dst2 then
			vol = dst2
		end
	end
	vol = f32(f32(vol * Core.audio.sfxVolume) * volume)
	if vol < f32(0.005) then
		return -1 --discard
	end
	if
		e == nil
		and getmetatable(self) == Sound
		and not (vol > self.lastVolume)
		and self.handle ~= 0
		and Time.timeSinceMillis(self.lastTimePlayed) <= self.minInterval
	then
		-- One as loud was played in this frame. So playAudioBus would do nothing, whatever the panning.
		return -1
	end
	if AudioBus.instanceOf(e) then
		return self:playAudioBus(vol, pitch, self:calcPan(x, y), false, true, e)
	end
	return self:play(vol, pitch, self:calcPan(x, y), false, e ~= false)
end

-- Plays the sound, looping. If the sound is already playing, it will be played again, concurrently. The volume, the pitch
-- multiplier and the panning are 1, 1 and 0 by default.
function Sound.loop(self: Sound, volume: number?, pitch: number?, pan: number?): number
	return self:play(volume or 1, pitch or 1, pan or 0, true)
end

-- The length in seconds
function Sound.getLength(self: Sound): number
	if self.handle == 0 or not Core.audio:initialized() then
		return 0
	end
	return f32(if self.stream then Soloud.streamLength(self.handle) else Soloud.wavLength(self.handle))
end

-- Sets the minimum interval for playbacks of this sound, in milliseconds. Additional playback within this interval will not
-- play a new sound instance.
function Sound.setMinInterval(self: Sound, interval: number)
	self.minInterval = interval
end

function Sound.setFalloffOffset(self: Sound, falloffOffset: number)
	self.falloffOffset = falloffOffset
end

function Sound.toString(self: Sound): string
	return "Sound: " .. if self.file == nil then "(uninitialized)" else Obj.toString(self.file)
end

return Sound
