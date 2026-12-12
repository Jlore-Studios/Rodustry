--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/TreeBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no drawing.

-- A tree that sways, drawn above units with its own shadow.
--
-- Partial (port/status.json): drawBase (rendering) errors "not yet ported". drawShadow does nothing, as upstream's
-- does. The shadow region stays nil.
local Block = require("../../Block")

local TreeBlock = setmetatable({}, Block)
TreeBlock.__index = TreeBlock

export type TreeBlock = any

function TreeBlock.construct(self: TreeBlock, name: string)
	Block.construct(self, name)
	self.shadowOffset = -4
	self.shadow = nil

	self.solid = true
	self.clipSize = 90
	self.customShadow = true
end

function TreeBlock.new(name: string): TreeBlock
	local self = setmetatable({}, TreeBlock)
	TreeBlock.construct(self, name)
	return self
end

function TreeBlock.drawBase(_self: TreeBlock, _tile: any)
	error("TreeBlock: not yet ported (rendering)", 2)
end

function TreeBlock.drawShadow(_self: TreeBlock, _tile: any) end

return TreeBlock
