--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/ShieldComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin; floats rounded per step.

-- An entity's shield and armor, and how damage goes through them.
--
-- HealthComp's damage(amount, withEffect), which this component doesn't replace, is one method with damage(amount),
-- which it does: a call with withEffect goes back to HealthComp's. damagePierce and damageArmorMult without withEffect
-- are HealthComp's too, which passes true.
local Damage = require("../Damage")
local Fx = require("../../content/Fx")
local HealthComp = require("./HealthComp")
local Num = require("../../java/Num")
local PosComp = require("./PosComp")
local Rules = require("../../game/Rules")
local Time = require("../../arc/util/Time")

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local ShieldComp = {}

export type Fields = {
	-- Absorbs health damage.
	shield: number,
	-- Subtracts an amount from damage. No need to save.
	armor: number,
	-- Shield opacity.
	shieldAlpha: number,
}

ShieldComp.fields = {
	shield = 0,
	armor = 0,
	shieldAlpha = 0,
} :: Fields

ShieldComp.component = {
	name = "ShieldComp",
	depends = { HealthComp, PosComp } :: { any },
	replace = { damage = true, damagePierce = true, damageArmorMult = true },
}

-- Vars needs the content, which needs this module's users, so it is required on first use.
local varsModule: any = nil
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../../Vars")
	end
	return varsModule
end

-- What rawDamage takes from an amount that is past armor: the unit's own and its team's health multipliers.
local function scaled(entity: any, amount: number): number
	local rules = vars().state.rules
	return f32(f32(amount / entity.healthMultiplier) / Rules.unitHealth(rules, entity.team))
end

function ShieldComp.damage(entity: any, amount: number, withEffect: boolean?)
	if withEffect ~= nil then
		HealthComp.damage(entity, amount, withEffect)
		return
	end
	--apply armor and scaling effects
	entity:rawDamage(
		scaled(
			entity,
			Damage.applyArmor(amount, if entity.armorOverride >= 0 then entity.armorOverride else entity.armor)
		)
	)
end

function ShieldComp.damagePierce(entity: any, amount: number, withEffect: boolean?)
	local pre = entity.hitTime

	entity:rawDamage(scaled(entity, amount))

	if withEffect == false then
		entity.hitTime = pre
	end
end

function ShieldComp.damageArmorMult(entity: any, amount: number, armorMult: number, withEffect: boolean?)
	local pre = entity.hitTime

	entity:rawDamage(
		scaled(
			entity,
			Damage.applyArmor(
				amount,
				f32((if entity.armorOverride >= 0 then entity.armorOverride else entity.armor) * armorMult)
			)
		)
	)

	if withEffect == false then
		entity.hitTime = pre
	end
end

function ShieldComp.rawDamage(entity: any, amount: number)
	local hadShields = entity.shield > f32(0.0001)

	if entity.health ~= entity.health then
		entity.health = 0
	end

	if hadShields then
		entity.shieldAlpha = 1
	end

	local shieldDamage = Num.min(Num.max(entity.shield, 0), amount)
	entity.shield = f32(entity.shield - shieldDamage)
	entity.hitTime = 1
	amount = f32(amount - shieldDamage)

	if amount > 0 and entity.type.killable then
		entity.health = f32(entity.health - amount)
		if entity.health <= 0 and not entity.dead then
			entity:kill()
		end

		if hadShields and entity.shield <= f32(0.0001) then
			Fx.unitShieldBreak:at(entity.x, entity.y, 0, entity.type:getShieldColor(entity), entity)
		end
	end
end

function ShieldComp.update(entity: any)
	if entity.shieldAlpha == 0 then
		return
	end
	entity.shieldAlpha = f32(entity.shieldAlpha - f32(Time.delta / 15))
	if entity.shieldAlpha < 0 then
		entity.shieldAlpha = 0
	end
end

return ShieldComp
