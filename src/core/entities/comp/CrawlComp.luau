--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/CrawlComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin.

-- A unit that crawls over walls, slower the more of them are under it, and crushes the buildings there.
local Angles = require("../../arc/math/Angles")
local EntityCollisions = require("../EntityCollisions")
local Fx = require("../../content/Fx")
local HitboxComp = require("./HitboxComp")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local PosComp = require("./PosComp")
local RotComp = require("./RotComp")
local Rules = require("../../game/Rules")
local Time = require("../../arc/util/Time")
local UnitComp = require("./UnitComp")
local lazy = require("../../java/lazy")

local blocks = lazy(function(): any
	return (require :: any)("../../content/Blocks")
end)

local f32 = Num.f32
-- Vars.tilesize
local tilesize = 8

local CrawlComp = {}

export type Fields = {
	lastDeepFloor: any,
	lastCrawlSlowdown: number,
	segmentRot: number,
	crawlTime: number,
}

CrawlComp.fields = {
	lastCrawlSlowdown = 1,
	segmentRot = 0,
}

CrawlComp.component = {
	name = "CrawlComp",
	depends = { PosComp, RotComp, HitboxComp, UnitComp } :: { any },
	nulls = { "lastDeepFloor" },
	fresh = {
		{
			name = "crawlTime",
			make = function(): any
				return Mathf.random(100)
			end,
			primitive = true,
		},
	},
	replace = { solidity = true, floorSpeedMultiplier = true, drownFloor = true },
}

local vars = lazy(function(): any
	return (require :: any)("../../Vars")
end)

function CrawlComp.solidity(entity: any): ((number, number) -> boolean)?
	return if entity:ignoreSolids() then nil else EntityCollisions.legsSolid
end

function CrawlComp.floorSpeedMultiplier(entity: any): number
	local on = if entity:isFlying() then blocks().air:asFloor() else entity:floorOn()
	--TODO take into account extra blocks
	local floor = f32((if on:isDeep() then f32(0.45) else on.speedMultiplier) ^ entity.type.floorMultiplier)
	return f32(f32(floor * entity.speedMultiplier) * entity.lastCrawlSlowdown)
end

function CrawlComp.add(entity: any)
	--reset segment rotation on add
	entity.segmentRot = entity.rotation
end

function CrawlComp.drownFloor(entity: any): any
	return entity.lastDeepFloor
end

function CrawlComp.update(entity: any)
	local type = entity.type
	if entity:moving() then
		local Vars = vars()
		local world, rules, team = Vars.world, Vars.state.rules, entity.team
		entity.segmentRot =
			Angles.moveToward(entity.segmentRot, entity.rotation, f32(type.segmentRotSpeed * Time.delta))

		local radius = Num.toInt(Num.max(0, f32(f32(entity.hitSize / tilesize) * 2)))
		local count, solids, deeps = 0, 0, 0
		entity.lastDeepFloor = nil

		--calculate tiles under this unit, and apply slowdown + particle effects
		for cx = -radius, radius do
			for cy = -radius, radius do
				if cx * cx + cy * cy <= radius then
					count += 1
					local t = world:tileWorld(f32(entity.x + cx * tilesize), f32(entity.y + cy * tilesize))
					if t ~= nil then
						if t:solid() then
							solids += 1
						end

						if t:floor():isDeep() then
							deeps += 1
							entity.lastDeepFloor = t:floor()
						end

						--TODO area damage to units
						if t.build ~= nil and t.build.team ~= team then
							local crush = f32(f32(type.crushDamage * Time.delta) * Rules.unitDamage(rules, team))
							t.build:damageTeam(team, crush)
						end

						if Mathf.chanceDelta(0.025) then
							Fx.crawlDust:at(t:worldx(), t:worldy(), t:getFloorColor())
						end
					else
						solids += 1
					end
				end
			end
		end

		--when most blocks under this unit cannot be drowned in, do not drown
		if f32(deeps / count) < 0.75 then
			entity.lastDeepFloor = nil
		end

		entity.lastCrawlSlowdown =
			Mathf.lerpDelta(1, type.crawlSlowdown, Mathf.clamp(f32(f32(solids / count) / type.crawlSlowdownFrac)))
	end
	entity.segmentRot = Angles.clampRange(entity.segmentRot, entity.rotation, type.segmentMaxRot)

	entity.crawlTime = f32(entity.crawlTime + entity:deltaLen())
end

return CrawlComp
