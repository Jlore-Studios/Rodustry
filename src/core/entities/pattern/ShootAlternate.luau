--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/pattern/ShootAlternate.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: all of it.

-- A pattern that cycles through barrels spread out in world units.
--
-- The translation: ShootAlternate(spread) and ShootAlternate() are new(spread?). Java's int % is Num.imod, and
-- Mathf.sign(boolean) is Mathf.signBool.
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local ShootPattern = require("./ShootPattern")

local f32 = Num.f32

local ShootAlternate = setmetatable({}, ShootPattern)
ShootAlternate.__index = ShootAlternate

export type ShootAlternate = any

function ShootAlternate.construct(self: ShootAlternate, spread: number?)
	ShootPattern.construct(self)
	-- number of barrels used for shooting.
	self.barrels = 2
	-- spread between barrels, in world units - not degrees.
	self.spread = 5
	-- offset of barrel to start on
	self.barrelOffset = 0
	-- If true, the shoot order is flipped.
	self.mirror = false

	if spread ~= nil then
		self.spread = spread
	end
end

function ShootAlternate.new(spread: number?): ShootAlternate
	local self = setmetatable({}, ShootAlternate)
	ShootAlternate.construct(self, spread)
	return self
end

function ShootAlternate.flip(self: ShootAlternate)
	self.mirror = not self.mirror
end

function ShootAlternate.shoot(
	self: ShootAlternate,
	totalShots: number,
	handler: ShootPattern.BulletHandler,
	barrelIncrementer: (() -> ())?
)
	for i = 0, self.shots - 1 do
		local index = f32(Num.imod(totalShots + i + self.barrelOffset, self.barrels) - f32(f32(self.barrels - 1) / 2))
		handler(
			f32(f32(index * self.spread) * -Mathf.signBool(self.mirror)),
			0,
			0,
			f32(self.firstShotDelay + f32(self.shotDelay * i)),
			nil
		)
		if barrelIncrementer ~= nil then
			barrelIncrementer()
		end
	end
end

function ShootAlternate.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ShootAlternate then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ShootAlternate
