--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/HealthComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: floats rounded per step.

-- An entity's health (docs/ENTITY_COMPONENTS.md): health, hitTime, maxHealth and dead with every method. Each method
-- calls the others on the entity, so an entity's own version runs, as Java's virtual calls do. Math.min on floats is
-- Num.min, so NaN stays NaN as Java's does; damage(amount) checks NaN with x ~= x, as Float.isNaN does.
--
-- Overloads that differ in arity are one method (CLAUDE.md, rule 3): heal(amount?), damage(amount, withEffect?),
-- damagePierce(amount, withEffect?) and damageArmorMult(amount, armorMult, withEffect?). A component that replaces only
-- damage(amount), as ShieldComp does, sends the other one back here.
local EntityComp = require("./EntityComp")
local Num = require("../../java/Num")
local PosComp = require("./PosComp")
local Time = require("../../arc/util/Time")

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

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

HealthComp.component = {
	name = "HealthComp",
	depends = { EntityComp, PosComp } :: { any },
	empty = { killed = true },
}

@native
function HealthComp.isValid(entity: any): boolean
	return not entity.dead and entity:isAdded()
end

function HealthComp.healthf(entity: any): number
	return f32(entity.health / entity.maxHealth)
end

@native
function HealthComp.update(entity: any)
	entity.hitTime = f32(entity.hitTime - f32(Time.delta / HIT_DURATION))
end

function HealthComp.killed(_entity: any)
	--implement by other components
end

function HealthComp.kill(entity: any)
	if entity.dead then
		return
	end

	entity.health = Num.min(entity.health, 0)
	entity.dead = true
	entity:killed()
	entity:remove()
end

-- heal() heals fully; heal(amount) heals by a flat amount.
function HealthComp.heal(entity: any, amount: number?)
	if amount == nil then
		entity.dead = false
		entity.health = entity.maxHealth
	else
		entity.health = f32(entity.health + amount)
		entity:clampHealth()
	end
end

@native
function HealthComp.damaged(entity: any): boolean
	return entity.health < f32(entity.maxHealth - f32(0.001))
end

-- Damage and pierce armor.
function HealthComp.damagePierce(entity: any, amount: number, withEffect: boolean?)
	entity:damage(amount, withEffect ~= false)
end

-- Damage and multiply armor received.
function HealthComp.damageArmorMult(entity: any, amount: number, _armorMult: number, withEffect: boolean?)
	entity:damage(amount, withEffect ~= false)
end

function HealthComp.damage(entity: any, amount: number, withEffect: boolean?)
	if withEffect ~= nil then
		local pre = entity.hitTime

		entity:damage(amount)

		if not withEffect then
			entity.hitTime = pre
		end
		return
	end

	if entity.health ~= entity.health then
		entity.health = 0
	end

	entity.health = f32(entity.health - amount)
	entity.hitTime = 1
	if entity.health <= 0 and not entity.dead then
		entity:kill()
	end
end

function HealthComp.damageContinuous(entity: any, amount: number)
	entity:damage(f32(amount * Time.delta), entity.hitTime <= -10 + HIT_DURATION)
end

function HealthComp.damageContinuousPierce(entity: any, amount: number)
	entity:damagePierce(f32(amount * Time.delta), entity.hitTime <= -20 + HIT_DURATION)
end

function HealthComp.damageContinuousArmorMult(entity: any, amount: number, armorMult: number)
	entity:damageArmorMult(f32(amount * Time.delta), armorMult, entity.hitTime <= -20 + HIT_DURATION)
end

function HealthComp.clampHealth(entity: any)
	entity.health = Num.min(entity.health, entity.maxHealth)
	if entity.health ~= entity.health then
		entity.health = 0
	end
end

-- Heals by a 0-1 fraction of max health.
function HealthComp.healFract(entity: any, amount: number)
	entity:heal(f32(amount * entity.maxHealth))
end

return HealthComp
