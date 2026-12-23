--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/WobbleProp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: the break sound is nil.

-- A prop that wobbles in the wind.
--
-- Partial (port/status.json): the break sound, Sounds.plantBreak, is nil: sounds aren't ported.
local Draw = require("../../../arc/graphics/g2d/Draw")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Prop = require("./Prop")
local Time = require("../../../arc/util/Time")

local f32 = Num.f32

local WobbleProp = setmetatable({}, Prop)
WobbleProp.__index = WobbleProp

export type WobbleProp = any

function WobbleProp.construct(self: WobbleProp, name: string)
	Prop.construct(self, name)
	self.wscl = 25
	self.wmag = 0.4
	self.wtscl = 1
	self.wmag2 = 1

	self.breakSound = nil -- Sounds.plantBreak
end

function WobbleProp.new(name: string): WobbleProp
	local self = setmetatable({}, WobbleProp)
	WobbleProp.construct(self, name)
	return self
end

function WobbleProp.drawBase(self: WobbleProp, tile: any)
	local region = if self.variants > 0
		then self.variantRegions[Mathf.randomSeedInt(tile:pos(), 0, math.max(0, #self.variantRegions - 1)) + 1]
		else self.region
	Draw.rectv(
		region,
		tile:worldx(),
		tile:worldy(),
		f32(region.width * region:scl()),
		f32(region.height * region:scl()),
		0,
		function(vec: any)
			vec:add(
				f32(
					Mathf.sin(f32(f32(vec.y * 3) + Time.time), self.wscl, self.wmag)
						+ Mathf.sin(f32(f32(vec.x * 3) - Time.time), f32(70 * self.wtscl), f32(f32(0.8) * self.wmag2))
				),
				f32(
					Mathf.cos(f32(f32(f32(vec.x * 3) + Time.time) + 8), f32(self.wscl + 6), f32(self.wmag * f32(1.1)))
						+ Mathf.sin(f32(f32(vec.y * 3) - Time.time), f32(50 * self.wtscl), f32(f32(0.2) * self.wmag2))
				)
			)
		end
	)
end

return WobbleProp
