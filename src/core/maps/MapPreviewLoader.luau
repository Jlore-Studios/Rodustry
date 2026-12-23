--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/MapPreviewLoader.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the rules that setupLoaders guards are named, not reflected.

-- Loads a map's preview, and has the maps make a new one for a map whose file is gone.
--
-- setupLoaders has nothing to do with previews: while a client plays on a server, it holds the server's rules on fog,
-- schematics and static fog to what they were when the world loaded. Upstream spells their names in bytes and finds them
-- by reflection, to keep them out of a search.
local AssetDescriptor = require("../arc/assets/AssetDescriptor")
local Content = require("../ctype/Content")
local Core = require("../arc/Core")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local Log = require("../arc/util/Log")
local Seq = require("../arc/struct/Seq")
local Texture = require("../arc/graphics/Texture")
local TextureLoader: any = require("../arc/assets/loaders/TextureLoader")
local Throwable = require("../java/Throwable")
local Vars = require("../Vars")

local Trigger = EventType.Trigger

local MapPreviewLoader: any = setmetatable({}, TextureLoader)
MapPreviewLoader.__index = MapPreviewLoader

local MapPreviewParameter: any = setmetatable({}, TextureLoader.TextureParameter)
MapPreviewParameter.__index = MapPreviewParameter
MapPreviewLoader.MapPreviewParameter = MapPreviewParameter

export type MapPreviewLoader = any
export type MapPreviewParameter = any

function MapPreviewParameter.new(map: any): MapPreviewParameter
	local self = setmetatable(TextureLoader.TextureParameter.new(), MapPreviewParameter) :: any
	self.map = map
	return self
end

function MapPreviewLoader.new(): MapPreviewLoader
	local files: any = Core.files
	return setmetatable(
		TextureLoader.new(function(path: string): any
			return files:absolute(path)
		end),
		MapPreviewLoader
	)
end

function MapPreviewLoader.loadAsync(self: MapPreviewLoader, manager: any, fileName: string, file: any, parameter: any)
	local ok, thrown = pcall(function()
		TextureLoader.loadAsync(self, manager, fileName, file:sibling(file:nameWithoutExtension()), parameter)
	end)
	if not ok then
		Log.errThrowable(Throwable.of(thrown))
		local vars: any = Vars
		vars.maps:queueNewPreview(parameter.map)
	end
end

function MapPreviewLoader.loadSync(
	self: MapPreviewLoader,
	manager: any,
	fileName: string,
	file: any,
	parameter: any
): any
	local ok, result = pcall(TextureLoader.loadSync, self, manager, fileName, file, parameter)
	if ok then
		return result
	end
	Log.errThrowable(Throwable.of(result))
	local ok2, result2 = pcall(Texture.new, file)
	if ok2 then
		return result2
	end
	Log.errThrowable(Throwable.of(result2))
	return Texture.new("sprites/error.png")
end

function MapPreviewLoader.getDependencies(
	_self: MapPreviewLoader,
	_fileName: string,
	_file: any,
	_parameter: any
): Seq.Seq
	return Seq.with(AssetDescriptor.new("contentcreate", Content))
end

local check: (() -> ())? = nil

function MapPreviewLoader.setupLoaders()
	local fog, noSchematics, staticFog = false, false, false
	Events.on(EventType.WorldLoadEvent, function(_e: any)
		local client, rules = Vars.net:client(), (Vars.state :: any).rules
		fog = client and rules.fog
		noSchematics = client and not rules.schematicsAllowed
		staticFog = client and rules.staticFog
	end)
	Events.on(EventType.ResetEvent, function(_e: any)
		fog = false
		noSchematics = false
		staticFog = false
	end)
	local function inst()
		local rules = (Vars.state :: any).rules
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
	check = inst
	Events.run(Trigger.update, inst)
	Events.run(Trigger.update, function()
		check = inst
	end)
end

function MapPreviewLoader.checkPreviews()
	if check ~= nil then
		check()
	end
end

return MapPreviewLoader
