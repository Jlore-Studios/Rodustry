--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/pattern/ShootSpread.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: all of it.

-- A pattern that spreads its shots out by an angle apiece.
--
-- The translation: ShootSpread(shots, spread) and ShootSpread() are new(shots?, spread?).
local Num = require("../../java/Num")
local ShootPattern = require("./ShootPattern")

local f32 = Num.f32

local ShootSpread = setmetatable({}, ShootPattern)
ShootSpread.__index = ShootSpread

export type ShootSpread = any

function ShootSpread.construct(self: ShootSpread, shots: number?, spread: number?)
	ShootPattern.construct(self)
	-- spread between bullets, in degrees.
	self.spread = 5

	if shots ~= nil and spread ~= nil then
		self.shots = shots
		self.spread = spread
	end
end

function ShootSpread.new(shots: number?, spread: number?): ShootSpread
	local self = setmetatable({}, ShootSpread)
	ShootSpread.construct(self, shots, spread)
	return self
end

function ShootSpread.circle(points: number): ShootSpread
	return ShootSpread.new(points, f32(360 / points))
end

function ShootSpread.shoot(
	self: ShootSpread,
	_totalShots: number,
	handler: ShootPattern.BulletHandler,
	_barrelIncrementer: (() -> ())?
)
	for i = 0, self.shots - 1 do
		local angleOffset = f32(f32(i * self.spread) - f32(f32((self.shots - 1) * self.spread) / 2))
		handler(0, 0, angleOffset, f32(self.firstShotDelay + f32(self.shotDelay * i)), nil)
	end
end

function ShootSpread.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ShootSpread then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ShootSpread
