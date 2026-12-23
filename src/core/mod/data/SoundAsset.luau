--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/mod/data/SoundAsset.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: constructors are construct() (DataAsset's header).
local DataAsset = require("./DataAsset")
local DataAssetType = require("./DataAssetType")

local SoundAsset = setmetatable({}, DataAsset)
SoundAsset.__index = SoundAsset

export type SoundAsset = any

function SoundAsset.new(): SoundAsset
	local self = setmetatable({}, SoundAsset) :: any
	DataAsset.construct(self)
	return self
end

function SoundAsset.getType(_self: SoundAsset): any
	return DataAssetType.sound
end

return SoundAsset
