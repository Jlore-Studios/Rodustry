--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/InterceptorBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: the constructors; no entities.

-- This class can only be used with PointDefenseBulletWeapon. Attempting to spawn it in outside of that weapon will
-- lead to standard behavior.
--
-- The translation: the three constructors are new(speed?, damage?, sprite?).
--
-- Partial (port/status.json): update, which steers the bullet entity into its target, errors "not yet ported
-- (entities (M9))".
local BasicBulletType = require("./BasicBulletType")

local InterceptorBulletType = setmetatable({}, BasicBulletType)
InterceptorBulletType.__index = InterceptorBulletType

export type InterceptorBulletType = any

local function notPorted(what: string): never
	error(`InterceptorBulletType: not yet ported ({what})`, 3)
end

-- InterceptorBulletType(speed, damage), InterceptorBulletType(), and
-- InterceptorBulletType(speed, damage, bulletSprite).
function InterceptorBulletType.construct(self: InterceptorBulletType, speed: number?, damage: number?, sprite: string?)
	BasicBulletType.construct(self, speed, damage, sprite)
end

function InterceptorBulletType.new(speed: number?, damage: number?, sprite: string?): InterceptorBulletType
	local self = setmetatable({}, InterceptorBulletType)
	InterceptorBulletType.construct(self, speed, damage, sprite)
	return self
end

function InterceptorBulletType.update(_self: InterceptorBulletType, _b: any)
	notPorted("entities (M9)")
end

function InterceptorBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == InterceptorBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return InterceptorBulletType
