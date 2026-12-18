--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/pattern/ShootBarrel.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: all of it.

-- A pattern that cycles through a list of barrels, each [x, y, rotation].
--
-- The translation: barrels is a Luau array from 1 holding Java's flat float[] in order, so Java's barrels[i] is
-- barrels[i + 1] here and the indices in shoot stay Java's, from 0. Java's int % and / are Num.imod and Num.idiv.
local Num = require("../../java/Num")
local ShootPattern = require("./ShootPattern")

local f32 = Num.f32

local ShootBarrel = setmetatable({}, ShootPattern)
ShootBarrel.__index = ShootBarrel

export type ShootBarrel = any

function ShootBarrel.construct(self: ShootBarrel)
	ShootPattern.construct(self)
	-- barrels [in x, y, rotation] format.
	self.barrels = { 0, 0, 0 }
	-- offset of barrel to start on
	self.barrelOffset = 0
end

function ShootBarrel.new(): ShootBarrel
	local self = setmetatable({}, ShootBarrel)
	ShootBarrel.construct(self)
	return self
end

function ShootBarrel.flip(self: ShootBarrel)
	local barrels = table.clone(self.barrels)
	self.barrels = barrels
	for i = 0, #barrels - 1, 3 do
		barrels[i + 1] = -barrels[i + 1]
		barrels[i + 3] = -barrels[i + 3]
	end
end

function ShootBarrel.shoot(
	self: ShootBarrel,
	totalShots: number,
	handler: ShootPattern.BulletHandler,
	barrelIncrementer: (() -> ())?
)
	for i = 0, self.shots - 1 do
		local index = Num.imod(i + totalShots + self.barrelOffset, Num.idiv(#self.barrels, 3)) * 3
		handler(
			self.barrels[index + 1],
			self.barrels[index + 2],
			self.barrels[index + 3],
			f32(self.firstShotDelay + f32(self.shotDelay * i)),
			nil
		)
		if barrelIncrementer ~= nil then
			barrelIncrementer()
		end
	end
end

function ShootBarrel.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ShootBarrel then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ShootBarrel
