--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/SpaceLiquidBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data and the constructor; no drawing.

-- A drifting space droplet. This should probably be an effect?
--
-- Partial (port/status.json): draw, which circles the bullet entity's liquid, errors "not yet ported (rendering)".
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")
local BulletType = require("./BulletType")

local f32 = Num.f32

local SpaceLiquidBulletType = setmetatable({}, BulletType)
SpaceLiquidBulletType.__index = SpaceLiquidBulletType

export type SpaceLiquidBulletType = any

local function notPorted(what: string): never
	error(`SpaceLiquidBulletType: not yet ported ({what})`, 3)
end

function SpaceLiquidBulletType.construct(self: SpaceLiquidBulletType)
	BulletType.construct(self, 3.5, 0)
	self.orbSize = 5.5

	-- The instance block.
	self.collides = false
	self.lifetime = 90
	self.despawnEffect = Fx.none
	self.hitEffect = Fx.none
	self.smokeEffect = Fx.none
	self.shootEffect = Fx.none
	self.drag = f32(0.002)
	self.hittable = false
end

function SpaceLiquidBulletType.new(): SpaceLiquidBulletType
	local self = setmetatable({}, SpaceLiquidBulletType)
	SpaceLiquidBulletType.construct(self)
	return self
end

function SpaceLiquidBulletType.draw(_self: SpaceLiquidBulletType, _b: any)
	notPorted("rendering")
end

function SpaceLiquidBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == SpaceLiquidBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return SpaceLiquidBulletType
