--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/ShieldRegenFieldAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the constructors are one new; sounds are nil until there are some.

-- Periodically adds shield to allies in range, up to a cap.
--
-- The translation: ShieldRegenFieldAbility(amount, max, reload, range) and the package-private
-- ShieldRegenFieldAbility() are new(amount?, max?, reload?, range?). sound (Sounds.shieldWave) isn't
-- ported (LICENSES.md): the field stays nil, which the content check skips.
local Ability = require("./Ability")
local Core = require("../../arc/Core")
local Fx = require("../../content/Fx")
local Mathf = require("../../arc/math/Mathf")
local Needs = require("../units/Needs")
local Num = require("../../java/Num")
local Strings = require("../../arc/util/Strings")
local Time = require("../../arc/util/Time")
local Vars = require("../../Vars")

local f32 = Num.f32

local ShieldRegenFieldAbility = setmetatable({}, Ability)
ShieldRegenFieldAbility.__index = ShieldRegenFieldAbility

export type ShieldRegenFieldAbility = any

function ShieldRegenFieldAbility.construct(
	self: ShieldRegenFieldAbility,
	amount: number?,
	max: number?,
	reload: number?,
	range: number?
)
	Ability.construct(self)
	self.amount = 1
	self.max = 100
	self.reload = 100
	self.range = 60
	self.applyEffect = Fx.shieldApply
	self.activeEffect = Fx.shieldWave
	self.sound = nil
	self.soundVolume = f32(0.7)
	self.parentizeEffects = false

	self.timer = 0
	self.applied = false

	-- The constructor's body.
	if amount ~= nil then
		self.amount = f32(amount)
		self.max = f32(max :: number)
		self.reload = f32(reload :: number)
		self.range = f32(range :: number)
	end
end

function ShieldRegenFieldAbility.new(
	amount: number?,
	max: number?,
	reload: number?,
	range: number?
): ShieldRegenFieldAbility
	local self = setmetatable({}, ShieldRegenFieldAbility)
	ShieldRegenFieldAbility.construct(self, amount, max, reload, range)
	return self
end

function ShieldRegenFieldAbility.addStats(self: ShieldRegenFieldAbility, t: any)
	Ability.addStats(self, t)
	t:add(Core.bundle:format("bullet.range", { Strings.autoFixed(f32(self.range / Vars.tilesize), 2) }))
	t:row()
	t:add(self:abilityStat("firingrate", { Strings.autoFixed(f32(60 / self.reload), 2) }))
	t:row()
	t:add(
		self:abilityStat("pulseregen", { Strings.autoFixed(self.amount, 2) })
			.. "[lightgray] ~ []"
			.. self:abilityStat("regen", { Strings.autoFixed(f32(f32(self.amount * 60) / self.reload), 2) })
	)
	t:row()
	t:add(self:abilityStat("shield", { Strings.autoFixed(self.max, 2) }))
end

function ShieldRegenFieldAbility.update(self: ShieldRegenFieldAbility, unit: any)
	self.timer = f32(self.timer + Time.delta)

	if self.timer >= self.reload then
		self.applied = false

		Needs.Units.nearby(unit.team, unit.x, unit.y, self.range, function(other: any)
			if other.shield < self.max then
				other.shield = Num.min(f32(other.shield + self.amount), self.max)
				other.shieldAlpha = 1
				self.applyEffect:at(
					other.x,
					other.y,
					0,
					other.type:getShieldColor(other),
					if self.parentizeEffects then other else nil
				)
				self.applied = true
			end
		end)

		if self.applied then
			self.activeEffect:at(unit.x, unit.y, unit.type:getShieldColor(unit))
			local pitch = f32(1 + Mathf.range(f32(0.1)))
			if self.sound ~= nil then
				self.sound:at(unit, pitch, self.soundVolume)
			end
		end

		self.timer = 0
	end
end

function ShieldRegenFieldAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ShieldRegenFieldAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ShieldRegenFieldAbility
