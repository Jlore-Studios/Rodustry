--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/RepairFieldAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the constructors are one new, and a client may say who is near (nearby).

-- Periodically heals damaged allies in range, optionally waiting until the heal is worth it (smartHeal).
--
-- The translation: RepairFieldAbility(), (amount, reload, range) and (amount, reload, range, healPercent)
-- are new(amount?, reload?, range?, healPercent?). The protected static scratch
-- list is the targets field.
local Ability = require("./Ability")
local Core = require("../../arc/Core")
local Fx = require("../../content/Fx")
local Mathf = require("../../arc/math/Mathf")
local Needs = require("../units/Needs")
local Seq = require("../../arc/struct/Seq")
local Sounds = require("../../gen/Sounds")
local Strings = require("../../arc/util/Strings")
local Time = require("../../arc/util/Time")
local Vars = require("../../Vars")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local RepairFieldAbility = setmetatable({}, Ability)
RepairFieldAbility.__index = RepairFieldAbility

export type RepairFieldAbility = any

-- a high capacity is needed to account for t1 spam in custom gamemodes, but set too high it becomes expensive
RepairFieldAbility.targets = Seq.new(50)

-- Not upstream's: what goes through a team's units around a place in place of Units.nearby, or nil. It may leave out those that aren't damaged,
-- and is told how many a field takes at most, of whom it is told first.
-- src/view/UnitSteps sets it while a client updates its units.
RepairFieldAbility.nearby = nil :: any

function RepairFieldAbility.construct(
	self: RepairFieldAbility,
	amount: number?,
	reload: number?,
	range: number?,
	healPercent: number?
)
	Ability.construct(self)
	self.amount = 1
	self.reload = 100
	self.range = 60
	self.healPercent = 0
	self.healEffect = Fx.heal
	self.activeEffect = Fx.healWaveDynamic
	self.sound = Sounds.healWave
	self.soundVolume = f32(0.5)
	self.parentizeEffects = false
	-- Multiplies healing to units of the same type by this amount.
	self.sameTypeHealMult = 1
	-- Maximum number of units healed.
	self.maxTargets = -1

	-- If true, this ability will consider missing hp, number of targets, cooldowns...etc.
	self.smartHeal = false
	-- If a damaged unit health % is lower than this heal it as soon as possible. Values close to 1 will likely waste healing potential.
	self.smartHealPercent = 0
	-- A multiplier on potential healing efficiency. High values -> efficient aoe healing. Low values -> efficient single target healing.
	self.smartHealStrength = 1
	-- If all damaged units havent been hurt for at least this amount of time, force healing them, regardless of thresholds.
	self.smartDowntime = 480
	-- How often to check for healing when at least 1 damaged unit is found.
	self.smartInterval = 20
	-- Random initial reload multiplier to check for damaged units. Useful for desyncing healer timers once.
	self.randDesync = -1

	self.healTimer = 0
	self.downTimer = 0
	self.healthMissing = 0
	self.sumMaxHealth = 0
	self.sumTypeMult = 0
	self.healthChange = 0
	self.hasHealed = false
	self.healNow = false

	-- The constructors' bodies.
	if amount ~= nil then
		self.amount = f32(amount)
		self.reload = f32(reload :: number)
		self.range = f32(range :: number)
		if healPercent ~= nil then
			self.healPercent = f32(healPercent)
		end
	end
end

function RepairFieldAbility.new(
	amount: number?,
	reload: number?,
	range: number?,
	healPercent: number?
): RepairFieldAbility
	local self = setmetatable({}, RepairFieldAbility)
	RepairFieldAbility.construct(self, amount, reload, range, healPercent)
	return self
end

function RepairFieldAbility.addStats(self: RepairFieldAbility, t: any)
	Ability.addStats(self, t)
	t:add(Core.bundle:format("bullet.range", { Strings.autoFixed(f32(self.range / Vars.tilesize), 2) }))
	t:row()
	t:add(self:abilityStat("firingrate", { Strings.autoFixed(f32(60 / self.reload), 2) }))
	t:row()
	if self.amount > 0 then
		t:add(
			Core.bundle:format("bullet.healamount", { Strings.autoFixed(self.amount, 2) })
				.. "[lightgray] ~ []"
				.. self:abilityStat("repairspeed", { Strings.autoFixed(f32(f32(self.amount * 60) / self.reload), 2) })
		)
		t:row()
	end
	if self.healPercent > 0 then
		t:row()
		t:add(
			Core.bundle:format("bullet.healpercent", { Strings.autoFixed(self.healPercent, 2) })
				.. "[lightgray] ~ []"
				.. self:abilityStat(
					"repairspeed",
					{ Strings.autoFixed(f32(f32(self.healPercent * 60) / self.reload), 2) .. "%" }
				)
		)
	end
	if self.sameTypeHealMult ~= 1 then
		t:row()
		t:add(self:abilityStat("sametypehealmultiplier", {
			(if self.sameTypeHealMult < 1 then "[negstat]" else "")
				.. Strings.autoFixed(f32(self.sameTypeHealMult * 100), 2),
		}))
	end
	if self.maxTargets > 0 then
		t:row()
		t:add(self:abilityStat("maxtargets", { self.maxTargets }))
	end
end

function RepairFieldAbility.update(self: RepairFieldAbility, unit: any)
	self.healTimer = f32(self.healTimer + Time.delta)
	self.downTimer = if self.smartHeal
			and self.healthChange >= self.healthMissing
			and self.healthMissing > 0
		then f32(self.downTimer + Time.delta)
		else 0

	if self.healTimer >= self.reload then
		local targets = RepairFieldAbility.targets
		targets:clear()
		self.hasHealed = false
		self.healNow = false
		self.healthChange = self.healthMissing
		self.healthMissing = 0
		self.sumMaxHealth = 0
		self.sumTypeMult = 0

		local limitTargets = self.maxTargets >= 0
		local healPercentMult = f32(self.healPercent / 100)

		local function look(other: any)
			-- check for 2 more targets just in case
			if limitTargets and targets.size >= self.maxTargets + 2 then
				return
			end

			if other:damaged() then
				targets:add(other)
				if self.smartHeal then
					local maxHealth = other.maxHealth
					self.healthMissing = f32(self.healthMissing + f32(maxHealth - other.health))
					self.sumMaxHealth = f32(self.sumMaxHealth + maxHealth)
					self.sumTypeMult =
						f32(self.sumTypeMult + (if unit.type == other.type then self.sameTypeHealMult else 1))
					if other:healthf() < self.smartHealPercent then
						self.healNow = true
					end
				end
			end
		end
		local nearby = RepairFieldAbility.nearby
		if nearby ~= nil then
			nearby(unit.team, unit.x, unit.y, self.range, look, if limitTargets then self.maxTargets + 2 else math.huge)
		else
			Needs.Units.nearby(unit.team, unit.x, unit.y, self.range, look)
		end
		local targetCount = targets.size

		-- mixed approach, care both about groups and single low hp units
		local ratio =
			f32(self.amount + f32(f32(healPercentMult * self.sumMaxHealth) * f32(self.sumTypeMult / targetCount)))
		local perTarget = f32(self.healthMissing / (if limitTargets then self.maxTargets else targetCount))
		local requiredHeals = f32(
			f32(f32(f32(self.healthMissing * f32(0.7)) + f32(perTarget * f32(0.3))) / self.smartHealStrength) / ratio
		)

		if requiredHeals >= 1 or not self.smartHeal or self.healNow or self.downTimer >= self.smartDowntime then
			-- sort closest if number of targets is limited
			if limitTargets then
				local isSameType = self.sameTypeHealMult < 1
				targets:sortFloatf(function(u: any): number
					return f32(u:dst2(unit.x, unit.y) + (if isSameType and u.type == unit.type then 6400 else 0))
				end)
			end

			local len = if limitTargets then math.min(targetCount, self.maxTargets) else targetCount
			for i = 0, len - 1 do
				local other = targets:get(i)
				if other:damaged() then
					local maxHealth = other.maxHealth
					local healMult = if unit.type == other.type then self.sameTypeHealMult else 1
					other:heal(f32(f32(self.amount + f32(healPercentMult * maxHealth)) * healMult))
					self.healEffect:at(other, self.parentizeEffects)
					self.hasHealed = true
				end
			end
			if self.hasHealed then
				self.healTimer = 0
				self.activeEffect:at(unit, self.range)
				self.sound:at(unit, f32(1 + Mathf.range(f32(0.1))), self.soundVolume)
			end

			-- increase how often this checks if there are damaged units but still below the healing threshold
		elseif self.smartHeal and targetCount > 0 then
			self.healTimer = if self.reload >= f32(2 * self.smartInterval)
				then f32(self.reload - self.smartInterval)
				else self.smartInterval
		elseif self.randDesync > 0 then
			self.healTimer = f32(Mathf.random(self.randDesync) * self.reload)
		else
			self.healTimer = 0
		end
	end
end

function RepairFieldAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == RepairFieldAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return RepairFieldAbility
