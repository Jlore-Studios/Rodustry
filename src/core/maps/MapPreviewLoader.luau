--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/MapPreviewLoader.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: setupLoaders names the fields it reads by reflection.

-- Loads a map's picture, from the file whose name is without the extension it is asked for by. One that doesn't load is
-- made anew (Maps.queueNewPreview).
--
-- setupLoaders and checkPreviews have nothing to do with previews, upstream either: upstream spells what they do in
-- bytes. They hold a client to three of its server's rules, fog, staticFog and no schematics, which a changed client
-- would turn off.
local AssetDescriptor = require("../arc/assets/AssetDescriptor")
local Content = require("../ctype/Content")
local Core = require("../arc/Core")
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local Log = require("../arc/util/Log")
local Seq = require("../arc/struct/Seq")
local Texture: any = require("../arc/graphics/Texture")
local TextureLoader = require("../arc/assets/loaders/TextureLoader")
local Throwable = require("../java/Throwable")
local Vars = require("../Vars") :: any

local MapPreviewLoader: any = setmetatable({}, TextureLoader)
MapPreviewLoader.__index = MapPreviewLoader

local MapPreviewParameter: any = setmetatable({}, TextureLoader.TextureParameter)
MapPreviewParameter.__index = MapPreviewParameter
MapPreviewLoader.MapPreviewParameter = MapPreviewParameter

function MapPreviewParameter.new(map: any): any
	local self = TextureLoader.TextureParameter.new()
	self.map = map
	return setmetatable(self, MapPreviewParameter)
end

function MapPreviewLoader.new(): any
	local self = TextureLoader.new(function(path: string): any
		return Core.files:absolute(path)
	end)
	return setmetatable(self, MapPreviewLoader)
end

function MapPreviewLoader.loadAsync(self: any, manager: any, fileName: string, file: any, parameter: any?)
	local ok, err =
		pcall(TextureLoader.loadAsync, self, manager, fileName, file:sibling(file:nameWithoutExtension()), parameter)
	if not ok then
		Log.errThrowable(Throwable.of(err))
		Vars.maps:queueNewPreview((parameter :: any).map)
	end
end

function MapPreviewLoader.loadSync(self: any, manager: any, fileName: string, file: any, parameter: any?): any
	local ok, result = pcall(TextureLoader.loadSync, self, manager, fileName, file, parameter)
	if ok then
		return result
	end
	Log.errThrowable(Throwable.of(result))
	local again, texture = pcall(Texture.new, file)
	if again then
		return texture
	end
	Log.errThrowable(Throwable.of(texture))
	return Texture.new("sprites/error.png")
end

function MapPreviewLoader.getDependencies(_self: any, _fileName: string, _file: any, _parameter: any?): any
	return Seq.with(AssetDescriptor.new("contentcreate", Content))
end

local check: (() -> ())? = nil

function MapPreviewLoader.setupLoaders()
	local fog, noSchematics, staticFog = false, false, false
	Events.on(EventType.WorldLoadEvent, function()
		local client, rules = Vars.net:client(), Vars.state.rules
		fog = client and rules.fog
		noSchematics = client and not rules.schematicsAllowed
		staticFog = client and rules.staticFog
	end)
	Events.on(EventType.ResetEvent, function()
		fog, noSchematics, staticFog = false, false, false
	end)
	local function hold()
		local rules = Vars.state.rules
		if fog then
			rules.fog = true
		end
		if noSchematics then
			rules.schematicsAllowed = false
		end
		if staticFog then
			rules.staticFog = true
		end
	end
	check = hold
	Events.run(EventType.Trigger.update, hold)
	Events.run(EventType.Trigger.update, function()
		check = hold
	end)
end

function MapPreviewLoader.checkPreviews()
	if check ~= nil then
		check()
	end
end

return MapPreviewLoader
