--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/Seaweed.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no drawing.

-- Seaweed that sways in the water.
--
-- Partial (port/status.json): drawBase (rendering) errors "not yet ported".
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
	local x, y = tile:worldx(), tile:worldy()
	local rotmag, rotscl = 3, 0.5
	local rot = Mathf.randomSeedRange(tile:pos(), 20)
		- 45
		+ Mathf.sin(Time.time + x, 50 * rotscl, 0.5 * rotmag)
		+ Mathf.sin(Time.time - y, 65 * rotscl, f32(f32(0.9) * rotmag))
		+ Mathf.sin(Time.time + y - x, 85 * rotscl, f32(f32(0.9) * rotmag))
	local w, h = region.width * region:scl(), region.height * region:scl()
	local scl, mag = 30, f32(0.3)
	Draw.rectv(region, x, y, w, h, rot, function(vec: any)
		vec:add(
			Mathf.sin(vec.y * 3 + Time.time, scl, mag) + Mathf.sin(vec.x * 3 - Time.time, 70, f32(0.8)),
			Mathf.cos(vec.x * 3 + Time.time + 8, scl + 6, f32(mag * f32(1.1)))
				+ Mathf.sin(vec.y * 3 - Time.time, 50, f32(0.2))
		)
	end)
end

return Seaweed
