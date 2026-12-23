--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/mod/data/MusicAsset.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: constructors are construct() (DataAsset's header).
local DataAsset = require("./DataAsset")
local DataAssetType = require("./DataAssetType")

local MusicAsset = setmetatable({}, DataAsset)
MusicAsset.__index = MusicAsset

export type MusicAsset = any

function MusicAsset.new(): MusicAsset
	local self = setmetatable({}, MusicAsset) :: any
	DataAsset.construct(self)
	return self
end

function MusicAsset.getType(_self: MusicAsset): any
	return DataAssetType.music
end

return MusicAsset
