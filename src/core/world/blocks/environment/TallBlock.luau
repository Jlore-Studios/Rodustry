--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/TallBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no drawing.

-- A tall block (a crystal, a spire) drawn above units, rotated a little at random, with its own shadow.
--
-- Partial (port/status.json): drawBase and icons (rendering) error "not yet ported". drawShadow does nothing, as
-- upstream's does.
local Block = require("../../Block")
local Layer = require("../../../graphics/Layer")
local Num = require("../../../java/Num")

local f32 = Num.f32

local TallBlock = setmetatable({}, Block)
TallBlock.__index = TallBlock

export type TallBlock = any

function TallBlock.construct(self: TallBlock, name: string)
	Block.construct(self, name)
	self.shadowOffset = -3
	self.layer = Layer.power + 1
	self.shadowLayer = Layer.power - 1
	self.rotationRand = 20
	self.shadowAlpha = f32(0.6)

	self.solid = true
	self.clipSize = 90
	self.customShadow = true
end

function TallBlock.new(name: string): TallBlock
	local self = setmetatable({}, TallBlock)
	TallBlock.construct(self, name)
	return self
end

function TallBlock.init(self: TallBlock)
	Block.init(self)
	self.hasShadow = true
end

function TallBlock.drawBase(_self: TallBlock, _tile: any)
	error("TallBlock: not yet ported (rendering)", 2)
end

function TallBlock.drawShadow(_self: TallBlock, _tile: any) end

function TallBlock.icons(_self: TallBlock): { any }
	error("TallBlock: not yet ported (rendering)", 2)
end

return TallBlock
