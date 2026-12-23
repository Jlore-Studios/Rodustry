--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/Map.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: new(tags) is Java's Map(StringMap); the overloads by arity are one method each.

-- A map file, and what its tags say of it.
--
-- The translation: Publishable's default hasSteamID is copied, as CLAUDE.md says an interface's are.
local Core = require("../arc/Core")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local Env = require("../world/meta/Env")
local Gamemode = require("../game/Gamemode")
local IntSet = require("../arc/struct/IntSet")
local JavaString = require("../java/JavaString")
local JsonIO = require("../io/JsonIO")
local Log = require("../arc/util/Log")
local Obj = require("../java/Obj")
local Planets = require("../content/Planets")
local Publishable = require("../type/Publishable")
local Rules = require("../game/Rules")
local Seq = require("../arc/struct/Seq")
local Strings = require("../arc/util/Strings")
local Throwable = require("../java/Throwable")
local Vars = require("../Vars")

local Map = {}
Map.__index = Map

export type Map = typeof(setmetatable(
	{} :: {
		-- Whether this is a custom map.
		custom: boolean,
		-- Metadata. Author description, display name, etc. (a StringMap)
		tags: any,
		-- Base file of this map (an Fi). File can be named anything at all.
		file: any,
		-- Format version.
		version: number,
		-- Whether this map is managed, e.g. downloaded from the Steam workshop.
		workshop: boolean,
		-- Map width/height, shorts.
		width: number,
		height: number,
		-- Preview texture.
		texture: any?,
		-- Build that this map was created in. -1 = unknown or custom build.
		build: number,
		-- All teams present on this map.
		teams: IntSet.IntSet,
		-- Number of enemy spawns on this map.
		spawns: number,
		-- Associated mod. If nil, no mod is associated.
		mod: any?,
	},
	Map
))

-- new(file, width, height, tags, custom, version?, build?), or new(tags): a custom map in the folder for them.
function Map.new(
	file: any,
	width: number?,
	height: number?,
	tags: any?,
	custom: boolean?,
	version: number?,
	build: number?
): Map
	if width == nil then
		tags = file
		file = Vars.customMapDirectory:child((tags :: any):get("name", "unknown"))
		width, height, custom = 0, 0, true
	end
	return setmetatable({
		custom = custom :: boolean,
		tags = tags,
		file = file,
		width = width :: number,
		height = height :: number,
		version = if version == nil then -1 else version,
		build = if build == nil then -1 else build,
		workshop = false,
		texture = nil,
		teams = IntSet.new(),
		spawns = 0,
		mod = nil,
	}, Map)
end

local function highScoreKey(self: Map): string
	return "hiscore" .. self.file:nameWithoutExtension() .. self.tags:get("steamid", "")
end

function Map.getHighScore(self: Map): number
	return Core.settings:getInt(highScoreKey(self), 0)
end

function Map.safeTexture(self: Map): any
	return if self.texture == nil then Core.assets:get("sprites/error.png") else self.texture
end

function Map.previewFile(self: Map): any
	return Vars.mapPreviewDirectory:child(
		(if self.workshop then self.file:parent():name() else self.file:nameWithoutExtension()) .. "_v2.png"
	)
end

function Map.cacheFile(self: Map): any
	return Vars.mapPreviewDirectory:child(
		if self.workshop
			then self.file:parent():name() .. "-workshop-cache.dat"
			else self.file:nameWithoutExtension() .. "-cache_v2.dat"
	)
end

function Map.setHighScore(self: Map, score: number)
	Core.settings:putInt(highScoreKey(self), score)
end

-- Returns the result of applying this map's rules to the specified gamemode.
function Map.applyRules(self: Map, mode: any): Rules.Rules
	-- mode specific defaults have been applied
	local out = Rules.new()
	mode:apply(out)

	-- now apply map-specific overrides
	return self:rules(out)
end

-- rules(): a new instance of Rules. rules(base): the map's rules over base.
function Map.rules(self: Map, base: any?): Rules.Rules
	local ok, result = pcall(function(): any
		local read: any = JsonIO.readBase(if base == nil then Rules.new() else base, self.tags:get("rules", "{}"))

		-- replace the default serpulo env with erekir
		if read.planet == Planets.serpulo and read:hasEnv(Env.scorching) then
			read.planet = Planets.erekir
		end
		if read.planet == nil then
			read.planet = Planets.serpulo
		end
		if read.spawns:isEmpty() then
			read.spawns = Vars.waves:get()
		end
		return read
	end)
	if ok then
		return result
	end
	-- error reading rules. ignore?
	Log.errThrowable(Throwable.of(result))
	return Rules.new()
end

-- Returns the generation filters that this map uses on load.
function Map.filters(self: Map): Seq.Seq
	local build = self.tags:getInt("build", -1)
	if build < 83 and build ~= -1 and self.tags:get("genfilters", "") == "" then
		return Seq.with()
	end
	return Vars.maps:readFilters(self.tags:get("genfilters", ""))
end

function Map.name(self: Map): string
	return self:tag("name")
end

function Map.author(self: Map): string
	return self:tag("author")
end

function Map.description(self: Map): string
	return self:tag("description")
end

function Map.plainName(self: Map): string
	return Strings.stripColors(self:name())
end

function Map.plainAuthor(self: Map): string
	return Strings.stripColors(self:author())
end

function Map.plainDescription(self: Map): string
	return Strings.stripColors(self:description())
end

function Map.tag(self: Map, name: string): string
	return if self:hasTag(name) then self.tags:get(name) else Core.bundle:get("unknown", "unknown")
end

function Map.hasTag(self: Map, name: string): boolean
	return self.tags:containsKey(name) and JavaString.trim(self.tags:get(name)) ~= ""
end

function Map.getSteamID(self: Map): string?
	return self.tags:get("steamid")
end

local function saveEditor()
	local ok, err = pcall(function()
		Vars.ui.editor:save()
	end)
	if not ok then
		Log.errThrowable(Throwable.of(err))
	end
end

function Map.addSteamID(self: Map, id: string)
	self.tags:put("steamid", id)
	Vars.editor.tags:put("steamid", id)

	saveEditor()

	Events.fire(EventType.MapPublishEvent.new())
end

function Map.removeSteamID(self: Map)
	self.tags:remove("steamid")
	Vars.editor.tags:remove("steamid")

	saveEditor()
end

function Map.steamTitle(self: Map): string
	return self:name()
end

function Map.steamDescription(self: Map): string
	return self:description()
end

function Map.steamTag(_self: Map): string
	return "map"
end

function Map.createSteamFolder(self: Map, id: string): any
	local mapFile = Vars.tmpDirectory:child("map_" .. id):child("map.msav")
	self.file:copyTo(mapFile)
	return mapFile:parent()
end

function Map.createSteamPreview(self: Map, _id: string): any
	local parent = self.file:parent()
	return Vars.mapPreviewDirectory:child(
		(
			if self.workshop
					and parent:exists()
					and parent:extEquals(".png")
				then parent:name()
				else self.file:nameWithoutExtension()
		) .. "_v2.png"
	)
end

function Map.extraTags(self: Map): Seq.Seq
	local mode = if Gamemode.attack:valid(self) then Gamemode.attack else Gamemode.survival
	return Seq.with(mode.name)
end

Map.hasSteamID = Publishable.hasSteamID

function Map.prePublish(self: Map): boolean
	self.tags:put("author", Vars.player.name)
	Vars.editor.tags:put("author", Vars.player.name)

	Vars.ui.editor:save()
	return true
end

-- Boolean.compare.
local function compare(a: boolean, b: boolean): number
	return if a == b then 0 elseif a then 1 else -1
end

function Map.compareTo(self: Map, map: Map): number
	local work = -compare(self.workshop, map.workshop)
	if work ~= 0 then
		return work
	end
	local type = -compare(self.custom, map.custom)
	if type ~= 0 then
		return type
	end
	local modes = compare(Gamemode.pvp:valid(self), Gamemode.pvp:valid(map))
	if modes ~= 0 then
		return modes
	end

	return Obj.compareTo(Strings.stripColors(self:name()), Strings.stripColors(map:name()))
end

function Map.toString(self: Map): string
	return `Map\{file='{self.file:toString()}'}`
end

Map.__tostring = Map.toString

function Map.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == Map
end

return Map
