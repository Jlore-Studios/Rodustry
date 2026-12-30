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

-- The one in use. Lune takes a method for a class once.
local current: any = nil
roblox.implementMethod("SoundService", "SetListener", function(_service: any, kind: any, at: any)
	assert(kind == roblox.Enum.ListenerType.CFrame, "the listener is a CFrame")
	current.listener = at
end)

function sounds.use(world: any, lengths: { [string]: number }): any
	local heard: any =
		{ service = roblox.Instance.new("SoundService"), made = {}, listener = nil, loading = {}, refused = {} }
	current = heard
	world.services.SoundService = heard.service
	world.services.ContentProvider.GetAssetFetchStatus = function(_self: any, id: string): any
		local Status = roblox.Enum.AssetFetchStatus
		return if heard.refused[id] then Status.Failure elseif heard.loading[id] then Status.Loading else Status.Success
	end
	world.makers.Sound = function(): any
		local members: any = table.clone(MEMBERS)
		local sound: any = {}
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
					return not heard.loading[members.SoundId] and not heard.refused[members.SoundId]
				end
				if MEMBERS[name] == nil and name ~= "Parent" and name ~= "SoundGroup" then
					error(`a Sound has no {name}`, 2)
				end
				return members[name]
			end,
			__newindex = function(_: any, name: string, value: any)
				if name == "IsPlaying" or (MEMBERS[name] == nil and name ~= "Parent" and name ~= "SoundGroup") then
					error(`a Sound's {name} can't be set`, 2)
				end
				assert(not members.destroyed, "the Sound is destroyed")
				members[name] = value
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
	return heard
end

return sounds
