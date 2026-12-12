--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/ContinuousFlameBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data and the constructors; no drawing or entities.

-- A continuous flame: the meltdown's beam.
--
-- The translation: ContinuousFlameBulletType(damage) and ContinuousFlameBulletType() are new(damage?).
--
-- Partial (port/status.json), each missing path erroring "not yet ported": draw and drawLight (rendering) and
-- currentLength (the bullet entity).
local Color = require("../../arc/graphics/Color")
local Fx = require("../../content/Fx")
local Interp = require("../../arc/math/Interp")
local Layer = require("../../graphics/Layer")
local Num = require("../../java/Num")
local ContinuousBulletType = require("./ContinuousBulletType")

local f32 = Num.f32

local ContinuousFlameBulletType = setmetatable({}, ContinuousBulletType)
ContinuousFlameBulletType.__index = ContinuousFlameBulletType

export type ContinuousFlameBulletType = any

local function notPorted(what: string): never
	error(`ContinuousFlameBulletType: not yet ported ({what})`, 3)
end

-- ContinuousFlameBulletType(damage), and ContinuousFlameBulletType().
function ContinuousFlameBulletType.construct(self: ContinuousFlameBulletType, damage: number?)
	ContinuousBulletType.construct(self)
	self.lightStroke = 40
	self.width = f32(3.7)
	self.oscScl = f32(1.2)
	self.oscMag = f32(0.02)
	self.divisions = 25

	self.drawFlare = true
	self.flareColor = Color.valueOf("e189f5")
	self.flareWidth = 3
	self.flareInnerScl = f32(0.5)
	self.flareLength = 40
	self.flareInnerLenScl = f32(0.5)
	self.flareLayer = f32(Layer.bullet - 0.0001)
	self.flareRotSpeed = f32(1.2)
	self.rotateFlare = false
	self.lengthInterp = Interp.slope

	-- Lengths, widths, ellipse panning, and offsets, all as fractions of the base width and length. Stored as an
	-- 'interleaved' array of values: LWPO1 LWPO2 LWPO3...
	self.lengthWidthPans = {
		f32(1.12),
		f32(1.3),
		f32(0.32),
		1,
		1,
		f32(0.3),
		f32(0.8),
		f32(0.9),
		f32(0.2),
		f32(0.5),
		f32(0.8),
		f32(0.15),
		f32(0.25),
		f32(0.7),
		f32(0.1),
	}

	self.colors = {
		Color.valueOf("eb7abe"):aFloat(f32(0.55)),
		Color.valueOf("e189f5"):aFloat(f32(0.7)),
		Color.valueOf("907ef7"):aFloat(f32(0.8)),
		Color.valueOf("91a4ff"),
		Color.white:cpy(),
	}

	-- The constructor's body.
	if damage ~= nil then
		self.damage = damage
	end

	-- The instance block.
	self.optimalLifeFract = f32(0.5)
	self.length = 120
	self.hitEffect = Fx.hitFlameBeam
	self.hitSize = 4
	self.drawSize = 420
	self.lifetime = 16
	self.hitColor = self.colors[2]:cpy():aFloat(1)
	self.lightColor = self.hitColor
	self.lightOpacity = f32(0.7)
	self.laserAbsorb = false
	self.ammoMultiplier = 1
	self.pierceArmor = true
end

function ContinuousFlameBulletType.new(damage: number?): ContinuousFlameBulletType
	local self = setmetatable({}, ContinuousFlameBulletType)
	ContinuousFlameBulletType.construct(self, damage)
	return self
end

function ContinuousFlameBulletType.draw(_self: ContinuousFlameBulletType, _b: any)
	notPorted("rendering")
end

function ContinuousFlameBulletType.currentLength(_self: ContinuousFlameBulletType, _b: any): number
	return notPorted("entities (M9)")
end

function ContinuousFlameBulletType.drawLight(_self: ContinuousFlameBulletType, _b: any)
	notPorted("rendering")
end

function ContinuousFlameBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ContinuousFlameBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ContinuousFlameBulletType
