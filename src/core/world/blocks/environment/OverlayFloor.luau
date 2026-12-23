--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/OverlayFloor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: none.

-- A floor drawn over another: an ore, a spawn, a character.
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

-- Whether x is an OverlayFloor: its class, or a superclass of its class, is OverlayFloor. Without this, Floor's would
-- answer, true for any floor.
function OverlayFloor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == OverlayFloor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return OverlayFloor
