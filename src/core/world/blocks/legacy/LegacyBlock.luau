--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/legacy/LegacyBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and removeSelf; no buildings.

-- A block kept only so old saves and maps still load: the world takes it
-- out again on load (World calls removeSelf on every LegacyBlock it
-- finds), so it shows in neither the editor nor the icon atlas.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The buildings: each subclass's inner Build comes with the
--     buildings, and with it the extra save bytes those builds read and
--     discard. removeSelf is live over the tile, whose remove and
--     setBlock error until Vars.world lands, as every tile write does.
local Block = require("../../Block")

local LegacyBlock = setmetatable({}, Block)
LegacyBlock.__index = LegacyBlock

export type LegacyBlock = any

function LegacyBlock.construct(self: LegacyBlock, name: string)
	Block.construct(self, name)
	self.inEditor = false
	self.generateIcons = false
end

function LegacyBlock.new(name: string): LegacyBlock
	local self = setmetatable({}, LegacyBlock)
	LegacyBlock.construct(self, name)
	return self
end

-- Removes this block from the world, or replaces it with something else.
function LegacyBlock.removeSelf(_self: LegacyBlock, tile: any)
	tile:remove()
end

-- Whether x is a LegacyBlock: its class, or a superclass of its class, is LegacyBlock.
function LegacyBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LegacyBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LegacyBlock
