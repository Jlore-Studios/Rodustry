--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/mod/data/ImageAsset.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: constructors are construct() (DataAsset's header).
local DataAsset = require("./DataAsset")
local DataAssetType = require("./DataAssetType")

local ImageAsset = setmetatable({}, DataAsset)
ImageAsset.__index = ImageAsset

export type ImageAsset = any

-- Java's ImageAsset() and ImageAsset(path, hash).
function ImageAsset.new(path: string?, hash: buffer?): ImageAsset
	local self = setmetatable({}, ImageAsset) :: any
	DataAsset.construct(self)
	if path ~= nil then
		self:setPath(path)
		self:setHash(hash)
	end
	return self
end

function ImageAsset.isGenerated(self: ImageAsset): boolean
	return string.sub(self.path, 1, 10) == "generated/"
end

function ImageAsset.getType(_self: ImageAsset): any
	return DataAssetType.image
end

return ImageAsset
