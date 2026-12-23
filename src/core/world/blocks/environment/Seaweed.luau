--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/Seaweed.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: none.

-- Seaweed that sways in the water.
local Draw = require("../../../arc/graphics/g2d/Draw")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Prop = require("./Prop")
local Time = require("../../../arc/util/Time")

local f32 = Num.f32

local Seaweed = setmetatable({}, Prop)
Seaweed.__index = Seaweed

export type Seaweed = any

function Seaweed.construct(self: Seaweed, name: string)
	Prop.construct(self, name)

	self.obstructsLight = false
end

function Seaweed.new(name: string): Seaweed
	local self = setmetatable({}, Seaweed)
	Seaweed.construct(self, name)
	return self
end

function Seaweed.drawBase(self: Seaweed, tile: any)
	local region = if self.variants > 0
		then self.variantRegions[Mathf.randomSeedInt(tile:pos(), 0, math.max(0, #self.variantRegions - 1)) + 1]
		else self.region
	local x = tile:worldx()
	local y = tile:worldy()
	local rotmag = 3
	local rotscl = 0.5
	local rot = f32(
		f32(
			f32(
				f32(Mathf.randomSeedRange(tile:pos(), 20) - 45)
					+ Mathf.sin(f32(Time.time + x), f32(50 * rotscl), f32(0.5 * rotmag))
			) + Mathf.sin(f32(Time.time - y), f32(65 * rotscl), f32(f32(0.9) * rotmag))
		) + Mathf.sin(f32(f32(Time.time + y) - x), f32(85 * rotscl), f32(f32(0.9) * rotmag))
	)
	local w = f32(region.width * region:scl())
	local h = f32(region.height * region:scl())
	local scl = 30
	local mag = f32(0.3)
	Draw.rectv(region, x, y, w, h, rot, function(vec: any)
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

return Seaweed
