--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/RailBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data and calculateRange; no entities.

-- A railgun slug: an instant piercing line.
--
-- Partial (port/status.json), each missing path erroring "not yet ported (entities (M9))": handlePierce, init,
-- hitTile and testCollision, which walk the bullet entity and its target.
local Fx = require("../../content/Fx")
local BulletType = require("./BulletType")

local RailBulletType = setmetatable({}, BulletType)
RailBulletType.__index = RailBulletType

export type RailBulletType = any

local function notPorted(what: string): never
	error(`RailBulletType: not yet ported ({what})`, 3)
end

function RailBulletType.construct(self: RailBulletType)
	BulletType.construct(self, nil, nil)
	self.pierceEffect = Fx.hitBulletSmall
	self.pointEffect = Fx.none
	self.lineEffect = Fx.none
	self.endEffect = Fx.none

	self.length = 100

	self.pointEffectSpace = 20

	-- The instance block.
	self.speed = 0
	self.pierceBuilding = true
	self.pierce = true
	self.reflectable = false
	self.hitEffect = Fx.none
	self.despawnEffect = Fx.none
	self.collides = false
	self.keepVelocity = false
	self.lifetime = 1
	self.delayFrags = true
end

function RailBulletType.new(): RailBulletType
	local self = setmetatable({}, RailBulletType)
	RailBulletType.construct(self)
	return self
end

function RailBulletType.calculateRange(self: RailBulletType): number
	return self.length
end

function RailBulletType.handlePierce(_self: RailBulletType, _b: any, _initialHealth: number, _x: number, _y: number)
	notPorted("entities (M9)")
end

-- init() is BulletType's; init(bullet) needs the entity and errors.
function RailBulletType.init(self: RailBulletType, b: any?)
	if b ~= nil then
		return notPorted("entities (M9)")
	end
	BulletType.init(self)
end

function RailBulletType.testCollision(_self: RailBulletType, _bullet: any, _tile: any): boolean
	return notPorted("entities (M9)")
end

function RailBulletType.hitTile(
	_self: RailBulletType,
	_b: any,
	_build: any,
	_x: number,
	_y: number,
	_initialHealth: number,
	_direct: boolean
)
	notPorted("entities (M9)")
end

function RailBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == RailBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return RailBulletType
