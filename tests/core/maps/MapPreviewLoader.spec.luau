--!strict
-- Rodustry: original file (GPL-3.0).
-- MapPreviewLoader (src/core/maps): the rules it guards, against Java's own listeners over 1,200 random operations
-- (data/upstream/vectors/previewguards.json, tools/extract/VectorsDistribution.java's previewGuards), and what it does
-- when a preview can't be read.

local Core = require("../../../src/core/arc/Core")
local EventType = require("../../../src/core/game/EventType")
local Events = require("../../../src/core/arc/Events")
local GameState = require("../../../src/core/core/GameState")
local Log = require("../../../src/core/arc/util/Log")
local MapPreviewLoader = require("../../../src/core/maps/MapPreviewLoader")
local Pixmap = require("../../../src/core/arc/graphics/Pixmap")
local Texture = require("../../../src/core/arc/graphics/Texture")
local TextureLoader: any = require("../../../src/core/arc/assets/loaders/TextureLoader")
local Vars = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")
local assert = require("../../assert")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local keep = require("../../keep")

local tests: { [string]: () -> () } = {}

tests["a client keeps the server's fog, schematics and static fog, as Java"] = function()
	local ops = json.decode(fs.readFile("data/upstream/vectors/previewguards.json")).scenarios[1]
	-- Only the loader hears these events, as in Java's run: another spec's Vars.init leaves listeners that want a world.
	-- keep puts them back.
	Events.clear()
	local anyVars: any = Vars
	anyVars.state = GameState.new()
	-- What another spec's Vars.init() has listening looks at the world that loads.
	anyVars.world = World.new()
	local rules = anyVars.state.rules
	local client = false
	anyVars.net = {
		client = function()
			return client
		end,
	}
	for i, op in ops do
		local kind, value = op[1], op[2]
		if kind == "setup" then
			MapPreviewLoader.setupLoaders()
		elseif kind == "check" then
			MapPreviewLoader.checkPreviews()
		elseif kind == "load" then
			Events.fire(EventType.WorldLoadEvent.new())
		elseif kind == "reset" then
			Events.fire(EventType.ResetEvent.new())
		elseif kind == "update" then
			Events.fire(EventType.Trigger.update)
		elseif kind == "client" then
			client = value
		else
			rules[kind] = value
		end
		assert.equal(
			{ rules.fog, rules.schematicsAllowed, rules.staticFog },
			{ op[3], op[4], op[5] },
			`operation {i} ({kind})`
		)
	end
end

-- Runs fn with Log's errors kept, and returns them.
local function logged(fn: () -> ()): { string }
	local errors = {}
	local logger = Log.logger
	Log.logger = function(level: any, text: string)
		if level == Log.LogLevel.err then
			table.insert(errors, text)
		end
	end
	local ok, thrown = pcall(fn)
	Log.logger = logger
	if not ok then
		error(thrown, 0)
	end
	return errors
end

-- Runs fn with TextureLoader's method in the place of its own.
local function instead(name: string, method: any, fn: () -> ())
	local own = TextureLoader[name]
	TextureLoader[name] = method
	local ok, thrown = pcall(fn)
	TextureLoader[name] = own
	if not ok then
		error(thrown, 0)
	end
end

local function file(name: string): any
	return {
		nameWithoutExtension = function()
			return (string.gsub(name, "%.[^.]*$", ""))
		end,
		sibling = function(_self: any, other: string)
			return "beside " .. other
		end,
		name = function()
			return name
		end,
	}
end

tests["a preview is the file beside its name, without the extension"] = function()
	local loader = MapPreviewLoader.new()
	local param = MapPreviewLoader.MapPreviewParameter.new("a map")
	assert.equal(param.map, "a map")
	assert.equal(param.genMipMaps, false)
	local got: any = nil
	instead("loadAsync", function(_self: any, manager: any, fileName: string, from: any, parameter: any)
		got = { manager, fileName, from, parameter == param }
	end, function()
		loader:loadAsync("manager", "x.png.spreview", file("x.png.spreview"), param)
	end)
	assert.equal(got, { "manager", "x.png.spreview", "beside x.png", true })
end

tests["a preview that can't be read is made again"] = function()
	local queued = {}
	local anyVars: any = Vars
	anyVars.maps = {
		queueNewPreview = function(_self: any, map: any)
			table.insert(queued, map)
		end,
	}
	local loader = MapPreviewLoader.new()
	local errors = logged(function()
		instead("loadAsync", function()
			error("no such file")
		end, function()
			loader:loadAsync(nil, "x", file("x"), MapPreviewLoader.MapPreviewParameter.new("a map"))
		end)
	end)
	assert.equal(queued, { "a map" })
	assert.equal(#errors, 1)
	assert.truthy(string.find(errors[1], "no such file", 1, true))
end

tests["a texture that doesn't load is read from its file, and then the error's sprite"] = function()
	local loader = MapPreviewLoader.new()
	local new = Texture.new
	local asked = {}
	local broken: any = "broken.png"
	local good = new(Pixmap.new(1, 1));
	(Texture :: any).new = function(from: any)
		table.insert(asked, from)
		if from == broken then
			error("not an image")
		end
		return good
	end
	local ok, thrown = pcall(function()
		instead("loadSync", function()
			error("no pixels")
		end, function()
			local errors = logged(function()
				assert.truthy(rawequal(loader:loadSync(nil, "x", "fine.png" :: any, nil), good))
				assert.truthy(rawequal(loader:loadSync(nil, "x", broken, nil), good))
			end)
			assert.equal(#errors, 3)
		end)
	end);
	(Texture :: any).new = new
	if not ok then
		error(thrown, 0)
	end
	assert.equal(asked, { "fine.png", "broken.png", "sprites/error.png" })
end

tests["it finds its files by their whole path, once the content is made"] = function()
	local anyCore: any = Core
	anyCore.files = {
		absolute = function(_self: any, path: string)
			return "at " .. path
		end,
	}
	local loader = MapPreviewLoader.new()
	assert.equal(loader:resolve("/maps/x.png"), "at /maps/x.png")
	local needs = loader:getDependencies("x", nil, nil)
	assert.equal(needs.size, 1)
	assert.equal(needs:get(0).fileName, "contentcreate")
end

return keep({ Core, Vars }, tests)
