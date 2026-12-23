--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/mod/data/DataAssetType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: no localized() yet; extensions is a Seq; the constructor is found on first use.
--
-- The kinds of data asset, each a JavaEnum constant with upstream's fields: folder, extensions, embedded, and
-- create(), which makes an asset of the kind. DataAssetType.all is values().
--
-- Partial in one path: localized() needs Core.bundle and errors "not yet ported".
local JavaEnum = require("../../java/JavaEnum")
local Seq = require("../../arc/struct/Seq")

local Methods = {}
Methods.__index = Methods

export type DataAssetType = any

-- Java's constructor field is a method reference (PatchAsset::new). The asset classes require this module, so each is
-- required on first use.
local MAKERS: { [string]: () -> any } = {
	patch = function()
		return (require :: any)("./PatchAsset").new(nil)
	end,
	content = function()
		return (require :: any)("./ContentAsset").new()
	end,
	bundle = function()
		return (require :: any)("./BundleAsset").new()
	end,
	image = function()
		return (require :: any)("./ImageAsset").new()
	end,
	sound = function()
		return (require :: any)("./SoundAsset").new()
	end,
	music = function()
		return (require :: any)("./MusicAsset").new()
	end,
}

local function value(name: string, ordinal: number, folder: string, extensions: { string }, embedded: boolean): any
	return table.freeze(setmetatable({
		name = name,
		ordinal = ordinal,
		folder = folder,
		extensions = Seq.with(table.unpack(extensions)),
		embedded = embedded,
	}, Methods))
end

function Methods.create(self: any): any
	return MAKERS[self.name]()
end

function Methods.localized(_self: any): string
	return error("DataAssetType: not yet ported (Core.bundle)", 2)
end

local DataAssetType: { [string]: any } = {
	patch = value("patch", 0, "patches", { "json", "hjson", "json5" }, true),
	content = value("content", 1, "content", { "json", "hjson", "json5" }, true),
	bundle = value("bundle", 2, "bundles", { "properties" }, false),
	image = value("image", 3, "sprites", { "png" }, false),
	sound = value("sound", 4, "sounds", { "mp3", "ogg" }, false),
	music = value("music", 5, "music", { "mp3", "ogg" }, false),
}

-- values(): use this, not JavaEnum.values, which the all field would trip.
DataAssetType.all = table.freeze(JavaEnum.values(DataAssetType :: any)) :: any

return table.freeze(DataAssetType)
