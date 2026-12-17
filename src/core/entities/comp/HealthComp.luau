--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/HealthComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: translated to Luau.

-- An entity's health (docs/ENTITY_COMPONENTS.md): health, hitTime, maxHealth and dead with every method. isValid()
-- loses Building's merge to BuildingComp (tile.build == self); kill()/killed() run on whatever remove()/killed() the
-- entity assembles. Math.min on floats is Num.min, so NaN stays NaN as Java's does; damage(amount) checks NaN with
-- x ~= x, as Float.isNaN does.
local Num = require("../../java/Num")
local Time = require("../../arc/util/Time")

local HealthComp = {}

-- hitDuration, in ticks: how long a hit flashes.
local HIT_DURATION = 9

export type Fields = {
	health: number,
	hitTime: number,
	maxHealth: number,
	dead: boolean,
}

HealthComp.fields = {
	health = 0,
	hitTime = 0,
	maxHealth = 1,
	dead = false,
} :: Fields

function HealthComp.isValid(entity: any): boolean
	return not entity.dead and entity:isAdded()
end

function HealthComp.healthf(entity: any): number
	return entity.health / entity.maxHealth
end

function HealthComp.update(entity: any)
	entity.hitTime -= Time.delta / HIT_DURATION
end

function HealthComp.killed(_entity: any) end

function HealthComp.kill(entity: any)
	if entity.dead then
		return
	end

	entity.health = Num.min(entity.health, 0)
	entity.dead = true
	entity:killed()
	entity:remove()
end

-- heal() and heal(amount) are one method: a nil amount heals fully, as upstream's heal() does.
function HealthComp.heal(entity: any, amount: number?)
	if amount == nil then
		entity.dead = false
		entity.health = entity.maxHealth
	else
		entity.health += amount
		HealthComp.clampHealth(entity)
	end
end

function HealthComp.damaged(entity: any): boolean
	return entity.health < entity.maxHealth - 0.001
end

-- damagePierce(amount, withEffect) and damagePierce(amount) are one method. The base has no armor, so the pierce
-- is a plain damage, as upstream's is.
function HealthComp.damagePierce(entity: any, amount: number, withEffect: boolean?)
	HealthComp.damage(entity, amount, if withEffect == nil then true else withEffect)
end

-- damageArmorMult(amount, armorMult, withEffect) and damageArmorMult(amount, armorMult) are one method. The base has
-- no armor, so both ignore their multiplier, as upstream's do.
function HealthComp.damageArmorMult(entity: any, amount: number, _armorMult: number, withEffect: boolean?)
	HealthComp.damage(entity, amount, if withEffect == nil then true else withEffect)
end

-- damage(amount) and damage(amount, withEffect) are one method.
function HealthComp.damage(entity: any, amount: number, withEffect: boolean?)
	local pre = entity.hitTime

	if entity.health ~= entity.health then
		entity.health = 0
	end

	entity.health -= amount
	entity.hitTime = 1
	if entity.health <= 0 and not entity.dead then
		HealthComp.kill(entity)
	end

	if withEffect == false then
		entity.hitTime = pre
	end
end

function HealthComp.damageContinuous(entity: any, amount: number)
	HealthComp.damage(entity, amount * Time.delta, entity.hitTime <= -10 + HIT_DURATION)
end

function HealthComp.damageContinuousPierce(entity: any, amount: number)
	HealthComp.damagePierce(entity, amount * Time.delta, entity.hitTime <= -20 + HIT_DURATION)
end

function HealthComp.damageContinuousArmorMult(entity: any, amount: number, armorMult: number)
	HealthComp.damageArmorMult(entity, amount * Time.delta, armorMult, entity.hitTime <= -20 + HIT_DURATION)
end

function HealthComp.clampHealth(entity: any)
	entity.health = Num.min(entity.health, entity.maxHealth)
	if entity.health ~= entity.health then
		entity.health = 0
	end
end

-- Heals by a 0-1 fraction of max health.
function HealthComp.healFract(entity: any, amount: number)
	HealthComp.heal(entity, amount * entity.maxHealth)
end

return HealthComp
