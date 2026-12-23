--!strict
-- Rodustry: original file (GPL-3.0).
-- Map on every map upstream bundles and on made-up tags, against Java's: data/upstream/vectors/save-maps.json, from
-- tools/extract/VectorsSaves.java's maps(). Its last row is the order compareTo sorts them in.

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local assert = require("../../assert")
local savefiles = require("../../savefiles")
local Core = require("../../../src/core/arc/Core")
local Fi = require("../../../src/core/arc/files/Fi")
local Gamemode = require("../../../src/core/game/Gamemode")
local JsonIO = require("../../../src/core/io/JsonIO")
local Map = require("../../../src/core/maps/Map")
local MapIO = require("../../../src/core/io/MapIO")
local Rand = require("../../../src/core/arc/math/Rand")
local Seq = require("../../../src/core/arc/struct/Seq")
local StringMap = require("../../../src/core/arc/struct/StringMap")

-- VectorsSaves.MAP_TAGS
local TAGS: { { string } } = {
	{},
	{ "name", "  " },
	{ "name", "[red]A[] map", "author", "[#ff0000aa]me", "description", "[[x] [nope] y" },
	{ "rules", "{broken" },
	{ "rules", "{planet:nope}" },
	{ "rules", "{env:67}" },
	{ "rules", "{attackMode:true,spawns:[{type:flare}]}" },
	{ "build", "82" },
	{ "build", "82", "genfilters", "[{class:scatter}]" },
	{ "build", "83", "genfilters", "[]" },
	{ "build", "x" },
	{ "steamid", "123" },
	{ "rules", "{teams:{1:{ai:true}},pvp:true}" },
}

local function shaOf(text: string): string
	return serde.hash("sha256", savefiles.ordered(text))
end

local function row(map: any): { any }
	return {
		map:plainName(),
		map:plainAuthor(),
		shaOf(map:plainDescription()),
		shaOf(JsonIO.write(map:rules())),
		shaOf(JsonIO.write(map:applyRules(Gamemode.attack))),
		if map.tags:get("genfilters", "") == ""
			then map:filters():toString(",", function(filter: any): string
				return filter:simpleName()
			end)
			else shaOf(JsonIO.write(map:filters())),
		map:extraTags():toString(),
		map:previewFile():name(),
		map:cacheFile():name(),
		map:getSteamID() or "null",
		map:steamTitle(),
	}
end

local NAMES = {
	"plainName",
	"plainAuthor",
	"plainDescription",
	"rules",
	"applyRules",
	"filters",
	"extraTags",
	"previewFile",
	"cacheFile",
	"getSteamID",
	"steamTitle",
}

return savefiles.inGame({
	["says of upstream's maps and of any tags what Java's does, and sorts as it does"] = function()
		local rows = savefiles.vectors("maps")
		local all: { any } = {}
		for i, file in savefiles.vectors("files") do
			local copy = Fi.new(string.match(file.path, "[^/]+$") :: string)
			copy:writeBytes(buffer.fromstring(fs.readFile(`upstream/mindustry/{file.path}`)), false)
			all[i] = MapIO.createMap(copy, false)
		end
		for _, tags in TAGS do
			table.insert(all, Map.new(StringMap.of(table.unpack(tags))))
		end
		assert.equal(#all + 1, #rows, "maps")

		local r = Rand.new(5)
		for i, map in all do
			map.workshop = r:nextInt(5) == 0
			if map.workshop and not map.custom then
				-- Java's file is in a folder, whose name a workshop map's files take.
				map = Map.new(
					Fi.new("folder"):child(map.file:name()),
					map.width,
					map.height,
					map.tags,
					map.custom,
					map.version,
					map.build
				)
				map.workshop = true
			end
			local ours = row(map)
			for k, name in NAMES do
				-- Those names say the folder, which here isn't Java's.
				if not (map.workshop and (name == "previewFile" or name == "cacheFile")) then
					assert.equal(ours[k], rows[i][k], `map {i - 1}: {name}`)
				end
			end
		end

		local index = {}
		for i, map in all do
			index[map] = i - 1
		end
		local sorted = Seq.with(table.unpack(all))
		sorted:sort()
		local order = {}
		for i, map in sorted do
			order[i + 1] = index[map]
		end
		assert.equal(order, rows[#rows], "order")
	end,

	["keeps its high score in the settings"] = function()
		local kept: { [string]: any } = {}
		Core.settings = {
			getInt = function(_: any, name: string, default: number): number
				return kept[name] or default
			end,
			putInt = function(_: any, name: string, value: any)
				kept[name] = value
			end,
		} :: any
		local map: any = Map.new(StringMap.of("name", "one", "steamid", "7"))
		local before = map:getHighScore()
		map:setHighScore(31)
		local after = map:getHighScore()
		Core.settings = nil :: any
		assert.equal({ before, after }, { 0, 31 })
		assert.equal(kept, { hiscoreone7 = 31 })
	end,
})
