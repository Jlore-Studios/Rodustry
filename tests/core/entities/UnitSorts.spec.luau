--!strict
-- Rodustry: original file (GPL-3.0).
-- UnitSorts (src/core/entities/UnitSorts.luau): every scoring function over stand-in units and
-- buildings whose distance and clustering answers are fixed, so each score is upstream's formula
-- to the float. The unit's dst2 is Mathf's, as a real unit's Position default is. Turret's
-- default unitSort is the closest function itself.

local assert = require("../../assert")
local Liquids = require("../../../src/core/content/Liquids")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Num = require("../../../src/core/java/Num")
local TargetPriority = require("../../../src/core/entities/TargetPriority")
local UnitSorts = require("../../../src/core/entities/UnitSorts")
local Vars = require("../../../src/core/Vars")

local f32 = Num.f32

local function unit(x: number, y: number): any
	local u: any = { x = x, y = y, maxHealth = 200, armor = f32(3.5), shield = f32(40.25) }
	u.dst2 = function(self: any, ox: number, oy: number): number
		return Mathf.dst2(self.x, self.y, ox, oy)
	end
	u.team = {
		data = function(_self: any): any
			return {
				getClustered = function(_data: any, _x: number, _y: number): number
					return 7
				end,
			}
		end,
	}
	return u
end

return {
	["the distance sorts are the squared distance and its negation"] = function()
		local u = unit(3, 4)
		assert.equal(UnitSorts.closest(u, 0, 0), 25)
		assert.equal(UnitSorts.farthest(u, 0, 0), -25)
		assert.equal(UnitSorts.closest(u, 3, 4), 0)
	end,

	["the stat sorts add the scaled squared distance to the stat"] = function()
		local u = unit(30, 40) -- 2500 squared from the origin, so 0.390625 scaled
		local scaled = f32(2500 / 6400)
		assert.equal(UnitSorts.strongest(u, 0, 0), f32(-200 + scaled))
		assert.equal(UnitSorts.weakest(u, 0, 0), f32(200 + scaled))
		assert.equal(UnitSorts.mostArmor(u, 0, 0), f32(f32(-3.5) + scaled))
		assert.equal(UnitSorts.leastArmor(u, 0, 0), f32(f32(3.5) + scaled))
		assert.equal(UnitSorts.mostShield(u, 0, 0), f32(f32(-40.25) + scaled))
		assert.equal(UnitSorts.leastShield(u, 0, 0), f32(f32(40.25) + scaled))
	end,

	["grouped counts the cluster and weighs distance only when asked"] = function()
		local u = unit(30, 40) -- 50 from the origin
		assert.equal(UnitSorts.groupedField(u, 0, 0), f32(-7 + f32(50 * f32(0.003))))
		assert.equal(UnitSorts.grouped(0)(u, 0, 0), -7)
		assert.equal(UnitSorts.grouped(-2)(u, 0, 0), -7)
		assert.equal(UnitSorts.grouped(2)(u, 0, 0), f32(-7 + 100))
	end,

	["the building sorts read the block priority, water lifting it past five"] = function()
		Vars.init()
		Vars.content:createBaseContent()
		local dry: any = { block = { priority = TargetPriority.turret }, liquids = nil }
		assert.equal(UnitSorts.buildingDefault(dry), 1)
		assert.equal(UnitSorts.buildingWater(dry), 1)
		local wet: any = {
			block = { priority = TargetPriority.base },
			liquids = {
				get = function(_self: any, liquid: any): number
					return if liquid == Liquids.water then 6 else 0
				end,
			},
		}
		assert.equal(UnitSorts.buildingWater(wet), 10)
		wet.liquids.get = function(_self: any, _liquid: any): number
			return 5
		end
		assert.equal(UnitSorts.buildingWater(wet), 0, "exactly five does not lift it")
	end,
}
