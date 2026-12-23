--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/PointDefenseTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, setStats and icons; no building.

-- A fast-turning turret that shoots incoming enemy bullets down with a small beam
-- instead of aiming at units: each hit shaves bulletDamage off its target bullet.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: PointDefenseBuild, upstream's inner class, comes with the buildings,
--     and with it the bullet hunting.
--   - Rendering: baseRegion stays nil, as every region does, and icons
--     hands it back with the block's region as upstream's does (Radar's pattern). The
--     shoot sound is nil, as every block's is.
local Color = require("../../../../arc/graphics/Color")
local Fx = require("../../../../content/Fx")
local Num = require("../../../../java/Num")
local ReloadTurret = require("./ReloadTurret")
local Sounds = require("../../../../gen/Sounds")
local Stat = require("../../../meta/Stat")
local StatUnit = require("../../../meta/StatUnit")

local f32 = Num.f32

local PointDefenseTurret = setmetatable({}, ReloadTurret)
PointDefenseTurret.__index = PointDefenseTurret

export type PointDefenseTurret = any

function PointDefenseTurret.construct(self: PointDefenseTurret, name: string)
	ReloadTurret.construct(self, name)
	self.timerTarget = self.timers
	self.timers += 1
	self.retargetTime = 5

	self.baseRegion = nil

	self.color = Color.white
	self.beamEffect = Fx.pointBeam
	self.hitEffect = Fx.pointHit
	self.shootEffect = Fx.sparkShoot

	self.shootSound = Sounds.shootSegment

	self.shootCone = 5
	self.bulletDamage = 10
	self.shootLength = 3

	self.rotateSpeed = 20
	self.reload = 30

	self.coolantMultiplier = 2
end

function PointDefenseTurret.new(name: string): PointDefenseTurret
	local self = setmetatable({}, PointDefenseTurret)
	PointDefenseTurret.construct(self, name)
	return self
end

function PointDefenseTurret.icons(self: PointDefenseTurret): { any }
	return { self.baseRegion, self.region }
end

function PointDefenseTurret.setStats(self: PointDefenseTurret)
	ReloadTurret.setStats(self)

	self.stats:add(Stat.reload, f32(60 / self.reload), StatUnit.perSecond)
	self.stats:add(Stat.damage, self.bulletDamage, StatUnit.none)
end

-- Whether x is a PointDefenseTurret: its class, or a superclass of its class, is
-- PointDefenseTurret.
function PointDefenseTurret.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PointDefenseTurret then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PointDefenseTurret
