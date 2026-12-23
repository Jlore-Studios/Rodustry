--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/core/FileTree.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Handles files in a modded context.
local Core = require("../arc/Core")
local Fi = require("../arc/files/Fi")
local Log = require("../arc/util/Log")
local Music = require("../arc/audio/Music")
local MusicLoader = require("../arc/assets/loaders/MusicLoader")
local ObjectMap = require("../arc/struct/ObjectMap")
local Sound = require("../arc/audio/Sound")
local SoundLoader = require("../arc/assets/loaders/SoundLoader")
local Sounds = require("../gen/Sounds")
local lazy = require("../java/lazy")

local FileTree = {}
FileTree.__index = FileTree

export type FileTree = any

-- Vars makes a FileTree as it loads.
local vars = lazy(function(): any
	return (require :: any)("../Vars")
end)

function FileTree.new(): FileTree
	return setmetatable({
		files = ObjectMap.new(),
		loadedSounds = ObjectMap.new(),
		loadedMusic = ObjectMap.new(),
	}, FileTree)
end

function FileTree.addFile(self: FileTree, path: string, f: any)
	self.files:put((string.gsub(path, "\\", "/")), f)
end

-- Gets an asset file.
function FileTree.get(self: FileTree, path: string, safe: boolean?): any
	if self.files:containsKey(path) then
		return self.files:get(path)
	elseif self.files:containsKey("/" .. path) then
		return self.files:get("/" .. path)
	elseif Core.files == nil and not safe then -- headless
		return Fi.get(path)
	else
		return Core.files:internal(path)
	end
end

-- Clears all mod files.
function FileTree.clear(self: FileTree)
	self.files:clear()
end

function FileTree.resolve(self: FileTree, fileName: string): any
	return self:get(fileName)
end

-- Java's Throwable::printStackTrace.
local function printError(e: any)
	Log.errThrowable(e)
end

-- Loads a sound by name from the sounds/ folder. OGG and MP3 are supported; the extension is automatically added to the
-- end of the file name. Results are cached; consecutive calls to this method with the same name will return the same
-- sound instance.
function FileTree.loadSound(self: FileTree, soundName: string): any
	if vars().headless then
		return Sounds.none
	end

	return self.loadedSounds:getProv(soundName, function(): any
		local path = FileTree.getAudioPath("sounds/" .. soundName)

		local sound = Sound.new()

		if path == nil then
			return sound
		end
		local desc = Core.assets:load(path, Sound, SoundLoader.SoundParameter.new(sound))
		desc.errored = printError

		return sound
	end)
end

-- Loads a music file by name from the music/ folder. OGG and MP3 are supported; the extension is automatically added to
-- the end of the file name. Results are cached; consecutive calls to this method with the same name will return the same
-- music instance.
function FileTree.loadMusic(self: FileTree, musicName: string): any
	if vars().headless then
		return Music.new()
	end

	return self.loadedMusic:getProv(musicName, function(): any
		local path = FileTree.getAudioPath("music/" .. musicName)

		local music = Music.new()

		if path == nil then
			return music
		end
		local desc = Core.assets:load(path, Music, MusicLoader.MusicParameter.new(music))
		desc.errored = printError

		return music
	end)
end

function FileTree.getAudioPath(name: string): string?
	local tree = vars().tree
	local ogg, mp3 = tree:get(name .. ".ogg"), tree:get(name .. ".mp3")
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
