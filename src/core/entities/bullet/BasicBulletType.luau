--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/BasicBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: the constructors are one; a host can have both sprites of a bullet in one (joined).

-- An extended BulletType for most ammo-based bullets shot from turrets and units. Draws 1-2 sprites that can spin
-- or shrink.
--
-- The translation: BasicBulletType(speed, damage, bulletSprite), BasicBulletType(speed, damage) and
-- BasicBulletType() are new(speed?, damage?, sprite?).
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local Interp = require("../../arc/math/Interp")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local BulletType = require("./BulletType")
local Tmp = require("../../arc/util/Tmp")

local f32 = Num.f32

local BasicBulletType = setmetatable({}, BulletType)
BasicBulletType.__index = BasicBulletType

export type BasicBulletType = any

-- For a host that has a bullet's back and its front in one image, in their colors (src/view/Bolts): the region of that, or nil while there is none.
BasicBulletType.joined = nil :: ((kind: any) -> any)?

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

function BasicBulletType.load(self: BasicBulletType)
	BulletType.load(self)

	self.backRegion = Core.atlas:find(if self.backSprite == nil then self.sprite .. "-back" else self.backSprite)
	self.frontRegion = Core.atlas:find(self.sprite)
end

function BasicBulletType.draw(self: BasicBulletType, b: any)
	self:drawSized(b, self.width, self.height)
end

-- The port's own: draw with this class's width and height, which LaserBoltBulletType's fields hide in Java.
function BasicBulletType.drawSized(self: BasicBulletType, b: any, fullWidth: number, fullHeight: number)
	BulletType.draw(self, b)
	local shrink = self.shrinkInterp(b:fout())
	local height = fullHeight * ((1 - self.shrinkY) + self.shrinkY * shrink)
	local width = fullWidth * ((1 - self.shrinkX) + self.shrinkX * shrink)
	local spun = if self.spin ~= 0 then Mathf.randomSeed(b.id, 360) + b.time * self.spin else 0
	local offset = -90 + spun + self.rotationOffset

	local mix = Tmp.c1:set(self.mixColorFrom):lerp(self.mixColorTo, b:fin())

	Draw.mixcol(mix, mix.a)

	local joined = BasicBulletType.joined
	if joined ~= nil and self.backRegion:found() then
		local both = joined(self)
		if both ~= nil then
			Draw.color()
			Draw.rect(both, b.x, b.y, width, height, b:rotation() + offset)
			Draw.reset()
			return
		end
	end

	if self.backRegion:found() then
		Draw.color(self.backColor)
		Draw.rect(self.backRegion, b.x, b.y, width, height, b:rotation() + offset)
	end

	Draw.color(self.frontColor)
	Draw.rect(self.frontRegion, b.x, b.y, width, height, b:rotation() + offset)

	Draw.reset()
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
