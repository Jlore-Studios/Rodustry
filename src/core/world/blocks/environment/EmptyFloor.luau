--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/EmptyFloor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no drawing.

-- Empty space: a solid floor that draws only its neighbours' edges.
--
-- Partial (port/status.json): drawBase (rendering) errors "not yet ported".
local Blocks = require("../../../content/Blocks")
local Floor = require("./Floor")

local EmptyFloor = setmetatable({}, Floor)
EmptyFloor.__index = EmptyFloor

export type EmptyFloor = any

function EmptyFloor.construct(self: EmptyFloor, name: string)
	Floor.construct(self, name)
	self.variants = 0
	self.canShadow = false
	self.placeableOn = false
	self.solid = true
	self.drawEdgeOut = false
	self.supportsBeingOverlaid = false
end

function EmptyFloor.new(name: string): EmptyFloor
	local self = setmetatable({}, EmptyFloor)
	EmptyFloor.construct(self, name)
	return self
end

function EmptyFloor.drawBase(self: EmptyFloor, tile: any)
	-- draws only edges, never itself
	self:drawEdges(tile)

	local floor = tile:overlay()
	if floor ~= Blocks.air and floor ~= self then
		floor:drawBase(tile)
	end
end

return EmptyFloor
