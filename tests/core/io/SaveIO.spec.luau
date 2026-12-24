--!strict
-- Rodustry: original file (GPL-3.0).
-- SaveIO and MapIO by file, and World.loadMap: the names of saves, their backups, and what a broken or a missing file
-- does. The steps are VectorsSaves.steps()'s, and Java's answers are data/upstream/vectors/save-steps.json.

local assert = require("../../assert")
local savefiles = require("../../savefiles")
local Core = require("../../../src/core/arc/Core") :: any
local Fi = require("../../../src/core/arc/files/Fi")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local Map = require("../../../src/core/maps/Map")
local MapIO = require("../../../src/core/io/MapIO")
local Rules = require("../../../src/core/game/Rules")
local SaveIO = require("../../../src/core/io/SaveIO")
local StringMap = require("../../../src/core/arc/struct/StringMap")
local Team = require("../../../src/core/game/Team") :: any
local Vars = require("../../../src/core/Vars") :: any
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

return savefiles.inGame({
	["saves by file do what Java's do, step by step"] = function()
		Vars.saveDirectory = Fi.new("data"):child("saves")
		local step, finish = savefiles.steps("steps")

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
			return savefiles.names(folder)
		end)
		step("valid", function()
			return SaveIO.isSaveValid(file)
		end)
		Vars.state.wave = 12
		step("saved again", function()
			SaveIO.save(file)
			return savefiles.names(folder)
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
		finish()
	end,
	["a host may rest as the tiles of the editor's map are written, and not as those of a game are"] = function()
		Vars.saveDirectory = Fi.new("data"):child("saves")
		Vars.saveDirectory:mkdirs()
		savefiles.scene(3)
		local file = Vars.saveDirectory:child("rests.msav")
		local ver = SaveIO.getVersion()
		local write = ver.writeMap
		local rests = {}
		ver.writeMap = function(self: any, stream: any, may: boolean?)
			table.insert(rests, may == true)
			write(self, stream, may)
		end
		local ok, err = pcall(function()
			SaveIO.save(file)
			MapIO.writeMap(file, Map.new(StringMap.of("name", "The scene")))
		end)
		ver.writeMap = nil
		assert.truthy(ok, tostring(err))
		assert.equal(rests, { false, true })
	end,
	["a map without the core that its rules need tells the player whose"] = function()
		Vars.saveDirectory = Fi.new("data"):child("saves")
		Vars.saveDirectory:mkdirs()
		local file = Vars.saveDirectory:child("empty.msav")
		Vars.world:loadGenerator(20, 20, function(tiles: any)
			tiles:fill()
			tiles:get(9, 9):setBlock(Vars.content:block("core-shard"), Team.sharded, 0)
		end)
		MapIO.writeMap(file, Map.new(StringMap.of("name", "One core")))

		local bundle = I18NBundle.createEmptyBundle()
		bundle.properties:put("map.nospawn", "add a {0} core")
		bundle.properties:put("map.nospawn.attack", "add {0} cores")
		Core.bundle = bundle
		local told: { string } = {}
		Vars.headless = false
		-- What a game with a screen puts where the map was looked at.
		Core.camera = { position = Vec2.new() }
		Vars.control = { input = {} }
		Vars.player = { set = function() end, setTeam = function() end }
		Vars.ui = {
			showErrorMessage = function(_: any, text: string)
				table.insert(told, text)
			end,
		}
		local function play(change: (rules: any) -> ())
			local rules = Rules.new() :: any
			change(rules)
			Vars.world:loadMap(MapIO.createMap(file, true), rules)
			assert.equal(Vars.world:isInvalidMap(), true, "the map can't be played")
		end
		play(function(rules: any)
			rules.defaultTeam = Team.crux
		end)
		play(function(rules: any)
			rules.attackMode = true
		end)
		Vars.headless = true
		local crux = Team.crux:coloredName()
		assert.equal(table.concat(told, "|"), `add a {crux} core|add {crux} cores`, "whose core is missing")
	end,
})
