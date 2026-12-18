--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/pattern/ShootPattern.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: all of it.

-- Handles different types of bullet patterns for shooting.
--
-- The translation:
--   - BulletHandler is a functional interface, so a handler is a Luau function (x, y, rotation, delayTicks, mover?):
--     handler.shoot(x, y, rotation, delay) is handler(x, y, rotation, delayTicks, nil), the default method's job.
--     (delay is a name the purity scan bans, so it is delayTicks here.) A Mover is a function too (entities/Mover).
--   - shoot(totalShots, handler, barrelIncrementer) and shoot(totalShots, handler) are one method, the incrementer
--     optional: upstream's first delegates to the second for mod compatibility, and every subclass overrides the
--     first, so one method dispatches as Java's do. The incrementer, a Runnable, is a function that takes nothing.
--   - copy() is Java's clone: a shallow copy of the fields under the same class.
local Num = require("../../java/Num")

local f32 = Num.f32

local ShootPattern = {}
ShootPattern.__index = ShootPattern

export type ShootPattern = any

-- A BulletHandler: called with each bullet that results.
--   x, y: offset of bullet, should be transformed by weapon rotation
--   rotation: rotation offset relative to weapon
--   delayTicks: bullet delay in ticks
export type BulletHandler = (x: number, y: number, rotation: number, delayTicks: number, mover: ((any) -> ())?) -> ()

function ShootPattern.construct(self: ShootPattern)
	-- amount of shots per "trigger pull"
	self.shots = 1
	-- delay in ticks before first shot
	self.firstShotDelay = 0
	-- delay in ticks between shots
	self.shotDelay = 0
end

function ShootPattern.new(): ShootPattern
	local self = setmetatable({}, ShootPattern)
	ShootPattern.construct(self)
	return self
end

-- Called on a single "trigger pull". This function should call the handler with any bullets that result.
function ShootPattern.shoot(
	self: ShootPattern,
	_totalShots: number,
	handler: BulletHandler,
	_barrelIncrementer: (() -> ())?
)
	for i = 0, self.shots - 1 do
		handler(0, 0, 0, f32(self.firstShotDelay + f32(self.shotDelay * i)), nil)
	end
end

-- Subclasses should override this to flip its sides.
function ShootPattern.flip(_self: ShootPattern) end

function ShootPattern.copy(self: ShootPattern): ShootPattern
	local out: any = setmetatable({}, getmetatable(self))
	for key, value in self do
		out[key] = value
	end
	return out
end

function ShootPattern.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ShootPattern then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ShootPattern
