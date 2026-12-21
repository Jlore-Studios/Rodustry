--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/CachedTile.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: a Tile subclass whose metatable is Tile.

-- A tile which does not trigger change events and whose entity types are cached. Prevents
-- garbage when loading previews: SavePreviewLoader swaps these into the grid while a save's
-- tiles are read for its preview.
--
-- The translation: CachedTile's metatable is Tile, as a subclass's is, and new is Tile's
-- (0, 0) constructor reclassed: Tile.new reads the content's air for its fields, so making
-- one before the content errors there, as Tile's does. changeBuild keeps the building the
-- provider makes without init, wiring its tile, block and the modules its block uses.
local Tile = require("./Tile")

local CachedTile = {}
CachedTile.__index = CachedTile
setmetatable(CachedTile, Tile)

export type CachedTile = Tile.Tile

function CachedTile.new(): CachedTile
	local self = Tile.new(0, 0)
	return setmetatable(self :: any, CachedTile)
end

-- This basically overrides the old tile code and doesn't remove from proximity.
function CachedTile.preChanged(_self: CachedTile) end

function CachedTile.changeBuild(self: CachedTile, _team: any, entityprov: () -> any, _rotation: number)
	self.build = nil

	local block = self:block()

	if block:hasBuilding() then
		local n = entityprov()
		n.tile = self
		n.block = block
		if block.hasItems then
			n.items = (require :: any)("./modules/ItemModule").new()
		end
		if block.hasLiquids then
			n.liquids = (require :: any)("./modules/LiquidModule").new()
		end
		if block.hasPower then
			n.power = (require :: any)("./modules/PowerModule").new()
		end
		self.build = n
	end
end

return CachedTile
