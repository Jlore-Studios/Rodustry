--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/UnitSorts.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: all of it.

-- The stock ways to rank a unit or a building as a target, each a small scoring function
-- (Units.Sortf and Units.BuildingPriorityf upstream, functional interfaces, so Luau
-- functions here): the lowest score wins. Each distance term is the squared distance from
-- the unit to the aim point scaled by 6400 (80 squared), so distance only breaks near
-- ties. grouped counts clustered ground units through the unit's team data, which errors
-- until Teams lands, as Team.data does.
local Liquids = require("../content/Liquids")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")

local f32 = Num.f32

local UnitSorts = {}

UnitSorts.closest = function(u: any, x: number, y: number): number
	return u:dst2(x, y)
end
UnitSorts.farthest = function(u: any, x: number, y: number): number
	return -u:dst2(x, y)
end
UnitSorts.strongest = function(u: any, x: number, y: number): number
	return f32(-u.maxHealth + f32(Mathf.dst2(u.x, u.y, x, y) / 6400))
end
UnitSorts.weakest = function(u: any, x: number, y: number): number
	return f32(u.maxHealth + f32(Mathf.dst2(u.x, u.y, x, y) / 6400))
end
UnitSorts.mostArmor = function(u: any, x: number, y: number): number
	return f32(-u.armor + f32(Mathf.dst2(u.x, u.y, x, y) / 6400))
end
UnitSorts.leastArmor = function(u: any, x: number, y: number): number
	return f32(u.armor + f32(Mathf.dst2(u.x, u.y, x, y) / 6400))
end
UnitSorts.mostShield = function(u: any, x: number, y: number): number
	return f32(-u.shield + f32(Mathf.dst2(u.x, u.y, x, y) / 6400))
end
UnitSorts.leastShield = function(u: any, x: number, y: number): number
	return f32(u.shield + f32(Mathf.dst2(u.x, u.y, x, y) / 6400))
end

-- The port's: the predicate of a turret that targets no building. The indexer needn't look for one then.
UnitSorts.noBuilding = function(_b: any): boolean
	return false
end

UnitSorts.buildingDefault = function(b: any): number
	return b.block.priority
end
UnitSorts.buildingWater = function(b: any): number
	return f32(b.block.priority + (if b.liquids ~= nil and b.liquids:get(Liquids.water) > 5 then 10 else 0))
end

-- Higher dstWeight values make distance more important; 0 or less ignores it. Flying
-- units aren't counted by the clustering upstream reads.
function UnitSorts.grouped(dstWeight: number): (any, number, number) -> number
	return function(u: any, x: number, y: number): number
		return f32(
			-u.team:data():getClustered(u.x, u.y)
				+ (if dstWeight > 0 then f32(Mathf.dst(u.x, u.y, x, y) * dstWeight) else 0)
		)
	end
end

-- Upstream's static `grouped` field is grouped(0.003f); the method keeps the name here, so
-- the field takes a Field suffix, as OrderedMap.keysField does (CLAUDE.md rule 3).
UnitSorts.groupedField = UnitSorts.grouped(f32(0.003))

return UnitSorts
