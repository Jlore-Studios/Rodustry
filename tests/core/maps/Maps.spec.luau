--!strict
-- Rodustry: original file (GPL-3.0).
-- The list of maps, step by step as VectorsSaves.list() takes it: loading, finding, saving, importing and removing maps,
-- the next one to play, and previews. Java's answers are data/upstream/vectors/save-list.json.

local assert = require("../../assert")
local savefiles = require("../../savefiles")
local AssetManager = require("../../../src/core/arc/assets/AssetManager")
local Content = require("../../../src/core/ctype/Content")
local Core = require("../../../src/core/arc/Core")
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType")
local Fi = require("../../../src/core/arc/files/Fi")
local Gamemode = require("../../../src/core/game/Gamemode")
local MapPreviewLoader = require("../../../src/core/maps/MapPreviewLoader")
local Maps = require("../../../src/core/maps/Maps")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Pixmap: any = require("../../../src/core/arc/graphics/Pixmap")
local StringMap = require("../../../src/core/arc/struct/StringMap")
local Texture = require("../../../src/core/arc/graphics/Texture")
local Threads = require("../../../src/core/arc/util/Threads") :: any
local Vars = require("../../../src/core/Vars") :: any
local Zlib = require("../../../src/core/java/Zlib")

local function each(maps: any, body: (any) -> string): string
	local list = {}
	for i, map in maps do
		list[i + 1] = body(map)
	end
	return table.concat(list, ", ")
end

local function listed(maps: any): string
	return each(maps, function(map: any): string
		return map:plainName() .. (if map.custom then "* " else " ") .. map.file:name()
	end)
end

local function looked(map: any): string
	if map == nil then
		return "null"
	end
	local texture = if map.texture == nil then "none" else `{map.texture.width}x{map.texture.height}`
	return `{map:plainName()} {map.spawns} [{savefiles.teams(map)}] {texture}`
end

local function hex(bytes: buffer): string
	return (
		string.gsub(buffer.tostring(bytes), ".", function(c: string): string
			return string.format("%02x", string.byte(c))
		end)
	)
end

return savefiles.inGame({
	["does what Java's does, step by step"] = function()
		local posted: { () -> () } = {}
		Core.app = {
			post = function(_: any, runnable: () -> ())
				table.insert(posted, runnable)
			end,
		} :: any
		local function frame()
			local now = posted
			posted = {}
			for _, runnable in now do
				runnable()
			end
		end

		Core.files = savefiles.assets()
		Vars.tree = (require("../../../src/core/core/FileTree")).new()
		local step, finish = savefiles.steps("list")
		local maps = Vars.maps
		local world = Vars.world
		local custom = Vars.customMapDirectory
		custom:mkdirs()
		maps:all():clear()
		step("loaded", function()
			maps:load()
			return listed(maps:all())
		end)
		step("internal", function()
			local map = maps:loadInternalMap("serpulo/frozenForest")
			return `{map:name()} {map.width} {maps:all().size}`
		end)
		step("internal missing", function()
			return maps:loadInternalMap("nope"):name()
		end)
		for i, name in { "Mine", "Mine", "a/b:c", "a/b?c", "", "CON", "Labyrinth map" } do
			step(`saved {i - 1}`, function()
				savefiles.scene(i - 1)
				local tags = StringMap.of("name", name)
				local map = maps:saveMap(tags)
				return `{map:name()} {map.file:name()} {map.width}x{map.height} {map.tags == tags} {maps:all().size} {savefiles.names(
					custom
				)}`
			end)
		end
		step("saved without a name", function()
			return maps:saveMap(StringMap.new()):name()
		end)
		custom:child("broken.msav"):writeString("not a map")
		custom:child("folder"):child("copy.MSAV"):writeBytes(custom:child("Mine.msav"):readBytes(), false)
		custom:child("other.txt"):writeString("no map")
		step("reloaded", function()
			maps:reload()
			return listed(maps:all())
		end)
		step("kinds", function()
			return `{listed(maps:customMaps())} {maps:defaultMaps().size} {maps:moddedMaps().size}`
		end)
		step("by name", function()
			return `{looked(maps:byName("Mine"))} {looked(maps:byName("nothing"))}`
		end)

		local modes = Maps.ShuffleMode :: any
		for m, mode in Gamemode.all :: { any } do
			for s, shuffle in { modes.none, modes.all, modes.custom, modes.builtin } do
				step(`next {mode.name} {shuffle.name}`, function()
					Mathf.rand:setSeed((m - 1) * 4 + s - 1)
					maps:setShuffleMode(shuffle)
					local list = {}
					local map: any = nil
					for i = 1, 6 do
						map = maps:getNextMap(mode, map)
						list[i] = if map == nil then "null" else map.file:name()
					end
					return `{maps:getShuffleMode()} {table.concat(list, ", ")}`
				end)
			end
		end
		step("next overridden", function()
			maps:setMapProvider(function(_mode: any, previous: any): any
				return if previous == nil then maps:all():peek() else nil
			end)
			maps:setNextMapOverride(maps:byName("Mine"))
			local pvp = Gamemode.pvp
			local first, second = maps:getNextMap(pvp), maps:getNextMap(pvp)
			return `{looked(first)}, {looked(second)}, {looked(maps:getNextMap(pvp, maps:all():first()))}`
		end)
		maps:setMapProvider(nil)

		Vars.logic:reset()
		local from = Vars.saveDirectory:child("import.msav")
		from:writeBytes(Core.files:internal("maps/serpulo/frozenForest.msav"):readBytes(), false)
		step("imported", function()
			world:resize(200, 200)
			local map = maps:importMap(from)
			return `{looked(map)} {savefiles.names(custom)} {savefiles.names(Vars.mapPreviewDirectory)}`
		end)
		step("imported again", function()
			world:resize(200, 200)
			return `{maps:importMap(from).file:name()} {maps:all().size}`
		end)
		-- It has a map's tags, and no content to make a preview of.
		local forest = savefiles.inflated("core/assets/maps/serpulo/frozenForest.msav")
		from:writeBytes(Zlib.deflate(savefiles.remade(forest, 11, { buffer.fromstring("\1\0") })), false)
		step("import failed", function()
			return maps:importMap(from).file:name()
		end)
		step("import broken", function()
			return maps:importMap(custom:child("broken.msav")).file:name()
		end)
		step("after imports", function()
			return `{maps:all().size} {savefiles.names(custom)}`
		end)
		step("removed", function()
			maps:removeMap(maps:byName("Mine"))
			return `{maps:all().size} {savefiles.names(custom)}`
		end)

		-- A client's save of a map has its picture.
		local manager = AssetManager.new(function(path: string): any
			return Fi.new(path)
		end)
		Core.assets = manager
		manager:loadRun("contentcreate", Content, function() end)
		manager:setLoader(Texture, ".msav", MapPreviewLoader.new())
		Vars.control = {
			saves = {
				getTotalPlaytime = function(): number
					return 0
				end,
			},
			input = { controlGroups = { n = 10 } },
		}
		step("saved by a client", function()
			savefiles.scene(4)
			Vars.headless = false
			-- What is looked at between two rests is a column at most.
			local asked, longest = 0, 0
			local made = Vars.world
			local rawTile = getmetatable(made).rawTile
			made.rawTile = function(...): any
				asked += 1
				longest = math.max(longest, asked)
				return rawTile(...)
			end
			Threads.setRest(function()
				asked = 0
			end)
			local ok, map = pcall(maps.saveMap, maps, StringMap.of("name", "Seen"))
			Threads.setRest(nil)
			made.rawTile = nil
			assert.equal(longest, made:height())
			Vars.headless = true
			if not ok then
				error(map, 0)
			end
			local picture = savefiles.image(Pixmap.new(map:previewFile()))
			return `{looked(map)} {hex(map:cacheFile():readBytes())} {picture}`
		end)

		local four: any = maps:all():select(function(): boolean
			return false
		end)
		for _, name in { "Seen", "CON", "a/b:c", "a/b?c" } do
			four:add(maps:byName(name))
		end
		step("previews loaded", function()
			posted = {}
			maps:all():set(four)
			local seen = maps:byName("Seen")
			for i = 1, 2 do
				four:get(i)
					:previewFile()
					:writeBytes(if i == 1 then buffer.fromstring("\1\2\3") else seen:previewFile():readBytes(), false)
			end
			four:get(1):cacheFile():writeBytes(seen:cacheFile():readBytes(), false)
			four:get(2):cacheFile():writeBytes(buffer.fromstring("\0\0"), false)
			for _, map in four do
				map.texture = nil
				map.teams:clear()
				map.spawns = 0
			end
			maps:loadPreviews()
			manager:finishLoading()
			return each(four, looked)
		end)
		step("previews made", function()
			world:resize(64, 64)
			frame()
			maps:createAllPreviews()
			frame()
			frame()
			return each(four, looked)
		end)
		finish()
	end,

	["shows what is wrong with a map to whoever opened it"] = function()
		local shown = {}
		Vars.ui = {
			showErrorMessage = function(_: any, text: string)
				table.insert(shown, text)
			end,
			showException = function(_: any, text: string, e: any)
				table.insert(shown, `{text} {e:toString()}`)
			end,
		} :: any
		local maps = Vars.maps
		maps:tryCatchMapError(function()
			error("IOException: Outdated legacy map format", 0)
		end)
		maps:tryCatchMapError(function()
			error("IOException: Incorrect header!", 0)
		end)
		maps:tryCatchMapError(function()
			error("IOException: no", 0)
		end)
		maps:tryCatchMapError(function() end)
		assert.equal(shown, { "@editor.errornot", "@editor.errorheader", "@editor.errorload java.io.IOException: no" })
	end,

	["a client can't turn its server's fog off, or schematics on"] = function()
		MapPreviewLoader.setupLoaders()
		local client = true
		Vars.net = {
			client = function(): boolean
				return client
			end,
		} :: any
		local function rules(fog: boolean, staticFog: boolean, schematics: boolean)
			local r = Vars.state.rules
			r.fog, r.staticFog, r.schematicsAllowed = fog, staticFog, schematics
		end
		local function now(): { boolean }
			local r = Vars.state.rules
			return { r.fog, r.staticFog, r.schematicsAllowed }
		end

		rules(true, true, false)
		Events.fire(EventType.WorldLoadEvent)
		rules(false, false, true)
		Events.fire(EventType.Trigger.update)
		assert.equal(now(), { true, true, false }, "held")
		rules(false, false, true)
		MapPreviewLoader.checkPreviews()
		assert.equal(now(), { true, true, false }, "held by a check")

		-- What the server allows stays the client's.
		rules(false, false, true)
		Events.fire(EventType.WorldLoadEvent)
		rules(true, true, false)
		Events.fire(EventType.Trigger.update)
		assert.equal(now(), { true, true, false }, "its own")

		rules(true, true, false)
		client = false
		Events.fire(EventType.WorldLoadEvent)
		rules(false, false, true)
		Events.fire(EventType.Trigger.update)
		assert.equal(now(), { false, false, true }, "not a client")

		client = true
		rules(true, true, false)
		Events.fire(EventType.WorldLoadEvent)
		Events.fire(EventType.ResetEvent)
		rules(false, false, true)
		MapPreviewLoader.checkPreviews()
		assert.equal(now(), { false, false, true }, "reset")
	end,
})
