--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/pattern/ShootSummon.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: all of it.

-- A pattern that summons its bullets at random points in a circle.
--
-- The translation: ShootSummon(x, y, radius, spread) and ShootSummon() are new(x?, y?, radius?, spread?).
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local ShootPattern = require("./ShootPattern")
local Tmp = require("../../arc/util/Tmp")

local f32 = Num.f32

local ShootSummon = setmetatable({}, ShootPattern)
ShootSummon.__index = ShootSummon

export type ShootSummon = any

function ShootSummon.construct(self: ShootSummon, x: number?, y: number?, radius: number?, spread: number?)
	ShootPattern.construct(self)
	self.x = 0
	self.y = 0
	self.radius = 0
	self.spread = 0

	if x ~= nil and y ~= nil and radius ~= nil and spread ~= nil then
		self.x = x
		self.y = y
		self.radius = radius
		self.spread = spread
	end
end

function ShootSummon.new(x: number?, y: number?, radius: number?, spread: number?): ShootSummon
	local self = setmetatable({}, ShootSummon)
	ShootSummon.construct(self, x, y, radius, spread)
	return self
end

function ShootSummon.shoot(
	self: ShootSummon,
	_totalShots: number,
	handler: ShootPattern.BulletHandler,
	_barrelIncrementer: (() -> ())?
)
	for i = 0, self.shots - 1 do
		Tmp.v1:trns(Mathf.random(360), Mathf.random(self.radius))

		handler(
			f32(self.x + Tmp.v1.x),
			f32(self.y + Tmp.v1.y),
			Mathf.range(self.spread),
			f32(self.firstShotDelay + f32(self.shotDelay * i)),
			nil
		)
	end
end

function ShootSummon.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ShootSummon then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ShootSummon
