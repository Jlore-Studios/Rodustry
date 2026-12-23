--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/SaveMeta.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: timestamp and timePlayed are plain numbers, as Time's milliseconds are.

-- What a save says of itself before anything else in it is read.
local Class = require("../java/Class")
local JsonIO = require("./JsonIO")
local Vars = require("../Vars")

local SaveMeta = {}
SaveMeta.__index = SaveMeta

export type SaveMeta = typeof(setmetatable(
	{} :: {
		version: number,
		build: number,
		timestamp: number,
		timePlayed: number,
		map: any,
		wave: number,
		rules: any,
		tags: any,
		mods: { string },
	},
	SaveMeta
))

local STRING_ARRAY = Class.forName("[Ljava.lang.String;")

function SaveMeta.new(
	version: number,
	timestamp: number,
	timePlayed: number,
	build: number,
	map: string?,
	wave: number,
	rules: any,
	tags: any
): SaveMeta
	return setmetatable({
		version = version,
		build = build,
		timestamp = timestamp,
		timePlayed = timePlayed,
		map = if Vars.maps == nil
			then nil
			else Vars.maps:all():find(function(m: any): boolean
				return m:name() == map
			end),
		wave = wave,
		rules = rules,
		tags = tags,
		mods = JsonIO.read(STRING_ARRAY, tags:get("mods", "[]")),
	}, SaveMeta)
end

function SaveMeta.isMap(self: SaveMeta): boolean
	return self.tags:containsKey("name")
end

return SaveMeta
