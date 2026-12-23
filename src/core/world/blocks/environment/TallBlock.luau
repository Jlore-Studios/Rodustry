--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/TallBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no drawing.

-- A tall block (a crystal, a spire) drawn above units, rotated a little at random, with its own shadow.
--
-- Partial (port/status.json): drawBase and icons (rendering) error "not yet ported". drawShadow does nothing, as
-- upstream's does.
local Block = require("../../Block")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Layer = require("../../../graphics/Layer")
local Mathf = require("../../../arc/math/Mathf")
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

function TallBlock.drawBase(self: TallBlock, tile: any)
	local rot = Mathf.randomSeedRange(tile:pos() + 1, self.rotationRand)

	Draw.z(self.shadowLayer)
	Draw.color(0, 0, 0, self.shadowAlpha)
	Draw.rect(
		if self.variants > 0
			then self.variantShadowRegions[Mathf.randomSeedInt(
				tile:pos(),
				0,
				math.max(0, #self.variantShadowRegions - 1)
			) + 1]
			else self.customShadowRegion,
		tile:worldx() + self.shadowOffset,
		tile:worldy() + self.shadowOffset,
		rot
	)

	Draw.color()

	Draw.z(self.layer)
	Draw.rect(
		if self.variants > 0
			then self.variantRegions[Mathf.randomSeedInt(tile:pos(), 0, math.max(0, #self.variantRegions - 1)) + 1]
			else self.region,
		tile:worldx(),
		tile:worldy(),
		rot
	)
end

function TallBlock.drawShadow(_self: TallBlock, _tile: any) end

function TallBlock.icons(self: TallBlock): { any }
	return if self.variants == 0 then Block.icons(self) else { Core.atlas:find(self.name .. "1") }
end

return TallBlock
