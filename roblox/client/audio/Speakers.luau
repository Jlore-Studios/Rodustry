--!strict
-- Rodustry: original file (GPL-3.0).
-- What a SoundEngine plays through on Roblox: a Sound for each voice, a SoundGroup for each bus.
--
-- A Sound has no left and right of its own. One that isn't in the middle is on a point around the listener, whom this
-- puts at a fixed place, as far to a side as it pans, and no distance makes it quieter. One in the middle is flat, so
-- that music keeps its own two sides.
--
-- A sound's name is its content id, and if it is only a part of that file, the seconds where it begins and ends after it
-- (SoundPack): "rbxassetid://1 2.5 3". It plays and goes round between those two.
--
-- Of the filters, the lowpass, highpass and bandpass (biquad, the only one the game uses: a pause muffles the sounds) are an
-- equalizer's three bands, each as loud as the filter leaves a tone in its middle. The echo is an echo. The others aren't
-- heard.
local SoundService = game:GetService("SoundService")

local Speakers = {}
Speakers.__index = Speakers

-- Where the listener is: far below anything that is drawn.
local LISTENER = CFrame.new(0, -5000, 0)
-- Nothing around the listener gets quieter within this many studs.
local NEAR, FAR = 5000, 10000
-- How far from the listener a voice is, in studs.
local REACH = 10
-- How many Sounds that are done wait for a voice, of each sound.
local SPARE = 4
-- The equalizer's bands, by the tone in their middle, in Hz: up to 400, to 4000, and above.
local BANDS: { [string]: number } = { LowGain = 200, MidGain = 1265, HighGain = 8000 }
-- As quiet as an equalizer makes a band, in decibels.
local QUIETEST = -80

type Channel = { sound: Sound, point: Attachment?, name: string, from: number }

export type Speakers = typeof(setmetatable(
	{} :: {
		-- Where the part is that has the voices around it: the workspace.
		parent: Instance?,
		part: Part?,
		groups: { [number]: SoundGroup },
		effects: { [string]: SoundEffect },
		spare: { [string]: { Sound } },
	},
	Speakers
))

function Speakers.new(parent: Instance?): Speakers
	return setmetatable({
		parent = parent,
		part = nil :: Part?,
		groups = {},
		effects = {},
		spare = {},
	}, Speakers)
end

local function groupOf(self: Speakers, bus: number): SoundGroup
	local known: SoundGroup? = self.groups[bus]
	if known ~= nil then
		return known
	end
	local group = Instance.new("SoundGroup")
	group.Name = `Rodustry{bus}`
	group.Volume = 1
	group.Parent = SoundService
	self.groups[bus] = group
	return group
end

local function around(self: Speakers): Part
	if self.part ~= nil then
		return self.part
	end
	local part = Instance.new("Part")
	part.Name = "RodustrySpeakers"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.CFrame = LISTENER
	part.Parent = self.parent or workspace
	SoundService:SetListener(Enum.ListenerType.CFrame, LISTENER)
	self.part = part
	return part
end

local function place(self: Speakers, channel: Channel, pan: number)
	if channel.point == nil then
		if pan == 0 then
			return
		end
		local new = Instance.new("Attachment")
		new.Parent = around(self)
		channel.point = new
		channel.sound.Parent = new
	end
	local side = math.clamp(pan, -1, 1);
	(channel.point :: Attachment).Position = Vector3.new(side, 0, -math.sqrt(1 - side * side)) * REACH
end

function Speakers.start(
	self: Speakers,
	name: string,
	bus: number,
	volume: number,
	pitch: number,
	pan: number,
	loop: boolean,
	paused: boolean
): Channel
	local id, first, to = string.match(name, "^(%S+) (%S+) (%S+)$")
	local from = tonumber(first) or 0
	local spare = self.spare[name]
	local sound = if spare ~= nil then table.remove(spare) else nil
	if sound == nil then
		local new = Instance.new("Sound")
		new.SoundId = if id ~= nil then id else name
		if id ~= nil then
			local region = NumberRange.new(from, tonumber(to) :: number)
			new.PlaybackRegionsEnabled = true
			new.PlaybackRegion, new.LoopRegion = region, region
		end
		new.RollOffMode = Enum.RollOffMode.Linear
		new.RollOffMaxDistance = FAR
		new.RollOffMinDistance = NEAR
		sound = new
	end
	assert(sound ~= nil, "Speakers: no Sound")
	sound.Volume = volume
	sound.PlaybackSpeed = pitch
	sound.Looped = loop
	sound.SoundGroup = groupOf(self, bus)
	local channel: Channel = { sound = sound, point = nil, name = name, from = from }
	place(self, channel, pan)
	if channel.point == nil then
		sound.Parent = SoundService
	end
	-- A Sound tells its time in the whole file.
	sound.TimePosition = from
	sound:Play()
	if paused then
		sound:Pause()
	end
	return channel
end

function Speakers.setVolume(_self: Speakers, channel: Channel, volume: number)
	channel.sound.Volume = volume
end

function Speakers.setPitch(_self: Speakers, channel: Channel, pitch: number)
	channel.sound.PlaybackSpeed = pitch
end

function Speakers.setPan(self: Speakers, channel: Channel, pan: number)
	place(self, channel, pan)
end

function Speakers.setLoop(_self: Speakers, channel: Channel, loop: boolean)
	channel.sound.Looped = loop
end

function Speakers.setPaused(_self: Speakers, channel: Channel, paused: boolean)
	if paused then
		channel.sound:Pause()
	else
		channel.sound:Resume()
	end
end

function Speakers.seek(_self: Speakers, channel: Channel, seconds: number)
	channel.sound.TimePosition = channel.from + seconds
end

function Speakers.ready(_self: Speakers, channel: Channel): boolean
	return channel.sound.IsLoaded
end

function Speakers.sounding(_self: Speakers, channel: Channel): boolean
	return channel.sound.IsPlaying
end

function Speakers.stop(self: Speakers, channel: Channel)
	local sound = channel.sound
	sound:Stop()
	sound.Parent = nil
	if channel.point ~= nil then
		channel.point:Destroy()
	end
	local spare = self.spare[channel.name]
	if spare == nil then
		spare = {}
		self.spare[channel.name] = spare
	end
	if #spare < SPARE then
		table.insert(spare, sound)
	else
		sound:Destroy()
	end
end

function Speakers.setBusVolume(self: Speakers, bus: number, volume: number)
	groupOf(self, bus).Volume = volume
end

-- How much louder or quieter, in decibels, SoLoud's biquad filter leaves a tone: a second order filter, 0 for lowpass, 1 for
-- highpass and 2 for bandpass. wet mixes it with the sound as it was.
local function gain(params: { number }, tone: number, wet: number): number
	local kind, frequency, resonance = params[1], params[2], params[3]
	local s = tone / frequency
	local below = math.sqrt((1 - s * s) ^ 2 + (s / resonance) ^ 2)
	local through = (if kind == 0 then 1 elseif kind == 1 then s * s else s / resonance) / below
	return math.max(20 * math.log10(1 - wet + wet * through), QUIETEST)
end

function Speakers.setBusFilter(self: Speakers, bus: number, index: number, filter: any?, wet: number)
	local key = `{bus} {index}`
	local kind = if filter ~= nil then filter.kind else nil
	local class = if kind == "biquad" then "EqualizerSoundEffect" elseif kind == "echo" then "EchoSoundEffect" else nil
	local effect: SoundEffect? = self.effects[key]
	if effect ~= nil and effect.ClassName ~= class then
		effect:Destroy()
		self.effects[key] = nil :: any
		effect = nil
	end
	if filter == nil or class == nil or #filter.params == 0 then
		return
	end
	local shown: SoundEffect
	if effect ~= nil then
		shown = effect
	else
		shown = Instance.new(class) :: SoundEffect
		shown.Parent = groupOf(self, bus)
		self.effects[key] = shown
	end
	shown.Enabled = wet > 0
	if kind == "biquad" then
		for band, tone in BANDS do
			(shown :: any)[band] = gain(filter.params, tone, wet)
		end
	else
		local echo = shown :: EchoSoundEffect
		echo.Delay, echo.Feedback = filter.params[1], filter.params[2]
		echo.WetLevel = math.max(20 * math.log10(wet), QUIETEST)
		echo.DryLevel = 0
	end
end

return Speakers
