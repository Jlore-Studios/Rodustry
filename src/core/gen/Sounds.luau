--!strict
-- Rodustry: original file (GPL-3.0).
-- mindustry.gen.Sounds, which upstream's annotation processor (AssetsProcess) generates from the files in
-- core/assets/sounds: each sound as a field by its file's name (Sounds.shootDuo), and its id, which a save or a packet
-- has in its place. SoundData has the names.
--
-- A sound here is a name and an id that plays nothing, as a headless game's is, until load() has Core.assets load its
-- file. The port ships none of the files (LICENSES.md): a host that has sounds of its own gives Core.assets the loader and
-- the files for them, or plays by getSoundId.
local Core = require("../arc/Core")
local IntMap = require("../arc/struct/IntMap")
local ObjectIntMap = require("../arc/struct/ObjectIntMap")
local Sound = require("../arc/audio/Sound")
local SoundData = require("./SoundData")

local Sounds: any = {}

local idToSound: any = IntMap.new()
local soundToId: any = ObjectIntMap.new()

-- Does not play anything.
Sounds.none = Sound.new()
-- Used a placeholder value for unset default values. This is usually reassigned in init() of the relevant block or unit.
-- Does not play anything.
Sounds.unset = Sound.new()

for i, data in SoundData.sounds do
	Sounds[data.name] = Sound.new()
	soundToId:put(Sounds[data.name], i - 1)
end

function Sounds.getSoundId(sound: any): number
	return soundToId:get(sound, -1)
end

function Sounds.getSound(id: number): any
	return idToSound:getProv(id, function()
		return Sounds.none
	end)
end

function Sounds.registerSound(sound: any, id: number)
	idToSound:put(id, sound)
	soundToId:put(sound, id)
end

function Sounds.unregisterSound(sound: any)
	local id = soundToId:get(sound, 0)
	if id ~= 0 then
		soundToId:remove(sound, 0)
		idToSound:remove(id)
	end
end

-- Not upstream's: the maps of what is registered, for tests/globals.luau to watch and put back.
function Sounds.maps(): { [string]: any }
	return { idToSound = idToSound, soundToId = soundToId }
end

function Sounds.load()
	for i, data in SoundData.sounds do
		Core.assets:load(data.path, Sound).loaded = function(a: any)
			Sounds[data.name] = a
			soundToId:put(a, i - 1)
			idToSound:put(i - 1, a)
		end
	end
end

return Sounds
