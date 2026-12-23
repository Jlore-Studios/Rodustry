--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/AirBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no drawing.

-- Air: the block of a tile that has none, and the floor of a tile that has none. Its init sets only its decoration
-- (it doesn't call Floor's), and it is always hidden.
--
-- Partial (port/status.json): getVariantRegions (rendering) errors "not yet ported". drawBase and load do nothing,
-- as upstream's do.
local Core = require("../../../arc/Core")
local Floor = require("./Floor")

local AirBlock = setmetatable({}, Floor)
AirBlock.__index = AirBlock

export type AirBlock = any

function AirBlock.construct(self: AirBlock, name: string)
	Floor.construct(self, name)
	self.alwaysReplace = true
	self.hasShadow = false
	self.useColor = false
	self.wall = self
	self.generateIcons = false
	self.needsSurface = false
	self.canShadow = false
	self.drawCached = false
	self.drawDynamic = false
end

function AirBlock.new(name: string): AirBlock
	local self = setmetatable({}, AirBlock)
	AirBlock.construct(self, name)
	return self
end

function AirBlock.drawBase(_self: AirBlock, _tile: any) end

function AirBlock.load(_self: AirBlock) end

function AirBlock.init(self: AirBlock)
	self.decoration = self
end

function AirBlock.isHidden(_self: AirBlock): boolean
	return true
end

function AirBlock.getVariantRegions(self: AirBlock): { any }
	if self.variantRegions == nil then
		self.variantRegions = { Core.atlas:find("clear") }
	end
	return self.variantRegions
end

return AirBlock
