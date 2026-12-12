--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/StaticTree.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no drawing.

-- A tree drawn as a static wall, cropped where it meets other walls.
--
-- Partial (port/status.json): drawBase (rendering) errors "not yet ported".
local StaticWall = require("./StaticWall")

local StaticTree = setmetatable({}, StaticWall)
StaticTree.__index = StaticTree

export type StaticTree = any

function StaticTree.construct(self: StaticTree, name: string)
	StaticWall.construct(self, name)
	self.variants = 0
end

function StaticTree.new(name: string): StaticTree
	local self = setmetatable({}, StaticTree)
	StaticTree.construct(self, name)
	return self
end

function StaticTree.drawBase(_self: StaticTree, _tile: any)
	error("StaticTree: not yet ported (rendering)", 2)
end

return StaticTree
