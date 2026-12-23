--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/StatusEffect.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: all but the visual effects a client shows and the icons.

-- A status effect a unit can have: burning, wet, the boss's. Two effects react when one is applied over the other:
-- an opposite cuts the time of the one it meets, and an affinity runs its own reaction.
--
-- The translation:
--   - init() and Java's init(Runnable) are one method: with an argument, nil or not, it sets the block init() runs.
--   - draw(unit, time) and draw(unit) are one method, draw(unit, time?), and both do nothing, as upstream's do.
--   - opposite(StatusEffect...) takes a Luau array: opposite({ wet, freezing }).
--   - A TransitionHandler is a function (unit, current, duration): Java's handle(unit, current, time).
--
-- Partial (port/status.json), each missing path erroring "not yet ported": update's random visual effect, which only a
-- client shows (it reads Vars.player and the fog), and createIcons (rendering). applied's effect goes through
-- Effect.at, which does nothing on a headless server and errors on a client until effects are ported. Stats: setStats' reaction and transition-damage lines format Stat.damage's
-- bundle text, so they error there, as a drill's booster line does.
local Color = require("../arc/graphics/Color")
local ContentType = require("../ctype/ContentType")
local Fx = require("../content/Fx")
local Num = require("../java/Num")
local ObjectMap = require("../arc/struct/ObjectMap")
local ObjectSet = require("../arc/struct/ObjectSet")
local Stat = require("../world/meta/Stat")
local StatUnit = require("../world/meta/StatUnit")
local Time = require("../arc/util/Time")
local UnlockableContent = require("../ctype/UnlockableContent")

local f32 = Num.f32

local StatusEffect = setmetatable({}, UnlockableContent)
StatusEffect.__index = StatusEffect

export type StatusEffect = any

-- Called when transitioning between two status effects: the unit, its entry for the current effect, and the applied
-- effect's time.
export type TransitionHandler = (unit: any, current: any, duration: number) -> ()

local function notPorted(what: string): never
	error(`StatusEffect: not yet ported ({what})`, 3)
end

function StatusEffect.construct(self: StatusEffect, name: string)
	UnlockableContent.construct(self, name)
	-- Damage dealt by the unit with the effect.
	self.damageMultiplier = 1
	-- Unit health multiplier.
	self.healthMultiplier = 1
	-- Unit speed multiplier.
	self.speedMultiplier = 1
	-- Unit reload multiplier.
	self.reloadMultiplier = 1
	-- Unit build speed multiplier.
	self.buildSpeedMultiplier = 1
	-- Unit drag multiplier.
	self.dragMultiplier = 1
	-- Damage dealt upon transition to an affinity.
	self.transitionDamage = 0
	-- Unit weapon(s) disabled.
	self.disarm = false
	-- Damage per frame.
	self.damage = 0
	-- Spacing (in ticks) between interval damage. <=0 to disable.
	self.intervalDamageTime = 0
	-- Damage dealt by interval damage.
	self.intervalDamage = 0
	-- If true, interval damage is armor piercing.
	self.intervalDamagePierce = false
	-- Chance of visual effect(s) appearing.
	self.effectChance = f32(0.15)
	-- Should the effect be given a parent.
	self.parentizeEffect = false
	-- If true, the effect never disappears.
	self.permanent = false
	-- If true, this effect will only react with other effects and cannot be applied.
	self.reactive = false
	-- Special flag for the dynamic effect type with custom stats - do not use.
	self.dynamic = false
	-- Whether to show this effect in the database.
	self.show = true
	-- Tint color of effect.
	self.color = Color.white:cpy()
	-- Effect that happens randomly on top of the affected unit.
	self.effect = Fx.none
	-- Effect that is displayed once when applied to a unit.
	self.applyEffect = Fx.none
	-- Whether the apply effect should display even if effect is already on the unit.
	self.applyExtend = false
	-- Tint color of apply effect.
	self.applyColor = Color.white:cpy()
	-- Should the apply effect be given a parent.
	self.parentizeApplyEffect = false
	-- Affinity & opposite values for stat displays.
	self.affinities = ObjectSet.new()
	self.opposites = ObjectSet.new()
	-- Set to false to disable outline generation.
	self.outline = true
	-- Transition handler map.
	self.transitions = ObjectMap.new()
	-- Called on init.
	self.initblock = function() end

	-- The constructor's body.
	self.allDatabaseTabs = true
end

function StatusEffect.new(name: string): StatusEffect
	local self = setmetatable({}, StatusEffect)
	StatusEffect.construct(self, name)
	return self
end

-- init(), and init(run), which sets the block init() runs.
function StatusEffect.init(self: StatusEffect, ...: (() -> ())?)
	if select("#", ...) > 0 then
		local run: (() -> ())? = ...
		self.initblock = run
		return
	end
	UnlockableContent.init(self)
	if self.initblock ~= nil then
		self.initblock()
	end
end

function StatusEffect.isHidden(self: StatusEffect): boolean
	return self.localizedName == self.name or not self.show
end

-- Vars needs the content loader, which needs this class (ContentData's MODULES), so it is required on first use,
-- as CellLiquid's is.
local varsModule: any = nil
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../Vars")
	end
	return varsModule
end

function StatusEffect.setStats(self: StatusEffect)
	if self.damageMultiplier ~= 1 then
		self.stats:addMultModifier(Stat.damageMultiplier, self.damageMultiplier)
	end
	if self.healthMultiplier ~= 1 then
		self.stats:addMultModifier(Stat.healthMultiplier, self.healthMultiplier)
	end
	if self.speedMultiplier ~= 1 then
		self.stats:addMultModifier(Stat.speedMultiplier, self.speedMultiplier)
	end
	if self.reloadMultiplier ~= 1 then
		self.stats:addMultModifier(Stat.reloadMultiplier, self.reloadMultiplier)
	end
	if self.buildSpeedMultiplier ~= 1 then
		self.stats:addMultModifier(Stat.buildSpeedMultiplier, self.buildSpeedMultiplier)
	end
	if self.damage > 0 then
		self.stats:add(Stat.damage, f32(self.damage * 60), StatUnit.perSecond)
	end
	if self.damage < 0 then
		self.stats:add(Stat.healing, f32(-self.damage * 60), StatUnit.perSecond)
	end

	if self.intervalDamageTime > 0 and self.intervalDamage > 0 then
		self.stats:add(Stat.damage, self.intervalDamage)
		self.stats:add(Stat.frequency, f32(60 / self.intervalDamageTime), StatUnit.perSecond)
	end

	local reacts = false

	for _, e in self.opposites:toSeq():sort() do
		self.stats:add(Stat.opposites, e:emoji() .. e:toString())
	end

	if self.reactive then
		local other = vars().content:statusEffects():find(function(f: any): boolean
			return f.affinities:contains(self)
		end)
		if other ~= nil and other.transitionDamage > 0 then
			self.stats:add(
				Stat.reactive,
				other:emoji()
					.. other:toString()
					.. " / [accent]"
					.. Num.toInt(other.transitionDamage)
					.. "[lightgray] "
					.. Stat.damage:localized()
			)
			reacts = true
		end
	end

	-- don't list affinities *and* reactions, as that would be redundant
	if not reacts then
		for _, e in self.affinities:toSeq():sort() do
			self.stats:add(Stat.affinities, e:emoji() .. e:toString())
		end

		if self.affinities.size > 0 and self.transitionDamage ~= 0 then
			self.stats:add(
				Stat.affinities,
				"/ [accent]" .. Num.toInt(self.transitionDamage) .. " " .. Stat.damage:localized()
			)
		end
	end
end

function StatusEffect.showUnlock(_self: StatusEffect): boolean
	return false
end

-- Runs every tick on the affected unit while time is greater than 0.
function StatusEffect.update(self: StatusEffect, unit: any, entry: any)
	if self.damage > 0 then
		unit:damageContinuousPierce(self.damage)
	elseif self.damage < 0 then --heal unit
		unit:heal(f32(f32(-1 * self.damage) * Time.delta))
	end

	if self.intervalDamageTime > 0 then
		entry.damageTime = f32(entry.damageTime + Time.delta)
		if entry.damageTime >= self.intervalDamageTime then
			-- Java's float %, exact on doubles that hold floats; neither side is negative
			entry.damageTime = entry.damageTime % self.intervalDamageTime
			if self.intervalDamagePierce then
				unit:damagePierce(self.intervalDamage)
			else
				unit:damage(self.intervalDamage)
			end
		end
	end

	if not vars().headless and self.effect ~= Fx.none then
		-- A client draws the effect at random around the unit, unless fog hides the unit from the player.
		notPorted("a client's status effects")
	end
end

-- Called when status effect is removed.
function StatusEffect.onRemoved(_self: StatusEffect, _unit: any) end

function StatusEffect.trans(self: StatusEffect, effect: StatusEffect, handler: TransitionHandler)
	self.transitions:put(effect, handler)
end

function StatusEffect.affinity(self: StatusEffect, effect: StatusEffect, handler: TransitionHandler)
	self.affinities:add(effect)
	effect.affinities:add(self)
	self:trans(effect, handler)
end

function StatusEffect.opposite(self: StatusEffect, effect: { StatusEffect })
	for _, other in effect do
		self:handleOpposite(other)
		other:handleOpposite(self)
	end
end

function StatusEffect.handleOpposite(self: StatusEffect, other: StatusEffect)
	self.opposites:add(other)
	self:trans(other, function(_unit: any, result: any, duration: number)
		result.time = f32(result.time - f32(duration * 0.5))
		if result.time <= 0 then
			result.time = duration
			result.effect = other
		end
	end)
end

-- draw(unit, time), which upstream keeps for backwards compatibility, and draw(unit): both do nothing.
function StatusEffect.draw(_self: StatusEffect, _unit: any, _duration: number?) end

function StatusEffect.reactsWith(self: StatusEffect, effect: StatusEffect): boolean
	return self.transitions:containsKey(effect)
end

-- Called when transitioning between two status effects. to is the state to transition to, duration the applied
-- status effect's time. Returns whether a reaction occurred.
function StatusEffect.applyTransition(
	self: StatusEffect,
	unit: any,
	to: StatusEffect,
	entry: any,
	duration: number
): boolean
	local handler = self.transitions:get(to)
	if handler ~= nil then
		handler(unit, entry, duration)
		return true
	end
	return false
end

function StatusEffect.applied(self: StatusEffect, unit: any, _duration: number, extend: boolean)
	if not extend or self.applyExtend then
		self.applyEffect:at(unit.x, unit.y, 0, self.applyColor, if self.parentizeApplyEffect then unit else nil)
	end
end

function StatusEffect.createIcons(_self: StatusEffect, _packer: any)
	notPorted("rendering")
end

function StatusEffect.toString(self: StatusEffect): string
	return self.localizedName
end

function StatusEffect.getContentType(_self: StatusEffect): any
	return ContentType.status
end

function StatusEffect.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == StatusEffect then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return StatusEffect
