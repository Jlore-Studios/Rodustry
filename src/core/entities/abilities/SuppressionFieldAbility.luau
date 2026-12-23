--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/SuppressionFieldAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: all but drawing and stats.

-- Periodically suppresses enemy building repair in range, with an orbiting particle orb.
--
-- The translation: particleInterp is upstream's lambda as a function (CLAUDE.md, rule 3). The protected
-- static rand (a new Rand draw reseed) is the rand field, seeded as Rand.new() seeds it here; only draw
-- reads it.
--
-- Damage is another lane's, and errors until it lands (entities/units/Needs).
--
-- Partial (port/status.json), each missing path erroring "not yet ported": draw (rendering)
-- and addStats (Ability's, which errors the same way).
local Ability = require("./Ability")
local Interp = require("../../arc/math/Interp")
local Layer = require("../../graphics/Layer")
local Needs = require("../units/Needs")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local Rand = require("../../arc/math/Rand")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")

local f32 = Num.f32

local SuppressionFieldAbility = setmetatable({}, Ability)
SuppressionFieldAbility.__index = SuppressionFieldAbility

export type SuppressionFieldAbility = any

SuppressionFieldAbility.rand = Rand.new()

local function notPorted(what: string): never
	error(`SuppressionFieldAbility: not yet ported ({what})`, 3)
end

function SuppressionFieldAbility.construct(self: SuppressionFieldAbility)
	Ability.construct(self)
	self.reload = 90
	self.maxDelay = 90
	self.range = 200

	self.orbRadius = f32(4.1)
	self.orbMidScl = f32(0.33)
	self.orbSinScl = 8
	self.orbSinMag = 1
	self.color = Pal.suppress
	self.layer = Layer.effect

	self.x = 0
	self.y = 0
	self.particles = 15
	self.particleSize = 4
	self.particleLen = 7
	self.rotateScl = 3
	self.particleLife = 110
	self.active = true
	self.particleInterp = function(f: number): number
		return Interp.circleOut(Interp.slope(f))
	end
	self.particleColor = Pal.sap:cpy()
	self.effectColor = Pal.sapBullet

	self.applyParticleChance = 13

	self.timer = 0
end

function SuppressionFieldAbility.new(): SuppressionFieldAbility
	local self = setmetatable({}, SuppressionFieldAbility)
	SuppressionFieldAbility.construct(self)
	return self
end

function SuppressionFieldAbility.init(self: SuppressionFieldAbility, _type: any)
	if not self.active then
		self.display = false
	end
end

function SuppressionFieldAbility.update(self: SuppressionFieldAbility, unit: any)
	if not self.active then
		return
	end

	self.timer = f32(self.timer + Time.delta)
	if self.timer >= self.maxDelay then
		Tmp.v1:set(self.x, self.y):rotate(f32(unit.rotation - 90)):add(unit)
		Needs.Damage.applySuppression(
			unit.team,
			Tmp.v1.x,
			Tmp.v1.y,
			self.range,
			self.reload,
			self.maxDelay,
			self.applyParticleChance,
			unit,
			self.effectColor
		)
		self.timer = 0
	end
end

function SuppressionFieldAbility.draw(_self: SuppressionFieldAbility, _unit: any)
	notPorted("rendering")
end

function SuppressionFieldAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == SuppressionFieldAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return SuppressionFieldAbility
