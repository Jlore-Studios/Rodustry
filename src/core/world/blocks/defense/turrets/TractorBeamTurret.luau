--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/TractorBeamTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init, setStats and icons; no building.

-- A turret that holds one enemy unit in a beam and pulls it closer, optionally wearing
-- it down and applying a status while it hangs there. init widens the block's clip size
-- to cover the beam's reach.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: TractorBeamBuild, upstream's inner class, comes with the buildings,
--     and with it the pulling.
--   - Stats: setStats' status line formats its text through the bundle, so it errors
--     there. Rendering: baseRegion and the laser regions stay nil, as every
--     region does, and icons hands the base back with the block's region as upstream's
--     does (Radar's pattern). The shoot sound is nil, as every block's is, and status
--     starts as StatusEffects.none off the holder the content build fills.
local BaseTurret = require("./BaseTurret")
local Color = require("../../../../arc/graphics/Color")
local Env = require("../../../meta/Env")
local Num = require("../../../../java/Num")
local Sounds = require("../../../../gen/Sounds")
local Stat = require("../../../meta/Stat")
local StatUnit = require("../../../meta/StatUnit")
local StatValues = require("../../../meta/StatValues")
local StatusEffects = require("../../../../content/StatusEffects")
local Vars = require("../../../../Vars")

local f32 = Num.f32

local TractorBeamTurret = setmetatable({}, BaseTurret)
TractorBeamTurret.__index = TractorBeamTurret

export type TractorBeamTurret = any

function TractorBeamTurret.construct(self: TractorBeamTurret, name: string)
	BaseTurret.construct(self, name)
	self.timerTarget = self.timers
	self.timers += 1
	self.retargetTime = 5

	self.shootCone = 6
	self.shootLength = 5
	self.laserWidth = f32(0.6)
	self.force = f32(0.3)
	self.scaledForce = 0
	self.damage = 0
	self.targetAir = true
	self.targetGround = false
	self.laserColor = Color.white
	self.status = StatusEffects.none
	self.statusDuration = 300
	self.statusChance = 1

	self.shootSound = Sounds.beamParallax
	self.shootSoundVolume = f32(0.9)

	self.baseRegion = nil
	self.laser = nil
	self.laserStart = nil
	self.laserEnd = nil

	self.rotateSpeed = 10
	self.coolantMultiplier = 1
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
end

function TractorBeamTurret.new(name: string): TractorBeamTurret
	local self = setmetatable({}, TractorBeamTurret)
	TractorBeamTurret.construct(self, name)
	return self
end

function TractorBeamTurret.icons(self: TractorBeamTurret): { any }
	return { self.baseRegion, self.region }
end

function TractorBeamTurret.setStats(self: TractorBeamTurret)
	BaseTurret.setStats(self)

	self.stats:add(Stat.targetsAir, self.targetAir)
	self.stats:add(Stat.targetsGround, self.targetGround)
	if self.damage > 0 then
		self.stats:add(Stat.damage, f32(self.damage * 60), StatUnit.perSecond)
	end
	if self.status ~= StatusEffects.none and self.statusChance > 0 then
		self.stats:add(Stat.status, StatValues.statusText(self.status, self.statusDuration, self.statusChance))
	end
end

function TractorBeamTurret.init(self: TractorBeamTurret)
	BaseTurret.init(self)

	self:updateClipRadius(f32(self.range + Vars.tilesize))
end

-- Whether x is a TractorBeamTurret: its class, or a superclass of its class, is
-- TractorBeamTurret.
function TractorBeamTurret.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == TractorBeamTurret then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return TractorBeamTurret
