--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/mod/Mods.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: LoadedMod, ModMeta and ModState, for data packs; nothing loads a mod.
--
-- What a mod is, for content that comes from one. The data patcher's own "mod" is one of these (DataPatcher.dpMod).
--
-- Not yet ported: Mods itself, which finds, loads and publishes mods, and what LoadedMod and ModMeta ask the settings,
-- the blacklist and Steam.
local JavaEnum = require("../java/JavaEnum")
local ObjectSet = require("../arc/struct/ObjectSet")
local Seq = require("../arc/struct/Seq")
local Strings = require("../arc/util/Strings")

local Mods = {}

Mods.ModState = table.freeze({
	enabled = JavaEnum.value("enabled", 0),
	contentErrors = JavaEnum.value("contentErrors", 1),
	missingDependencies = JavaEnum.value("missingDependencies", 2),
	incompleteDependencies = JavaEnum.value("incompleteDependencies", 3),
	circularDependencies = JavaEnum.value("circularDependencies", 4),
	unsupported = JavaEnum.value("unsupported", 5),
	disabled = JavaEnum.value("disabled", 6),
})

-- Java's name.toLowerCase(Locale.ROOT).replace(" ", "-").
local function internal(name: string): string
	return (string.gsub(string.lower(name), " ", "-"))
end

-- A mod's metadata: what its mod.json says.
local ModMeta = {}
ModMeta.__index = ModMeta
Mods.ModMeta = ModMeta

export type ModMeta = any
export type LoadedMod = any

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

function ModMeta.getMinMajor(self: ModMeta): number
	return Strings.parseInt(string.match(self.minGameVersion or "0", "^[^.]*") :: string, 0)
end

-- A mod that is loaded, or that stands for one.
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
	}, LoadedMod)
end

-- Whether this is a java class mod.
function LoadedMod.isJava(self: LoadedMod): boolean
	return self.meta.java or self.main ~= nil or self.meta.main ~= nil
end

function LoadedMod.enabled(self: LoadedMod): boolean
	return self.state == Mods.ModState.enabled or self.state == Mods.ModState.contentErrors
end

function LoadedMod.hasUnmetDependencies(self: LoadedMod): boolean
	return not self.missingDependencies:isEmpty()
end

function LoadedMod.hasContentErrors(self: LoadedMod): boolean
	return not self.erroredContent:isEmpty()
end

function LoadedMod.getMinMajor(self: LoadedMod): number
	return self.meta:getMinMajor()
end

return table.freeze(Mods)
