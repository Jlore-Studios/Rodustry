--!strict
-- Rodustry: original file (GPL-3.0).
-- Sounds for the specs of what plays them: a SoundService, and Sounds that move on when the test says so. A Sound here has
-- the members Roblox's has that the port uses, and another is an error.
--
--   local heard = sounds.use(world, { ["rbxassetid://1"] = 2.5 })     how long each sound is, in seconds
--   heard.service                   the SoundService
--   heard.listener                  where the listener was put, or nil
--   heard.playing()                 the Sounds that play and are somewhere they can be heard, in the order they were made
--   heard.pass(seconds)             time goes by
--   heard.refused["rbxassetid://1"] = true     Roblox won't load it: it is on its way for ever, and ContentProvider says that it failed
--   heard.loading["rbxassetid://1"] = true     its file is still on its way: what plays it stands still until that is nil
--                                   Tweens of a Sound (TweenService) go on with it
--   heard.takes = 3                 how many seconds a file takes, from when the first Sound with it was somewhere in the place
local host = require("./host")
local roblox: any = require("@lune/roblox")

local sounds = {}

local MEMBERS = {
	SoundId = "",
	Volume = 0.5,
	PlaybackSpeed = 1,
	Looped = false,
	TimePosition = 0,
	RollOffMode = roblox.Enum.RollOffMode.Inverse,
	RollOffMinDistance = 10,
	RollOffMaxDistance = 10000,
	IsPlaying = false,
	PlaybackRegionsEnabled = false,
	PlaybackRegion = roblox.NumberRange.new(0, 60000),
	LoopRegion = roblox.NumberRange.new(0, 60000),
}

-- What a Sound may have or not.
local OTHERS: { [string]: boolean } = { Parent = true, SoundGroup = true, Name = true }

-- The one in use. Lune takes a method for a class once.
local current: any = nil
roblox.implementMethod("SoundService", "SetListener", function(_service: any, kind: any, at: any)
	assert(kind == roblox.Enum.ListenerType.CFrame, "the listener is a CFrame")
	current.listener = at
end)

function sounds.use(world: any, lengths: { [string]: number }): any
	local heard: any =
		{ service = roblox.Instance.new("SoundService"), made = {}, listener = nil, loading = {}, refused = {} }
	-- The seconds that went by, and when each file was first asked for.
	local clock, asked = 0, {} :: { [string]: number }
	heard.takes = 0
	local function arrived(id: string): boolean
		return not heard.loading[id]
			and not heard.refused[id]
			and (heard.takes == 0 or (asked[id] ~= nil and clock - asked[id] >= heard.takes))
	end
	current = heard
	world.services.SoundService = heard.service
	world.services.ContentProvider.GetAssetFetchStatus = function(_self: any, id: string): any
		local Status = roblox.Enum.AssetFetchStatus
		return if heard.refused[id] then Status.Failure elseif not arrived(id) then Status.Loading else Status.Success
	end
	local tweens: { any } = {}
	world.services.TweenService = {
		Create = function(_self: any, sound: any, info: any, goal: any): any
			local tween: any = { sound = sound, seconds = info.Time, passed = 0, from = 0, to = goal.Volume }
			function tween.Play()
				tween.from = sound.Volume
				table.insert(tweens, tween)
			end
			function tween.Cancel()
				local at = table.find(tweens, tween)
				if at ~= nil then
					table.remove(tweens, at)
				end
			end
			return tween
		end,
	}
	world.makers.Sound = function(): any
		local members: any = table.clone(MEMBERS)
		local sound: any = host.attributed({})
		sound.Loaded, sound.AttributeChanged = host.signal(), host.signal()
		local set = sound.SetAttribute
		function sound.SetAttribute(self: any, name: string, value: any)
			set(self, name, value)
			sound.AttributeChanged:fire(name)
		end
		function sound.Play()
			members.IsPlaying = true
		end
		function sound.Pause()
			members.IsPlaying = false
		end
		function sound.Resume()
			members.IsPlaying = true
		end
		function sound.Stop()
			members.IsPlaying, members.TimePosition = false, 0
		end
		function sound.Destroy()
			members.Parent, members.destroyed = nil, true
		end
		setmetatable(sound, {
			__index = function(_: any, name: string): any
				if name == "IsLoaded" then
					return arrived(members.SoundId)
				end
				if MEMBERS[name] == nil and not OTHERS[name] then
					error(`a Sound has no {name}`, 2)
				end
				return members[name]
			end,
			__newindex = function(_: any, name: string, value: any)
				if name == "IsPlaying" or (MEMBERS[name] == nil and not OTHERS[name]) then
					error(`a Sound's {name} can't be set`, 2)
				end
				assert(not members.destroyed, "the Sound is destroyed")
				members[name] = value
				if name == "Parent" and value ~= nil then
					asked[members.SoundId] = asked[members.SoundId] or clock
				end
			end,
		})
		table.insert(heard.made, sound)
		return sound
	end
	function heard.playing(): { any }
		local out = {}
		for _, sound in heard.made do
			if sound.IsPlaying and sound.Parent ~= nil then
				table.insert(out, sound)
			end
		end
		return out
	end
	function heard.pass(seconds: number)
		for _, tween in table.clone(tweens) do
			tween.passed += seconds
			local part = math.min(tween.passed / tween.seconds, 1)
			tween.sound.Volume = tween.from + (tween.to - tween.from) * part
			if part == 1 then
				tween.Cancel()
			end
		end
		local before = clock
		clock += seconds
		for _, sound in heard.made do
			local since = asked[sound.SoundId]
			if since ~= nil and heard.takes > 0 and before - since < heard.takes and sound.IsLoaded then
				sound.Loaded:fire(sound.SoundId)
			end
		end
		for _, sound in heard.playing() do
			if not sound.IsLoaded then
				continue
			end
			local at, length = sound.TimePosition + seconds * sound.PlaybackSpeed, lengths[sound.SoundId] or 0
			local from, last = 0, length
			if sound.PlaybackRegionsEnabled then
				-- As the Sound's page says: a region is in the file's seconds, and one without a length is none. The loop's is
				-- inside the other.
				local whole, loop = sound.PlaybackRegion, sound.LoopRegion
				if whole.Min ~= whole.Max then
					from, last = math.max(whole.Min, 0), math.min(whole.Max, length)
				end
				if sound.Looped and loop.Min ~= loop.Max then
					from, last = math.max(from, loop.Min), math.min(last, loop.Max)
				end
			end
			if at >= last then
				if sound.Looped then
					at = from + (at - from) % (last - from)
				else
					sound.Stop()
					continue
				end
			end
			sound.TimePosition = at
		end
	end
	-- SoundService is Lune's own, in which no such Sound can be.
	world.load("roblox/client/audio/First").find = function(): any
		for _, sound in heard.made do
			if sound.Name == "RodustryMusic" and sound.Parent ~= nil then
				return sound
			end
		end
		return nil
	end
	return heard
end

return sounds
