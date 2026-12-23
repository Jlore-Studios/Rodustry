--!strict
-- Rodustry: original file (GPL-3.0).
-- Folders and zips of data mods, against upstream's own Mods (data/upstream/vectors/mods-*.json, from
-- tools/extract/VectorsMods.java, whose comments say what a run is).
local assert = require("../../assert")
local base64 = require("../../base64")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local images = require("../../images")
local Core = require("../../../src/core/arc/Core") :: any
local ContentLoader = require("../../../src/core/core/ContentLoader")
local ContentType = require("../../../src/core/ctype/ContentType")
local CRC32 = require("../../../src/core/java/CRC32")
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType")
local FileSystem = require("../../../src/core/java/FileSystem")
local FileTree = require("../../../src/core/core/FileTree")
local Fi = require("../../../src/core/arc/files/Fi")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local Locale = require("../../../src/core/java/Locale")
local Log = require("../../../src/core/arc/util/Log")
local Mods = require("../../../src/core/mod/Mods") :: any
local Num = require("../../../src/core/java/Num")
local Obj = require("../../../src/core/java/Obj")
local Seq = require("../../../src/core/arc/struct/Seq")
local Settings = require("../../../src/core/arc/Settings")
local Texture = require("../../../src/core/arc/graphics/Texture") :: any
local TextureAtlas = require("../../../src/core/arc/graphics/g2d/TextureAtlas")
local Throwable = require("../../../src/core/java/Throwable")
local UnlockableContent = require("../../../src/core/ctype/UnlockableContent")
local UnitStance = require("../../../src/core/ai/UnitStance") :: any
local Vars = require("../../../src/core/Vars") :: any
local Version = require("../../../src/core/core/Version") :: any

local happened: { string } = {}
local posted: { () -> () } = {}

local function plain(text: string): string
	text = string.gsub(string.split(text, "\n")[1], "%d+ms", "?ms")
	local _, last = string.find(text, "Exception", 1, true)
	return if last == nil then text else string.sub(text, 1, last)
end

local function tell(what: string)
	table.insert(happened, what)
end

-- A test with files in memory, and what VectorsMods sets up.
local function withMods(test: () -> ()): () -> ()
	return function()
		local files, headless, failed = FileSystem.current, Vars.headless, Vars.failedToLaunch
		local logger, useColors, level = Log.logger, Log.useColors, Log.level
		local settings, app, bundle = Core.settings, Core.app, Core.bundle
		local build, revision = Version.build, Version.revision
		local tree, modDirectory, ui, mods = Vars.tree, Vars.modDirectory, Vars.ui, Vars.mods
		local coreFiles, atlas, size, logicVars = Core.files, Core.atlas, Vars.maxTextureSize, Vars.logicVars
		FileSystem.current = FileSystem.memory()
		Vars.init()
		if UnitStance.mineAuto == nil then
			-- The stances of mods' items copy it.
			Vars.content:createBaseContent()
			Vars.init()
		end
		Core.files = nil
		Version.build, Version.revision = 160, 8
		Core.app = {
			post = function(_: any, run: () -> ())
				table.insert(posted, run)
			end,
			exit = function()
				tell("exit")
			end,
		}
		Vars.ui = {
			showErrorMessage = function(_: any, text: string)
				tell(`showErrorMessage {text}`)
			end,
			showInfoOnHidden = function(_: any, info: string, listener: () -> ())
				tell(`showInfoOnHidden {info}`)
				listener()
			end,
		}
		Log.level = Log.LogLevel.debug
		Log.useColors = false
		Log.logger = function(kind: any, text: string)
			tell(`{kind.name}: {plain(text)}`)
		end
		local ok, thrown = true, nil :: any
		Events.collect(function()
			Events.on(EventType.FileTreeInitEvent, function()
				tell("FileTreeInitEvent")
			end)
			Events.on(EventType.ModContentLoadEvent, function()
				tell("ModContentLoadEvent")
			end)
			Events.run(EventType.Trigger.importMod, function()
				tell("importMod")
			end)
			ok, thrown = pcall(test)
		end)()
		Version.build, Version.revision = build, revision
		Vars.tree, Vars.modDirectory, Vars.ui, Vars.mods = tree, modDirectory, ui, mods
		Core.settings, Core.app, Core.bundle, Core.files = settings, app, bundle, coreFiles
		Core.atlas, Vars.maxTextureSize, Vars.logicVars = atlas, size, logicVars
		Log.logger, Log.useColors, Log.level = logger, useColors, level
		FileSystem.current, Vars.headless, Vars.failedToLaunch = files, headless, failed
		Vars.init()
		if not ok then
			error(thrown, 0)
		end
	end
end

local function names(all: any): string
	return Obj.toString(all:map(function(m: any): string
		return if m == nil then "null" else m.name
	end))
end

local function sorted(all: { string }): string
	table.sort(all)
	return `[{table.concat(all, ", ")}]`
end

local function text(value: any): string
	return if value == nil then "null" else Obj.toString(value)
end

-- VectorsMods.state.
local function state(mods: any): { string }
	local out = {}
	for _, m in mods:list() do
		local order = m.meta.contentOrder
		table.insert(
			out,
			table.concat({
				m:toString(),
				m.state.name,
				names(m.dependencies),
				names(m.softDependencies),
				Obj.toString(m.missingDependencies),
				Obj.toString(m.missingSoftDependencies),
				`java {m:isJava()} enabled {m:enabled()} {m:shouldBeEnabled()} failed {m:failed()} unmet {m:hasUnmetDependencies()}`
					.. ` errors {m:hasContentErrors()} supported {m:isSupported()} blacklisted {m:isBlacklisted()}`
					.. ` outdated {m:isOutdated()} major {m:getMinMajor()}`,
				`{text(m:getRepo())} {text(m:getSteamID())} {m:hasSteamID()} {m:steamTitle()} {text(
					m:steamDescription()
				)} {m:steamTag()}`,
				m.meta:toString(),
				m.meta:shortDescription(),
				`{text(m.meta.internalName)} {if order == nil then "null" else `[{table.concat(order, ", ")}]`} {m.meta.legacyCompatible}`,
				if m.iconTexture == nil then "" else `{m.iconTexture.width}x{m.iconTexture.height}`,
			}, " | ")
		)
	end
	table.insert(
		out,
		`ordered {names(mods:orderedMods())} {Obj.toString(mods:getModStrings())} reload {mods:requiresReload()}`
			.. ` errors {mods:hasContentErrors()} skip {mods:skipModLoading()}`
	)
	local settings = {}
	for _, key in Core.settings:keys() do
		table.insert(settings, `{key}={text(Core.settings:get(key, nil))}`)
	end
	table.insert(out, `settings {sorted(settings)}`)
	local files = {}
	for _, e in Vars.tree.files do
		table.insert(files, `{e.key}={e.value:path()}`)
	end
	table.insert(out, `files {sorted(files)}`)
	local bundle = Core.bundle
	while bundle ~= nil do
		local texts = {}
		for _, e in bundle:getProperties() do
			table.insert(texts, `{e.key}={e.value}`)
		end
		table.insert(out, `texts {bundle:getLocale():toString()} {sorted(texts)}`)
		bundle = bundle:getParent()
	end
	for _, type_ in ContentType.all do
		for _, c in Vars.content:getBy(type_) do
			local mod, file = c.minfo.mod, c.minfo.sourceFile
			table.insert(
				out,
				`content {type_.name} {c.name or ""} {c.id} {if mod == nil then "null" else mod.name}`
					.. ` {if file == nil then "null" else file:path()} {c:hasErrored()}`
					.. (if type_ == ContentType.item then ` {c.hardness} {Num.floatToString(c.cost)}` else "")
			)
		end
	end
	return out
end

local ops: { [string]: (any, any, any) -> any } = {
	load = function(mods)
		mods:load()
	end,
	loadSync = function(mods)
		mods:loadSync()
	end,
	loadContent = function()
		Vars.content:createModContent()
	end,
	loadModPatches = function(mods)
		mods:loadModPatches()
	end,
	enable = function(mods, args)
		mods:setEnabled(mods:getMod(args[1]), args[2])
	end,
	import = function(mods, args)
		return mods:importMod(Fi.new(args[1]), args[2]).name
	end,
	remove = function(mods, name)
		mods:removeMod(mods:getMod(name))
	end,
	incompatible = function(mods, args)
		local theirs = Seq.with(table.unpack(args))
		local missing = mods:getIncompatibility(theirs)
		return `{Obj.toString(missing)} {Obj.toString(theirs)}`
	end,
	listFiles = function(mods, folder)
		local found = {}
		mods:listFiles(folder, function(mod: any, file: any)
			table.insert(found, `{mod.name} {file:path()}`)
		end)
		return found
	end,
	post = function()
		local all = table.clone(posted)
		table.clear(posted)
		for _, run in all do
			run()
		end
	end,
	reload = function(mods)
		mods:reload()
	end,
	post2 = function() end,
	repo = function(mods, name)
		local mod = mods:getMod(name)
		mod:setRepo("their/" .. name)
		mod:addSteamID("77")
		if #name > 4 then
			mod:removeSteamID()
		end
	end,
	publish = function(mods, name)
		local mod = mods:getMod(name)
		return `{mod:prePublish()} {mod:extraTags().size} {mod:createSteamFolder("1"):equals(mod.file)}`
			.. ` {mod:createSteamPreview("1"):name()}`
	end,
	get = function(mods, name)
		return `{mods:getMod(name) ~= nil} {mods:locateMod(name) ~= nil} {mods:getMods() == mods:list()}`
	end,
}

local tests: { [string]: () -> () } = {}

local function writeFiles(files: { any })
	for _, file in files do
		if file[2] then
			Fi.new(file[1]):writeString(file[2])
		else
			Fi.new(file[1]):writeBytes(base64(file[3]))
		end
	end
end

for i, run in json.decode(fs.readFile("data/upstream/vectors/mods-runs.json"), { null = false }) do
	tests[`run {i} of loading mods does as Java's`] = withMods(function()
		writeFiles(run.files)
		Core.settings = Settings.new()
		for _, one in run.settings do
			Core.settings:put(one[1], one[2])
		end
		Vars.modDirectory = Fi.new("mods")
		Vars.modDirectory:mkdirs()
		Vars.headless, Vars.failedToLaunch = not run.client, run.failed
		Vars.tree = FileTree.new()
		Vars.content = ContentLoader.new()
		Core.bundle = I18NBundle.createBundle(Fi.new("texts/bundle"), Locale.new(if run.french then "fr" else ""))
		table.clear(posted)
		local mods = Mods.new()
		Vars.mods = mods
		local before: { string } = {}
		for n, step in run.steps do
			table.clear(happened)
			local at = `step {n}, {step[1]} {Obj.toString(step[2])}`
			local ok, result: any = pcall(ops[step[1]], mods, step[2])
			if not ok then
				local e = Throwable.of(result)
				result = "!" .. (if step[4] == `!{e.className}` then e.className else e:toString())
			end
			assert.equal(happened, step[3], at)
			if result ~= nil or step[4] then
				assert.equal(result, step[4], at)
			end
			local now = state(mods)
			for k, line in step[5] do
				assert.equal(now[k], line or before[k], `{at}, line {k}`)
			end
			assert.equal(#now, #step[5], at)
			before = now
		end
	end)
end

-- VectorsImages.text.
local function textOf(texture: any): string
	if texture:isDisposed() then
		return "disposed"
	end
	return `{texture.width}x{texture.height} {texture:getMinFilter().name} {CRC32.of(texture.image.pixels)}`
end

-- VectorsMods.REGIONS.
local REGIONS: { { any } } = {
	{ "white", 0, 0, 0, 3, 3 },
	{ "error", 0, 4, 0, 32, 32 },
	{ "router", 0, 40, 0, 32, 32 },
	{ "block-1", 0, 0, 40, 32, 32 },
	{ "block-2", 0, 40, 40, 64, 64 },
	{ "button", 0, 80, 0, 24, 20 },
	{ "stone1", 1, 0, 0, 32, 32 },
	{ "edge", 1, 40, 0, 96, 96 },
	{ "whiteui", 2, 0, 0, 3, 3 },
	{ "panel", 2, 10, 10, 30, 30 },
	{ "rubble-1-0", 3, 0, 0, 40, 40 },
	{ "scorch", 3, 50, 0, 64, 64 },
}

for i, run in json.decode(fs.readFile("data/upstream/vectors/mods-sprites.json"), { null = false }) do
	tests[`atlas {i} with the mods' sprites is Java's`] = withMods(function()
		writeFiles(run.files)
		Core.settings = Settings.new()
		-- The third leaves it unset (null).
		if i ~= 3 then
			Core.settings:put("linear", run.linear)
		end
		Vars.modDirectory = Fi.new("mods")
		Vars.tree = FileTree.new()
		Vars.content = ContentLoader.new()
		Vars.content:createBaseContent()
		Vars.logicVars = nil
		Vars.maxTextureSize = 256
		Vars.headless = false
		Core.bundle = I18NBundle.createEmptyBundle()
		Core.atlas = TextureAtlas.new()
		local pages = {}
		for k = 0, 3 do
			pages[k] = Texture.new(images.image(136, 128, 40 + k, 1))
		end
		for _, r in REGIONS do
			Core.atlas:addRegion(r[1], pages[r[2]], r[3], r[4], r[5], r[6])
		end
		Core.atlas:find("button").splits = { 3, 4, 5, 6 }
		Core.atlas:find("button").pads = { 1, 2, 3, 4 }
		Core.atlas:setErrorRegion("error")
		Events.on(EventType.AtlasPackEvent, function()
			tell("AtlasPackEvent")
		end)
		local mods = Mods.new()
		Vars.mods = mods
		for _, step in run.steps do
			table.clear(happened)
			local ok, thrown = pcall(function()
				if step[1] == "init" then
					Vars.content:init()
				else
					mods[step[1]](mods)
				end
			end)
			assert.equal(happened, step[2], step[1])
			assert.equal(if ok then false else Throwable.of(thrown):toString(), step[3], step[1])
		end
		local textures, regions, icons, crcs = {}, {}, {}, {}
		for _, texture in Core.atlas:getTextures() do
			crcs[texture] = textOf(texture)
			table.insert(textures, crcs[texture])
		end
		table.sort(textures)
		for _, e in Core.atlas:getRegionMap() do
			local r = e.value
			table.insert(
				regions,
				{
					e.key,
					crcs[r.texture] or textOf(r.texture),
					r:getX(),
					r:getY(),
					r.width,
					r.height,
					r.splits or false,
					r.pads or false,
					r.scale,
				} :: { any }
			)
		end
		table.sort(regions, function(a, b)
			return a[1] < b[1]
		end)
		local function icon(region: any): any
			return if TextureAtlas.AtlasRegion.instanceOf(region) then region.name else false
		end
		for _, all in Vars.content:getContentMap() do
			for _, c in all do
				if Obj.instanceOf(c, UnlockableContent) and c.minfo.mod ~= nil then
					table.insert(icons, { c.name, icon(c.fullIcon), icon(c.uiIcon) } :: { any })
				end
			end
		end
		assert.equal(icons, run.icons)
		assert.equal(#regions, #run.regions)
		for k, region in regions do
			local want = run.regions[k]
			want[9] = Num.f32(want[9])
			assert.equal(region, want)
		end
		assert.equal(textures, run.pages)
	end)
end

-- The text is what a JVM says of upstream's `meta.name.replace(" ", "")`.
tests["a mod without a name isn't imported"] = withMods(function()
	FileSystem.current = FileSystem.memory()
	Vars.headless = true
	Vars.modDirectory = Fi.new("mods")
	Vars.modDirectory:mkdirs()
	Core.settings = Settings.new()
	Vars.mods = Mods.new()
	local from = Fi.new("from")
	from:child("mod.json"):writeString("{version: 1}")
	assert.errors(function()
		Vars.mods:loadMod(from, true, true)
	end, 'Cannot invoke "String.replace(java.lang.CharSequence, java.lang.CharSequence)" because "meta.name" is null')
	assert.equal(Vars.mods:list().size, 0)
end)

return tests
