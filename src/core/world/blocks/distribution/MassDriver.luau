--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/MassDriver.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, DriverState, DriverBulletData and icons; no building or drawing.

-- Shoots its items in a bolt to a linked driver up to range away: the two align,
-- the shooter fires a full minDistribute, and the receiver takes them on landing.
--
-- The translation: Point2.class, one config key, is the Point2 module, and
-- Integer.class, the other, is Block.INTEGER (Block's header), as ItemBridge's
-- are; the handlers write the building's link as upstream's do. DriverState is the
-- nested enum (its all, upstream's values()), and DriverBulletData the nested
-- Poolable the bolt carries: made whole here, its items sized to the content as
-- upstream's field initializer sizes them.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: MassDriverBuild, upstream's inner class (a RotBlock), comes
--     with the buildings, and with it the aiming, firing and receiving.
--   - Rendering: load (the bolt's too) and drawPlace. The base region stays nil,
--     and icons hands the regions back unset, as DirectionBridge's does.
--     The sounds are nil, as every block's are.
--   - The bolt: upstream's field initializer makes a MassDriverBolt, which registers
--     as bullet content. Here bullet stays nil in a hand-made driver, as a turret's
--     drawer does: a content build's dump carries the bolt as its own bullet entry
--     and the reference to it replaces the nil, where making one in construct would
--     register a second, orphan bolt in that build (HANDOFF.md, Open problems).
local Block = require("../../Block")
local Env = require("../../meta/Env")
local Fx = require("../../../content/Fx")
local JavaEnum = require("../../../java/JavaEnum")
local Num = require("../../../java/Num")
local Point2 = require("../../../arc/math/geom/Point2")
local Pool = require("../../../arc/util/pooling/Pool")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Vars = require("../../../Vars")

local f32 = Num.f32

local MassDriver = setmetatable({}, Block)
MassDriver.__index = MassDriver

export type MassDriver = any

local DriverState: { [string]: any } = {
	idle = JavaEnum.value("idle", 0), --nothing is shooting at this mass driver and it does not have any target
	accepting = JavaEnum.value("accepting", 1), --currently getting shot at, unload items
	shooting = JavaEnum.value("shooting", 2),
}
DriverState.all = table.freeze(JavaEnum.values(DriverState))
MassDriver.DriverState = table.freeze(DriverState)

local DriverBulletData = {}
DriverBulletData.__index = DriverBulletData
DriverBulletData[Pool.Poolable] = true
MassDriver.DriverBulletData = DriverBulletData

export type DriverBulletData = any

function DriverBulletData.new(): DriverBulletData
	local self = setmetatable({}, DriverBulletData)
	self.from = nil
	self.to = nil
	local items = table.create(Vars.content:items().size, 0)
	self.items = items
	return self
end

function DriverBulletData.reset(self: DriverBulletData)
	self.from = nil
	self.to = nil
end

local function notPorted(what: string): never
	error(`MassDriver: not yet ported ({what})`, 3)
end

function MassDriver.construct(self: MassDriver, name: string)
	Block.construct(self, name)
	self.range = 0
	self.rotateSpeed = f32(5)
	self.translation = f32(7)
	self.minDistribute = 10
	self.knockback = f32(4)
	self.reload = f32(100)
	self.bullet = nil -- new MassDriverBolt() (the header says why it waits)
	self.bulletSpeed = f32(5.5)
	self.bulletLifetime = f32(200)
	self.shootEffect = Fx.shootBig2
	self.smokeEffect = Fx.shootBigSmoke2
	self.receiveEffect = Fx.mineBig
	self.shootSound = nil -- Sounds.massdriver (sounds aren't ported)
	self.receiveSound = nil -- Sounds.massdriverReceive (sounds aren't ported)
	self.shootSoundVolume = f32(0.5)
	self.shake = f32(3)
	self.baseRegion = nil

	self.update = true
	self.solid = true
	self.configurable = true
	self.hasItems = true
	self.hasPower = true
	self.outlineIcon = true
	self.sync = true
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))

	--point2 is relative
	self:config(Point2, function(tile: any, point: any)
		tile.link = Point2.pack(point.x + tile:tileX(), point.y + tile:tileY())
	end)
	self:config(Block.INTEGER, function(tile: any, point: any)
		tile.link = point
	end)
end

function MassDriver.new(name: string): MassDriver
	local self = setmetatable({}, MassDriver)
	MassDriver.construct(self, name)
	return self
end

function MassDriver.load(_self: MassDriver)
	notPorted("rendering")
end

function MassDriver.setStats(self: MassDriver)
	Block.setStats(self)

	self.stats:add(Stat.shootRange, f32(self.range / Vars.tilesize), StatUnit.blocks)
	-- The value is a StatValue (a function); displaying it needs the UI tables, as every StatValue's does.
	self.stats:add(Stat.reload, function(_table: any)
		notPorted("UI")
	end)
	self.stats:add(Stat.receiveRate, 60, StatUnit.itemsSecond)
end

function MassDriver.icons(self: MassDriver): { any }
	return { self.baseRegion, self.region }
end

function MassDriver.drawPlace(_self: MassDriver, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

-- Whether x is a MassDriver: its class, or a superclass of its class, is MassDriver.
function MassDriver.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == MassDriver then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return MassDriver
