--!strict
-- Rodustry: original file (GPL-3.0).
-- Upstream's maps (core/assets/maps) and its tests' old saves, of every save version it still has files of, loaded here
-- and in Java: data/upstream/vectors/save-files.json, from tools/extract/VectorsSaves.java's files(). For every file, what
-- its Map and its SaveMeta say, and each region of what the game writes once it is loaded. For some, as a file takes
-- seconds, also what it writes once that is loaded, and what it writes once the map is loaded to play, filters and all.
--
-- bundledmaps(part, parts) is one part of them, as a spec's tests: a spec runs on one core.

local fs = require("@lune/fs")
local process = require("@lune/process")
local assert = require("./assert")
local savefiles = require("./savefiles")
local Core = require("../src/core/arc/Core")
local Fi = require("../src/core/arc/files/Fi")
local MapIO = require("../src/core/io/MapIO")
local SaveIO = require("../src/core/io/SaveIO")
local Vars = require("../src/core/Vars") :: any

-- Every how many files that write the same twice are written twice, and are played. Files that Java writes another way
-- the second time are all written twice. With RODUSTRY_MAPS=all in the environment, every file is written twice and played.
local ALL = process.env.RODUSTRY_MAPS == "all"
local AGAIN, PLAYED = if ALL then 1 else 8, if ALL then 1 else 8

local function check(row: any, seed: number)
	local file = Fi.new("map.msav")
	file:writeBytes(buffer.fromstring(fs.readFile(`upstream/mindustry/{row.path}`)), false)

	local map: any = MapIO.createMap(file, false)
	assert.equal(
		{ map.version, map.build, map.width, map.height, map:name(), map:author(), map.tags.size },
		row.map,
		`{row.path}: map`
	)
	local meta = SaveIO.getMeta(file)
	assert.equal({
		meta.version,
		meta.build,
		string.format("%d", meta.timestamp),
		meta.timePlayed,
		meta.wave,
		#meta.mods,
		meta:isMap(),
		meta.tags.size,
		meta.map == nil,
	}, row.meta, `{row.path}: meta`)

	savefiles.begin(seed)
	MapIO.loadMap(map)
	local written, save = savefiles.written()
	savefiles.same(written, row.written, row.path)

	if row.again ~= nil or seed % AGAIN == 0 then
		savefiles.begin(seed)
		savefiles.load(save :: buffer)
		savefiles.same(savefiles.written(), row.again or row.written, `{row.path}, saved and loaded`)
	end
	if row.played ~= nil and (ALL or seed % PLAYED == 1) then
		savefiles.begin(seed)
		Vars.world:loadMap(map)
		savefiles.same(savefiles.written(), row.played, `{row.path}, played`)
	end
end

return function(part: number, parts: number): { [string]: () -> () }
	return savefiles.inGame({
		["loads and saves upstream's maps as Java does"] = function()
			-- A save says which map it is of, if the game has it.
			Core.files = savefiles.assets()
			Vars.maps:load()
			for i, row in savefiles.vectors("files") do
				if i % parts == part - 1 then
					check(row, i - 1)
				end
			end
		end,
	})
end
