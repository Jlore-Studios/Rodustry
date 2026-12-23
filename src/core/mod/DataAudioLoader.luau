--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/mod/DataAudioLoader.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.
--
-- Loads the sounds and music a data pack brings. Headless, each is an empty Sound or Music, and the sounds have ids.
local Core = require("../arc/Core")
local Log = require("../arc/util/Log")
local Music = require("../arc/audio/Music")
local ObjectMap = require("../arc/struct/ObjectMap")
local ObjectSet = require("../arc/struct/ObjectSet")
local Seq = require("../arc/struct/Seq")
local Sound = require("../arc/audio/Sound")
local Sounds = require("../gen/Sounds")
local Vars = require("../Vars") :: any

local soundIdOffset = 100000

local DataAudioLoader = {}
DataAudioLoader.__index = DataAudioLoader

DataAudioLoader.prefix = "dp-"

type Fields = {
	loadedSounds: Seq.Seq,
	loadedMusic: Seq.Seq,
	registered: ObjectSet.ObjectSet,
	fileToName: ObjectMap.ObjectMap,
}

export type DataAudioLoader = typeof(setmetatable({} :: Fields, DataAudioLoader))

function DataAudioLoader.new(): DataAudioLoader
	return setmetatable({
		loadedSounds = Seq.new(),
		loadedMusic = Seq.new(),
		registered = ObjectSet.new(),
		fileToName = ObjectMap.new(),
	}, DataAudioLoader)
end

-- The name an asset registers under, or nil, with a warning, if there is one already.
local function realNameOf(self: DataAudioLoader, asset: any): string?
	local realName = DataAudioLoader.prefix .. string.gsub(asset.name, " ", "_")
	if self.registered:contains(realName) then
		Log.warn("Duplicate audio file: " .. asset.name)
		return nil
	end
	return realName
end

function DataAudioLoader.load(self: DataAudioLoader, sounds: any, musics: any)
	local nextSoundId = soundIdOffset + 1

	for _, asset in sounds do
		local realName = realNameOf(self, asset)
		if realName == nil then
			continue
		end

		local file = asset:getCacheFile()
		--large sounds become streams, standard ones don't
		local sound = if Vars.headless or file == nil
			then Sound.new()
			elseif file:length() > 100000 then Sound.createStream(file)
			else Sound.createLazy(file)
		self.loadedSounds:add(sound)

		Sounds.registerSound(sound, nextSoundId)
		nextSoundId += 1

		if Vars.headless or not Core.audio:initialized() or sound.file == nil then
			continue
		end

		Vars.logicVars:put("@sfx-" .. realName, nextSoundId - 1, false)

		Core.assets:addAsset(realName, Sound, sound)
		self.registered:add(realName)
		self.fileToName:put(file, realName)
	end

	for _, asset in musics do
		local realName = realNameOf(self, asset)
		if realName == nil then
			continue
		end

		local file = asset:getCacheFile()
		local music = if Vars.headless or file == nil then Music.new() else Music.create(file)
		self.loadedMusic:add(music)

		if Vars.headless or not Core.audio:initialized() or music.file == nil then
			continue
		end

		Core.assets:addAsset(realName, Music, music)
		self.registered:add(realName)
		self.fileToName:put(file, realName)
	end
end

-- The extension-less audio name of the cached file, including the prefix, or nil.
function DataAudioLoader.getName(self: DataAudioLoader, file: any): string?
	return self.fileToName:get(file)
end

function DataAudioLoader.unload(self: DataAudioLoader)
	for _, sound in self.loadedSounds do
		sound:dispose()
		Sounds.unregisterSound(sound)
	end

	for _, music in self.loadedMusic do
		music:dispose()
	end

	if not Vars.headless then
		for _, reg in self.registered do
			Vars.logicVars:remove("@sfx-" .. reg)
			--unloading shouldn't throw an error, but ignore it just in case
			pcall(Core.assets.unload, Core.assets, reg)
		end
	end

	self.loadedSounds:clear()
	self.loadedMusic:clear()
	self.registered:clear()
	self.fileToName:clear()
end

return DataAudioLoader
