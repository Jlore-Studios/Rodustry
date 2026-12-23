--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/SapBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the inits are one.

-- A sap beam: short, draining, and slow.
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Damage = require("../Damage")
local Draw = require("../../arc/graphics/g2d/Draw")
local Drawf = require("../../graphics/Drawf")
local EntityProcess = require("../EntityProcess")
local Fx = require("../../content/Fx")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local StatusEffects = require("../../content/StatusEffects")
local Tmp = require("../../arc/util/Tmp")
local Vec2 = require("../../arc/math/geom/Vec2")
local BulletType = require("./BulletType")

local f32 = Num.f32
local is = EntityProcess.is

local SapBulletType = setmetatable({}, BulletType)
SapBulletType.__index = SapBulletType

export type SapBulletType = any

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

function SapBulletType.load(self: SapBulletType)
	BulletType.load(self)

	self.laserRegion = Core.atlas:find(self.sprite)
	self.laserEndRegion = Core.atlas:find(self.sprite .. "-end")
end

function SapBulletType.draw(self: SapBulletType, b: any)
	local data = b.data
	-- data instanceof Position
	if type(data) == "table" and data.getX ~= nil then
		Tmp.v1:set(data):lerp(b, b:fin())

		Draw.color(self.color)
		Drawf.laser(self.laserRegion, self.laserEndRegion, b.x, b.y, Tmp.v1.x, Tmp.v1.y, self.width * b:fout())

		Draw.reset()

		Drawf.light(b.x, b.y, Tmp.v1.x, Tmp.v1.y, 15 * b:fout(), self.lightColor, self.lightOpacity)
	end
end

function SapBulletType.drawLight(_self: SapBulletType, _b: any) end

function SapBulletType.calculateRange(self: SapBulletType): number
	return Num.max(self.length, self.maxRange)
end

-- init() is the content init, BulletType's, and init(bullet) the entity init.
function SapBulletType.init(self: SapBulletType, b: any?)
	BulletType.init(self, b)
	if b == nil then
		return
	end

	local len = Mathf.random(self.length, f32(self.length + self.lengthRand))
	local target = Damage.linecast(b, b.x, b.y, b:rotation(), len)
	b.data = target

	if target ~= nil then
		local result = Num.max(Num.min(target.health, self.damage), 0)

		if is(b.owner, "HealthComp") then
			b.owner:heal(f32(result * self.sapStrength))
		end
	end

	if is(target, "HitboxComp") then
		local hit = target :: any
		hit:collision(b, hit.x, hit.y)
		b:collision(hit, hit.x, hit.y)
	elseif is(target, "BuildingComp") then
		local tile = target :: any
		if tile:collide(b) then
			tile:collision(b)
			self:hit(b, tile.x, tile.y)
		end
	else
		b.data = Vec2.new():trns(b:rotation(), len):add(b.x, b.y)
	end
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
