--!strict
-- Rodustry: derived from Arc arc-core/src/arc/audio/Soloud.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a table of functions a host sets, in place of the native library.

-- The sound engine, which Arc's audio classes call. Upstream's is the native SoLoud; here a host sets the functions of this
-- table, then makes an Audio. Until then each errors, and MockAudio, which a headless game uses, calls none.
--
-- A handle is a number for a loaded sound, a stream, a bus or a filter: any but 0, which is none. A voice, the id of one
-- sound as it plays, is a number above 0. A load that fails errors.
--
--   init()
--   deinit()
--   backendString(): string
--   backendId(): number
--   backendChannels(): number
--   backendSamplerate(): number
--   backendBufferSize(): number
--   version(): number
--   activeVoiceCount(): number
--   stopAll()
--   pauseAll(paused)
--   biquadSet(handle, type, frequency, resonance)
--   echoSet(handle, delay, decay, filter)
--   lofiSet(handle, sampleRate, bitDepth)
--   flangerSet(handle, delay, frequency)
--   waveShaperSet(handle, amount)
--   bassBoostSet(handle, amount)
--   robotizeSet(handle, freq, waveform)
--   freeverbSet(handle, mode, roomSize, damp, width)
--   filterBiquad(): handle
--   filterEcho(): handle
--   filterLofi(): handle
--   filterFlanger(): handle
--   filterBassBoost(): handle
--   filterWaveShaper(): handle
--   filterRobotize(): handle
--   filterFreeverb(): handle
--   setGlobalFilter(index, handle)
--   filterFade(voice, filter, attribute, value, timeSec)
--   filterSet(voice, filter, attribute, value)
--   busNew(): handle
--   idSeek(id, seconds)
--   idVolume(id, volume)
--   idGetVolume(id): number
--   idPan(id, pan)
--   idPitch(id, pitch)
--   idPause(id, pause)
--   idGetPause(voice): boolean
--   idProtected(id, protect)
--   idStop(voice)
--   idLooping(voice, looping)
--   idGetLooping(voice): boolean
--   idPosition(voice): number
--   idValid(voice): boolean
--   wavLoadBytes(bytes, length): handle
--   wavLoadFile(path): handle
--   streamLoadBytes(bytes, length): handle
--   streamLoadFile(path): handle
--   streamLength(handle): number
--   wavLength(handle): number
--   sourceDestroy(handle)
--   sourceInaudible(handle, tick, play)
--   sourcePlay(handle, volume?, pitch?, pan?, loop?): number
--   sourceCount(handle): number
--   sourcePlayBus(handle, busHandle, volume, pitch, pan, loop): number
--   sourcePriority(handle, priority)
--   sourceMinConcurrentInterrupt(handle, value)
--   sourceMaxConcurrent(handle, maxConcurrent)
--   sourceConcurrentGroup(handle, group)
--   sourceLoop(handle, loop)
--   sourceSingleInstance(handle, single)
--   sourceStop(handle)
--   sourceFilter(handle, index, filter)

local Soloud: { [string]: (...any) -> any } = {}

for _, name in
	{
		"init",
		"deinit",
		"backendString",
		"backendId",
		"backendChannels",
		"backendSamplerate",
		"backendBufferSize",
		"version",
		"activeVoiceCount",
		"stopAll",
		"pauseAll",
		"biquadSet",
		"echoSet",
		"lofiSet",
		"flangerSet",
		"waveShaperSet",
		"bassBoostSet",
		"robotizeSet",
		"freeverbSet",
		"filterBiquad",
		"filterEcho",
		"filterLofi",
		"filterFlanger",
		"filterBassBoost",
		"filterWaveShaper",
		"filterRobotize",
		"filterFreeverb",
		"setGlobalFilter",
		"filterFade",
		"filterSet",
		"busNew",
		"idSeek",
		"idVolume",
		"idGetVolume",
		"idPan",
		"idPitch",
		"idPause",
		"idGetPause",
		"idProtected",
		"idStop",
		"idLooping",
		"idGetLooping",
		"idPosition",
		"idValid",
		"wavLoadBytes",
		"wavLoadFile",
		"streamLoadBytes",
		"streamLoadFile",
		"streamLength",
		"wavLength",
		"sourceDestroy",
		"sourceInaudible",
		"sourcePlay",
		"sourceCount",
		"sourcePlayBus",
		"sourcePriority",
		"sourceMinConcurrentInterrupt",
		"sourceMaxConcurrent",
		"sourceConcurrentGroup",
		"sourceLoop",
		"sourceSingleInstance",
		"sourceStop",
		"sourceFilter",
	}
do
	Soloud[name] = function()
		return error(`UnsatisfiedLinkError: Soloud.{name}: the host has no sound engine`, 0)
	end
end

return Soloud
