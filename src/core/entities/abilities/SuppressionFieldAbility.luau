--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/SuppressionFieldAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: translated to Luau.

-- Periodically suppresses enemy building repair in range, with an orbiting particle orb.
--
-- The translation: particleInterp is upstream's lambda as a function (CLAUDE.md, rule 3). The protected
-- static rand (a new Rand draw reseed) is the rand field, seeded as Rand.new() seeds it here; only draw
-- reads it.
local Ability = require("./Ability")
local Angles = require("../../arc/math/Angles")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local Fill = require("../../arc/graphics/g2d/Fill")
local Interp = require("../../arc/math/Interp")
local Layer = require("../../graphics/Layer")
local Lines = require("../../arc/graphics/g2d/Lines")
local Mathf = require("../../arc/math/Mathf")
local Needs = require("../units/Needs")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local Pal = require("../../graphics/Pal")
local Rand = require("../../arc/math/Rand")
local Strings = require("../../arc/util/Strings")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local Vars = require("../../Vars")

local f32 = Num.f32

local SuppressionFieldAbility = setmetatable({}, Ability)
SuppressionFieldAbility.__index = SuppressionFieldAbility

export type SuppressionFieldAbility = any

SuppressionFieldAbility.rand = Rand.new()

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

function SuppressionFieldAbility.addStats(self: SuppressionFieldAbility, t: any)
	Ability.addStats(self, t)
	t:add(Core.bundle:format("bullet.range", { Strings.autoFixed(f32(self.range / Vars.tilesize), 2) }))
	t:row()
	t:add(self:abilityStat("duration", { Strings.autoFixed(f32(self.reload / 60), 2) }))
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

function SuppressionFieldAbility.draw(self: SuppressionFieldAbility, unit: any)
	Draw.z(self.layer)

	local rad = f32(self.orbRadius + Mathf.absin(self.orbSinScl, self.orbSinMag))
	Tmp.v1:set(self.x, self.y):rotate(f32(unit.rotation - 90)):add(unit)
	local rx, ry = Tmp.v1.x, Tmp.v1.y

	local base = f32(Time.time / self.particleLife)
	local rand = SuppressionFieldAbility.rand
	rand:setSeed(Num.int32(unit.id + Obj.hashCode(self)))
	Draw.color(self.particleColor)
	for _ = 1, self.particles do
		local fin = f32(rand:random(1) + base) % 1
		local fout = f32(1 - fin)
		local spin = f32(f32(Time.time / self.rotateScl) + unit.rotation)
		local angle = f32(rand:random(360) + math.fmod(spin, 360))
		local len = f32(self.particleLen * f32(self.particleInterp(fout)))
		Fill.circle(
			f32(rx + Angles.trnsx(angle, len)),
			f32(ry + Angles.trnsy(angle, len)),
			f32(self.particleSize * Mathf.slope(fin))
		)
	end

	Lines.stroke(2)

	Draw.color(self.color)
	Lines.circle(rx, ry, rad)

	Draw.color(self.color)
	Fill.circle(rx, ry, f32(rad * self.orbMidScl))

	Draw.reset()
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
