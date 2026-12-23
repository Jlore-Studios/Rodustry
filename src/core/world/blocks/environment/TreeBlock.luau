--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/TreeBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: none.

-- A tree that sways, drawn above units with its own shadow.
--
-- drawShadow does nothing, as upstream's does.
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
	local x = tile:worldx()
	local y = tile:worldy()
	local rot = f32(
		f32(
			f32(Mathf.randomSeedInt(tile:pos(), 0, 4) * 90 + Mathf.sin(f32(Time.time + x), 50, 0.5))
				+ Mathf.sin(f32(Time.time - y), 65, f32(0.9))
		) + Mathf.sin(f32(f32(Time.time + y) - x), 85, f32(0.9))
	)
	local w = f32(self.region.width * self.region:scl())
	local h = f32(self.region.height * self.region:scl())
	local scl = 30
	local mag = f32(0.2)
	local shad = if self.variants == 0
		then self.customShadowRegion
		else self.variantShadowRegions[Mathf.randomSeedInt(
			tile:pos(),
			0,
			math.max(0, #self.variantShadowRegions - 1)
		) + 1]
	if shad:found() then
		Draw.z(f32(Layer.power - 1))
		Draw.rect(shad, f32(tile:worldx() + self.shadowOffset), f32(tile:worldy() + self.shadowOffset), rot)
	end
	local reg = if self.variants == 0
		then self.region
		else self.variantRegions[Mathf.randomSeedInt(tile:pos(), 0, math.max(0, #self.variantRegions - 1)) + 1]
	Draw.z(f32(Layer.power + 1))
	Draw.rectv(reg, x, y, w, h, rot, function(vec: any)
		vec:add(
			f32(
				Mathf.sin(f32(f32(vec.y * 3) + Time.time), scl, mag)
					+ Mathf.sin(f32(f32(vec.x * 3) - Time.time), 70, f32(0.8))
			),
			f32(
				Mathf.cos(f32(f32(f32(vec.x * 3) + Time.time) + 8), f32(scl + 6), f32(mag * f32(1.1)))
					+ Mathf.sin(f32(f32(vec.y * 3) - Time.time), 50, f32(0.2))
			)
		)
	end)
end

function TreeBlock.drawShadow(_self: TreeBlock, _tile: any) end

return TreeBlock
