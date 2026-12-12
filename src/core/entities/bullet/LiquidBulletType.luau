--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/LiquidBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data and the constructor; no entities, drawing or the world.

-- A flying droplet: applies its liquid on hit.
--
-- The translation: LiquidBulletType(liquid) and LiquidBulletType() (nil) are new(liquid?).
--
-- Partial (port/status.json), each missing path erroring "not yet ported": update, draw, despawned and hit, which
-- boil, puddle, smoke and burn off the bullet entity and the world; willBoil is the liquid's (Attribute), hit's
-- fire calls the world's.
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")
local BulletType = require("./BulletType")

local f32 = Num.f32

local LiquidBulletType = setmetatable({}, BulletType)
LiquidBulletType.__index = LiquidBulletType

export type LiquidBulletType = any

local function notPorted(what: string): never
	error(`LiquidBulletType: not yet ported ({what})`, 3)
end

-- LiquidBulletType(liquid), and LiquidBulletType().
function LiquidBulletType.construct(self: LiquidBulletType, liquid: any?)
	BulletType.construct(self, 3.5, 0)
	self.liquid = nil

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

function LiquidBulletType.update(_self: LiquidBulletType, _b: any)
	notPorted("entities (M9)")
end

function LiquidBulletType.draw(_self: LiquidBulletType, _b: any)
	notPorted("entities (M9)")
end

function LiquidBulletType.despawned(_self: LiquidBulletType, _b: any)
	notPorted("entities (M9)")
end

function LiquidBulletType.hit(_self: LiquidBulletType, _b: any, _x: number, _y: number, _createFrags: boolean?)
	notPorted("entities (M9)")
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
