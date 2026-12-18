--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/EnergyFieldAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and the constructors; no units, drawing, sounds or stats.

-- Periodically zaps or heals everything in range with chain lightning.
--
-- The translation: EnergyFieldAbility(damage, reload, range) and the package-private EnergyFieldAbility()
-- are new(damage?, reload?, range?). shootSound (Sounds.shootEnergyField) isn't ported (LICENSES.md): the
-- field stays nil, which the content check skips. status (StatusEffects.electrified) and the Fx effects are
-- the holders' fields, nil until the content build sets them, as BulletType's status is.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Units (M9): update (Units, Damage, the entity groups).
--   - Rendering: draw.
--   - Stats: addStats (Ability's, which errors the same way).
local Ability = require("./Ability")
local Fx = require("../../content/Fx")
local Layer = require("../../graphics/Layer")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local Seq = require("../../arc/struct/Seq")
local StatusEffects = require("../../content/StatusEffects")

local f32 = Num.f32

local EnergyFieldAbility = setmetatable({}, Ability)
EnergyFieldAbility.__index = EnergyFieldAbility

export type EnergyFieldAbility = any

-- Upstream's private static scratch list for update.
EnergyFieldAbility.all = Seq.new()

local function notPorted(what: string): never
	error(`EnergyFieldAbility: not yet ported ({what})`, 3)
end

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

function EnergyFieldAbility.draw(_self: EnergyFieldAbility, _unit: any)
	notPorted("rendering")
end

function EnergyFieldAbility.update(_self: EnergyFieldAbility, _unit: any)
	notPorted("units (M9)")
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
