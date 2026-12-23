--!strict
-- Rodustry: derived from Arc arc-core/src/arc/assets/loaders/SoundLoader.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: constructors that differ by type are one.

-- AssetLoader to load Sound instances.
-- @author mzechner
local AssetLoader = require("./AssetLoader")
local AssetLoaderParameters = require("../AssetLoaderParameters")
local AsynchronousAssetLoader = require("./AsynchronousAssetLoader")
local Core = require("../../Core")

local SoundLoader: any = setmetatable({}, AsynchronousAssetLoader)
SoundLoader.__index = SoundLoader

local SoundParameter: any = setmetatable({}, AssetLoaderParameters :: any)
SoundParameter.__index = SoundParameter
SoundLoader.SoundParameter = SoundParameter

export type SoundLoader = any
export type SoundParameter = any

-- new(sound?), the Sound to load into, or new(loadedCallback).
function SoundParameter.new(a: any?): SoundParameter
	local callback = if type(a) == "function" then a else nil
	local self = setmetatable({ sound = if callback == nil then a else nil }, SoundParameter)
	AssetLoaderParameters.construct(self, callback)
	return self
end

function SoundLoader.construct(self: SoundLoader, resolver: AssetLoader.FileHandleResolver)
	AssetLoader.construct(self, resolver)
	self.sound = nil
end

function SoundLoader.new(resolver: AssetLoader.FileHandleResolver): SoundLoader
	local self = setmetatable({}, SoundLoader)
	SoundLoader.construct(self, resolver)
	return self
end

-- The Sound instance currently loaded by this SoundLoader, otherwise nil if none has been loaded yet.
function SoundLoader.getLoadedSound(self: SoundLoader): any
	return self.sound
end

function SoundLoader.loadAsync(
	self: SoundLoader,
	_manager: any,
	_fileName: string,
	file: any,
	parameter: SoundParameter?
)
	if parameter ~= nil and parameter.sound ~= nil then
		self.sound = parameter.sound
		parameter.sound:load(file)
	else
		self.sound = Core.audio:newSound(file)
	end
end

function SoundLoader.loadSync(
	self: SoundLoader,
	_manager: any,
	_fileName: string,
	_file: any,
	_parameter: SoundParameter?
): any
	local sound = self.sound
	self.sound = nil
	return sound
end

function SoundLoader.getDependencies(
	_self: SoundLoader,
	_fileName: string,
	_file: any,
	_parameter: SoundParameter?
): any
	return nil
end

return SoundLoader
