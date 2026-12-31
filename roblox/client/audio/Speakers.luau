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
local ContentProvider = game:GetService("ContentProvider")
local SoundService = game:GetService("SoundService")

local First = require("./First")

local Speakers = {}
Speakers.__index = Speakers

-- Where the listener is: far below anything that is drawn.
local LISTENER = CFrame.new(0, -5000, 0)
-- Nothing around the listener gets quieter within this many studs.
local NEAR, FAR = 5000, 10000
-- How far from the listener a voice is, in studs.
local REACH = 10
-- How many Sounds that are done wait for a voice, of each sound. One that was around the listener keeps its point: both leave and come back together.
local SPARE = 4
-- The equalizer's bands, by the tone in their middle, in Hz: up to 400, to 4000, and above.
local BANDS: { [string]: number } = { LowGain = 200, MidGain = 1265, HighGain = 8000 }
-- As quiet as an equalizer makes a band, in decibels.
local QUIETEST = -80

-- What its Sound was told last is kept, since telling it again costs as much as telling it something new.
type Channel = {
	sound: Sound,
	point: Attachment?,
	name: string,
	from: number,
	bus: number,
	volume: number,
	pitch: number,
	pan: number,
	loop: boolean,
}
-- A bus's filter, and what it was made of.
type Effect = { shown: SoundEffect, wet: number, params: { number } }

export type Speakers = typeof(setmetatable(
	{} :: {
		-- Where the part is that has the voices around it: the workspace.
		parent: Instance?,
		part: Part?,
		groups: { [number]: SoundGroup },
		effects: { [string]: Effect },
		spare: { [string]: { Channel } },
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

-- One in the middle that has no point yet stays flat.
local function place(self: Speakers, channel: Channel, pan: number)
	if pan == channel.pan then
		return
	end
	channel.pan = pan
	local point = channel.point
	if point == nil then
		local new = Instance.new("Attachment")
		new.Parent = around(self)
		channel.point = new
		channel.sound.Parent = new
		point = new
	end
	local side = math.clamp(pan, -1, 1);
	(point :: Attachment).Position = Vector3.new(side, 0, -math.sqrt(1 - side * side)) * REACH
end

-- first: a Sound that plays it already.
local function newChannel(name: string, first: Sound?): Channel
	local id, start, to = string.match(name, "^(%S+) (%S+) (%S+)$")
	local from = tonumber(start) or 0
	local new = first or Instance.new("Sound")
	if first == nil then
		new.SoundId = if id ~= nil then id else name
	end
	if first == nil and id ~= nil then
		local region = NumberRange.new(from, tonumber(to) :: number)
		new.PlaybackRegionsEnabled = true
		new.PlaybackRegion, new.LoopRegion = region, region
	end
	new.RollOffMode = Enum.RollOffMode.Linear
	new.RollOffMaxDistance = FAR
	new.RollOffMinDistance = NEAR
	-- Nothing it could be told is what it was told last.
	return {
		sound = new,
		point = nil,
		name = name,
		from = from,
		bus = -1,
		volume = -1,
		pitch = -1,
		pan = 0,
		loop = new.Looped,
	}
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
	local spare = self.spare[name]
	local first = if loop then First.take(name) else nil
	local channel = if first ~= nil
		then newChannel(name, first)
		else (if spare ~= nil then table.remove(spare) else nil) or newChannel(name)
	local sound = channel.sound
	self:setVolume(channel, volume)
	self:setPitch(channel, pitch)
	self:setLoop(channel, loop)
	if channel.bus ~= bus then
		channel.bus = bus
		sound.SoundGroup = groupOf(self, bus)
	end
	if pan ~= 0 then
		if channel.point ~= nil then
			channel.point.Parent = around(self)
		end
		place(self, channel, pan)
	else
		sound.Parent = SoundService
		if channel.point ~= nil then
			channel.point:Destroy()
			channel.point, channel.pan = nil, 0
		end
	end
	if first == nil or not first.IsPlaying then
		-- A Sound tells its time in the whole file.
		sound.TimePosition = channel.from
		sound:Play()
	end
	if paused then
		sound:Pause()
	end
	return channel
end

function Speakers.setVolume(_self: Speakers, channel: Channel, volume: number)
	if channel.volume ~= volume then
		channel.volume = volume
		channel.sound.Volume = volume
	end
end

function Speakers.setPitch(_self: Speakers, channel: Channel, pitch: number)
	if channel.pitch ~= pitch then
		channel.pitch = pitch
		channel.sound.PlaybackSpeed = pitch
	end
end

function Speakers.setPan(self: Speakers, channel: Channel, pan: number)
	place(self, channel, pan)
end

function Speakers.setLoop(_self: Speakers, channel: Channel, loop: boolean)
	if channel.loop ~= loop then
		channel.loop = loop
		channel.sound.Looped = loop
	end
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

-- Has Roblox load a sound before it is played. Whether it is there, or nil if Roblox won't load it.
function Speakers.prepare(self: Speakers, name: string): boolean?
	local spare = self.spare[name] or {}
	self.spare[name] = spare
	local channel: Channel? = spare[#spare]
	if channel == nil then
		channel = newChannel(name)
		table.insert(spare, channel :: Channel)
	end
	local known = channel :: Channel
	local sound = known.sound
	if known.point == nil and sound.Parent == nil then
		sound.Parent = SoundService
		task.spawn(function()
			-- What becomes of it, refused says.
			pcall(function()
				ContentProvider:PreloadAsync({ sound })
			end)
		end)
	end
	if sound.IsLoaded then
		return true
	end
	return if self:refused(known) then nil else false
end

-- Whether Roblox has said that it won't load it: the asset isn't there, or isn't this place's to play.
function Speakers.refused(_self: Speakers, channel: Channel): boolean
	local ok, status = pcall(function(): Enum.AssetFetchStatus
		return ContentProvider:GetAssetFetchStatus(channel.sound.SoundId)
	end)
	return ok and status == Enum.AssetFetchStatus.Failure
end

function Speakers.sounding(_self: Speakers, channel: Channel): boolean
	return channel.sound.IsPlaying
end

-- As a phone does for a call.
function Speakers.stopped(_self: Speakers, channel: Channel): boolean
	return not channel.sound.IsPlaying
end

function Speakers.stop(self: Speakers, channel: Channel)
	local sound, point = channel.sound, channel.point
	sound:Stop()
	local spare = self.spare[channel.name]
	if spare == nil then
		spare = {}
		self.spare[channel.name] = spare
	end
	if #spare < SPARE then
		if point ~= nil then
			point.Parent = nil
		else
			sound.Parent = nil
		end
		table.insert(spare, channel)
	else
		sound:Destroy()
		if point ~= nil then
			point:Destroy()
		end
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

-- The game fades the one of a pause in every frame, also while nothing about it changes.
function Speakers.setBusFilter(self: Speakers, bus: number, index: number, filter: any?, wet: number)
	local key = `{bus} {index}`
	local kind = if filter ~= nil then filter.kind else nil
	local class = if kind == "biquad" then "EqualizerSoundEffect" elseif kind == "echo" then "EchoSoundEffect" else nil
	local effect: Effect? = self.effects[key]
	if effect ~= nil and effect.shown.ClassName ~= class then
		effect.shown:Destroy()
		self.effects[key] = nil :: any
		effect = nil
	end
	if filter == nil or class == nil or #filter.params == 0 then
		return
	end
	local params: { number } = filter.params
	if effect == nil then
		local new = Instance.new(class) :: SoundEffect
		new.Parent = groupOf(self, bus)
		effect = { shown = new, wet = -1, params = {} }
		self.effects[key] = effect :: Effect
	end
	local known = effect :: Effect
	local same = known.wet == wet and #known.params == #params
	for i, value in params do
		same = same and known.params[i] == value
	end
	if same then
		return
	end
	known.wet, known.params = wet, table.clone(params)
	local shown = known.shown
	shown.Enabled = wet > 0
	if kind == "biquad" then
		for band, tone in BANDS do
			(shown :: any)[band] = gain(params, tone, wet)
		end
	else
		local echo = shown :: EchoSoundEffect
		echo.Delay, echo.Feedback = params[1], params[2]
		echo.WetLevel = math.max(20 * math.log10(wet), QUIETEST)
		echo.DryLevel = 0
	end
end

return Speakers
