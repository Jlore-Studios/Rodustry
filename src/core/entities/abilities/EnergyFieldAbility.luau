--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/EnergyFieldAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: sounds are nil until there are some.

-- Periodically zaps or heals everything in range with chain lightning.
--
-- The translation: EnergyFieldAbility(damage, reload, range) and the package-private EnergyFieldAbility()
-- are new(damage?, reload?, range?). shootSound (Sounds.shootEnergyField) isn't ported (LICENSES.md): the
-- field stays nil, which the content check skips. status (StatusEffects.electrified) and the Fx effects are
-- the holders' fields, nil until the content build sets them, as BulletType's status is.
--
-- A building's damage(Team, float) is damageTeam.
local Ability = require("./Ability")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local Drawf = require("../../graphics/Drawf")
local Fill = require("../../arc/graphics/g2d/Fill")
local Fx = require("../../content/Fx")
local Layer = require("../../graphics/Layer")
local Lines = require("../../arc/graphics/g2d/Lines")
local Mathf = require("../../arc/math/Mathf")
local Needs = require("../units/Needs")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local Rules = require("../../game/Rules")
local Seq = require("../../arc/struct/Seq")
local StatusEffects = require("../../content/StatusEffects")
local StatValues = require("../../world/meta/StatValues")
local Strings = require("../../arc/util/Strings")
local Team = require("../../game/Team")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local Vars = require("../../Vars")

local f32 = Num.f32

local EnergyFieldAbility = setmetatable({}, Ability)
EnergyFieldAbility.__index = EnergyFieldAbility

export type EnergyFieldAbility = any

-- Upstream's private static scratch list for update.
EnergyFieldAbility.all = Seq.new()

function EnergyFieldAbility.construct(self: EnergyFieldAbility, damage: number?, reload: number?, range: number?)
	Ability.construct(self)
	self.damage = 1
	self.reload = 100
	self.range = 60
	self.healEffect = Fx.heal
	self.hitEffect = Fx.hitLaserBlast
	self.damageEffect = Fx.chainLightning
	self.status = StatusEffects.electrified
	self.shootSound = nil
	self.statusDuration = 360
	self.x = 0
	self.y = 0
	self.targetGround = true
	self.targetAir = true
	self.hitBuildings = true
	self.hitUnits = true
	self.maxTargets = 25
	self.healPercent = 3
	-- Multiplies healing to units of the same type by this amount.
	self.sameTypeHealMult = 1
	self.displayHeal = true

	self.layer = f32(Layer.bullet - f32(0.001))
	self.blinkScl = 20
	self.blinkSize = f32(0.1)
	self.effectRadius = 5
	self.sectorRad = f32(0.14)
	self.rotateSpeed = f32(0.5)
	self.sectors = 5
	self.color = Pal.heal
	self.useAmmo = true

	self.timer = 0
	self.curStroke = 0
	self.anyNearby = false

	-- The constructor's body.
	if damage ~= nil then
		self.damage = f32(damage)
		self.reload = f32(reload :: number)
		self.range = f32(range :: number)
	end
end

function EnergyFieldAbility.new(damage: number?, reload: number?, range: number?): EnergyFieldAbility
	local self = setmetatable({}, EnergyFieldAbility)
	EnergyFieldAbility.construct(self, damage, reload, range)
	return self
end

function EnergyFieldAbility.addStats(self: EnergyFieldAbility, t: any)
	local description = if self.displayHeal then ".healdescription" else ".description"
	t:add(Core.bundle:get(self:getBundle() .. description)):wrap():width(Ability.descriptionWidth)
	t:row()

	t:add(Core.bundle:format("bullet.range", { Strings.autoFixed(f32(self.range / Vars.tilesize), 2) }))
	t:row()
	t:add(self:abilityStat("firingrate", { Strings.autoFixed(f32(60 / self.reload), 2) }))
	t:row()
	t:add(self:abilityStat("maxtargets", { self.maxTargets }))
	t:row()
	t:add(Core.bundle:format("bullet.damage", { self.damage }))
	local status = self.status
	if status ~= StatusEffects.none then
		t:row()
		t:add((if status:hasEmoji() then status:emoji() else "") .. "[stat]" .. status.localizedName)
			:with(function(l: any)
				StatValues.withTooltip(l, status)
			end)
	end
	if self.displayHeal then
		t:row()
		t:add(Core.bundle:format("bullet.healpercent", { Strings.autoFixed(self.healPercent, 2) }))
		t:row()
		t:add(self:abilityStat("sametypehealmultiplier", {
			(if self.sameTypeHealMult < 1 then "[negstat]" else "")
				.. Strings.autoFixed(f32(self.sameTypeHealMult * 100), 2),
		}))
	end
end

function EnergyFieldAbility.draw(self: EnergyFieldAbility, unit: any)
	Ability.draw(self, unit)

	Draw.z(self.layer)
	Draw.color(self.color)
	Tmp.v1:trns(f32(unit.rotation - 90), self.x, self.y):add(unit.x, unit.y)
	local rx, ry = Tmp.v1.x, Tmp.v1.y
	local orbRadius = f32(self.effectRadius * f32(1 + Mathf.absin(self.blinkScl, self.blinkSize)))

	Fill.circle(rx, ry, orbRadius)
	Draw.color()
	Fill.circle(rx, ry, f32(orbRadius / 2))

	Lines.stroke(f32(f32(0.7) + Mathf.absin(self.blinkScl, f32(0.7))), self.color)

	for i = 0, self.sectors - 1 do
		local rot = f32(f32(unit.rotation + f32(f32(i * 360) / self.sectors)) - f32(Time.time * self.rotateSpeed))
		Lines.arc(rx, ry, f32(orbRadius + 3), self.sectorRad, rot)
	end

	Lines.stroke(f32(Lines.getStroke() * self.curStroke))

	if self.curStroke > 0 then
		for i = 0, self.sectors - 1 do
			local rot = f32(f32(unit.rotation + f32(f32(i * 360) / self.sectors)) + f32(Time.time * self.rotateSpeed))
			Lines.arc(rx, ry, self.range, self.sectorRad, rot)
		end
	end

	Drawf.light(rx, ry, f32(self.range * 1.5), self.color, f32(self.curStroke * f32(0.8)))

	Draw.reset()
end

function EnergyFieldAbility.update(self: EnergyFieldAbility, unit: any)
	self.curStroke = Mathf.lerpDelta(self.curStroke, if self.anyNearby then 1 else 0, f32(0.09))

	self.timer = f32(self.timer + Time.delta)
	if self.timer >= self.reload then
		Tmp.v1:trns(f32(unit.rotation - 90), self.x, self.y):add(unit.x, unit.y)
		local rx, ry = Tmp.v1.x, Tmp.v1.y
		self.anyNearby = false
		local rules = Vars.state.rules
		local all = EnergyFieldAbility.all

		all:clear()

		if self.hitUnits then
			Needs.Units.nearby(nil, rx, ry, self.range, function(other: any)
				if
					other ~= unit
					and other:checkTarget(self.targetAir, self.targetGround)
					and other:targetable(unit.team)
					and (other.team ~= unit.team or other:damaged())
				then
					all:add(other)
				end
			end)
		end

		if self.hitBuildings and self.targetGround then
			Needs.Units.nearbyBuildings(rx, ry, self.range, function(b: any)
				if
					(b.team ~= Team.derelict or rules.coreCapture)
					and ((b.team ~= unit.team and b.block.targetable) or b:damaged())
					and not b.block.privileged
				then
					all:add(b)
				end
			end)
		end

		all:sortFloatf(function(h: any): number
			return h:dst2(rx, ry)
		end)
		local len = math.min(all.size, self.maxTargets)
		local scaledDamage = f32(f32(self.damage * Rules.unitDamage(rules, unit.team)) * unit.damageMultiplier)

		for i = 0, len - 1 do
			local other = all:get(i)

			-- lightning gets absorbed by plastanium
			local absorber = Needs.Damage.findAbsorber(unit.team, rx, ry, other:getX(), other:getY())
			if absorber ~= nil then
				other = absorber
			end
			local is = other.components

			if other.team == unit.team then
				if other:damaged() then
					self.anyNearby = true
					local healMult = if is.UnitComp and other.type == unit.type then self.sameTypeHealMult else 1
					other:heal(f32(f32(f32(self.healPercent / 100) * other.maxHealth) * healMult))
					self.healEffect:at(other)
					self.damageEffect:at(rx, ry, 0, self.color, other)
					self.hitEffect:at(rx, ry, unit:angleTo(other), self.color)

					if is.BuildingComp then
						Fx.healBlockFull:at(other.x, other.y, 0, self.color, other.block)
					end
				end
			else
				self.anyNearby = true
				if is.BuildingComp then
					other:damageTeam(unit.team, scaledDamage)
				else
					other:damage(scaledDamage)
				end
				if is.StatusComp then
					other:apply(self.status, self.statusDuration)
				end
				self.hitEffect:at(other.x, other.y, unit:angleTo(other), self.color)
				self.damageEffect:at(rx, ry, 0, self.color, other)
				self.hitEffect:at(rx, ry, unit:angleTo(other), self.color)
			end
		end

		if self.anyNearby then
			local pitch = f32(1 + Mathf.range(f32(0.1)))
			if self.shootSound ~= nil then
				self.shootSound:at(unit, pitch, 1)
			end
		end

		self.timer = 0
	end
end

function EnergyFieldAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == EnergyFieldAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return EnergyFieldAbility
