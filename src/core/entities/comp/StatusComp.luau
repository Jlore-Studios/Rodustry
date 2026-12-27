--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/StatusComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin; floats rounded per step.

-- An entity's status effects, and the multipliers they come to.
--
-- The translation:
--   - apply(effect) and apply(effect, duration) are one method.
--   - A status entry comes from a pool that never resets it (StatusEntry isn't Poolable upstream), so a dynamic
--     status starts with whatever multipliers the entry held before.
--   - draw() runs each effect's draw, which upstream leaves empty.
local Bits = require("../../arc/struct/Bits")
local Color = require("../../arc/graphics/Color")
local ContentType = require("../../ctype/ContentType")
local Num = require("../../java/Num")
local Pools = require("../../arc/util/pooling/Pools")
local PosComp = require("./PosComp")
local Seq = require("../../arc/struct/Seq")
local StatusEffects = require("../../content/StatusEffects")
local StatusEntry = require("../units/StatusEntry")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local StatusComp = {}

export type Fields = {
	statuses: Seq.Seq,
	applied: Bits.Bits,
	speedMultiplier: number,
	damageMultiplier: number,
	healthMultiplier: number,
	reloadMultiplier: number,
	buildSpeedMultiplier: number,
	dragMultiplier: number,
	armorOverride: number,
	disarmed: boolean,
}

-- these are considered read-only
-- note: armor is a special case; it is an override when >= 0, otherwise ignored
StatusComp.fields = {
	speedMultiplier = 1,
	damageMultiplier = 1,
	healthMultiplier = 1,
	reloadMultiplier = 1,
	buildSpeedMultiplier = 1,
	dragMultiplier = 1,
	armorOverride = -1,
	disarmed = false,
}

-- Vars needs the content, which needs the effects, so it is required on first use.
local varsModule: any = nil
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../../Vars")
	end
	return varsModule
end

StatusComp.component = {
	name = "StatusComp",
	depends = { PosComp } :: { any },
	fresh = {
		{
			name = "statuses",
			make = function(): any
				return Seq.new(4)
			end,
		},
		{
			name = "applied",
			make = function(): any
				return Bits.new(vars().content:getBy(ContentType.status).size)
			end,
		},
	},
	abstract = { isGrounded = true },
}

local function applyStatus(entity: any, effect: any, duration: number, shorten: boolean)
	if effect == StatusEffects.none or effect == nil or entity:isImmune(effect) then
		return --don't apply empty or immune effects
	end

	if shorten and duration == 0 then
		if entity:hasEffect(effect) then
			entity:unapply(effect)
		end
		return
	end

	--unlock status effects regardless of whether they were applied to friendly units
	if vars().state:isCampaign() then
		effect:unlock()
	end

	local statuses = entity.statuses
	if statuses.size > 0 then
		--check for opposite effects
		local i = 0
		while i < statuses.size do
			local entry = statuses:get(i)
			--extend or shorten effect
			if entry.effect == effect then
				entry.time = if shorten then duration else Num.max(entry.time, duration)
				effect:applied(entity, entry.time, true)
				return
			elseif entry.effect:applyTransition(entity, effect, entry, duration) then --find reaction
				--TODO effect may react with multiple other effects
				--stop looking when one is found
				return
			end
			i += 1
		end
	end

	if not effect.reactive then
		--otherwise, no opposites found, add direct effect
		local entry = Pools.obtain(StatusEntry, StatusEntry.new)
		entry.damageTime = 0
		entry:set(effect, duration)
		entity.applied:set(effect.id)
		statuses:add(entry)
		effect:applied(entity, duration, false)
	end
end

-- apply(effect) applies a status effect for 1 tick (for permanent effects); apply(effect, duration) adds a status
-- effect to this unit.
function StatusComp.apply(entity: any, effect: any, duration: number?)
	applyStatus(entity, effect, if duration == nil then 1 else duration, false)
end

function StatusComp.getDuration(entity: any, effect: any): number
	local entry = entity.statuses:find(function(e: any): boolean
		return e.effect == effect
	end)
	return if entry == nil then 0 else entry.time
end

function StatusComp.setDuration(entity: any, effect: any, duration: number)
	applyStatus(entity, effect, duration, true)
end

function StatusComp.clearStatuses(entity: any)
	entity.statuses:each(function(e: any)
		e.effect:onRemoved(entity)
	end)
	entity.statuses:clear()
end

-- Removes a status effect.
function StatusComp.unapply(entity: any, effect: any)
	entity.statuses:removeBoolf(function(e: any): boolean
		if e.effect == effect then
			e.effect:onRemoved(entity)
			Pools.free(e)
			return true
		end
		return false
	end)
end

function StatusComp.isBoss(entity: any): boolean
	return entity:hasEffect(StatusEffects.boss)
end

function StatusComp.isImmune(entity: any, effect: any): boolean
	return entity.type.immunities:contains(effect)
end

function StatusComp.statusColor(entity: any): Color.Color
	local statuses = entity.statuses
	if statuses.size == 0 then
		return Tmp.c1:set(Color.white)
	end

	local r, g, b, total = 1, 1, 1, 0
	for _, entry in statuses do
		local intensity = if entry.time < 10 then f32(entry.time / 10) else 1
		local color = entry.effect.color
		r = f32(r + f32(color.r * intensity))
		g = f32(g + f32(color.g * intensity))
		b = f32(b + f32(color.b * intensity))
		total = f32(total + intensity)
	end
	local count = f32(statuses.size + total)
	return Tmp.c1:set(f32(r / count), f32(g / count), f32(b / count), 1)
end

-- Applies a dynamic status effect, with stat multipliers that can be customized. Returns the entry to write multipliers
-- to. If the dynamic status was already applied, returns the previous entry.
function StatusComp.applyDynamicStatus(entity: any): StatusEntry.StatusEntry
	if entity:hasEffect(StatusEffects.dynamic) then
		local entry = entity.statuses:find(function(s: any): boolean
			return s.effect.dynamic
		end)
		if entry ~= nil then
			return entry
		end
	end

	local entry = Pools.obtain(StatusEntry, StatusEntry.new)
	entry:set(StatusEffects.dynamic, math.huge)
	entity.statuses:add(entry)
	entity.applied:set(StatusEffects.dynamic.id)
	entry.effect:applied(entity, entry.time, false)
	return entry
end

-- Uses a dynamic status effect to override speed (in tiles/second).
function StatusComp.statusSpeed(entity: any, speed: number)
	--type.speed should never be 0
	entity:applyDynamicStatus().speedMultiplier = f32(speed / f32(f32(entity.type.speed * 60) / vars().tilesize))
end

-- Uses a dynamic status effect to change damage.
function StatusComp.statusDamageMultiplier(entity: any, damageMultiplier: number)
	entity:applyDynamicStatus().damageMultiplier = damageMultiplier
end

-- Uses a dynamic status effect to change reload.
function StatusComp.statusReloadMultiplier(entity: any, reloadMultiplier: number)
	entity:applyDynamicStatus().reloadMultiplier = reloadMultiplier
end

-- Uses a dynamic status effect to override max health.
function StatusComp.statusMaxHealth(entity: any, health: number)
	--maxHealth should never be zero
	entity:applyDynamicStatus().healthMultiplier = f32(health / entity.maxHealth)
end

-- Uses a dynamic status effect to override build speed.
function StatusComp.statusBuildSpeed(entity: any, buildSpeed: number)
	--build speed should never be zero
	entity:applyDynamicStatus().buildSpeedMultiplier = f32(buildSpeed / entity.type.buildSpeed)
end

-- Uses a dynamic status effect to override drag.
function StatusComp.statusDrag(entity: any, drag: number)
	--prevent divide by 0 (drag can be zero, if someone makes a broken unit)
	entity:applyDynamicStatus().dragMultiplier = if entity.type.drag == 0 then 0 else f32(drag / entity.type.drag)
end

-- Uses a dynamic status effect to override armor.
function StatusComp.statusArmor(entity: any, armor: number)
	entity:applyDynamicStatus().armorOverride = armor
end

function StatusComp.isGrounded(_entity: any): boolean
	error("StatusComp: isGrounded is abstract", 2)
end

function StatusComp.update(entity: any)
	if entity:isGrounded() and not entity.type.hovering then
		--apply effect
		local floor = entity:floorOn()
		-- apply does nothing with none, which nearly all floors have
		if floor.status ~= StatusEffects.none then
			entity:apply(floor.status, floor.statusDuration)
		end
	end

	local applied = entity.applied
	applied:clear()
	entity.armorOverride = -1
	entity.speedMultiplier = 1
	entity.damageMultiplier = 1
	entity.healthMultiplier = 1
	entity.reloadMultiplier = 1
	entity.buildSpeedMultiplier = 1
	entity.dragMultiplier = 1
	entity.disarmed = false

	local statuses = entity.statuses
	if statuses:isEmpty() then
		return
	end

	local index = 0

	while index < statuses.size do
		local entry = statuses:get(index)
		index += 1

		entry.time = Num.max(f32(entry.time - Time.delta), 0)

		local effect = entry.effect
		if effect == nil or (entry.time <= 0 and not effect.permanent) then
			if effect ~= nil then
				effect:onRemoved(entity)
			end

			Pools.free(entry)
			index -= 1
			statuses:removeInt(index)
		else
			applied:set(effect.id)

			--TODO this is very ugly...
			local from: any = if effect.dynamic then entry else effect
			entity.speedMultiplier = f32(entity.speedMultiplier * from.speedMultiplier)
			entity.healthMultiplier = f32(entity.healthMultiplier * from.healthMultiplier)
			entity.damageMultiplier = f32(entity.damageMultiplier * from.damageMultiplier)
			entity.reloadMultiplier = f32(entity.reloadMultiplier * from.reloadMultiplier)
			entity.buildSpeedMultiplier = f32(entity.buildSpeedMultiplier * from.buildSpeedMultiplier)
			entity.dragMultiplier = f32(entity.dragMultiplier * from.dragMultiplier)
			--armor is a special case; many units have it set it to 0, so an override at values >= 0 is used
			if effect.dynamic and entry.armorOverride >= 0 then
				entity.armorOverride = entry.armorOverride
			end

			if effect.disarm then
				entity.disarmed = true
			end

			effect:update(entity, entry)
		end
	end
end

function StatusComp.statusBits(entity: any): Bits.Bits
	return entity.applied
end

function StatusComp.draw(entity: any)
	for _, e in entity.statuses do
		e.effect:draw(entity, e.time)
	end
end

function StatusComp.hasEffect(entity: any, effect: any): boolean
	return entity.applied:get(effect.id)
end

return StatusComp
