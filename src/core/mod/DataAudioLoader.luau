--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/mod/DataAudioLoader.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: a headless game's, which plays nothing.
--
-- Loads the sounds and music a data pack brings. Headless, upstream makes an empty Sound or Music for each and gives
-- the sounds ids, which nothing plays or reads by name: the port keeps nothing. With a client it errors.
--
-- Not yet ported: a client's sounds (Sounds, Core.audio and Core.assets).
local ObjectMap = require("../arc/struct/ObjectMap")
local Vars = require("../Vars") :: any

local DataAudioLoader = {}
DataAudioLoader.__index = DataAudioLoader

DataAudioLoader.prefix = "dp-"

export type DataAudioLoader = typeof(setmetatable({} :: { fileToName: ObjectMap.ObjectMap }, DataAudioLoader))

function DataAudioLoader.new(): DataAudioLoader
	return setmetatable({ fileToName = ObjectMap.new() }, DataAudioLoader)
end

function DataAudioLoader.load(_self: DataAudioLoader, sounds: any, musics: any)
	if not Vars.headless and sounds.size + musics.size > 0 then
		error("DataAudioLoader: not yet ported (Sounds)", 2)
	end
end

-- The extension-less audio name of the cached file, including the prefix, or nil.
function DataAudioLoader.getName(self: DataAudioLoader, file: any): string?
	return self.fileToName:get(file)
end

function DataAudioLoader.unload(self: DataAudioLoader)
	self.fileToName:clear()
end

return DataAudioLoader
