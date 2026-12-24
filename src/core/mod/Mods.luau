--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/mod/Mods.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a mod is data only, as upstream's are with Vars.skipModCode.

-- Finds, loads and orders mods, which are folders or zips in Vars.modDirectory, and makes their content.
--
-- The translation:
--   - Rodustry's mods are data: content and patches in (H)JSON, sprites, sounds, music, bundles and schematics. Upstream
--     runs no mod's code while Vars.skipModCode is true, and this is what it does then. A mod with classes or scripts
--     loads without them: its `main` and `loader` are always nil. What only code uses isn't here: the class loader
--     (mainLoader), Scripts (getScripts, hasScripts, loadScripts), eachClass and contextRun, getMod(Class), and
--     getConfigFolder(Mod) and getConfig(Mod). LoadedMod.isJava still says which mods have code.
--   - There is no Steam, so mods come from the folder alone, and none is unsubscribed from.
--   - loadAsync runs at once: Java reads images on other threads and waits for the main one.
--   - Java's constructor listens for ClientLoadEvent. Here the module does, once, for Vars.mods, since one process can
--     hold many games.
--   - The field requiresReload is requiresReloadField, beside the method.
local Align = require("../arc/util/Align")
local Class = require("../java/Class")
local Color = require("../arc/graphics/Color")
local ContentParser = require("./ContentParser")
local ContentType = require("../ctype/ContentType")
local Core = require("../arc/Core")
local ErrorContent = require("../type/ErrorContent")
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local JavaEnum = require("../java/JavaEnum")
local JavaString = require("../java/JavaString")
local Json = require("../arc/util/serialization/Json")
local Jval = require("../arc/util/serialization/Jval")
local Loadable = require("../arc/assets/Loadable")
local Log = require("../arc/util/Log")
local MultiPacker = require("../graphics/MultiPacker")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local ObjectFloatMap = require("../arc/struct/ObjectFloatMap")
local ObjectMap = require("../arc/struct/ObjectMap")
local ObjectSet = require("../arc/struct/ObjectSet")
local OrderedMap = require("../arc/struct/OrderedMap")
local OrderedSet = require("../arc/struct/OrderedSet")
local PatchAsset = require("./data/PatchAsset")
local Pixmap = require("../arc/graphics/Pixmap")
local PixmapRegion = require("../arc/graphics/g2d/PixmapRegion")
local Pixmaps = require("../arc/graphics/Pixmaps")
local PropertiesUtils = require("../arc/util/io/PropertiesUtils")
local Publishable = require("../type/Publishable")
local Seq = require("../arc/struct/Seq")
local Strings = require("../arc/util/Strings")
local Structs = require("../arc/util/Structs")
local Texture = require("../arc/graphics/Texture")
local TextureAtlas = require("../arc/graphics/g2d/TextureAtlas")
local Throwable = require("../java/Throwable")
local Time = require("../arc/util/Time")
local UnitStance = require("../ai/UnitStance")
local UnlockableContent = require("../ctype/UnlockableContent")
local Vars = require("../Vars")
local Version = require("../core/Version")
local ZipFi = require("../arc/files/ZipFi")

local PageType = MultiPacker.PageType
local pageTypeAll = JavaEnum.values(PageType :: any)
local TextureFilter = Texture.TextureFilter

local Mods = {}
Mods.__index = Mods

export type Mods = any
export type ModMeta = any
export type LoadedMod = any

local metaFiles = { "mod.json", "mod.hjson", "plugin.json", "plugin.hjson" }
-- it would be nice to parse semver and have syntax like "<1.0.5" here, but mods clearly don't use semver and it's an
-- inconsistent mess
local blacklistedMods = ObjectSet.with(
	"ui-lib",
	"braindustry",
	"schema",
	"scheme-size:1.0.5",
	"scheme-size:1.0.4",
	"scheme-size:1.0.3",
	"scheme-size:1.0.1",
	"scheme-size:1.0.0",
	"scheme-size:1.1.0",
	"scheme-size:1.0.4.1",
	-- new patch API as of build 159 breaks older versions of the patch editor
	"patch-editor:1.10.1",
	"patch-editor:1.10.0",
	"patch-editor:1.9.5",
	"patch-editor:1.9.4",
	"patch-editor:1.9.3"
)

local ModState = table.freeze({
	enabled = JavaEnum.value("enabled", 0),
	contentErrors = JavaEnum.value("contentErrors", 1),
	missingDependencies = JavaEnum.value("missingDependencies", 2),
	incompleteDependencies = JavaEnum.value("incompleteDependencies", 3),
	circularDependencies = JavaEnum.value("circularDependencies", 4),
	unsupported = JavaEnum.value("unsupported", 5),
	disabled = JavaEnum.value("disabled", 6),
})
Mods.ModState = ModState

-- Java's name.toLowerCase(Locale.ROOT).replace(" ", "-").
local function internal(name: string): string
	return (string.gsub(JavaString.toLowerCase(name), " ", "-"))
end

-- A mod's metadata: what its mod.json says.
local ModMeta = {}
ModMeta.__index = ModMeta
Mods.ModMeta = ModMeta

function ModMeta.new(): ModMeta
	return setmetatable({
		-- Name as defined in mod.json. Stripped of colors, but may contain spaces.
		name = nil :: string?,
		-- Name without spaces in all lower case.
		internalName = nil :: string?,
		-- Minimum game version that this mod requires, e.g. "140.1"
		minGameVersion = "0",
		displayName = nil :: string?,
		author = nil :: string?,
		description = nil :: string?,
		subtitle = nil :: string?,
		version = nil :: string?,
		main = nil :: string?,
		repo = nil :: string?,
		dependencies = Seq.new(),
		softDependencies = Seq.new(),
		-- Hidden mods are only server-side or client-side, and do not support adding new content.
		hidden = false,
		-- If true, this mod should be loaded as a Java class mod. This is technically optional, but highly recommended.
		java = false,
		iosCompatible = false,
		-- To rescale textures with a different size. Represents the size in pixels of the sprite of a 1x1 block.
		texturescale = 1,
		-- If true, bleeding is skipped and no content icons are generated.
		pregenerated = false,
		-- If set, load the mod content in this order by content names.
		contentOrder = nil :: { string }?,
		-- Mod from an older major version that is compatible with the latest one as well.
		legacyCompatible = false,
	}, ModMeta)
end

-- Removes all colors.
function ModMeta.cleanup(self: ModMeta)
	local function strip(text: string?): string?
		return if text ~= nil then Strings.stripColors(text) else nil
	end
	self.name = strip(self.name)
	self.displayName = strip(self.displayName) or self.name
	self.version = self.version or "0"
	self.author = strip(self.author)
	self.description = strip(self.description)
	if self.subtitle ~= nil then
		self.subtitle = string.gsub(Strings.stripColors(self.subtitle), "\n", "")
	end
	if self.name ~= nil then
		self.internalName = internal(self.name)
	end
end

-- Some mods are known to cause issues with the game; this detects and returns whether a mod is manually blacklisted.
function ModMeta.isBlacklisted(self: ModMeta): boolean
	return self.name ~= nil
		and (blacklistedMods:contains(self.name) or blacklistedMods:contains(`{self.name}:{self.version or "null"}`))
end

function ModMeta.shortDescription(self: ModMeta): string
	local most = Vars.maxModSubtitleLength
	local text = self.subtitle
	if text == nil then
		text = if self.description == nil or JavaString.length(self.description) > most then "" else self.description
	end
	return Strings.truncate(text, most, "...")
end

function ModMeta.getMinMajor(self: ModMeta): number
	return Strings.parseInt(string.match(self.minGameVersion or "0", "^[^.]*") :: string, 0)
end

function ModMeta.toString(self: ModMeta): string
	local function quoted(text: string?): string
		return `'{text or "null"}'`
	end
	return "ModMeta{"
		.. `name={quoted(self.name)}`
		.. `, minGameVersion={quoted(self.minGameVersion)}`
		.. `, displayName={quoted(self.displayName)}`
		.. `, author={quoted(self.author)}`
		.. `, description={quoted(self.description)}`
		.. `, subtitle={quoted(self.subtitle)}`
		.. `, version={quoted(self.version)}`
		.. `, main={quoted(self.main)}`
		.. `, repo={quoted(self.repo)}`
		.. `, dependencies={Obj.toString(self.dependencies)}`
		.. `, softDependencies={Obj.toString(self.softDependencies)}`
		.. `, hidden={self.hidden}`
		.. `, java={self.java}`
		.. `, texturescale={Num.floatToString(self.texturescale)}`
		.. `, pregenerated={self.pregenerated}`
		.. "}"
end

-- Represents a mod's state. May be a folder or zip.
local LoadedMod = {}
LoadedMod.__index = LoadedMod
Mods.LoadedMod = LoadedMod

function LoadedMod.new(file: any, root: any, main: any, loader: any, meta: ModMeta): LoadedMod
	return setmetatable({
		-- The location of this mod's zip file/folder on the disk.
		file = file,
		-- The root zip file; points to the contents of this mod. In the case of folders, this is the same as the mod's
		-- file.
		root = root,
		-- The mod's main class; may be nil.
		main = main,
		-- Class loader for JAR mods. Always nil here.
		loader = loader,
		-- This mod's metadata.
		meta = meta,
		-- Internal mod name. Used for textures.
		name = internal(meta.name),
		-- This mod's dependencies as already-loaded mods, and its soft ones.
		dependencies = Seq.new(),
		softDependencies = Seq.new(),
		-- All missing dependencies of this mod as strings, required and soft.
		missingDependencies = Seq.new(),
		missingSoftDependencies = Seq.new(),
		-- Content with initialization code.
		erroredContent = ObjectSet.new(),
		-- Current state of this mod.
		state = Mods.ModState.enabled,
		-- Icon texture. Should be disposed.
		iconTexture = nil :: any,
	}, LoadedMod)
end

-- Whether this is a java class mod.
function LoadedMod.isJava(self: LoadedMod): boolean
	return self.meta.java or self.main ~= nil or self.meta.main ~= nil
end

function LoadedMod.getRepo(self: LoadedMod): string?
	return Core.settings:getString(`mod-{self.name}-repo`, self.meta.repo)
end

function LoadedMod.setRepo(self: LoadedMod, repo: string)
	Core.settings:put(`mod-{self.name}-repo`, repo)
end

function LoadedMod.enabled(self: LoadedMod): boolean
	return self.state == Mods.ModState.enabled or self.state == Mods.ModState.contentErrors
end

function LoadedMod.shouldBeEnabled(self: LoadedMod): boolean
	return Core.settings:getBool(`mod-{self.name}-enabled`, true)
end

function LoadedMod.failed(self: LoadedMod): boolean
	return Core.settings:getBool(`mod-{self.name}-failed`, false)
end

function LoadedMod.hasUnmetDependencies(self: LoadedMod): boolean
	return not self.missingDependencies:isEmpty()
end

function LoadedMod.hasContentErrors(self: LoadedMod): boolean
	return not self.erroredContent:isEmpty()
end

-- Whether this mod is supported by the game version.
function LoadedMod.isSupported(self: LoadedMod): boolean
	-- no unsupported mods on servers
	if Vars.headless then
		return true
	end

	if self:isOutdated() or self:isBlacklisted() then
		return false
	end

	return Version.isAtLeast(self.meta.minGameVersion)
end

-- Some mods are known to cause issues with the game; this detects and returns whether a mod is manually blacklisted.
function LoadedMod.isBlacklisted(self: LoadedMod): boolean
	return self.meta:isBlacklisted()
end

-- Whether this mod is outdated, i.e. not compatible with v8.
function LoadedMod.isOutdated(self: LoadedMod): boolean
	return self:getMinMajor() < (if self:isJava() then Vars.minJavaModGameVersion else Vars.minModGameVersion)
		and not self.meta.legacyCompatible
end

function LoadedMod.getMinMajor(self: LoadedMod): number
	return self.meta:getMinMajor()
end

function LoadedMod.dispose(self: LoadedMod)
	if self.iconTexture ~= nil then
		self.iconTexture:dispose()
		self.iconTexture = nil
	end
end

-- Disposable's default.
function LoadedMod.isDisposed(_self: LoadedMod): boolean
	return false
end

LoadedMod.extraTags = Publishable.extraTags
LoadedMod.hasSteamID = Publishable.hasSteamID

function LoadedMod.getSteamID(self: LoadedMod): string?
	return Core.settings:getString(`{self.name}-steamid`, nil)
end

function LoadedMod.addSteamID(self: LoadedMod, id: string)
	Core.settings:put(`{self.name}-steamid`, id)
end

function LoadedMod.removeSteamID(self: LoadedMod)
	Core.settings:remove(`{self.name}-steamid`)
end

function LoadedMod.steamTitle(self: LoadedMod): string
	return self.meta.name
end

function LoadedMod.steamDescription(self: LoadedMod): string?
	return self.meta.description
end

function LoadedMod.steamTag(_self: LoadedMod): string
	return "mod"
end

function LoadedMod.createSteamFolder(self: LoadedMod, _id: string): any
	return self.file
end

function LoadedMod.createSteamPreview(self: LoadedMod, _id: string): any
	return self.file:child("preview.png")
end

function LoadedMod.prePublish(self: LoadedMod): boolean
	if not self.file:isDirectory() then
		Vars.ui:showErrorMessage("@mod.folder.missing")
		return false
	end

	if not self.file:child("preview.png"):exists() then
		Vars.ui:showErrorMessage("@mod.preview.missing")
		return false
	end

	return true
end

function LoadedMod.toString(self: LoadedMod): string
	return `LoadedMod\{file={Obj.toString(self.file)}, root={Obj.toString(self.root)}, name='{self.name}'}`
end

Mods.ModDependency = {}
Mods.ModDependency.__index = Mods.ModDependency

function Mods.ModDependency.new(name: string, required: boolean): any
	return setmetatable({ name = name, required = required }, Mods.ModDependency)
end

Mods.ModResolutionContext = {}
Mods.ModResolutionContext.__index = Mods.ModResolutionContext

function Mods.ModResolutionContext.new(): any
	return setmetatable({
		-- By the mod's internal name, a Seq of ModDependency.
		dependencies = ObjectMap.new(),
		visited = ObjectSet.new(),
		ordered = OrderedSet.new(),
		-- The ModState of each mod that can't be loaded.
		invalid = OrderedMap.new(),
	}, Mods.ModResolutionContext)
end

local function exception(className: string, message: string?, cause: any?): any
	return Throwable.new(className, message, cause)
end

-- new ModLoadException(message).
local function loadException(message: string): never
	return error(exception("mindustry.mod.Mods$ModLoadException", message), 0)
end

local function throwIO(cause: any): never
	return error(exception("java.io.IOException", cause:toString(), cause), 0)
end

-- What Java's catch holds, but for "not yet ported", which is raised again.
local caught = ContentParser.caught

function Mods.new(): Mods
	return setmetatable({
		json = Json.new(),
		parser = ContentParser.new(),
		-- By a bundle's name, its files.
		bundles = ObjectMap.new(),
		specialFolders = ObjectSet.with("bundles", "sprites", "sprites-override", ".git"),

		-- Ordered mods cache. Set to nil to invalidate.
		lastOrderedMods = Seq.new() :: any,

		mods = Seq.new(),
		newImports = Seq.new(),
		requiresReloadField = false,
	}, Mods) :: any
end

Events.onStatic(EventType.ClientLoadEvent, function()
	local mods = Vars.mods
	-- A spec may have a stand-in there.
	if Obj.instanceOf(mods, Mods) then
		Core.app:post(function()
			mods:checkWarnings()
		end)
	end
end)

-- Calls the function with each file of the enabled mods' subdirectories of this name, and its mod.
function Mods.listFiles(self: Mods, directory: string, cons: (LoadedMod, any) -> ())
	self:eachEnabled(function(mod: any)
		local file = mod.root:child(directory)
		if file:exists() then
			for _, child in file:list() do
				if not child:isDirectory() then
					cons(mod, child)
				end
			end
		end
	end)
end

-- The loaded mod found by name, or nil if not found.
function Mods.getMod(self: Mods, name: string): LoadedMod?
	return self.mods:find(function(m: any): boolean
		return m.name == name
	end)
end

-- Imports an external mod file. Folders are not supported here. The mod is enabled unless forceEnable is false.
function Mods.importMod(self: Mods, file: any, forceEnable: boolean?): LoadedMod
	-- for some reason, android likes to add colons to file names, e.g. primary:ExampleJavaMod.jar, which breaks dexing
	local baseName = string.gsub(string.gsub(file:nameWithoutExtension(), ":", "_"), " ", "_")
	local finalName = baseName
	-- find a name to prevent any name conflicts
	local count = 1
	while Vars.modDirectory:child(finalName .. ".zip"):exists() do
		finalName = baseName .. count
		count += 1
	end

	local dest = Vars.modDirectory:child(finalName .. ".zip")

	local ok, result = pcall(function(): any
		file:copyTo(dest)

		local loaded = self:loadMod(dest, true, true)
		self.mods:add(loaded)
		self.newImports:add(loaded)
		-- invalidate ordered mods cache
		self.lastOrderedMods = nil
		self.requiresReloadField = true
		-- enable the mod on import
		Core.settings:put(`mod-{loaded.name}-failed`, false)
		if forceEnable ~= false then
			Core.settings:put(`mod-{loaded.name}-enabled`, true)
		end
		self:sortMods()
		-- try to load the mod's icon so it displays on import
		Core.app:post(function()
			self:loadIcon(loaded)
		end)

		Events.fire(EventType.Trigger.importMod)

		return loaded
	end)
	if not ok then
		dest:delete()
		if Throwable.isIOException(result) then
			error(result, 0)
		end
		throwIO(caught(result))
	end
	return result
end

-- While the mods' icons are made: finds the regions as they are packed, and the old atlas' textures. Its pixmaps are
-- the packed ones, not the disposed ones.
local ShadowAtlas: any = setmetatable({}, TextureAtlas)
ShadowAtlas.__index = ShadowAtlas

function ShadowAtlas.new(shadow: any, packer: any, whiteRegion: any): any
	local self: any = TextureAtlas.new()
	self.shadow, self.packer, self.whiteRegion = shadow, packer, whiteRegion
	-- needed for the correct operation of the found() method in the TextureRegion
	self.error = shadow:find("error")
	return setmetatable(self, ShadowAtlas)
end

function ShadowAtlas.white(self: any): any
	return self.whiteRegion
end

function ShadowAtlas.find(self: any, name: string, ...: any): any
	if select("#", ...) > 0 then
		local def = (...)
		if self:has(name) then
			return self:find(name)
		end
		return if type(def) == "string" then self:find(def) else def
	end
	local base = self.packer:getPacked(name)

	if base ~= nil then
		local reg =
			TextureAtlas.AtlasRegion.new(self.shadow:find(name).texture, base.x, base.y, base.width, base.height)
		reg.name = name
		reg.pixmapRegion = base
		return reg
	end

	return self.shadow:find(name)
end

function ShadowAtlas.isFound(self: any, region: any): boolean
	return region ~= self.shadow:find("error")
end

function ShadowAtlas.has(self: any, s: string): boolean
	return self.shadow:has(s) or self.packer:getPacked(s) ~= nil
end

-- return the *actual* pixmap regions, not the disposed ones.
function ShadowAtlas.getPixmap(self: any, from: any): any
	local region = if type(from) == "string" then self:find(from) else from:asAtlas()
	local out = self.packer:getPacked(region.name)
	-- this should not happen in normal situations
	if out == nil then
		return self.packer:getPacked("error")
	end
	return out
end

-- The atlas with the mods' sprites.
local ModAtlas: any = setmetatable({}, TextureAtlas)
ModAtlas.__index = ModAtlas

function ModAtlas.getPixmap(self: any, region: any): any
	local other = TextureAtlas.getPixmap(self, region)
	if other.pixmap:isDisposed() then
		error(exception("java.lang.RuntimeException", "Calling getPixmap outside of createIcons is not supported!"), 0)
	end

	return other
end

local function isPng(file: any): boolean
	return file:extension() == "png"
end

-- Repacks all in-game sprites.
function Mods.loadAsync(self: Mods)
	if not self.mods:containsBoolf(LoadedMod.enabled) then
		return
	end

	local startTime = Time.millis()

	-- TODO this should estimate sprite sizes per page
	local packer = MultiPacker.new()
	local textureResize = ObjectFloatMap.new()
	local totalSprites = 0
	-- all packing tasks to await: each reads an image and returns what packs it
	local tasks: { () -> () -> () } = {}

	self:eachEnabled(function(mod: any)
		local sprites = mod.root:child("sprites"):findAll(isPng)
		local overrides = mod.root:child("sprites-override"):findAll(isPng)

		if sprites:isEmpty() and overrides:isEmpty() then
			return
		end

		self:packSprites(packer, sprites, mod, true, tasks, textureResize)
		self:packSprites(packer, overrides, mod, false, tasks, textureResize)

		Log.debug("Packed @ images for mod '@'.", { sprites.size + overrides.size, mod.meta.name })
		totalSprites += sprites.size + overrides.size
	end)

	if #tasks == 0 then
		return
	end

	for _, task_ in tasks do
		local read, packRun: any = pcall(task_)
		if not read then
			-- this means loading the image failed, log it and move on
			local e = caught(packRun)
			Log.errThrowable(exception("java.util.concurrent.ExecutionException", e:toString(), e))
			continue
		end
		-- actually pack the image
		local packed, thrown = pcall(packRun)
		if not packed then
			-- the image can fail to fit in the spritesheet
			local e = caught(thrown)
			Log.err("Failed to fit image into the spritesheet, skipping.")
			Log.errThrowable(e)
		end
	end

	Log.debug("Total sprites: @", { totalSprites })

	local filter = if Core.settings:getBool("linear", true) then TextureFilter.linear else TextureFilter.nearest

	local entries: { any } = {}
	for i in pageTypeAll do
		entries[i] = Seq.new()
	end

	local pageTypes = ObjectMap.of(
		Core.atlas:find("white").texture,
		PageType.main,
		Core.atlas:find("stone1").texture,
		PageType.environment,
		Core.atlas:find("whiteui").texture,
		PageType.ui,
		Core.atlas:find("rubble-1-0").texture,
		PageType.rubble
	)

	for _, region in Core.atlas:getRegions() do
		local type_ = pageTypes:get(region.texture, PageType.main)

		if not packer:has(type_, region.name) then
			entries[type_.ordinal + 1]:add({
				name = region.name,
				region = Core.atlas:getPixmap(region),
				splits = region.splits,
				pads = region.pads,
			})
		end
	end

	-- sort each page type by size first, for optimal packing
	for i, type_: any in pageTypeAll do
		local rects: any = entries[i]
		-- TODO is this in reverse order?
		rects:sort(Structs.comparingInt(function(o: any): number
			local region = o.region
			return if region.width > region.height then -region.width else -region.height
		end))

		for _, entry in rects do
			packer:add(type_, entry.name, entry.region, entry.splits, entry.pads)
		end
	end

	local whitePixmap = Pixmaps.blankPixmap()
	local whiteTex = Texture.new(whitePixmap)
	local whiteRegion = TextureAtlas.AtlasRegion.new(whiteTex, 0, 0, 1, 1)

	Core.atlas:dispose()

	-- dead shadow-atlas for getting regions, but not pixmaps
	-- dummy texture atlas that returns the 'shadow' regions; used for mod loading
	Core.atlas = ShadowAtlas.new(Core.atlas, packer, whiteRegion)

	-- generate new icons
	for _, arr in Vars.content:getContentMap() do
		arr:each(function(c: any)
			if Obj.instanceOf(c, UnlockableContent) and c.minfo.mod ~= nil then
				c:load()
				c:loadIcon()
				if c.generateIcons and not c.minfo.mod.meta.pregenerated then
					c:createIcons(packer)
				end
			end
		end)
	end

	whitePixmap:dispose()
	whiteTex:dispose()

	-- replace old atlas data
	Core.atlas = packer:flush(filter, setmetatable(TextureAtlas.new() :: any, ModAtlas))

	textureResize:each(function(e: any)
		Core.atlas:find(e.key).scale = e.value
	end)

	Core.atlas:setErrorRegion("error")
	Log.debug("Total pages: @", { Core.atlas:getTextures().size })

	packer:printStats()

	Events.fire(EventType.AtlasPackEvent.new(packer))

	packer:dispose()

	Log.debug("Total time to pack and generate sprites: @ms", { Time.timeSinceMillis(startTime) })
end

function Mods.loadIcons(self: Mods)
	for _, mod in self.mods do
		self:loadIcon(mod)
	end
end

function Mods.loadIcon(_self: Mods, mod: LoadedMod)
	-- try to load icon for each mod that can have one
	if Vars.headless then
		return
	end

	local icon = mod.root:child("icon.png")
	if not icon:exists() then
		icon = mod.root:child("preview.png")
	end
	if not icon:exists() then
		return
	end

	local ok, thrown = pcall(function()
		mod.iconTexture = Texture.new(icon)
		mod.iconTexture:setFilter(TextureFilter.linear)
	end)
	if not ok then
		Log.err("Failed to load icon for mod '@'.", { mod.name, caught(thrown) })
	end
end

local function getPage(file: any): any
	local path = file:path()
	local function contains(text: string): boolean
		return string.find(path, text, 1, true) ~= nil
	end
	return if contains("sprites/blocks/environment") or contains("sprites-override/blocks/environment")
		then PageType.environment
		elseif contains("sprites/rubble") or contains("sprites-override/rubble") then PageType.rubble
		elseif contains("sprites/ui") or contains("sprites-override/ui") then PageType.ui
		else PageType.main
end

function Mods.packSprites(
	_self: Mods,
	packer: any,
	sprites: any,
	mod: LoadedMod,
	prefix: boolean,
	tasks: { () -> () -> () },
	textureResize: any
)
	local bleed = Core.settings:getBool("linear", true) and not mod.meta.pregenerated
	local textureScale = mod.meta.texturescale

	for _, file in sprites do
		local baseName: string = file:nameWithoutExtension()
		local regionName = string.match(baseName, "^[^.]*") :: string

		if baseName == "" then
			continue -- fixes #11855 in case anyone tries to do it again
		end

		if not prefix and not Core.atlas:has(regionName) then
			Log.warn("Sprite '@' in mod '@' attempts to override a non-existent sprite.", { regionName, mod.name })
		end

		-- read and bleed pixmaps
		table.insert(tasks, function(): () -> ()
			local ok, result: any = pcall(function(): any
				local pix = Pixmap.new(file:readBytes())
				-- only bleeds when linear filtering is on at startup
				if bleed then
					Pixmaps.bleed(pix, 2)
				end
				return pix
			end)
			if not ok then
				-- rethrow exception with details about the cause of failure
				local message = `Failed to load image {file:toString()} for mod {mod.name}`
				error(exception("java.lang.Exception", message, caught(result)), 0)
			end
			-- this returns a *function* which actually packs the resulting pixmap; this has to be done outside the method
			return function()
				-- don't prefix with mod name if it's already prefixed by a category, e.g. `block-modname-content-full`.
				local hyphen = string.find(baseName, "-", 1, true)
				local named = hyphen ~= nil
					and string.sub(baseName, hyphen + 1, hyphen + #mod.name + 1) == mod.name .. "-"
				local fullName = (if prefix and not named then mod.name .. "-" else "") .. baseName

				packer:add(getPage(file), fullName, PixmapRegion.new(result))
				if textureScale ~= 1 then
					textureResize:put(fullName, textureScale)
				end
				result:dispose()
			end
		end)
	end
end

function Mods.loadSync(self: Mods)
	self:loadIcons()
end

Mods.getName = Loadable.getName
Mods.getDependencies = Loadable.getDependencies

-- Removes a mod file and marks it for requiring a restart.
function Mods.removeMod(self: Mods, mod: LoadedMod)
	if getmetatable(mod.root) == ZipFi then
		mod.root:delete()
	end

	local deleted = if mod.file:isDirectory() then mod.file:deleteDirectory() else mod.file:delete()

	if not deleted then
		Vars.ui:showErrorMessage("@mod.delete.error")
		return
	end
	self.mods:remove(mod)
	self.newImports:remove(mod)
	mod:dispose()
	if mod.state ~= ModState.disabled then
		self.requiresReloadField = true
	end
end

function Mods.requiresReload(self: Mods): boolean
	return self.requiresReloadField
end

-- Whether to skip mod loading due to previous initialization failure.
function Mods.skipModLoading(_self: Mods): boolean
	return Vars.failedToLaunch and Core.settings:getBool("modcrashdisable", true)
end

local function resolveRoot(fi: any): any
	local files = fi:list()
	return if #files == 1 and files[1]:isDirectory() then files[1] else fi
end

-- Loads all mods from the folder, but does not call any methods on them.
function Mods.load(self: Mods)
	-- Add local mods
	local candidates = Seq.with(table.unpack(Vars.modDirectory:list())):retainAll(function(f: any): boolean
		return f:extEquals("jar")
			or f:extEquals("zip")
			or (
				f:isDirectory()
				and Structs.containsBoolf(metaFiles, function(meta: string): boolean
					return resolveRoot(f):child(meta):exists()
				end)
			)
	end)

	local mapping = ObjectMap.new()
	local metas = Seq.new()

	for _, file in candidates do
		local ok, meta: any = pcall(function(): any
			return self:findMeta(resolveRoot(if file:isDirectory() then file else ZipFi.new(file)))
		end)
		if not ok then
			caught(meta)
			continue
		end

		if meta == nil or meta.name == nil then
			continue
		end
		metas:add(meta)
		mapping:put(meta.internalName, file)
	end

	for _, entry in self:resolveDependencies(metas) do
		local file = mapping:get(entry.key)

		Log.debug("[Mods] Loading mod @", { file })

		local ok, thrown = pcall(function()
			local mod = self:loadMod(file, false, entry.value == ModState.enabled)
			mod.state = entry.value
			self.mods:add(mod)
			-- invalidate ordered mods cache
			self.lastOrderedMods = nil
		end)
		if not ok then
			local e = caught(thrown)
			Log.err("Failed to load mod file @. Skipping.", { file })
			Log.errThrowable(e)
		end
	end

	-- Resolve the state
	self.mods:each(function(mod: any)
		self:updateDependencies(mod)
	end)
	for _, mod in self.mods do
		-- Skip mods where the state has already been resolved
		if mod.state ~= ModState.enabled then
			continue
		end
		if not mod:isSupported() then
			mod.state = ModState.unsupported
		elseif not mod:shouldBeEnabled() then
			mod.state = ModState.disabled
		end
	end

	self:sortMods()
	self:buildFiles()
end

function Mods.sortMods(self: Mods)
	-- sort mods to make sure servers handle them properly and they appear correctly in the dialog
	self.mods:sort(Structs.comps(
		Structs.comparingInt(function(m: any): number
			return m.state.ordinal
		end),
		Structs.comparing(function(m: any): any
			return m.name
		end)
	))
end

function Mods.updateDependencies(self: Mods, mod: LoadedMod)
	-- Java's Seq of a mod's dependencies holds a null for each that is missing.
	local function locate(names: any, missing: any): any
		local found = Seq.new()
		for _, name in names do
			local other = self:locateMod(name)
			found:add(other)
			if other == nil then
				missing:add(name)
			end
		end
		return found
	end
	mod.missingDependencies:clear()
	mod.missingSoftDependencies:clear()
	mod.dependencies = locate(mod.meta.dependencies, mod.missingDependencies)
	mod.softDependencies = locate(mod.meta.softDependencies, mod.missingSoftDependencies)
end

-- Mods ordered in the correct way needed for dependencies.
function Mods.orderedMods(self: Mods): any
	-- update cache if it's "dirty"/empty
	if self.lastOrderedMods == nil then
		-- only enabled mods participate; this state is resolved in load()
		local enabled = self.mods:select(LoadedMod.enabled)

		local mapping = enabled:asMap(function(m: any): string
			return m.meta.internalName
		end)
		self.lastOrderedMods = self:resolveDependencies(enabled:map(function(m: any): any
			return m.meta
		end))
			:orderedKeys()
			:map(function(name: string): any
				return mapping:get(name)
			end)
	end
	return self.lastOrderedMods
end

function Mods.locateMod(self: Mods, name: string): LoadedMod?
	return self.mods:find(function(mod: any): boolean
		return mod:enabled() and mod.name == name
	end)
end

function Mods.buildFiles(self: Mods)
	for _, mod in self:orderedMods() do
		local zipFolder = not mod.file:isDirectory() and mod.root:parent() ~= nil
		local parentName: string? = if zipFolder then mod.root:name() else nil
		for _, file in mod.root:list() do
			-- ignore special folders like bundles or sprites
			if file:isDirectory() and not self.specialFolders:contains(file:name()) then
				file:walk(function(f: any)
					Vars.tree:addFile(
						if mod.file:isDirectory()
							then string.sub(f:path(), 1 + #mod.file:path() + 1)
							elseif parentName ~= nil then string.sub(f:path(), #parentName + 1 + 1)
							else f:path(),
						f
					)
				end)
			end
		end

		-- load up bundles.
		local folder = mod.root:child("bundles")
		if folder:exists() then
			for _, file in folder:list() do
				if string.sub(file:name(), 1, 6) == "bundle" and file:extension() == "properties" then
					self.bundles:getProv(file:nameWithoutExtension(), Seq.new):add(file)
				end
			end
		end
	end
	Events.fire(EventType.FileTreeInitEvent.new())

	-- add new keys to each bundle
	local bundle: any = Core.bundle
	while bundle ~= nil do
		local str = bundle:getLocale():toString()
		local locale = "bundle" .. (if str == "" then "" else "_" .. str)
		for _, file in self.bundles:getProv(locale, Seq.new) do
			local ok, thrown = pcall(function()
				PropertiesUtils.load(bundle:getProperties(), file:reader())
			end)
			if not ok then
				Log.errThrowable(`Error loading bundle: {file:toString()}/{locale}`, caught(thrown))
			end
		end
		bundle = bundle:getParent()
	end
end

-- What only a client's dialogs need, required once one is shown.
local function interface(): (any, any, any, any)
	return (require :: any)("../arc/scene/ui/Dialog"),
		(require :: any)("../gen/Icon"),
		(require :: any)("../ui/Styles"),
		(require :: any)("../graphics/Pal")
end

-- Check all warnings related to content and show relevant dialogs. Client only.
-- TODO move to another class, Mods.java should not handle UI
function Mods.checkWarnings(self: Mods)
	local Dialog, Icon, Styles, Pal = interface()

	-- show list of errored content
	if self.mods:containsBoolf(LoadedMod.hasContentErrors) then
		Vars.ui.loadfrag:hide()
		local dialog: any = Dialog.new("")
		local cont = dialog.cont
		dialog:setFillParent(true)
		cont:margin(15)
		cont:add("@error.title")
		cont:row()
		cont:image():width(300):pad(2):colspan(2):height(4):color(Color.scarlet)
		cont:row()
		cont:add("@mod.errors"):wrap():growX():center():labelAlign(Align.center)
		cont:row()
		cont:paneCons(function(p: any)
			for _, m in self.mods do
				if not (m:enabled() and m:hasContentErrors()) then
					continue
				end
				p:add(m.name):color(Pal.accent):left()
				p:row()
				p:image():fillX():pad(4):color(Pal.accent)
				p:row()
				p:tableCons(function(d: any)
					d:left():marginLeft(15)
					-- Java's order is that of the contents' identity hashes, so any.
					for _, c in m.erroredContent do
						d:add(c.minfo.sourceFile:nameWithoutExtension()):left():padRight(10)
						d:button("@details", Icon.downOpen, Styles.cleart, function()
							local details: any = Dialog.new("")
							details:setFillParent(true)
							details.cont
								:paneCons(function(e: any)
									e:add(c.minfo.error):wrap():grow():labelAlign(Align.center, Align.left)
								end)
								:grow()
							details.cont:row()
							details.cont
								:button("@ok", Icon.left, function()
									details:hide()
								end)
								:size(240, 60)
							details:show()
						end)
							:size(190, 50)
							:left()
							:marginLeft(6)
						d:row()
					end
				end):left()
				p:row()
			end
		end)

		cont:row()
		cont:button("@ok", function()
			dialog:hide()
		end):size(300, 50)
		dialog:show()
	end

	-- show list of missing dependencies
	local toCheck = self.mods:select(function(mod: any): boolean
		return mod:shouldBeEnabled() and mod:hasUnmetDependencies()
	end)
	if not toCheck:isEmpty() then
		Vars.ui.loadfrag:hide()
		self:checkDependencies(toCheck, false)
	end
end

-- Assume mods in toCheck are missing dependencies.
-- TODO move to another class, Mods.java should not handle UI
function Mods.checkDependencies(self: Mods, toCheck: any, soft: boolean)
	local Dialog, Icon = interface()
	local dialog: any = Dialog.new("")
	local cont = dialog.cont
	dialog:setFillParent(true)
	cont:margin(15)
	local span = if soft then 3 else 2
	cont:add("@mod.dependencies.error"):colspan(span)
	cont:row()
	cont:image():width(300):colspan(span):pad(2):height(4):color(Color.scarlet)
	cont:row()
	cont:paneCons(function(p: any)
		for _, mod in toCheck do
			p:add(`{Core.bundle:get("mods.name")} [accent]{mod.meta.displayName or "null"}`)
				:wrap()
				:growX()
				:left()
				:labelAlign(Align.left)
			p:row()
			p:tableCons(function(d: any)
				for _, dep in mod.missingDependencies do
					d:add(`[lightgray] > []{dep}`):wrap():growX():left():labelAlign(Align.left)
					d:row()
				end
				if soft then
					for _, dep in mod.missingSoftDependencies do
						d:add(`[lightgray] > []{dep} [lightgray]{Core.bundle:get("mod.dependencies.soft")}`)
							:wrap()
							:growX()
							:left()
							:labelAlign(Align.left)
						d:row()
					end
				end
			end)
				:growX()
				:padBottom(8)
				:padLeft(8)
			p:row()
		end
	end)
		:fillX()
		:colspan(span)

	cont:row()

	local function import(softToo: boolean)
		dialog:hide()
		local toImport = Seq.new()
		for _, mod in toCheck do
			for _, dep in mod.missingDependencies do
				toImport:addUnique(dep)
			end
		end
		if softToo then
			for _, mod in toCheck do
				for _, dep in mod.missingSoftDependencies do
					toImport:addUnique(dep)
				end
			end
		end
		self:downloadDependencies(toImport)
	end

	cont:button("@cancel", Icon.cancel, function()
		dialog:hide()
	end):size(160, 50)
	local download = if soft then "@mod.dependencies.downloadreq" else "@mod.dependencies.download"
	cont:button(download, Icon.download, function()
		import(false)
	end):size(160, 50)
	if soft then
		if Core.graphics:isPortrait() then
			cont:row()
		end
		cont:button("@mod.dependencies.downloadall", Icon.download, function()
			import(true)
		end):size(160, 50)
	end
	dialog:show()
end

function Mods.downloadDependencies(self: Mods, toImport: any)
	Vars.ui.mods.browser:downloadDependencies(toImport, function(results: any)
		self.requiresReloadField = self.requiresReloadField or results:any()
	end)
end

function Mods.reload(self: Mods)
	self.newImports:each(function(mod: any)
		self:updateDependencies(mod)
	end)
	self.newImports:removeAll(function(m: any): boolean
		return m.missingDependencies:isEmpty() and m.softDependencies:isEmpty()
	end)

	if self.newImports:any() then
		self:checkDependencies(
			self.newImports,
			self.newImports:containsBoolf(function(m: any): boolean
				return m.softDependencies:any()
			end)
		)
	else
		Vars.ui:showInfoOnHidden("@mods.reloadexit", function()
			Log.info("Exiting to reload mods.")
			Core.app:exit()
		end)
	end
end

function Mods.hasContentErrors(self: Mods): boolean
	return self.mods:containsBoolf(LoadedMod.hasContentErrors)
end

-- A file of content, in the order of its mod's name and its own.
local LoadRun = {}
LoadRun.__index = LoadRun

function LoadRun.compareTo(self: any, l: any): number
	local mod = Obj.compareTo(self.mod.name, l.mod.name)
	if mod ~= 0 then
		return mod
	end
	return Obj.compareTo(self.file:name(), l.file:name())
end

local function isJson(f: any): boolean
	return f:extEquals("json") or f:extEquals("hjson")
end

-- Creates all the content found in mod files.
function Mods.loadContent(self: Mods)
	Vars.content:setCurrentMod(nil)

	local runs = Seq.new()

	for _, mod in self:orderedMods() do
		local unorderedContent = Seq.new()
		local orderedContent = ObjectMap.new()
		local contentOrder: { string }? = mod.meta.contentOrder
		local orderSet = if contentOrder == nil then nil else ObjectSet.with(table.unpack(contentOrder))

		if mod.root:child("content"):exists() then
			local contentRoot = mod.root:child("content")
			for _, type_ in ContentType.all do
				local lower = string.lower(type_.name)
				-- search both the proper folder name (e.g. "weather", "statuses") and the old nonsensical folder names
				-- ("weathers", "status")
				local oldName = lower .. (if string.sub(lower, -1) == "s" then "" else "s")
				local folderName = type_.folderName
				local folders = { contentRoot:child(folderName) }
				if oldName ~= folderName then
					table.insert(folders, 1, contentRoot:child(oldName))
				end

				for _, folder in folders do
					if folder:exists() then
						for _, file in folder:findAll(isJson) do
							local run = setmetatable({ type = type_, file = file, mod = mod }, LoadRun)
							-- if this is part of the ordered content, put it aside to be dealt with later
							if orderSet ~= nil and orderSet:contains(file:nameWithoutExtension()) then
								orderedContent:put(file:nameWithoutExtension(), run)
							else
								unorderedContent:add(run)
							end
						end
					end
				end
			end
		end

		-- ordered content will be loaded first, if it exists
		if contentOrder ~= nil then
			for _, contentName in contentOrder do
				local run = orderedContent:get(contentName)
				if run ~= nil then
					runs:add(run)
				else
					Log.warn("Cannot find content defined in contentOrder: @", { contentName })
				end
			end
		end

		-- unordered content is sorted alphabetically per mod
		runs:addAll(unorderedContent:sort())
	end

	for _, l in runs do
		local current = Vars.content:getLastAdded()
		local ok, thrown = pcall(function()
			-- this binds the content but does not load it entirely
			local loaded =
				self.parser:parse(l.mod, l.file:nameWithoutExtension(), l.file:readString("UTF-8"), l.file, l.type)
			Log.debug("[@] Loaded '@'.", {
				l.mod.meta.name,
				if Obj.instanceOf(loaded, UnlockableContent) then loaded.localizedName else loaded,
			})
		end)
		if not ok then
			local e = caught(thrown)
			if current ~= Vars.content:getLastAdded() and Vars.content:getLastAdded() ~= nil then
				self.parser:markError(Vars.content:getLastAdded(), l.mod, l.file, e)
			else
				self.parser:markError(ErrorContent.new(), l.mod, l.file, e)
			end
		end
	end

	-- this finishes parsing content fields
	self.parser:finishParsing()

	UnitStance.loadAfterMods()

	Events.fire(EventType.ModContentLoadEvent.new())
end

function Mods.loadModPatches(self: Mods)
	-- It uses LoadedMod, so it can't be required while this loads.
	local DataPatcher: any = (require :: any)("./DataPatcher")
	for _, mod in self:orderedMods() do
		if mod.root:child("patches"):exists() then
			local ok, thrown = pcall(function()
				local patches = mod.root:child("patches"):findAll(isJson)
				if patches.size > 0 then
					-- create a new patcher per mod so the fields don't get reset
					local patcher = DataPatcher.new()
					patches:sort()
					patcher:apply(
						patches:map(function(f: any): any
							return PatchAsset.new(f:readString())
						end),
						Seq.new()
					)
				end
			end)
			if not ok then
				Log.errThrowable(`Failed to apply patches from mod {mod.meta.name}`, caught(thrown))
			end
		end
	end
end

function Mods.handleContentError(self: Mods, content: any, thrown: any)
	self.parser:markContentError(content, thrown)
end

-- Adds a listener for parsed JSON objects.
function Mods.addParseListener(self: Mods, hook: any)
	self.parser.listeners:add(hook)
end

-- A list of mods and versions, in the format name:version.
function Mods.getModStrings(self: Mods): any
	return self.mods
		:select(function(l: any): boolean
			return not l.meta.hidden and l:enabled()
		end)
		:map(function(l: any): string
			return `{l.name}:{l.meta.version or "null"}`
		end)
end

-- Makes a mod enabled or disabled. shifts it.
function Mods.setEnabled(self: Mods, mod: LoadedMod, enabled: boolean)
	if mod:enabled() ~= enabled then
		Core.settings:put(`mod-{mod.name}-enabled`, enabled)
		Core.settings:put(`mod-{mod.name}-failed`, false)
		self.requiresReloadField = true
		mod.state = if enabled then ModState.enabled else ModState.disabled
		self.mods:each(function(m: any)
			self:updateDependencies(m)
		end)
		self:sortMods()
	end
end

-- The mods that the client is missing.
-- The inputted array is changed to contain the extra mods that the client has but the server doesn't.
function Mods.getIncompatibility(self: Mods, out: any): any
	local mods = self:getModStrings()
	local result = mods:copy()
	for _, mod in mods do
		if out:remove(mod) then
			result:remove(mod)
		end
	end
	return result
end

-- TODO: deprecate?
function Mods.list(self: Mods): any
	return self.mods
end

-- All mods, including disabled ones.
function Mods.getMods(self: Mods): any
	return self.mods
end

-- Iterates through each enabled mod.
function Mods.eachEnabled(self: Mods, cons: (LoadedMod) -> ())
	self:orderedMods():each(LoadedMod.enabled, cons)
end

-- Tries to find the config file of a mod/plugin.
function Mods.findMeta(self: Mods, file: any): ModMeta?
	local metaFile: any = nil
	for _, name in metaFiles do
		metaFile = file:child(name)
		if metaFile:exists() then
			break
		end
	end

	if not metaFile:exists() then
		return nil
	end

	local text = Jval.read(metaFile:readString()):toString(Jval.Jformat.plain)
	local meta = self.json:fromJson(Class.forName("mindustry.mod.Mods$ModMeta"), text)
	meta:cleanup()
	return meta
end

-- Resolves the loading order of a list mods/plugins using their internal names.
function Mods.resolveDependencies(self: Mods, metas: any): any
	local context = Mods.ModResolutionContext.new()

	for _, meta in metas do
		local dependencies = Seq.new()
		for _, dependency in meta.dependencies do
			dependencies:add(Mods.ModDependency.new(dependency, true))
		end
		for _, dependency in meta.softDependencies do
			dependencies:add(Mods.ModDependency.new(dependency, false))
		end
		context.dependencies:put(meta.internalName, dependencies)
	end

	for _, key in context.dependencies:keys() do
		if context.ordered:contains(key) then
			continue
		end
		self:resolve(key, context)
		context.visited:clear()
	end

	local result = OrderedMap.new()
	for _, name in context.ordered do
		result:put(name, ModState.enabled)
	end
	result:putAll(context.invalid)
	return result
end

function Mods.resolve(self: Mods, element: string, context: any): boolean
	context.visited:add(element)
	for _, dependency in context.dependencies:get(element) do
		local name = dependency.name
		-- Circular dependencies ?
		if context.visited:contains(name) and not context.ordered:contains(name) then
			context.invalid:put(name, ModState.circularDependencies)
			return false
			-- If dependency present, resolve it, or if it's not required, ignore it
		elseif context.dependencies:containsKey(name) then
			if
				(
					(not context.ordered:contains(name) and not self:resolve(name, context))
					or not Core.settings:getBool(`mod-{name}-enabled`, true)
				) and dependency.required
			then
				context.invalid:put(element, ModState.incompleteDependencies)
				return false
			end
			-- The dependency is missing, but if not required, skip
		elseif dependency.required then
			context.invalid:put(element, ModState.missingDependencies)
			return false
		end
	end
	if not context.ordered:contains(element) then
		context.ordered:add(element)
	end
	return true
end

-- Loads a mod file+meta, but does not add it to the list.
-- Note that directories can be loaded as mods.
-- `_initialize`: whether Java would run the mod's code.
function Mods.loadMod(self: Mods, sourceFile: any, overwrite: boolean, _initialize: boolean): LoadedMod
	local rootZip: any = nil

	local ok, result = pcall(function(): any
		if not sourceFile:isDirectory() then
			rootZip = ZipFi.new(sourceFile)
		end
		local zip = resolveRoot(if rootZip ~= nil then rootZip else sourceFile)

		local meta: any = self:findMeta(zip)

		if meta == nil then
			Log.warn("Mod @ doesn't have a '[mod/plugin].[h]json' file, skipping.", { zip })
			loadException("Invalid file: No mod.json found.")
		end

		if meta.name == nil then
			local message = 'Cannot invoke "String.replace(java.lang.CharSequence, java.lang.CharSequence)" because '
				.. '"meta.name" is null'
			error(exception("java.lang.NullPointerException", message), 0)
		end
		local baseName = internal(meta.name)

		local other = self.mods:find(function(m: any): boolean
			return m.name == baseName
		end)

		if other ~= nil then
			-- steam mods can't really be deleted, they need to be unsubscribed
			if overwrite and not other:hasSteamID() then
				-- close zip file
				if getmetatable(other.root) == ZipFi then
					other.root:delete()
				end
				-- delete the old mod directory
				if other.file:isDirectory() then
					other.file:deleteDirectory()
				else
					other.file:delete()
				end
				-- unload
				self.mods:remove(other)
			else
				loadException(`A mod with the name '{baseName}' is already imported.`)
			end
		end

		-- disallow putting a description after the version
		if meta.version ~= nil then
			meta.version = string.match(meta.version, "^[^\n]*")
		end

		-- skip mod loading if it failed
		if self:skipModLoading() then
			local wasEnabled = Core.settings:getBool(`mod-{baseName}-enabled`, true)
			Core.settings:put(`mod-{baseName}-enabled`, false)
			Core.settings:put(`mod-{baseName}-failed`, wasEnabled)
		end

		if not Vars.headless and Core.settings:getBool(`mod-{baseName}-enabled`, true) then
			Log.info("Loading mod: @", { meta.name })
		end

		return LoadedMod.new(sourceFile, zip, nil, nil, meta)
	end)
	if not ok then
		-- delete root zip file so it can be closed on windows
		if rootZip ~= nil then
			rootZip:delete()
		end
		error(result, 0)
	end
	return result
end

return Mods
