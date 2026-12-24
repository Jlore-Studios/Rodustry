--!strict
-- Rodustry: original file (GPL-3.0).
-- Vars.init() and initWorld() (src/core/Vars.luau): a process can hold one game after another, and an earlier game's
-- world must not hear a later one's events.

local fs = require("@lune/fs")

local Color: any = require("../../src/core/arc/graphics/Color")
local Core: any = require("../../src/core/arc/Core")
local Fi: any = require("../../src/core/arc/files/Fi")
local Items = require("../../src/core/content/Items")
local Settings: any = require("../../src/core/arc/Settings")
local Team = require("../../src/core/game/Team")
local Vars: any = require("../../src/core/Vars")
local Version = require("../../src/core/core/Version")
local assert = require("../assert")
local json = require("../../tools/json")
local steps = require("../steps")

return {
	["each initWorld replaces the last one's world, and init drops it"] = function()
		Vars.headless = true
		local first, firstPath
		for _ = 1, 2 do
			Vars.init()
			assert.equal(Vars.world, nil)
			assert.equal(Vars.indexer, nil)
			assert.equal(Vars.controlPath, nil)
			Vars.content:createBaseContent()
			Vars.initWorld()
			first = first or Vars.indexer
			firstPath = firstPath or Vars.controlPath
		end
		Vars.initWorld()
		assert.truthy(not rawequal(first, Vars.indexer))

		local path = Vars.controlPath
		assert.truthy(not rawequal(firstPath, path))

		local content = Vars.content
		Vars.world:loadGenerator(6, 6, function(tiles: any)
			tiles:fill()
			for _, tile in tiles do
				tile:setFloor(content:block("stone"))
			end
			tiles:get(1, 1):setOverlay(content:block("ore-copper"))
		end)
		local router = content:block("router")
		assert.equal(Vars.indexer:hasOre(Items.copper), true)
		assert.equal(first.floorMap, nil, "the first game's indexer heard of no world")
		assert.equal(Vars.indexer:isBlockPresent(router), false)
		assert.truthy(Vars.spawner ~= nil and Vars.pathfinder ~= nil and Vars.fogControl ~= nil)
		assert.equal(Vars.universe, nil, "there are no settings to read its time from")
		-- Loading a world makes a new unit pathfinder, once, and it alone hears of a changed tile.
		local loaded = Vars.controlPath
		assert.truthy(not rawequal(path, loaded))
		assert.equal({ loaded.running, loaded.cwidth, path.running, firstPath.running }, { true, 1, false, false })
		Vars.world:tile(3, 3):setBlock(content:block("stone-wall"), Team.derelict)
		assert.truthy(loaded.queue:size() > 0)
		assert.equal({ path.queue:size(), firstPath.queue:size() }, { 0, 0 })
		assert.equal(Team.sharded:data().buildings.size, 0)
		Vars.headless = false
		Vars.init()
		assert.equal(Vars.pathfinder, nil)
		assert.equal(Vars.fogControl, nil)

		local settings = Core.settings
		Core.settings = Settings.new()
		Vars.initWorld()
		assert.equal(Vars.universe:seconds(), 0)
		Core.settings = settings
		Vars.init()
		assert.equal(Vars.universe, nil)
	end,

	-- Mods does, which a world's making loads: its listener went with the first world of a process, for good.
	["what listens as it loads outlives the world it loaded for"] = function()
		-- Modules of their own, none of them loaded yet: another spec may have loaded these.
		local fresh = steps.new().require
		local events = fresh("src/core/arc/Events")
		-- By its line of code, how many listeners a module's body has added.
		local static: { [string]: number } = {}
		local function count(listener: any, by: number)
			local source, line = debug.info(listener, "sl")
			local path = string.match(source, "src/core/[%w/]+")
			if path == nil then
				return
			end
			local code = string.split(fs.readFile(`{path}.luau`), "\n")[line]
			if string.find(code, "^Events%.%a+%(") ~= nil then
				static[`{path}:{line}`] = (static[`{path}:{line}`] or 0) + by
			end
		end
		local remove = events.remove
		for _, name in { "on", "onStatic" } do
			local on = events[name]
			events[name] = function(class: any, listener: any)
				count(listener, 1)
				on(class, listener)
			end
		end
		events.remove = function(class: any, listener: any): boolean
			count(listener, -1)
			return remove(class, listener)
		end
		local vars = fresh("src/core/Vars")
		vars.headless = true
		vars.init()
		vars.content:createBaseContent()
		vars.initWorld()
		vars.init()
		local seen, gone = 0, {}
		for where, left in static do
			seen += 1
			if left ~= 1 then
				table.insert(gone, `{where}: {left}`)
			end
		end
		assert.none(gone, "listeners of a module's own, and how many are left")
		-- Vars has one itself, and so have Mods and what the content loads.
		assert.truthy(seen >= 5, `{seen} seen`)
	end,

	["init lists the locales by their names, as Java's, and the router's last"] = function()
		local want: any
		local java: any = json.decode(fs.readFile("data/upstream/vectors/world-vars.json"))
		for _, row in java.init do
			if row[1] == "locales" then
				want = row[3]
			end
		end
		assert.equal(#want, 36)
		local before = table.clone(Vars)
		local files = Core.files
		local ok, err = pcall(function()
			Vars.locales = nil
			Core.files = nil :: any
			Vars.init()
			assert.equal(Vars.locales, nil, "there are no files to read them from")
			local there = false
			Core.files = {
				internal = function(_: any, path: string): any
					return {
						exists = function(): boolean
							return there
						end,
						readString = function(): string
							assert.equal(path, "locales")
							return table.concat(java.localeFile, "\n")
						end,
					}
				end,
			} :: any
			Vars.init()
			assert.equal(Vars.locales, nil, "nor is their file there")
			there = true
			Vars.loadLocales = false
			Vars.init()
			assert.equal(Vars.locales, nil, "they aren't asked for")
			Vars.loadLocales = true
			Vars.init()
			local got = {}
			for i, locale in Vars.locales do
				got[i] = locale:toString()
			end
			assert.equal(got, want)
			assert.equal({ Vars.locales[1]:getLanguage(), Vars.locales[1]:getCountry() }, { "id", "ID" })
		end)
		Core.files = files
		for field in table.clone(Vars) do
			Vars[field] = before[field]
		end
		if not ok then
			error(err, 0)
		end
	end,

	["the constants are Java's, and init's directories"] = function()
		local java: any = json.decode(fs.readFile("data/upstream/vectors/world-vars.json"))
		-- Java's own, the platform's, or a web address.
		local without = {}
		for _, name in
			{
				"skipModCode",
				"discordURL",
				"patchesGuideURL",
				"reportIssueURL",
				"steamBansURLs",
			}
		do
			without[name] = true
		end
		local function shown(value: any): any
			if type(value) == "table" and getmetatable(value) == Color then
				return "#" .. value:toString()
			elseif type(value) == "table" and value.ordinal ~= nil then
				return value.name
			elseif type(value) == "table" then
				local list = {}
				for i, item in value do
					list[i] = shown(item)
				end
				return list
			end
			return value
		end
		local held = 0
		for _, row in java.fresh do
			local name, kind, value = row[1], row[2], row[3]
			if kind == "value" and not without[name] then
				held += 1
				assert.equal(shown(Vars[name]), value, name)
			elseif kind == "value" then
				assert.equal(Vars[name], nil, `{name} is here now, so compare it`)
			end
		end
		assert.truthy(held > 60, `{held} constants`)

		local before = table.clone(Vars)
		local settings = Core.settings
		local store = Settings.new()
		store:setDataDirectory(Fi.new("/tmp/vars-spec"))
		Core.settings = store
		local ok, err = pcall(function()
			Vars.init()
			local files = 0
			for _, row in java.init do
				if row[2] == "file" and row[1] ~= "bebuildDirectory" then
					files += 1
					assert.equal(Vars[row[1]]:absolutePath(), "/tmp/vars-spec" .. row[3], row[1])
				end
			end
			assert.equal(files, 10)
			assert.equal(Vars.modDirectory:exists(), true)

			-- A launch that never finished leaves its file behind.
			Vars.checkLaunch()
			assert.equal({ Vars.failedToLaunch, Vars.launchIDFile:exists() }, { false, true })
			assert.equal(store:getAppName(), "Mindustry")
			Vars.checkLaunch()
			assert.equal(Vars.failedToLaunch, true)
			Vars.finishLaunch()
			assert.equal(Vars.launchIDFile:exists(), false)
			assert.equal(store:getInt("lastBuild", 77), Version.build)
			assert.equal(store:getString("lastBuildString", ""), Version.buildString())
			Vars.checkLaunch()
			assert.equal(Vars.failedToLaunch, false)
			Vars.launchIDFile = nil
			Vars.finishLaunch()
		end)
		Fi.new("/tmp/vars-spec"):deleteDirectory()
		Core.settings = settings
		for field in table.clone(Vars) do
			Vars[field] = before[field]
		end
		if not ok then
			error(err, 0)
		end
	end,
}
