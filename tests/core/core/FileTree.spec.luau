--!strict
-- Rodustry: original file (GPL-3.0).
-- FileTree, by FileTree.java: a pack's files stand in for the game's, and sounds load by name.
local assert = require("../../assert")
local keep = require("../../keep")
local Core = require("../../../src/core/arc/Core") :: any
local Fi = require("../../../src/core/arc/files/Fi") :: any
local FileTree = require("../../../src/core/core/FileTree") :: any
local Log = require("../../../src/core/arc/util/Log") :: any
local Music = require("../../../src/core/arc/audio/Music") :: any
local Sound = require("../../../src/core/arc/audio/Sound") :: any
local Sounds = require("../../../src/core/gen/Sounds") :: any
local Throwable = require("../../../src/core/java/Throwable") :: any
local Vars = require("../../../src/core/Vars") :: any

local tests: { [string]: () -> () } = {}

-- A file that is there, or not.
local function file(name: string, there: boolean): any
	return {
		name = name,
		exists = function(): boolean
			return there
		end,
	}
end

local loaded: { any } = {}
local logged: { string } = {}

-- A client's tree, whose game has the files given, and assets that only write down what they are asked to load.
local function client(files: { string }): any
	table.clear(loaded)
	table.clear(logged)
	Vars.headless = false
	Core.files = {
		internal = function(_: any, path: string): any
			return file(path, table.find(files, path) ~= nil)
		end,
	}
	Core.assets = {
		load = function(_: any, path: string, type: any, parameter: any): any
			local desc = { path = path, type = type, parameter = parameter } :: any
			table.insert(loaded, desc)
			return desc
		end,
	}
	Log.logger = function(level: any, text: string)
		table.insert(logged, `{level.name}: {text}`)
	end
	Vars.tree = FileTree.new()
	return Vars.tree
end

tests["a file that was added comes before the game's, with or without a slash before it"] = function()
	local tree = client({})
	local one, two = file("one", true), file("two", true)
	tree:addFile("sprites\\a\\b.png", one)
	tree:addFile("/maps/c.msav", two)
	assert.truthy(tree:get("sprites/a/b.png") == one)
	assert.truthy(tree:get("maps/c.msav") == two)
	assert.truthy(tree:get("/maps/c.msav") == two)
	assert.truthy(tree:resolve("maps/c.msav") == two)
	assert.equal(tree:get("/sprites/a/b.png").name, "/sprites/a/b.png")
	assert.equal(tree:get("d").name, "d")
	tree:clear()
	assert.equal(tree:get("maps/c.msav").name, "maps/c.msav")
end

tests["without the game's files a path is one on the host's"] = function()
	local tree = client({})
	Core.files = nil
	local found = tree:get("some/where.txt")
	assert.truthy(Fi.instanceOf(found))
	assert.equal(found:path(), "some/where.txt")
	-- safe asks for the game's files whatever happens, and errors without them, as Java does
	assert.errors(function()
		tree:get("some/where.txt", true)
	end, "internal")
end

tests["a sound loads once, an ogg before an mp3"] = function()
	local tree = client({ "sounds/a.ogg", "sounds/a.mp3", "sounds/b.mp3", "music/c.ogg", "music/d.mp3" })
	local a = tree:loadSound("a")
	assert.truthy(getmetatable(a) == Sound)
	assert.truthy(tree:loadSound("a") == a)
	tree:loadSound("b")
	local c = tree:loadMusic("c")
	assert.truthy(getmetatable(c) == Music)
	assert.truthy(tree:loadMusic("c") == c)
	tree:loadMusic("d")
	local paths = {}
	for _, desc in loaded do
		table.insert(paths, desc.path)
	end
	assert.equal(paths, { "sounds/a.ogg", "sounds/b.mp3", "music/c.ogg", "music/d.mp3" })
	assert.truthy(loaded[1].type == Sound and loaded[1].parameter.sound == a)
	assert.truthy(loaded[3].type == Music and loaded[3].parameter.music == c)
	assert.equal(logged, {})
	for i, desc in loaded do
		desc.errored(Throwable.new("java.io.IOException", `broken {i}`))
		assert.truthy(string.find(logged[i], `broken {i}`, 1, true) ~= nil)
	end
end

tests["a sound that isn't there is an empty one, and a warning"] = function()
	local tree = client({})
	assert.truthy(getmetatable(tree:loadSound("gone")) == Sound)
	assert.truthy(getmetatable(tree:loadMusic("gone")) == Music)
	assert.equal(loaded, {})
	assert.equal(logged, {
		"warn: Audio file not found: sounds/gone (.mp3 or .ogg)",
		"warn: Audio file not found: music/gone (.mp3 or .ogg)",
	})
end

tests["a headless game loads none"] = function()
	local tree = client({ "sounds/a.ogg", "music/a.ogg" })
	Vars.headless = true
	assert.truthy(tree:loadSound("a") == Sounds.none)
	assert.truthy(tree:loadSound("b") == Sounds.none)
	local music = tree:loadMusic("a")
	assert.truthy(getmetatable(music) == Music)
	assert.truthy(tree:loadMusic("a") ~= music)
	assert.equal(loaded, {})
end

return keep({ Core, Log, Vars }, tests)
