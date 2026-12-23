--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/TankComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: no tread dust on a client.

-- A unit on treads: it slows down over walls, crushes buildings under it, and breaks fragile blocks around it.
--
-- Partial (port/status.json): the dust of its treads, which only a client's player sees, is not yet ported. A server
-- (Vars.headless) has none.
local ElevationMoveComp = require("./ElevationMoveComp")
local Geometry = require("../../arc/math/geom/Geometry")
local HitboxComp = require("./HitboxComp")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local PosComp = require("./PosComp")
local Rules = require("../../game/Rules")
local Time = require("../../arc/util/Time")
local UnitComp = require("./UnitComp")
local lazy = require("../../java/lazy")

local constructBlock = lazy(function(): any
	return (require :: any)("../../world/blocks/ConstructBlock")
end)
local blocks = lazy(function(): any
	return (require :: any)("../../content/Blocks")
end)

local f32 = Num.f32
-- Vars.tilesize
local tilesize = 8

local TankComp = {}

export type Fields = {
	treadEffectTime: number,
	lastSlowdown: number,
	treadTime: number,
	walked: boolean,
	lastDeepFloor: any,
}

TankComp.fields = {
	treadEffectTime = 0,
	lastSlowdown = 1,
	treadTime = 0,
	walked = false,
}

TankComp.component = {
	name = "TankComp",
	depends = { PosComp, HitboxComp, UnitComp, ElevationMoveComp } :: { any },
	nulls = { "lastDeepFloor" },
	replace = { floorSpeedMultiplier = true, drownFloor = true },
}

local vars = lazy(function(): any
	return (require :: any)("../../Vars")
end)

function TankComp.update(entity: any)
	local Vars = vars()
	local client, world, rules = Vars.net:client(), Vars.world, Vars.state.rules
	local type, team = entity.type, entity.team

	--dust
	if
		not Vars.headless
		and (entity.walked or (client and entity:deltaLen() >= f32(0.01)))
		and Vars.player ~= nil
		and not entity:inFogTo(Vars.player.team)
	then
		error("TankComp: not yet ported (Effect.floorDustAngle)", 2)
	end

	entity.lastDeepFloor = nil
	local anyNonDeep = false

	if type.crushFragile and not entity.disarmed then
		for _, offset in Geometry.d8Field do
			local other = world:buildWorld(f32(entity.x + offset.x * tilesize), f32(entity.y + offset.y * tilesize))
			if other ~= nil and other.team ~= team and other.block.crushFragile then
				other:damageTeam(team, 1000000000)
			end
		end
	end

	--calculate overlapping tiles so it slows down when going "over" walls
	local r = math.max(Num.toInt(f32(f32(entity.hitSize * 0.75) / tilesize)), 0)

	local solids, total = 0, (r * 2 + 1) * (r * 2 + 1)
	for dx = -r, r do
		for dy = -r, r do
			local t = world:tileWorld(f32(entity.x + dx * tilesize), f32(entity.y + dy * tilesize))
			if t == nil or t:solid() then
				solids += 1
			end

			if t ~= nil and t:floor():isDeep() then
				entity.lastDeepFloor = t:floor()
			else
				anyNonDeep = true
			end

			if
				type.crushDamage > 0
				and not entity.disarmed
				and (entity.walked or entity:deltaLen() >= f32(0.01))
				and t ~= nil
				--damage radius is 1 tile smaller to prevent it from just touching walls as it passes
				and math.max(math.abs(dx), math.abs(dy)) <= r - 1
			then
				if t.build ~= nil and t.build.team ~= team then
					local crush = f32(f32(type.crushDamage * Time.delta) * t:block().crushDamageMultiplier)
					crush = f32(crush * Rules.unitDamage(rules, team))
					local pace = f32(f32(f32(entity.speedMultiplier - 1) / 5) + 1)
					t.build:damageTeam(team, f32(crush * pace))
				elseif t:block().unitMoveBreakable then
					local ConstructBlock = constructBlock()
					ConstructBlock.deconstructFinish(t, t:block(), entity)
				end
			end
		end
	end

	if anyNonDeep then
		entity.lastDeepFloor = nil
	end

	entity.lastSlowdown =
		Mathf.lerp(1, type.crawlSlowdown, Mathf.clamp(f32(f32(solids / total) / type.crawlSlowdownFrac)))

	--trigger animation only when walking manually
	if entity.walked or client then
		entity.treadTime = f32(entity.treadTime + entity:deltaLen())
		entity.walked = false
	end
end

function TankComp.floorSpeedMultiplier(entity: any): number
	local type = entity.type
	local on = if entity:isFlying() or type.hovering then blocks().air:asFloor() else entity:floorOn()
	--TODO take into account extra blocks
	return f32(f32(f32(on.speedMultiplier ^ type.floorMultiplier) * entity.speedMultiplier) * entity.lastSlowdown)
end

function TankComp.drownFloor(entity: any): any
	return if entity:canDrown() then entity.lastDeepFloor else nil
end

function TankComp.moveAt(entity: any, vector: any, _acceleration: number?)
	--mark walking state when moving in a controlled manner
	if not vector:isZero(f32(0.001)) then
		entity.walked = true
	end
end

function TankComp.approach(entity: any, vector: any)
	--mark walking state when moving in a controlled manner
	if not vector:isZero(f32(0.001)) then
		entity.walked = true
	end
end

return TankComp
