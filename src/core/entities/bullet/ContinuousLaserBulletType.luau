--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/ContinuousLaserBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data and the constructors; no drawing or entities.

-- A continuous laser: the lancer's beam.
--
-- The translation: ContinuousLaserBulletType(damage) and ContinuousLaserBulletType() are new(damage?).
--
-- Partial (port/status.json), each missing path erroring "not yet ported": draw and drawLight (rendering) and
-- currentLength (the bullet entity).
local Color = require("../../arc/graphics/Color")
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")
local ContinuousBulletType = require("./ContinuousBulletType")

local f32 = Num.f32

local ContinuousLaserBulletType = setmetatable({}, ContinuousBulletType)
ContinuousLaserBulletType.__index = ContinuousLaserBulletType

export type ContinuousLaserBulletType = any

local function notPorted(what: string): never
	error(`ContinuousLaserBulletType: not yet ported ({what})`, 3)
end

-- ContinuousLaserBulletType(damage), and ContinuousLaserBulletType().
function ContinuousLaserBulletType.construct(self: ContinuousLaserBulletType, damage: number?)
	ContinuousBulletType.construct(self)
	self.fadeTime = 16
	self.lightStroke = 40
	self.divisions = 13
	self.colors = { Color.valueOf("ec745855"), Color.valueOf("ec7458aa"), Color.valueOf("ff9c5a"), Color.white }
	self.strokeFrom = 2
	self.strokeTo = f32(0.5)
	self.pointyScaling = f32(0.75)
	self.backLength = 7
	self.frontLength = 35
	self.width = 9
	self.oscScl = f32(0.8)
	self.oscMag = f32(1.5)

	-- The constructor's body.
	if damage ~= nil then
		self.damage = damage
	end

	-- The instance block.
	self.shake = 1
	self.largeHit = true
	self.hitEffect = Fx.hitBeam
	self.hitSize = 4
	self.drawSize = 420
	self.lifetime = 16
	self.hitColor = self.colors[3]
	self.incendAmount = 1
	self.incendSpread = 5
	self.incendChance = f32(0.4)
	self.lightColor = Color.orange
	self.lightOpacity = f32(0.7)
end

function ContinuousLaserBulletType.new(damage: number?): ContinuousLaserBulletType
	local self = setmetatable({}, ContinuousLaserBulletType)
	ContinuousLaserBulletType.construct(self, damage)
	return self
end

function ContinuousLaserBulletType.draw(_self: ContinuousLaserBulletType, _b: any)
	notPorted("rendering")
end

function ContinuousLaserBulletType.drawLight(_self: ContinuousLaserBulletType, _b: any)
	notPorted("rendering")
end

function ContinuousLaserBulletType.currentLength(_self: ContinuousLaserBulletType, _b: any): number
	return notPorted("entities (M9)")
end

function ContinuousLaserBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ContinuousLaserBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ContinuousLaserBulletType
