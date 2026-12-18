--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/pattern/ShootSine.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: all of it.

-- A pattern that offsets each shot's angle along a sine of its index.
--
-- The translation: ShootSine(scl, mag) and ShootSine() are new(scl?, mag?).
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local ShootPattern = require("./ShootPattern")

local f32 = Num.f32

local ShootSine = setmetatable({}, ShootPattern)
ShootSine.__index = ShootSine

export type ShootSine = any

function ShootSine.construct(self: ShootSine, scl: number?, mag: number?)
	ShootPattern.construct(self)
	-- scaling applied to bullet index
	self.scl = 4
	-- magnitude of sine curve for position displacement
	self.mag = 20

	if scl ~= nil and mag ~= nil then
		self.scl = scl
		self.mag = mag
	end
end

function ShootSine.new(scl: number?, mag: number?): ShootSine
	local self = setmetatable({}, ShootSine)
	ShootSine.construct(self, scl, mag)
	return self
end

function ShootSine.shoot(
	self: ShootSine,
	totalShots: number,
	handler: ShootPattern.BulletHandler,
	_barrelIncrementer: (() -> ())?
)
	for i = 0, self.shots - 1 do
		local angleOffset = Mathf.sin(i + totalShots, self.scl, self.mag)
		handler(0, 0, angleOffset, f32(self.firstShotDelay + f32(self.shotDelay * i)), nil)
	end
end

function ShootSine.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ShootSine then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ShootSine
