--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/TreeBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: all but the loading of its shadow.

-- A tree that sways, drawn above units with its own shadow.
--
-- Partial (port/status.json): shadow is an @Load field, which Block.load fills once that is ported. drawShadow does
-- nothing, as upstream's does.
local Block = require("../../Block")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Layer = require("../../../graphics/Layer")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Time = require("../../../arc/util/Time")

local f32 = Num.f32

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

function TreeBlock.drawBase(self: TreeBlock, tile: any)
	local x, y = tile:worldx(), tile:worldy()
	local rot = Mathf.randomSeedInt(tile:pos(), 0, 4) * 90
		+ Mathf.sin(Time.time + x, 50, 0.5)
		+ Mathf.sin(Time.time - y, 65, f32(0.9))
		+ Mathf.sin(Time.time + y - x, 85, f32(0.9))
	local w, h = self.region.width * self.region:scl(), self.region.height * self.region:scl()
	local scl, mag = 30, f32(0.2)

	local shad = if self.variants == 0
		then self.customShadowRegion
		else self.variantShadowRegions[Mathf.randomSeedInt(
			tile:pos(),
			0,
			math.max(0, #self.variantShadowRegions - 1)
		) + 1]

	if shad:found() then
		Draw.z(Layer.power - 1)
		Draw.rect(shad, tile:worldx() + self.shadowOffset, tile:worldy() + self.shadowOffset, rot)
	end

	local reg = if self.variants == 0
		then self.region
		else self.variantRegions[Mathf.randomSeedInt(tile:pos(), 0, math.max(0, #self.variantRegions - 1)) + 1]

	Draw.z(Layer.power + 1)
	Draw.rectv(reg, x, y, w, h, rot, function(vec: any)
		vec:add(
			Mathf.sin(vec.y * 3 + Time.time, scl, mag) + Mathf.sin(vec.x * 3 - Time.time, 70, f32(0.8)),
			Mathf.cos(vec.x * 3 + Time.time + 8, scl + 6, f32(mag * f32(1.1)))
				+ Mathf.sin(vec.y * 3 - Time.time, 50, f32(0.2))
		)
	end)
end

function TreeBlock.drawShadow(_self: TreeBlock, _tile: any) end

return TreeBlock
