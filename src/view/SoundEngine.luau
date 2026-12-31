--!strict
-- Rodustry: original file (GPL-3.0).
-- The sound engine behind Arc's audio (arc/audio/Soloud), for a host that can play a sound but knows no buses, limits,
-- priorities or fades. It keeps the voices as SoLoud does, and tells the host's speakers what to do with each.
--
--   local engine = SoundEngine.new(speakers, read)     read(path) gives a file's bytes, or nil
--   engine:install()                                   sets Soloud's functions. Then Core.audio = Audio.new()
--   engine:update(seconds)                             once a frame
--
-- A sound's file isn't audio here but a reference, SoundEngine.reference(sound, seconds): what the host calls the sound
-- and how long it is. An empty file is a sound that nobody has: it loads, and plays nothing.
--
-- A voice's end is by this engine's clock and the sound's length, so all but the speakers is the same on any host.
--
-- What Arc's own version of SoLoud decides, as its library does when it is run (docs/lanes/sounds.md). Its code isn't in the
-- Java:
--   - A sound's group has at most maxConcurrent voices of it. One more takes the place of the oldest that has played for
--     minConcurrentInterrupt seconds, both by the sound that comes, and whatever the priorities. If there is none, it doesn't
--     play.
--   - When all voices are taken, one more takes the oldest of the lowest priority, if that isn't above its own. A protected
--     one (music) is never taken.
-- A voice whose sound is still on its way to the host hasn't begun. One whose sound the host is refused is over, and for a minute that sound is
-- one that nobody has. Music that the host has stopped, as a phone does for a call, is over too, before its time.
-- A filter is known by its kind and parameters, and the speakers make of it what they can.
local Soloud = require("../core/arc/audio/Soloud")

local SoundEngine = {}
SoundEngine.__index = SoundEngine

-- How many voices sound at once.
SoundEngine.MOST_VOICES = 48
-- How long after its end a voice waits for speakers that are still at it, in seconds: the sound came late.
local LATE = 3
-- How long one waits for a sound that is still on its way, in seconds: a shot that comes later is of no use, and a protected
-- voice (music) has more to say. A loop waits as long as it takes.
local WAIT, LONG_WAIT = 3, 60
-- After how many seconds a sound that the host was refused is asked for again.
local AGAIN = 60
-- For how many seconds the host may have stopped a protected voice that has begun.
local HUSHED = 0.5

-- A filter as the speakers get it. wet, from 0 to 1, is how much of it is heard.
export type Filter = { kind: string, params: { number } }
-- What a voice plays through: a number of the speakers' own.
export type Channel = any

export type Speakers = {
	-- Starts a sound from its beginning. bus is a number for each bus, 0 for none.
	start: (
		self: any,
		sound: string,
		bus: number,
		volume: number,
		pitch: number,
		pan: number,
		loop: boolean,
		paused: boolean
	) -> Channel,
	setVolume: (self: any, channel: Channel, volume: number) -> (),
	setPitch: (self: any, channel: Channel, pitch: number) -> (),
	setPan: (self: any, channel: Channel, pan: number) -> (),
	setLoop: (self: any, channel: Channel, loop: boolean) -> (),
	setPaused: (self: any, channel: Channel, paused: boolean) -> (),
	seek: (self: any, channel: Channel, seconds: number) -> (),
	-- Whether a channel's sound has arrived. It begins by itself once it has.
	ready: (self: any, channel: Channel) -> boolean,
	-- Whether a channel's sound won't arrive. Speakers that can't tell have no such function.
	refused: ((self: any, channel: Channel) -> boolean)?,
	-- Has a sound on its way that will be started later. Whether it has arrived, or nil if it won't. Speakers that need none have no such function.
	prepare: ((self: any, sound: string) -> boolean?)?,
	-- Whether a channel that plays once is still heard.
	sounding: (self: any, channel: Channel) -> boolean,
	-- Whether the host has stopped a channel that is to play. Speakers whose host doesn't have no such function.
	stopped: ((self: any, channel: Channel) -> boolean)?,
	-- The channel is free from here on.
	stop: (self: any, channel: Channel) -> (),
	setBusVolume: (self: any, bus: number, volume: number) -> (),
	setBusFilter: (self: any, bus: number, index: number, filter: Filter?, wet: number) -> (),
}

type Source = {
	handle: number,
	-- The host's name of the sound, or nil for a bus or a sound that nobody has.
	sound: string?,
	length: number,
	bus: boolean,
	priority: number,
	most: number,
	group: number,
	interrupt: number,
	loop: boolean,
	single: boolean,
	filters: { [number]: number },
}

type Voice = {
	id: number,
	source: Source,
	-- The voice of the bus it plays on, or nil.
	on: Voice?,
	channel: Channel?,
	volume: number,
	pitch: number,
	pan: number,
	loop: boolean,
	paused: boolean,
	protected: boolean,
	-- Seconds since it began, while not paused, and where in the sound it is.
	age: number,
	position: number,
	-- Whether its sound had arrived when it was last asked.
	begun: boolean,
	-- For how many seconds a protected one hasn't been heard.
	hushed: number,
	-- A bus's filters: how much of each is heard, and the fade it is in.
	wet: { [number]: number },
	fades: { [number]: { from: number, to: number, seconds: number, passed: number } },
}

export type SoundEngine = typeof(setmetatable(
	{} :: {
		speakers: Speakers,
		read: (path: string) -> buffer?,
		sources: { [number]: Source },
		filters: { [number]: Filter },
		handles: number,
		-- The oldest first.
		voices: { Voice },
		byId: { [number]: Voice },
		ids: number,
		-- The seconds that went by, and when the host was refused which sound.
		clock: number,
		refused: { [string]: number },
	},
	SoundEngine
))

local MARK = "rodustry sound"

function SoundEngine.reference(sound: string, seconds: number): buffer
	return buffer.fromstring(`{MARK}\n{sound}\n{seconds}`)
end

function SoundEngine.new(speakers: Speakers, read: (path: string) -> buffer?): SoundEngine
	return setmetatable({
		speakers = speakers,
		read = read,
		sources = {},
		filters = {},
		handles = 0,
		voices = {},
		byId = {},
		ids = 0,
		clock = 0,
		refused = {},
	}, SoundEngine)
end

local function newHandle(self: SoundEngine): number
	self.handles += 1
	return self.handles
end

local function newSource(self: SoundEngine, sound: string?, length: number, bus: boolean): number
	local handle = newHandle(self)
	self.sources[handle] = {
		handle = handle,
		sound = sound,
		length = length,
		bus = bus,
		priority = 0,
		most = 0,
		-- One of its own. A game's are above 0.
		group = -handle,
		interrupt = 0,
		loop = false,
		single = false,
		filters = {},
	}
	return handle
end

local function load(self: SoundEngine, bytes: buffer): number
	if buffer.len(bytes) == 0 then
		return newSource(self, nil, 0, false)
	end
	local sound, seconds = string.match(buffer.tostring(bytes), `^{MARK}\n([^\n]+)\n([^\n]+)$`)
	local length = tonumber(seconds)
	if sound == nil or length == nil then
		error("ArcRuntimeException: File found, but could not be loaded", 0)
	end
	return newSource(self, sound, length, false)
end

local function loadFile(self: SoundEngine, path: string): number
	local bytes = self.read(path)
	if bytes == nil then
		error("ArcRuntimeException: File not found", 0)
	end
	return load(self, bytes)
end

local function end_(self: SoundEngine, voice: Voice)
	local at = table.find(self.voices, voice)
	if at == nil then
		return
	end
	table.remove(self.voices, at)
	self.byId[voice.id] = nil
	if voice.channel ~= nil then
		self.speakers:stop(voice.channel)
	end
	if voice.source.bus then
		-- All that plays on a bus stops with it.
		for i = #self.voices, 1, -1 do
			local other = self.voices[i]
			if other ~= nil and other.on == voice then
				end_(self, other)
			end
		end
	end
end

local function showFilter(self: SoundEngine, bus: Voice, index: number)
	local handle = bus.source.filters[index]
	self.speakers:setBusFilter(
		bus.source.handle,
		index,
		if handle ~= nil then self.filters[handle] else nil,
		bus.wet[index] or 1
	)
end

-- The oldest voice of a group that has played for so many seconds.
local function oldestOf(self: SoundEngine, group: number, interrupt: number): Voice?
	for _, voice in self.voices do
		if voice.source.group == group and not voice.protected and voice.age >= interrupt then
			return voice
		end
	end
	return nil
end

-- The oldest voice that may go for one of this priority, of those with the lowest.
local function leastOf(self: SoundEngine, priority: number): Voice?
	local found: Voice? = nil
	for _, voice in self.voices do
		local source = voice.source
		if
			not source.bus
			and not voice.protected
			and source.priority <= priority
			and (found == nil or source.priority < found.source.priority)
		then
			found = voice
		end
	end
	return found
end

local function play(
	self: SoundEngine,
	handle: number,
	on: Voice?,
	volume: number,
	pitch: number,
	pan: number,
	loop: boolean
): number
	local source = self.sources[handle]
	if source.sound == nil and not source.bus then
		return 0
	end
	local since = if source.sound ~= nil then self.refused[source.sound] else nil
	if since ~= nil and self.clock - since < AGAIN then
		return 0
	end
	if source.single then
		for i = #self.voices, 1, -1 do
			local voice = self.voices[i]
			if voice ~= nil and voice.source == source then
				end_(self, voice)
			end
		end
	end
	if not source.bus then
		local group, count = 0, 0
		for _, voice in self.voices do
			count += if voice.source.bus then 0 else 1
			group += if voice.source.group == source.group then 1 else 0
		end
		if source.most > 0 and group >= source.most then
			local gone = oldestOf(self, source.group, source.interrupt)
			if gone == nil then
				return 0
			end
			end_(self, gone)
		elseif count >= SoundEngine.MOST_VOICES then
			local gone = leastOf(self, source.priority)
			if gone == nil then
				return 0
			end
			end_(self, gone)
		end
	end
	self.ids += 1
	local voice: Voice = {
		id = self.ids,
		source = source,
		on = on,
		channel = nil,
		volume = volume,
		pitch = pitch,
		pan = pan,
		loop = loop or source.loop,
		paused = false,
		protected = false,
		age = 0,
		position = 0,
		begun = source.bus,
		hushed = 0,
		wet = {},
		fades = {},
	}
	table.insert(self.voices, voice)
	self.byId[voice.id] = voice
	if source.bus then
		self.speakers:setBusVolume(handle, volume)
		for index in source.filters do
			showFilter(self, voice, index)
		end
	else
		local bus = if on ~= nil then on.source.handle else 0
		voice.channel =
			self.speakers:start(source.sound :: string, bus, volume, pitch, pan, voice.loop, on ~= nil and on.paused)
	end
	return voice.id
end

-- Whether a voice is held, by itself or by its bus.
local function held(voice: Voice): boolean
	return voice.paused or (voice.on ~= nil and voice.on.paused)
end

local function pause(self: SoundEngine, voice: Voice, paused: boolean)
	if voice.paused == paused then
		return
	end
	for _, other in self.voices do
		if other.channel ~= nil and (other == voice or other.on == voice) then
			local before = held(other)
			voice.paused = paused
			if held(other) ~= before then
				self.speakers:setPaused(other.channel, paused)
			end
			voice.paused = not paused
		end
	end
	voice.paused = paused
end

-- Moves the voices on by so many seconds, ends those that are done, and goes on with the fades.
function SoundEngine.update(self: SoundEngine, seconds: number)
	self.clock += seconds
	for i = #self.voices, 1, -1 do
		local voice = self.voices[i]
		if voice == nil or held(voice) then
			continue
		end
		voice.age += seconds
		if voice.source.bus then
			for index, fade in voice.fades do
				fade.passed += seconds
				local t = if fade.seconds > 0 then math.min(fade.passed / fade.seconds, 1) else 1
				voice.wet[index] = fade.from + (fade.to - fade.from) * t
				if t == 1 then
					voice.fades[index] = nil
				end
				showFilter(self, voice, index)
			end
			continue
		end
		if not voice.begun then
			voice.begun = self.speakers:ready(voice.channel)
			if not voice.begun then
				local refused = self.speakers.refused
				if refused ~= nil and refused(self.speakers, voice.channel) then
					self.refused[voice.source.sound :: string] = self.clock
					end_(self, voice)
				elseif not voice.loop and voice.age >= (if voice.protected then LONG_WAIT else WAIT) then
					end_(self, voice)
				end
				continue
			end
		end
		local stopped = self.speakers.stopped
		if voice.protected and stopped ~= nil then
			voice.hushed = if stopped(self.speakers, voice.channel) then voice.hushed + seconds else 0
		end
		local length = voice.source.length
		voice.position += seconds * voice.pitch
		if voice.position >= length then
			if voice.loop then
				voice.position = if length > 0 then voice.position % length else 0
			elseif voice.position >= length + LATE or not self.speakers:sounding(voice.channel) then
				end_(self, voice)
			end
		elseif voice.hushed >= HUSHED then
			end_(self, voice)
		end
	end
end

-- Has a source's sound on its way before it is played, and says whether it is "here", "comes" or is "never" to come. It may be asked each frame.
function SoundEngine.prepare(self: SoundEngine, handle: number): string
	local source = self.sources[handle]
	local sound = if source ~= nil then source.sound else nil
	if sound == nil then
		return "never"
	end
	local since, prepare = self.refused[sound], self.speakers.prepare
	if since ~= nil and self.clock - since < AGAIN then
		return "never"
	elseif prepare == nil then
		return "here"
	end
	local here = prepare(self.speakers, sound)
	if here == nil then
		self.refused[sound] = self.clock
		return "never"
	end
	return if here then "here" else "comes"
end

-- Sets the functions of arc/audio/Soloud.
function SoundEngine.install(self: SoundEngine)
	local speakers, sources, byId = self.speakers, self.sources, self.byId
	local S: { [string]: any } = Soloud

	function S.init() end
	function S.deinit()
		S.stopAll()
	end
	function S.backendString(): string
		return "Rodustry"
	end
	function S.backendId(): number
		return 0
	end
	function S.backendChannels(): number
		return 2
	end
	function S.backendSamplerate(): number
		return 44100
	end
	function S.backendBufferSize(): number
		return 0
	end
	-- SoLoud's, whose voices these are: 2.02.
	function S.version(): number
		return 202
	end
	function S.activeVoiceCount(): number
		return #self.voices
	end
	function S.stopAll()
		while #self.voices > 0 do
			end_(self, self.voices[#self.voices])
		end
	end
	function S.pauseAll(paused: boolean)
		for _, voice in self.voices do
			pause(self, voice, paused)
		end
	end

	local function filter(kind: string): () -> number
		return function(): number
			local handle = newHandle(self)
			self.filters[handle] = { kind = kind, params = {} }
			return handle
		end
	end
	local function set(handle: number, ...: number)
		self.filters[handle].params = { ... }
		for _, voice in self.voices do
			for index, other in voice.source.filters do
				if other == handle and voice.source.bus then
					showFilter(self, voice, index)
				end
			end
		end
	end
	local kinds: { [string]: string } = {
		Biquad = "biquad",
		Echo = "echo",
		Lofi = "lofi",
		Flanger = "flanger",
		BassBoost = "bassBoost",
		WaveShaper = "waveShaper",
		Robotize = "robotize",
		Freeverb = "freeverb",
	}
	for name, kind in kinds do
		S["filter" .. name] = filter(kind)
		S[kind .. "Set"] = set
	end
	-- Of all that sounds, and of a sound by itself: the speakers have none.
	function S.setGlobalFilter() end
	function S.sourceFilter(handle: number, index: number, filterHandle: number)
		local source = sources[handle]
		source.filters[index] = if filterHandle ~= 0 then filterHandle else nil :: any
		for _, voice in self.voices do
			if voice.source == source and source.bus then
				voice.wet[index], voice.fades[index] = nil :: any, nil :: any
				showFilter(self, voice, index)
			end
		end
	end
	function S.filterFade(id: number, index: number, attribute: number, value: number, seconds: number)
		local voice = byId[id]
		if voice ~= nil and attribute == 0 then
			voice.fades[index] = { from = voice.wet[index] or 1, to = value, seconds = seconds, passed = 0 }
		end
	end
	function S.filterSet(id: number, index: number, attribute: number, value: number)
		local voice = byId[id]
		if voice ~= nil and attribute == 0 then
			voice.fades[index] = nil :: any
			voice.wet[index] = value
			if voice.source.bus then
				showFilter(self, voice, index)
			end
		end
	end

	function S.busNew(): number
		return newSource(self, nil, 0, true)
	end

	function S.idSeek(id: number, seconds: number)
		local voice = byId[id]
		if voice ~= nil and voice.channel ~= nil then
			voice.position = math.max(seconds, 0)
			speakers:seek(voice.channel, voice.position)
		end
	end
	function S.idVolume(id: number, volume: number)
		local voice = byId[id]
		if voice ~= nil and voice.volume ~= volume then
			voice.volume = volume
			if voice.source.bus then
				speakers:setBusVolume(voice.source.handle, volume)
			else
				speakers:setVolume(voice.channel, volume)
			end
		end
	end
	function S.idGetVolume(id: number): number
		local voice = byId[id]
		return if voice ~= nil then voice.volume else 0
	end
	function S.idPan(id: number, pan: number)
		local voice = byId[id]
		if voice ~= nil and voice.pan ~= pan then
			voice.pan = pan
			if voice.channel ~= nil then
				speakers:setPan(voice.channel, pan)
			end
		end
	end
	function S.idPitch(id: number, pitch: number)
		local voice = byId[id]
		if voice ~= nil and voice.pitch ~= pitch then
			voice.pitch = pitch
			if voice.channel ~= nil then
				speakers:setPitch(voice.channel, pitch)
			end
		end
	end
	function S.idPause(id: number, paused: boolean)
		local voice = byId[id]
		if voice ~= nil then
			pause(self, voice, paused)
		end
	end
	function S.idGetPause(id: number): boolean
		local voice = byId[id]
		return voice ~= nil and voice.paused
	end
	function S.idProtected(id: number, protect: boolean)
		local voice = byId[id]
		if voice ~= nil then
			voice.protected = protect
		end
	end
	function S.idStop(id: number)
		local voice = byId[id]
		if voice ~= nil then
			end_(self, voice)
		end
	end
	function S.idLooping(id: number, looping: boolean)
		local voice = byId[id]
		if voice ~= nil and voice.loop ~= looping then
			voice.loop = looping
			if voice.channel ~= nil then
				speakers:setLoop(voice.channel, looping)
			end
		end
	end
	function S.idGetLooping(id: number): boolean
		local voice = byId[id]
		return voice ~= nil and voice.loop
	end
	function S.idPosition(id: number): number
		local voice = byId[id]
		return if voice ~= nil then voice.position else 0
	end
	function S.idValid(id: number): boolean
		return byId[id] ~= nil
	end

	function S.wavLoadBytes(bytes: buffer): number
		return load(self, bytes)
	end
	function S.wavLoadFile(path: string): number
		return loadFile(self, path)
	end
	S.streamLoadBytes, S.streamLoadFile = S.wavLoadBytes, S.wavLoadFile
	function S.wavLength(handle: number): number
		return sources[handle].length
	end
	S.streamLength = S.wavLength
	function S.sourceStop(handle: number)
		local source = sources[handle]
		for i = #self.voices, 1, -1 do
			local voice = self.voices[i]
			if voice ~= nil and voice.source == source then
				end_(self, voice)
			end
		end
	end
	function S.sourceDestroy(handle: number)
		S.sourceStop(handle)
		sources[handle] = nil
	end
	-- A sound too quiet to hear goes on, as SoLoud's do unless told otherwise.
	function S.sourceInaudible() end
	function S.sourcePlay(handle: number, volume: number?, pitch: number?, pan: number?, loop: boolean?): number
		return play(self, handle, nil, volume or 1, pitch or 1, pan or 0, loop == true)
	end
	function S.sourcePlayBus(
		handle: number,
		bus: number,
		volume: number,
		pitch: number,
		pan: number,
		loop: boolean
	): number
		for i = #self.voices, 1, -1 do
			local on = self.voices[i]
			if on.source.handle == bus then
				return play(self, handle, on, volume, pitch, pan, loop)
			end
		end
		-- A bus that doesn't play takes nothing.
		return 0
	end
	function S.sourceCount(handle: number): number
		local source, count = sources[handle], 0
		for _, voice in self.voices do
			count += if voice.source == source then 1 else 0
		end
		return count
	end
	function S.sourcePriority(handle: number, priority: number)
		sources[handle].priority = priority
	end
	function S.sourceMinConcurrentInterrupt(handle: number, seconds: number)
		sources[handle].interrupt = seconds
	end
	function S.sourceMaxConcurrent(handle: number, most: number)
		sources[handle].most = most
	end
	function S.sourceConcurrentGroup(handle: number, group: number)
		sources[handle].group = group
	end
	function S.sourceLoop(handle: number, loop: boolean)
		sources[handle].loop = loop
	end
	function S.sourceSingleInstance(handle: number, single: boolean)
		sources[handle].single = single
	end
end

return SoundEngine
