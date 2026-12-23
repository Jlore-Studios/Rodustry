--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/core/FileTree.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a sound that fails to load logs its error.

-- Handles files in a modded context: a file a pack or mod adds stands in for the game's own at the same path.
--
-- The translation:
-- - Headless, Java's loadSound returns Sounds.none, a Sound with nothing in it. Sounds aren't ported, so FileTree.none
--   is one.
-- - An asset that fails to load prints its stack trace in Java. Here it goes to the log.
local Core = require("../arc/Core")
local Fi = require("../arc/files/Fi")
local Log = require("../arc/util/Log")
local Music: any = require("../arc/audio/Music")
local MusicLoader = require("../arc/assets/loaders/MusicLoader")
local ObjectMap = require("../arc/struct/ObjectMap")
local Sound: any = require("../arc/audio/Sound")
local SoundLoader = require("../arc/assets/loaders/SoundLoader")
local Vars = require("../Vars")

local FileTree = {}
FileTree.__index = FileTree

type Fields = {
	files: ObjectMap.ObjectMap,
	loadedSounds: ObjectMap.ObjectMap,
	loadedMusic: ObjectMap.ObjectMap,
}
export type FileTree = typeof(setmetatable({} :: Fields, FileTree))

-- The sound that plays nothing.
FileTree.none = Sound.new()

function FileTree.new(): FileTree
	return setmetatable({
		files = ObjectMap.new(),
		loadedSounds = ObjectMap.new(),
		loadedMusic = ObjectMap.new(),
	}, FileTree)
end

local function logError(t: any)
	Log.errThrowable(t)
end

function FileTree.addFile(self: FileTree, path: string, f: Fi.Fi)
	self.files:put((string.gsub(path, "\\", "/")), f)
end

-- Gets an asset file.
function FileTree.get(self: FileTree, path: string, safe: boolean?): Fi.Fi
	if self.files:containsKey(path) then
		return self.files:get(path)
	elseif self.files:containsKey("/" .. path) then
		return self.files:get("/" .. path)
	elseif Core.files == nil and not safe then --headless
		return Fi.get(path)
	else
		return Core.files:internal(path)
	end
end

-- Clears all mod files.
function FileTree.clear(self: FileTree)
	self.files:clear()
end

function FileTree.resolve(self: FileTree, fileName: string): Fi.Fi
	return self:get(fileName)
end

-- Loads a sound by name from the sounds/ folder. OGG and MP3 are supported; the extension is automatically added to the
-- end of the file name. Results are cached; consecutive calls to this method with the same name will return the same
-- sound instance.
function FileTree.loadSound(self: FileTree, soundName: string): any
	if Vars.headless then
		return FileTree.none
	end

	return self.loadedSounds:getProv(soundName, function(): any
		local name = "sounds/" .. soundName
		local path = FileTree.getAudioPath(name)

		local sound = Sound.new()

		if path == nil then
			return sound
		end
		local desc = Core.assets:load(path, Sound, SoundLoader.SoundParameter.new(sound))
		desc.errored = logError

		return sound
	end)
end

-- Loads a music file by name from the music/ folder. OGG and MP3 are supported; the extension is automatically added to
-- the end of the file name. Results are cached; consecutive calls to this method with the same name will return the same
-- music instance.
function FileTree.loadMusic(self: FileTree, musicName: string): any
	if Vars.headless then
		return Music.new()
	end

	return self.loadedMusic:getProv(musicName, function(): any
		local name = "music/" .. musicName
		local path = FileTree.getAudioPath(name)

		local music = Music.new()

		if path == nil then
			return music
		end
		local desc = Core.assets:load(path, Music, MusicLoader.MusicParameter.new(music))
		desc.errored = logError

		return music
	end)
end

function FileTree.getAudioPath(name: string): string?
	local ogg, mp3 = Vars.tree:get(name .. ".ogg"), Vars.tree:get(name .. ".mp3")
	if ogg:exists() then
		return name .. ".ogg"
	end
	if mp3:exists() then
		return name .. ".mp3"
	end

	Log.warn("Audio file not found: @ (.mp3 or .ogg)", { name })
	return nil
end

return FileTree
