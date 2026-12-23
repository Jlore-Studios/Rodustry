--!strict
-- Rodustry: original file (GPL-3.0).
-- mindustry.gen.Musics, which upstream's annotation processor (AssetsProcess) generates from the files in
-- core/assets/music: each piece of music as a field by its file's name (Musics.menu). Sounds' header says what they are here.
local Core = require("../arc/Core")
local Music = require("../arc/audio/Music")
local SoundData = require("./SoundData")

local Musics: any = {}

for _, data in SoundData.music do
	Musics[data.name] = Music.new()
end

function Musics.load()
	for _, data in SoundData.music do
		Core.assets:load(data.path, Music).loaded = function(a: any)
			Musics[data.name] = a
		end
	end
end

return Musics
