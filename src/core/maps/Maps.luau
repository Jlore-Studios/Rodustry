--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/Maps.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a MapProvider is a function, and a host may have no platform or mods, and may rest as a map is saved (Threads.rest).

-- The list of maps: upstream's own, a player's custom ones, the workshop's and mods'.
--
-- The translation:
-- - A MapProvider is a function (mode, previous) -> Map?, and so is each ShuffleMode's provider.
-- - Where upstream always has a platform and mods, a host may have neither (Vars.platform, Vars.mods): it has no maps of
--   theirs then. A host whose assets load no content (Core.assets) makes no previews when it is loaded.
local Blocks = require("../content/Blocks")
local Class = require("../java/Class")
local Core = require("../arc/Core")
local DataInputStream = require("../java/DataInputStream")
local DataOutputStream = require("../java/DataOutputStream")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local Gamemode = require("../game/Gamemode")
local JsonIO = require("../io/JsonIO")
local JsonWriter = require("../arc/util/serialization/JsonWriter")
local Log = require("../arc/util/Log")
local ObjectSet = require("../arc/struct/ObjectSet")
local Seq = require("../arc/struct/Seq")
local SpawnGroup = require("../game/SpawnGroup")
local StringMap = require("../arc/struct/StringMap")
local Strings = require("../arc/util/Strings")
local Structs = require("../arc/util/Structs")
local Threads = require("../arc/util/Threads")
local Throwable = require("../java/Throwable")
local Vars = require("../Vars") :: any

local BlendFilter = require("./filters/BlendFilter")
local ClearFilter = require("./filters/ClearFilter")
local CoreSpawnFilter = require("./filters/CoreSpawnFilter")
local DistortFilter = require("./filters/DistortFilter")
local EnemySpawnFilter = require("./filters/EnemySpawnFilter")
local LogicFilter = require("./filters/LogicFilter")
local MedianFilter = require("./filters/MedianFilter")
local MirrorFilter = require("./filters/MirrorFilter")
local NoiseFilter = require("./filters/NoiseFilter")
local OreFilter = require("./filters/OreFilter")
local OreMedianFilter = require("./filters/OreMedianFilter")
local RiverNoiseFilter = require("./filters/RiverNoiseFilter")
local ScatterFilter = require("./filters/ScatterFilter")
local SpawnPathFilter = require("./filters/SpawnPathFilter")
local TerrainFilter = require("./filters/TerrainFilter")

local Maps = {}
Maps.__index = Maps

-- All generation filter types.
Maps.allFilterTypes = {
	NoiseFilter.new,
	ScatterFilter.new,
	TerrainFilter.new,
	DistortFilter.new,
	RiverNoiseFilter.new,
	OreFilter.new,
	OreMedianFilter.new,
	MedianFilter.new,
	BlendFilter.new,
	MirrorFilter.new,
	ClearFilter.new,
	CoreSpawnFilter.new,
	EnemySpawnFilter.new,
	SpawnPathFilter.new,
	LogicFilter.new,
} :: { () -> any }

export type Maps = any
export type MapProvider = (mode: any, previous: any?) -> any?

-- List of all built-in maps. Filenames only.
local defaultMapNames = {
	"maze",
	"fortress",
	"labyrinth",
	"islands",
	"tendrils",
	"caldera",
	"wasteland",
	"shattered",
	"fork",
	"triad",
	"mudFlats",
	"moltenLake",
	"archipelago",
	"debrisField",
	"domain",
	"veins",
	"glacier",
	"passage",
}
-- Maps tagged as PvP
local pvpMaps = { "veins", "glacier", "passage" }
-- If true, the defaultMapNames are prefixed with default/
local useDefaultFolder = true

local ShuffleModeValue = {}
ShuffleModeValue.__index = ShuffleModeValue

export type ShuffleMode = typeof(setmetatable(
	{} :: { name: string, ordinal: number, provider: MapProvider },
	ShuffleModeValue
))

function ShuffleModeValue.next(self: ShuffleMode, mode: any, previous: any?): any?
	return self.provider(mode, previous)
end

function ShuffleModeValue.__tostring(self: ShuffleMode): string
	return self.name
end

local function valid(mode: any, map: any): boolean
	local pvp = not map.custom and Structs.contains(pvpMaps, map.file:nameWithoutExtension())
	if mode == Gamemode.survival or mode == Gamemode.attack or mode == Gamemode.sandbox then
		return not pvp
	end
	if mode == Gamemode.pvp then
		return map.custom or pvp
	end
	return true
end

local function nextOf(mode: any, prev: any?, ...: Seq.Seq): any?
	local maps = Seq.withArrays(...)
	maps:shuffle()

	return maps:find(function(m: any): boolean
		return (m ~= prev or maps.size == 1) and valid(mode, m)
	end)
end

local function shuffleMode(name: string, ordinal: number, provider: MapProvider): ShuffleMode
	return table.freeze(setmetatable({ name = name, ordinal = ordinal, provider = provider }, ShuffleModeValue)) :: any
end

Maps.ShuffleMode = table.freeze({
	none = shuffleMode("none", 0, function(_mode: any, _map: any?): any?
		return nil
	end),
	all = shuffleMode("all", 1, function(mode: any, prev: any?): any?
		return nextOf(mode, prev, Vars.maps:defaultMaps(), Vars.maps:customMaps())
	end),
	custom = shuffleMode("custom", 2, function(mode: any, prev: any?): any?
		return nextOf(
			mode,
			prev,
			if Vars.maps:customMaps():isEmpty() then Vars.maps:defaultMaps() else Vars.maps:customMaps()
		)
	end),
	builtin = shuffleMode("builtin", 3, function(mode: any, prev: any?): any?
		return nextOf(mode, prev, Vars.maps:defaultMaps())
	end),
})

local MapIO_: any
local function MapIO(): any
	MapIO_ = MapIO_ or (require :: any)("../io/MapIO")
	return MapIO_
end

local function Texture(): any
	return (require :: any)("../arc/graphics/Texture")
end

-- Runs body, and raises its IOExceptions as RuntimeExceptions.
local function unchecked(body: () -> ...any): any
	local ok, result = pcall(body)
	if not ok then
		if (require :: any)("../io/SaveIO").isIOException(result) then
			local cause = Throwable.of(result)
			error(Throwable.new("java.lang.RuntimeException", cause:toString(), cause), 0)
		end
		error(result, 0)
	end
	return result
end

local function disposeTexture(map: any)
	if map.texture ~= nil then
		map.texture:dispose()
		map.texture = nil
	end
end

function Maps.new(): Maps
	local self = setmetatable({
		-- All maps stored in an ordered array.
		maps = Seq.new(),
		shuffleMode = Maps.ShuffleMode.all,
		shuffler = nil :: MapProvider?,
		nextMapOverride = nil :: any,
		previewList = ObjectSet.new(),
	}, Maps) :: any

	Events.on(EventType.ClientLoadEvent, function()
		self.maps:sort()
	end)

	if Core.assets ~= nil then
		local loader = Core.assets:getLoader((require :: any)("../core/ContentLoader"))
		if loader ~= nil then
			loader.loaded = function()
				self:createAllPreviews()
			end
		end
	end
	return self
end

function Maps.getShuffleMode(self: Maps): ShuffleMode
	return self.shuffleMode
end

function Maps.setShuffleMode(self: Maps, mode: ShuffleMode)
	self.shuffleMode = mode
end

-- Set the provider for the map(s) to be played on. Will override the default shuffle mode setting.
function Maps.setMapProvider(self: Maps, provider: MapProvider?)
	self.shuffler = provider
end

-- Set the map that will override the next selected map.
function Maps.setNextMapOverride(self: Maps, nextMapOverride: any?)
	self.nextMapOverride = nextMapOverride
end

-- Returns the next map to shuffle to. May be nil, in which case the server should be stopped.
function Maps.getNextMap(self: Maps, mode: any, previous: any?): any?
	if self.nextMapOverride ~= nil then
		local next_ = self.nextMapOverride
		self.nextMapOverride = nil
		return next_
	end

	if self.shuffler ~= nil then
		return self.shuffler(mode, previous)
	end
	return self.shuffleMode:next(mode, previous)
end

-- Returns a list of all maps, including custom ones.
function Maps.all(self: Maps): Seq.Seq
	return self.maps
end

-- Returns a list of only custom maps.
function Maps.customMaps(self: Maps): Seq.Seq
	return self.maps:select(function(m: any): boolean
		return m.custom
	end)
end

-- Returns a list of only default maps.
function Maps.defaultMaps(self: Maps): Seq.Seq
	return self.maps:select(function(m: any): boolean
		return not m.custom and m.mod == nil
	end)
end

-- Returns a list of only modded maps.
function Maps.moddedMaps(self: Maps): Seq.Seq
	return self.maps:select(function(m: any): boolean
		return m.mod ~= nil
	end)
end

function Maps.byName(self: Maps, name: string): any?
	return self.maps:find(function(m: any): boolean
		return m:name() == name
	end)
end

-- Loads a map from the map folder and returns it. Should only be used for zone maps.
-- Does not add this map to the map list.
function Maps.loadInternalMap(_self: Maps, name: string): any
	local file = Vars.tree:get("maps/" .. name .. "." .. Vars.mapExtension)

	return unchecked(function(): any
		return MapIO().createMap(file, false)
	end)
end

local function loadMap(self: Maps, file: any, custom: boolean): any
	local map = MapIO().createMap(file, custom)

	if map:name() == nil then
		error(Throwable.new("java.io.IOException", `Map name cannot be empty! File: {file:toString()}`), 0)
	end

	self.maps:add(map)
	self.maps:sort()
	return map
end

-- Runs body, and logs what it raises.
local function logged(message: string, file: any, body: () -> ...any)
	local ok, err = pcall(body)
	if not ok then
		Log.err(message, { file })
		Log.errThrowable(Throwable.of(err))
	end
end

-- Load all maps. Should be called at application start.
function Maps.load(self: Maps)
	-- defaults; must work
	unchecked(function()
		for _, name in defaultMapNames do
			local file = Core.files:internal(
				(if useDefaultFolder then "maps/default/" else "maps/") .. name .. "." .. Vars.mapExtension
			)
			loadMap(self, file, false)
		end
	end)

	-- custom
	Vars.customMapDirectory:walk(function(file: any)
		logged("Failed to load custom map file '@'!", file, function()
			if string.lower(file:extension()) == Vars.mapExtension then
				loadMap(self, file, true)
			end
		end)
	end)

	-- workshop
	if Vars.platform ~= nil then
		for _, file in Vars.platform:getWorkshopContent((require :: any)("./Map")) do
			logged("Failed to load workshop map file '@'!", file, function()
				-- HACK this achievement isn't completing for some reason
				(require :: any)("../service/Achievement").downloadMapWorkshop:complete()
				local map = loadMap(self, file, false)
				map.workshop = true
				map.tags:put("steamid", file:parent():name())
			end)
		end
	end

	-- mod
	if Vars.mods ~= nil then
		Vars.mods:listFiles("maps", function(mod: any, file: any)
			logged("Failed to load mod map file '@'!", file, function()
				local map = loadMap(self, file, false)
				map.mod = mod
			end)
		end)
	end
end

function Maps.reload(self: Maps)
	for _, map in self.maps do
		disposeTexture(map)
	end
	self.maps:clear()
	self:load()
end

-- Find a new filename to put a map to.
local function findFile(unsanitizedName: string): any
	local name = Strings.sanitizeFilename(unsanitizedName)
	if name == "" then
		name = "blank"
	end

	local index = 0
	while true do
		local result =
			Vars.customMapDirectory:child(name .. (if index == 0 then "" else "_" .. index) .. "." .. Vars.mapExtension)
		if not result:exists() then
			return result
		end
		index += 1
	end
end

local function writeCache(map: any)
	local stream = DataOutputStream.new(map:cacheFile():write(false))
	stream:write(0)
	stream:writeInt(map.spawns)
	stream:write(map.teams.size)
	local iter = map.teams:iterator()
	while iter.hasNext do
		stream:write(iter:next())
	end
	stream:close()
end

local function readCache(map: any)
	local stream = DataInputStream.new(map:cacheFile():read())
	local ok, err = pcall(function()
		stream:read() -- version
		map.spawns = stream:readInt()
		local teamsize = stream:readByte()
		for _ = 1, teamsize do
			map.teams:add(stream:read())
		end
	end)
	stream:close()
	if not ok then
		error(err, 0)
	end
end

-- Save a custom map to the directory. This updates all values and stored data necessary.
-- The tags are copied to prevent mutation later. embedAssets is true by default.
function Maps.saveMap(self: Maps, baseTags: any, embedAssets: boolean?): any
	local Map = (require :: any)("./Map")
	return unchecked(function(): ...any
		local tags: any = StringMap.new(baseTags)
		local name = tags:get("name")
		if name == nil then
			error("IllegalArgumentException: Can't save a map with no name. How did this happen?", 0)
		end
		local file

		-- find map with the same exact display name
		local other = self.maps:find(function(m: any): boolean
			return m:name() == name
		end)

		if other ~= nil then
			-- dispose of map if it's already there
			disposeTexture(other)
			self.maps:remove(other)
			file = other.file
		else
			file = findFile(name)
		end

		-- create map, write it, etc etc etc
		local world = Vars.world
		local map = Map.new(file, world:width(), world:height(), tags, true)
		Vars.fogControl:resetFog()
		MapIO().writeMap(file, map, embedAssets ~= false)

		if not Vars.headless then
			local Blocks_: any = Blocks
			local CoreBlock = (require :: any)("../world/blocks/storage/CoreBlock")
			-- reset attributes
			map.teams:clear()
			map.spawns = 0

			for x = 0, map.width - 1 do
				Threads.rest()
				for y = 0, map.height - 1 do
					local tile = world:rawTile(x, y)

					if CoreBlock.instanceOf(tile:block()) then
						map.teams:add(tile:getTeamID())
					end

					if tile:overlay() == Blocks_.spawn then
						map.spawns += 1
					end
				end
			end

			local preview = map:previewFile():path() .. "." .. Vars.mapExtension
			if Core.assets:isLoaded(preview) then
				Core.assets:unload(preview)
			end

			local pix = MapIO().generatePreview(world.tiles)
			writeCache(map)

			map.texture = Texture().new(pix)
			Core.executor:submit(function(): any
				map:previewFile():writePng(pix)
				pix:dispose()
				return nil
			end)
		end
		self.maps:add(map)
		self.maps:sort()

		return map
	end)
end

local function createNewPreview(map: any, failed: (any) -> ())
	local ok, err = pcall(function()
		-- if it's here, then the preview failed to load or doesn't exist, make it
		-- this has to be done synchronously!
		local pix = MapIO().generatePreview(map)
		map.texture = Texture().new(pix)
		Core.executor:submit(function(): any
			local written, e = pcall(function()
				map:previewFile():writePng(pix)
				writeCache(map)
			end)
			if not written then
				Log.errThrowable(Throwable.of(e))
			end
			pix:dispose()
			return nil
		end)
	end)
	if not ok then
		local e = Throwable.of(err)
		failed(e)
		Log.errThrowable("Failed to generate preview!", e)
	end
end

-- Imports a map, then saves it. This updates all values and stored data necessary.
function Maps.importMap(self: Maps, file: any): any
	local dest = findFile(file:name())
	file:copyTo(dest)

	local map = loadMap(self, dest, true)
	local thrown: any = nil

	createNewPreview(map, function(e: any)
		self.maps:remove(map)
		pcall(map.file.delete, map.file)
		thrown = e
	end)

	if thrown ~= nil then
		error(Throwable.new("java.io.IOException", thrown:toString(), thrown), 0)
	end

	return map
end

-- Attempts to run the following code;
-- catches any errors and attempts to display them in a readable way.
function Maps.tryCatchMapError(_self: Maps, run: () -> ...any)
	local ok, err = pcall(run)
	if not ok then
		local e = Throwable.of(err)
		Log.errThrowable(e)

		if e.message == "Outdated legacy map format" then
			Vars.ui:showErrorMessage("@editor.errornot")
		elseif e.message ~= nil and string.find(e.message, "Incorrect header!", 1, true) ~= nil then
			Vars.ui:showErrorMessage("@editor.errorheader")
		else
			Vars.ui:showException("@editor.errorload", e)
		end
	end
end

-- Removes a map completely.
function Maps.removeMap(self: Maps, map: any)
	disposeTexture(map)

	self.maps:remove(map)
	map.file:delete()
end

-- Reads a list of filters, or makes the default ones if there is no text or it can't be read.
function Maps.readFilters(self: Maps, str: string?): Seq.Seq
	if str == nil or str == "" then
		-- create default filters list
		local filters = Seq.new()

		for _, block in Vars.content:blocks() do
			if block:isFloor() and block.inEditor and block:asFloor().decoration ~= Blocks.air then
				local filter = ScatterFilter.new()
				filter.flooronto = block:asFloor()
				filter.block = block:asFloor().decoration
				filters:add(filter)
			end
		end

		self:addDefaultOres(filters)

		return filters
	end
	local ok, filters = pcall(JsonIO.read, Seq, str)
	if not ok then
		-- What isn't ported yet can't pass for text Java couldn't read.
		if string.find(tostring(filters), "[Nn]ot yet ported") ~= nil then
			error(filters, 0)
		end
		return self:readFilters("")
	end
	return filters
end

function Maps.addDefaultOres(_self: Maps, filters: Seq.Seq)
	local ores = Vars.content:blocks():select(function(b: any): boolean
		return b:isOverlay() and b:asFloor().oreDefault
	end)
	for _, block in ores do
		local filter = OreFilter.new()
		filter.threshold = block:asFloor().oreThreshold
		filter.scl = block:asFloor().oreScale
		filter.ore = block
		filters:add(filter)
	end
end

function Maps.writeWaves(_self: Maps, groups: Seq.Seq?): string
	if groups == nil then
		return "[]"
	end

	local buffer = {}
	local json = JsonIO.json
	json:setWriter(JsonWriter.new(function(text: string)
		table.insert(buffer, text)
	end))

	json:writeArrayStart()
	for i = 0, groups.size - 1 do
		json:writeObjectStart(SpawnGroup, SpawnGroup)
		groups:get(i):write(json)
		json:writeObjectEnd()
	end
	json:writeArrayEnd()
	return table.concat(buffer)
end

local SPAWN_GROUPS = Class.forName("[Lmindustry.game.SpawnGroup;")

function Maps.readWaves(_self: Maps, str: string?): Seq.Seq?
	if str == nil then
		return nil
	end
	return if str == "[]" then Seq.new() else Seq.with(table.unpack(JsonIO.json:fromJson(SPAWN_GROUPS, str)))
end

-- assets: what loads them, if not Core.assets. Not upstream's: a host may load them once the game is up.
function Maps.loadPreviews(self: Maps, assets: any?)
	local AssetDescriptor = (require :: any)("../arc/assets/AssetDescriptor")
	local MapPreviewLoader = (require :: any)("./MapPreviewLoader")
	for _, map in self.maps do
		-- try to load preview
		if map:previewFile():exists() then
			-- this may fail, but calls queueNewPreview
			(assets or Core.assets):load(
				AssetDescriptor.new(
					map:previewFile():path() .. "." .. Vars.mapExtension,
					Texture(),
					MapPreviewLoader.MapPreviewParameter.new(map)
				)
			).loaded = function(
				t: any
			): ()
				map.texture = t
			end

			local ok, err = pcall(readCache :: any, map)
			if not ok then
				Log.errThrowable(Throwable.of(err))
				self:queueNewPreview(map)
			end
		else
			self:queueNewPreview(map)
		end
	end
end

function Maps.createAllPreviews(self: Maps)
	Core.app:post(function()
		for _, map in self.previewList do
			createNewPreview(map, function(_e: any)
				Core.app:post(function()
					map.texture = Core.assets:get("sprites/error.png")
				end)
			end)
		end
		self.previewList:clear()
	end)
end

function Maps.queueNewPreview(self: Maps, map: any)
	Core.app:post(function()
		self.previewList:add(map)
	end)
end

return Maps
