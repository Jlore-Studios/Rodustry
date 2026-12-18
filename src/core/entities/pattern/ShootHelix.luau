--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/pattern/ShootHelix.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: all of it.

-- A pattern whose bullets weave in a helix, through a Mover on each.
--
-- The translation: ShootHelix(scl, mag), ShootHelix(scl, mag, offset) and ShootHelix() are new(scl?, mag?,
-- offset?). The Mover is a function (entities/Mover), and the bullet it moves is its argument: b.time reads the
-- bullet entity (M9), which nothing calls until bullets exist.
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local ShootPattern = require("./ShootPattern")

local f32 = Num.f32

local ShootHelix = setmetatable({}, ShootPattern)
ShootHelix.__index = ShootHelix

export type ShootHelix = any

function ShootHelix.construct(self: ShootHelix, scl: number?, mag: number?, offset: number?)
	ShootPattern.construct(self)
	self.scl = 2
	self.mag = f32(1.5)
	self.offset = f32(Mathf.PI * 1.25)

	if scl ~= nil and mag ~= nil then
		self.scl = scl
		self.mag = mag
		if offset ~= nil then
			self.offset = offset
		end
	end
end

function ShootHelix.new(scl: number?, mag: number?, offset: number?): ShootHelix
	local self = setmetatable({}, ShootHelix)
	ShootHelix.construct(self, scl, mag, offset)
	return self
end

function ShootHelix.shoot(
	self: ShootHelix,
	_totalShots: number,
	handler: ShootPattern.BulletHandler,
	_barrelIncrementer: (() -> ())?
)
	for i = 0, self.shots - 1 do
		for _, sign in Mathf.signs do
			local scl, mag, offset = self.scl, self.mag, self.offset
			handler(0, 0, 0, f32(self.firstShotDelay + f32(self.shotDelay * i)), function(b: any)
				b:moveRelative(0, Mathf.sin(f32(b.time + offset), scl, f32(mag * sign)))
			end)
		end
	end
end

function ShootHelix.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ShootHelix then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ShootHelix
