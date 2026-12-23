--!strict
-- Rodustry: derived from Arc arc-core/src/arc/assets/loaders/MusicLoader.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: constructors that differ by type are one.

-- AssetLoader to load Music instances.
-- @author mzechner
local AssetLoader = require("./AssetLoader")
local AssetLoaderParameters = require("../AssetLoaderParameters")
local AsynchronousAssetLoader = require("./AsynchronousAssetLoader")
local Core = require("../../Core")
local Log = require("../../util/Log")
local Throwable = require("../../../java/Throwable")

local MusicLoader: any = setmetatable({}, AsynchronousAssetLoader)
MusicLoader.__index = MusicLoader

local MusicParameter: any = setmetatable({}, AssetLoaderParameters :: any)
MusicParameter.__index = MusicParameter
MusicLoader.MusicParameter = MusicParameter

export type MusicLoader = any
export type MusicParameter = any

-- new(music?), the Music to load into, or new(loadedCallback).
function MusicParameter.new(a: any?): MusicParameter
	local callback = if type(a) == "function" then a else nil
	local self = setmetatable({ music = if callback == nil then a else nil }, MusicParameter)
	AssetLoaderParameters.construct(self, callback)
	return self
end

function MusicLoader.construct(self: MusicLoader, resolver: AssetLoader.FileHandleResolver)
	AssetLoader.construct(self, resolver)
	self.music = nil
end

function MusicLoader.new(resolver: AssetLoader.FileHandleResolver): MusicLoader
	local self = setmetatable({}, MusicLoader)
	MusicLoader.construct(self, resolver)
	return self
end

-- The Music instance currently loaded by this MusicLoader, otherwise nil if none has been loaded yet.
function MusicLoader.getLoadedMusic(self: MusicLoader): any
	return self.music
end

function MusicLoader.loadAsync(
	self: MusicLoader,
	_manager: any,
	_fileName: string,
	file: any,
	parameter: MusicParameter?
)
	if parameter ~= nil and parameter.music ~= nil then
		self.music = parameter.music
		local ok, e = pcall(parameter.music.load, parameter.music, file)
		if not ok then
			Log.errThrowable(Throwable.of(e))
		end
	else
		self.music = Core.audio:newMusic(file)
	end
end

function MusicLoader.loadSync(
	self: MusicLoader,
	_manager: any,
	_fileName: string,
	_file: any,
	_parameter: MusicParameter?
): any
	local music = self.music
	self.music = nil
	return music
end

function MusicLoader.getDependencies(
	_self: MusicLoader,
	_fileName: string,
	_file: any,
	_parameter: MusicParameter?
): any
	return nil
end

return MusicLoader
