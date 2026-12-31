--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/SaveMeta.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: timestamp and timePlayed are plain numbers, as Time's milliseconds are; the rules may be read once they are asked for.

-- What a save says of itself before anything else in it is read.
local Class = require("../java/Class")
local JsonIO = require("./JsonIO")
local Vars = require("../Vars")

local SaveMeta = {}

-- Rules that are read when they are first asked for (new) aren't there before that.
SaveMeta.__index = function(self: any, key: any): any
	local read = rawget(self, "readRules")
	if key == "rules" and read ~= nil then
		self.readRules = nil
		self.rules = read()
		return self.rules
	end
	return (SaveMeta :: any)[key]
end

export type SaveMeta = typeof(setmetatable(
	{} :: {
		version: number,
		build: number,
		timestamp: number,
		timePlayed: number,
		map: any,
		wave: number,
		rules: any,
		readRules: (() -> any)?,
		tags: any,
		mods: { string },
	},
	SaveMeta
))

local STRING_ARRAY = Class.forName("[Ljava.lang.String;")

-- rules: or a function that reads them, which takes some 40 ms, for a host that has no such time and hardly ever asks for them.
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
		rules = if type(rules) == "function" then nil else rules,
		readRules = if type(rules) == "function" then rules else nil,
		tags = tags,
		mods = JsonIO.read(STRING_ARRAY, tags:get("mods", "[]")),
	}, SaveMeta)
end

function SaveMeta.isMap(self: SaveMeta): boolean
	return self.tags:containsKey("name")
end

return SaveMeta
