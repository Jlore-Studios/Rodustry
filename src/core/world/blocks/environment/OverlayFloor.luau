--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/OverlayFloor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: all but the drawing.

-- A floor drawn over another: an ore, a spawn, a character.
--
-- Partial (port/status.json), each missing path erroring "not yet ported (<what>)": drawBase
-- (rendering).
local Draw = require("../../../arc/graphics/g2d/Draw")
local Floor = require("./Floor")
local Mathf = require("../../../arc/math/Mathf")

local OverlayFloor = setmetatable({}, Floor)
OverlayFloor.__index = OverlayFloor

export type OverlayFloor = any

function OverlayFloor.construct(self: OverlayFloor, name: string)
	Floor.construct(self, name)
	self.useColor = false
end

function OverlayFloor.new(name: string): OverlayFloor
	local self = setmetatable({}, OverlayFloor)
	OverlayFloor.construct(self, name)
	return self
end

function OverlayFloor.canPlaceOn(self: OverlayFloor, tile: any, _team: any, _rotation: number): boolean
	return not self.wallOre or tile:block().solid
end

function OverlayFloor.drawBase(self: OverlayFloor, tile: any)
	Draw.rect(
		self.variantRegions[Mathf.randomSeedInt(tile:pos(), 0, math.max(0, #self.variantRegions - 1)) + 1],
		tile:worldx(),
		tile:worldy()
	)
end

return OverlayFloor
