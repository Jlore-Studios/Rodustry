--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/FireBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data and the constructors; no entities or drawing.

-- A burning fragment.
--
-- The translation: FireBulletType(speed, damage) and FireBulletType() are new(speed?, damage?).
--
-- Partial (port/status.json), each missing path erroring "not yet ported (entities (M9))": init(bullet), draw and
-- update, which read and move the bullet entity.
local Color = require("../../arc/graphics/Color")
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local BulletType = require("./BulletType")

local f32 = Num.f32

local FireBulletType = setmetatable({}, BulletType)
FireBulletType.__index = FireBulletType

export type FireBulletType = any

local function notPorted(what: string): never
	error(`FireBulletType: not yet ported ({what})`, 3)
end

-- FireBulletType(speed, damage), and FireBulletType().
function FireBulletType.construct(self: FireBulletType, speed: number?, damage: number?)
	BulletType.construct(self, speed, damage)
	self.colorFrom = Pal.lightFlame
	self.colorMid = Pal.darkFlame
	self.colorTo = Color.gray
	self.radius = 3
	self.velMin = f32(0.6)
	self.velMax = f32(2.6)
	self.fireTrailChance = f32(0.04)
	self.trailEffect2 = Fx.ballfire
	self.fireEffectChance = f32(0.1)
	self.fireEffectChance2 = f32(0.1)

	-- The instance block: it runs before the constructor's body, which sets nothing.
	self.pierce = true
	self.collidesTiles = false
	self.collides = false
	self.drag = f32(0.03)
	self.hitEffect = Fx.none
	self.despawnEffect = Fx.none
	self.trailEffect = Fx.fireballsmoke
end

function FireBulletType.new(speed: number?, damage: number?): FireBulletType
	local self = setmetatable({}, FireBulletType)
	FireBulletType.construct(self, speed, damage)
	return self
end

-- init() is BulletType's; init(bullet) needs the entity and errors.
function FireBulletType.init(self: FireBulletType, b: any?)
	if b ~= nil then
		return notPorted("entities (M9)")
	end
	BulletType.init(self)
end

function FireBulletType.draw(_self: FireBulletType, _b: any)
	notPorted("entities (M9)")
end

function FireBulletType.update(_self: FireBulletType, _b: any)
	notPorted("entities (M9)")
end

function FireBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == FireBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return FireBulletType
