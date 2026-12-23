--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/LiquidBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one.

-- A flying droplet: applies its liquid on hit.
--
-- The translation: LiquidBulletType(liquid) and LiquidBulletType() (nil) are new(liquid?).
--
local Color = require("../../arc/graphics/Color")
local Draw = require("../../arc/graphics/g2d/Draw")
local Fill = require("../../arc/graphics/g2d/Fill")
local Fires = require("../Fires")
local Fx = require("../../content/Fx")
local Geometry = require("../../arc/math/geom/Geometry")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Puddles = require("../Puddles")
local Tmp = require("../../arc/util/Tmp")
local Vars = require("../../Vars")
local BulletType = require("./BulletType")

local f32 = Num.f32

local LiquidBulletType = setmetatable({}, BulletType)
LiquidBulletType.__index = LiquidBulletType

export type LiquidBulletType = any

-- LiquidBulletType(liquid), and LiquidBulletType().
function LiquidBulletType.construct(self: LiquidBulletType, liquid: any?)
	BulletType.construct(self, 3.5, 0)
	self.liquid = nil
	self.puddleSize = 6
	self.orbSize = 3
	self.boilTime = 5

	if liquid ~= nil then
		self.liquid = liquid
		self.status = liquid.effect
		self.hitColor = liquid.color
		self.lightColor = liquid.lightColor
		self.lightOpacity = liquid.lightColor.a
	end

	self.ammoMultiplier = 1
	self.lifetime = 34
	self.statusDuration = 120
	self.despawnEffect = Fx.none
	self.hitEffect = Fx.hitLiquid
	self.smokeEffect = Fx.none
	self.shootEffect = Fx.none
	self.drag = f32(0.001)
	self.knockback = f32(0.55)
	self.displayAmmoMultiplier = false
end

function LiquidBulletType.new(liquid: any?): LiquidBulletType
	local self = setmetatable({}, LiquidBulletType)
	LiquidBulletType.construct(self, liquid)
	return self
end

function LiquidBulletType.update(self: LiquidBulletType, b: any)
	BulletType.update(self, b)

	if self.liquid:willBoil() and b.time >= Mathf.randomSeed(b.id, self.boilTime) then
		Fx.vaporSmall:at(b.x, b.y, self.liquid.gasColor)
		b:remove()
		return
	end

	if self.liquid:canExtinguish() then
		local tile = Vars.world:tileWorld(b.x, b.y)
		if tile ~= nil and Fires.has(tile.x, tile.y) then
			Fires.extinguish(tile, 100)
			b:remove()
			self:hit(b)
		end
	end
end

function LiquidBulletType.draw(self: LiquidBulletType, b: any)
	BulletType.draw(self, b)
	local liquid = self.liquid
	if liquid:willBoil() then
		Draw.color(
			liquid.color,
			Tmp.c3:set(liquid.gasColor):aFloat(f32(0.4)),
			b.time / Mathf.randomSeed(b.id, self.boilTime)
		)
		Fill.circle(b.x, b.y, self.orbSize * (b:fin() * 1.1 + 1))
	else
		Draw.color(liquid.color, Color.white, b:fout() / 100)
		Fill.circle(b.x, b.y, self.orbSize)
	end

	Draw.reset()
end

function LiquidBulletType.despawned(self: LiquidBulletType, b: any)
	BulletType.despawned(self, b)

	--don't create liquids when the projectile despawns
	if not self.liquid:willBoil() then
		self.hitEffect:at(b.x, b.y, b:rotation(), self.liquid.color)
	end
end

function LiquidBulletType.hit(self: LiquidBulletType, b: any, x: number?, y: number?, _createFrags: boolean?)
	local hitx: number, hity: number = if x == nil then b.x else x, if y == nil then b.y else y
	local liquid, world = self.liquid, Vars.world

	self.hitEffect:at(hitx, hity, liquid.color)
	Puddles.deposit(world:tileWorld(hitx, hity), liquid, self.puddleSize)

	if liquid.temperature <= 0.5 and liquid.flammability < f32(0.3) then
		local intensity = f32(f32(400 * f32(liquid.heatCapacity / f32(0.4))) * f32(self.puddleSize / 6))
		Fires.extinguish(world:tileWorld(hitx, hity), intensity)
		for _, p in Geometry.d4Field do
			local tile = world:tileWorld(f32(hitx + p.x * Vars.tilesize), f32(hity + p.y * Vars.tilesize))
			Fires.extinguish(tile, intensity)
		end
	end
end

function LiquidBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LiquidBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LiquidBulletType
