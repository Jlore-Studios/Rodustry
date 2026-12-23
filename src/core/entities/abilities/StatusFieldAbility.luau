--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/StatusFieldAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the constructors are one new.

-- Periodically applies a status effect to allies in range.
--
-- The translation: StatusFieldAbility(effect, duration, reload, range) and the package-private
-- StatusFieldAbility() are new(effect?, duration?, reload?, range?).
local Ability = require("./Ability")
local Angles = require("../../arc/math/Angles")
local Core = require("../../arc/Core")
local Fx = require("../../content/Fx")
local Needs = require("../units/Needs")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local Strings = require("../../arc/util/Strings")
local Time = require("../../arc/util/Time")
local Vars = require("../../Vars")

local f32 = Num.f32

local StatusFieldAbility = setmetatable({}, Ability)
StatusFieldAbility.__index = StatusFieldAbility

export type StatusFieldAbility = any

function StatusFieldAbility.construct(
	self: StatusFieldAbility,
	effect: any?,
	duration: number?,
	reload: number?,
	range: number?
)
	Ability.construct(self)
	self.effect = nil
	self.duration = 60
	self.reload = 100
	self.range = 20
	self.onShoot = false
	self.applyEffect = Fx.none
	self.activeEffect = Fx.overdriveWave
	self.effectX = 0
	self.effectY = 0
	self.parentizeEffects = false
	self.effectSizeParam = true
	self.color = Pal.accent

	self.timer = 0

	-- The constructor's body.
	if effect ~= nil then
		self.duration = f32(duration :: number)
		self.reload = f32(reload :: number)
		self.range = f32(range :: number)
		self.effect = effect
	end
end

function StatusFieldAbility.new(effect: any?, duration: number?, reload: number?, range: number?): StatusFieldAbility
	local self = setmetatable({}, StatusFieldAbility)
	StatusFieldAbility.construct(self, effect, duration, reload, range)
	return self
end

function StatusFieldAbility.addStats(self: StatusFieldAbility, t: any)
	Ability.addStats(self, t)
	t:add(Core.bundle:format("bullet.range", { Strings.autoFixed(f32(self.range / Vars.tilesize), 2) }))
	t:row()
	t:add(self:abilityStat("firingrate", { Strings.autoFixed(f32(60 / self.reload), 2) }))
	t:row()
	t:add((if self.effect:hasEmoji() then self.effect:emoji() else "") .. "[stat]" .. self.effect.localizedName)
end

function StatusFieldAbility.update(self: StatusFieldAbility, unit: any)
	self.timer = f32(self.timer + Time.delta)

	if self.timer >= self.reload and (not self.onShoot or unit.isShooting) then
		Needs.Units.nearby(unit.team, unit.x, unit.y, self.range, function(other: any)
			other:apply(self.effect, self.duration)
			self.applyEffect:at(other, self.parentizeEffects)
		end)

		local x = f32(unit.x + Angles.trnsx(unit.rotation, self.effectY, self.effectX))
		local y = f32(unit.y + Angles.trnsy(unit.rotation, self.effectY, self.effectX))
		self.activeEffect:at(
			x,
			y,
			if self.effectSizeParam then self.range else unit.rotation,
			self.color,
			if self.parentizeEffects then unit else nil
		)

		self.timer = 0
	end
end

function StatusFieldAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == StatusFieldAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return StatusFieldAbility
