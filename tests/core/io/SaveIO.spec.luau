--!strict
-- Rodustry: original file (GPL-3.0).
-- SaveIO and MapIO by file, and World.loadMap: the names of saves, their backups, and what a broken or a missing file
-- does. The steps are VectorsSaves.steps()'s, and Java's answers are data/upstream/vectors/save-steps.json.

local assert = require("../../assert")
local savefiles = require("../../savefiles")
local Fi = require("../../../src/core/arc/files/Fi")
local Map = require("../../../src/core/maps/Map")
local MapIO = require("../../../src/core/io/MapIO")
local SaveIO = require("../../../src/core/io/SaveIO")
local StringMap = require("../../../src/core/arc/struct/StringMap")
local Vars = require("../../../src/core/Vars") :: any

-- The names of a folder's files, in order.
local function names(folder: any): string
	local list = {}
	for _, file in folder:list() do
		table.insert(list, file:name())
	end
	table.sort(list)
	return table.concat(list, ",")
end

return savefiles.inGame({
	["saves by file do what Java's do, step by step"] = function()
		Vars.saveDirectory = Fi.new("data"):child("saves")
		local rows = savefiles.vectors("steps")
		local at = 0
		local function step(name: string, body: () -> any)
			at += 1
			assert.equal(name, rows[at][1], `step {at}`)
			local ok, result = pcall(body)
			if not ok then
				result = savefiles.causes(result)
			end
			-- Java names the system's exception for a missing file as the cause. Fi's error here has none.
			local want = string.gsub(rows[at][2], " < java%.io%.FileNotFoundException.*$", "")
			-- What is wrong with bytes that aren't deflated is in Zlib's own words (InflaterInputStream's header).
			local function plain(text: string): string
				return (string.gsub(text, "ZipException: [%a ]+", "ZipException"))
			end
			assert.equal(plain(tostring(result)), plain(want), name)
		end

		local folder = Vars.saveDirectory

		folder:mkdirs()
		local file = SaveIO.fileFor(3)
		step("names", function()
			return `{file:name()} {SaveIO.backupFileFor(file):name()}`
		end)
		step("missing", function()
			return SaveIO.isSaveValid(file)
		end)
		step("missing meta", function()
			return SaveIO.getMeta(file).wave
		end)
		local options = savefiles.scene(1)
		Vars.state.wave = 11
		step("saved", function()
			SaveIO.save(file, options)
			return names(folder)
		end)
		step("valid", function()
			return SaveIO.isSaveValid(file)
		end)
		Vars.state.wave = 12
		step("saved again", function()
			SaveIO.save(file)
			return names(folder)
		end)
		step("metas", function()
			return `{SaveIO.getMeta(file).wave} {SaveIO.getMeta(SaveIO.backupFileFor(file)).wave}`
		end)
		local function load(from: any): () -> any
			return function()
				SaveIO.load(from)
				return Vars.state.wave
			end
		end
		step("loaded", load("3"))
		file:writeString("not a save")
		step("broken valid", function()
			return SaveIO.isSaveValid(file)
		end)
		step("broken meta", function()
			return SaveIO.getMeta(file).wave
		end)
		step("broken loaded", load(file))
		SaveIO.backupFileFor(file):delete()
		step("no backup valid", function()
			return SaveIO.isSaveValid(file)
		end)
		step("no backup loaded", load(file))
		step("missing loaded", load("nope"))
		step("image", function()
			return MapIO.isImage(file)
		end)
		file:writeBytes(buffer.fromstring("\137PNG\r\n\26\n\0"), false)
		step("png", function()
			return MapIO.isImage(file)
		end)

		-- A map of the scene, written and played.
		local mapFile = folder:child("scene.msav")
		savefiles.scene(3)
		step("map written", function()
			local tags = StringMap.of("name", "The scene", "author", "me", "wave", "3")
			MapIO.writeMap(mapFile, Map.new(mapFile, 9, 9, tags, true))
			local map: any = MapIO.createMap(mapFile, true)
			return `{map:name()} {map:author()} {map.width}x{map.height} {map.custom} {map.version} {map.tags:get(
				"wave"
			)} {map:toString()}`
		end)
		local world = Vars.world
		local function played(): any
			world:loadMap(MapIO.createMap(mapFile, true))
			return Vars.state.map:name()
		end
		step("map played", function()
			return `{played()} {world:isInvalidMap()}`
		end)
		Vars.logic:reset()
		world:loadGenerator(20, 20, function(tiles: any)
			tiles:fill()
		end)
		MapIO.writeMap(mapFile, Map.new(StringMap.of("name", "Empty")))
		step("no cores", played)
		step("no cores after", function()
			return `{Vars.state.map:name()} {world:isInvalidMap()} {world:isGenerating()}`
		end)
		local map = MapIO.createMap(mapFile, true)
		mapFile:writeString("not a map")
		step("broken map", function()
			world:loadMap(map)
			return `{Vars.state.map:name()} {world:isInvalidMap()}`
		end)
		step("broken map read", function()
			return MapIO.createMap(mapFile, true):name()
		end)
		assert.equal(at, #rows, "steps")
	end,
})
