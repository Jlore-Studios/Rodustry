--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/SapBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data and calculateRange; no entities, drawing or loading.

-- A sap beam: short, draining, and slow.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": load (regions: the atlas); draw and
-- drawLight (rendering); init(bullet), which drains off the bullet entity (entities (M9)).
local Color = require("../../arc/graphics/Color")
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local StatusEffects = require("../../content/StatusEffects")
local BulletType = require("./BulletType")

local f32 = Num.f32

local SapBulletType = setmetatable({}, BulletType)
SapBulletType.__index = SapBulletType

export type SapBulletType = any

local function notPorted(what: string): never
	error(`SapBulletType: not yet ported ({what})`, 3)
end

function SapBulletType.construct(self: SapBulletType)
	BulletType.construct(self, nil, nil)
	self.length = 100
	self.lengthRand = 0
	self.sapStrength = f32(0.5)
	self.color = Color.white:cpy()
	self.width = f32(0.4)
	self.sprite = "laser"

	self.laserRegion = nil
	self.laserEndRegion = nil

	-- The instance block.
	self.speed = 0
	self.despawnEffect = Fx.none
	self.pierce = true
	self.collides = false
	self.hitSize = 0
	self.hittable = false
	self.hitEffect = Fx.hitLiquid
	self.status = StatusEffects.sapped
	self.lightColor = Pal.sap
	self.lightOpacity = f32(0.6)
	self.statusDuration = 180
	self.impact = true
end

function SapBulletType.new(): SapBulletType
	local self = setmetatable({}, SapBulletType)
	SapBulletType.construct(self)
	return self
end

function SapBulletType.load(_self: SapBulletType)
	notPorted("rendering")
end

function SapBulletType.draw(_self: SapBulletType, _b: any)
	notPorted("rendering")
end

function SapBulletType.drawLight(_self: SapBulletType, _b: any)
	notPorted("rendering")
end

function SapBulletType.calculateRange(self: SapBulletType): number
	return Num.max(self.length, self.maxRange)
end

-- init() is BulletType's; init(bullet) needs the entity and errors.
function SapBulletType.init(self: SapBulletType, b: any?)
	if b ~= nil then
		return notPorted("entities (M9)")
	end
	BulletType.init(self)
end

function SapBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == SapBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return SapBulletType
