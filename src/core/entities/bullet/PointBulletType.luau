--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/PointBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data; no entities.

-- An instant hitscan point: it travels its full range the tick it spawns.
--
-- Partial (port/status.json): init(bullet), which walks the bullet entity to its target, errors "not yet ported
-- (entities (M9))". Its statics (cdist, result) live for that method and wait with it.
local BulletType = require("./BulletType")

local PointBulletType = setmetatable({}, BulletType)
PointBulletType.__index = PointBulletType

export type PointBulletType = any

local function notPorted(what: string): never
	error(`PointBulletType: not yet ported ({what})`, 3)
end

function PointBulletType.construct(self: PointBulletType)
	BulletType.construct(self, nil, nil)
	self.trailSpacing = 10

	self.scaleLife = true
	self.lifetime = 100
	self.collides = false
	self.reflectable = false
	self.keepVelocity = false
end

function PointBulletType.new(): PointBulletType
	local self = setmetatable({}, PointBulletType)
	PointBulletType.construct(self)
	return self
end

-- init() is BulletType's; init(bullet) needs the entity and errors.
function PointBulletType.init(self: PointBulletType, b: any?)
	if b ~= nil then
		return notPorted("entities (M9)")
	end
	BulletType.init(self)
end

function PointBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PointBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PointBulletType
