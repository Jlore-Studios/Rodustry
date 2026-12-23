--!strict
-- Rodustry: derived from Arc arc-core/src/arc/assets/AssetDescriptor.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a Java class is a class table, and constructors that differ by type are one.

-- Describes an asset to be loaded by its filename, type and AssetLoaderParameters. Instances of this are used in
-- AssetLoadingTask to load the actual asset.
-- @author mzechner
--
-- A type is the asset's class table (Sound, Texture), in Java's Class's place. Its name is Class.ofModule's
-- (src/core/java/Class.luau), so naming a class that isn't upstream's needs a Class.define.
local Class: any -- it can load every ported class, so on first use
local Fi = require("../files/Fi")

local AssetDescriptor = {}
AssetDescriptor.__index = AssetDescriptor

export type AssetDescriptor = typeof(setmetatable(
	{} :: {
		fileName: string,
		type: any,
		params: any,
		-- The resolved file. May be nil if the fileName has not been resolved yet.
		file: any,
		-- Callback for when this asset is loaded.
		loaded: (any) -> (),
		-- Callback for when this asset has an error, given a Throwable.
		errored: ((any) -> ())?,
	},
	AssetDescriptor
))

-- The Class of a class table: Java's type.getSimpleName() is classOf(type):getSimpleName(). Not upstream's.
function AssetDescriptor.classOf(type_: any): any
	Class = Class or (require :: any)("../../java/Class")
	return Class.ofModule(type_) or error("AssetDescriptor: no Java class is known for this type; use Class.define", 2)
end

-- new(assetType), whose fileName is the class's simple name, new(fileName, assetType, params?), or new(file, assetType,
-- params?), with an already resolved name.
function AssetDescriptor.new(a: any, assetType: any?, params: any?): AssetDescriptor
	if assetType == nil then
		return AssetDescriptor.new(AssetDescriptor.classOf(a):getSimpleName(), a)
	end
	local file = if Fi.instanceOf(a) then a else nil
	return setmetatable({
		fileName = string.gsub(if file ~= nil then file:path() else a, "\\", "/"),
		type = assetType,
		params = params,
		file = file,
		loaded = function(_t: any) end,
		errored = nil :: ((any) -> ())?,
	}, AssetDescriptor)
end

function AssetDescriptor.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == AssetDescriptor
end

function AssetDescriptor.toString(self: AssetDescriptor): string
	return self.fileName .. ", " .. AssetDescriptor.classOf(self.type):getName()
end

AssetDescriptor.__tostring = AssetDescriptor.toString

return AssetDescriptor
