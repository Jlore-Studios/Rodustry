--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/BasicBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data and the constructors; no drawing or regions.

-- An extended BulletType for most ammo-based bullets shot from turrets and units. Draws 1-2 sprites that can spin
-- or shrink.
--
-- The translation: BasicBulletType(speed, damage, bulletSprite), BasicBulletType(speed, damage) and
-- BasicBulletType() are new(speed?, damage?, sprite?).
--
-- Partial (port/status.json), each missing path erroring "not yet ported": drawing (load, draw: the atlas, regions).
local Color = require("../../arc/graphics/Color")
local Interp = require("../../arc/math/Interp")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local BulletType = require("./BulletType")

local f32 = Num.f32

local BasicBulletType = setmetatable({}, BulletType)
BasicBulletType.__index = BasicBulletType

export type BasicBulletType = any

local function notPorted(what: string): never
	error(`BasicBulletType: not yet ported ({what})`, 3)
end

-- BasicBulletType(speed, damage, bulletSprite), BasicBulletType(speed, damage) and BasicBulletType(), for mods.
function BasicBulletType.construct(self: BasicBulletType, speed: number?, damage: number?, sprite: string?)
	BulletType.construct(self, speed, damage)
	self.backColor = Pal.bulletYellowBack
	self.frontColor = Pal.bulletYellow
	self.mixColorFrom = Color.new(1, 1, 1, 0)
	self.mixColorTo = Color.new(1, 1, 1, 0)
	self.width = 5
	self.height = 7
	self.shrinkX = 0
	self.shrinkY = f32(0.5)
	self.shrinkInterp = Interp.linear
	self.spin = 0
	self.rotationOffset = 0
	self.sprite = "bullet"
	self.backSprite = nil

	self.backRegion = nil
	self.frontRegion = nil

	-- The constructor's body.
	if sprite ~= nil then
		self.sprite = sprite
	end
end

function BasicBulletType.new(speed: number?, damage: number?, sprite: string?): BasicBulletType
	-- BasicBulletType(speed, damage, "bullet") and BasicBulletType().
	local wantSpeed = if speed ~= nil then speed else 1
	local wantDamage = if damage ~= nil then damage else 1
	local self = setmetatable({}, BasicBulletType)
	BasicBulletType.construct(self, wantSpeed, wantDamage, sprite)
	return self
end

function BasicBulletType.load(_self: BasicBulletType)
	notPorted("rendering")
end

function BasicBulletType.draw(_self: BasicBulletType, _b: any)
	notPorted("rendering")
end

function BasicBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == BasicBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return BasicBulletType
