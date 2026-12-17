--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/OverlayFloor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no drawing or Tile.

-- A floor drawn over another: an ore, a spawn, a character.
--
-- Partial (port/status.json), each missing path erroring "not yet ported (<what>)": drawBase (rendering), and
-- canPlaceOn for a wall ore, which reads the Tile's block.
local Floor = require("./Floor")

local OverlayFloor = setmetatable({}, Floor)
OverlayFloor.__index = OverlayFloor

export type OverlayFloor = any

local function notPorted(what: string): never
	error(`OverlayFloor: not yet ported ({what})`, 3)
end

function OverlayFloor.construct(self: OverlayFloor, name: string)
	Floor.construct(self, name)
	self.useColor = false
end

function OverlayFloor.new(name: string): OverlayFloor
	local self = setmetatable({}, OverlayFloor)
	OverlayFloor.construct(self, name)
	return self
end

function OverlayFloor.canPlaceOn(self: OverlayFloor, _tile: any, _team: any, _rotation: number): boolean
	if not self.wallOre then
		return true
	end
	-- tile.block().solid
	return notPorted("Tile")
end

function OverlayFloor.drawBase(_self: OverlayFloor, _tile: any)
	notPorted("rendering")
end

return OverlayFloor
