--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/Maps.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the filters' and the waves' JSON, not the list of maps.

-- Partial (port/status.json): the maps themselves (all, byName, loading, saving, previews, shuffling) aren't here yet.
-- They need Map, MapIO and files.
local Blocks = require("../content/Blocks")
local Class = require("../java/Class")
local JsonIO = require("../io/JsonIO")
local JsonWriter = require("../arc/util/serialization/JsonWriter")
local Seq = require("../arc/struct/Seq")
local SpawnGroup = require("../game/SpawnGroup")
local Vars = require("../Vars")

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

function Maps.new(): Maps
	return setmetatable({
		-- All maps stored in an ordered array.
		maps = Seq.new(),
	}, Maps)
end

-- Returns a list of all maps, including custom ones.
function Maps.all(self: Maps): Seq.Seq
	return self.maps
end

function Maps.byName(self: Maps, name: string): any?
	return self.maps:find(function(m: any): boolean
		return m:name() == name
	end)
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

return Maps
