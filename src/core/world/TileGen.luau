--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/TileGen.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none.

-- What a generator decides for one tile before the tile exists: its floor, its wall and its
-- overlay. A fresh one is stone under air, as upstream's instance initializer leaves it;
-- reset puts it back. The fields read the Blocks holder when reset runs, so they are nil
-- until the content loads, as Java's statics are.
local Blocks = require("../content/Blocks")

local TileGen = {}
TileGen.__index = TileGen

type Fields = {
	floor: any,
	block: any,
	overlay: any,
}

export type TileGen = typeof(setmetatable({} :: Fields, TileGen))

function TileGen.new(): TileGen
	local self = setmetatable({ floor = nil, block = nil, overlay = nil } :: Fields, TileGen)
	self:reset()
	return self
end

function TileGen.reset(self: TileGen)
	self.floor = Blocks.stone
	self.block = Blocks.air
	self.overlay = Blocks.air
end

return TileGen
