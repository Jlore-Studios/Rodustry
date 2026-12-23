--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/PayloadMassDriver.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, PayloadDriverState, PayloadMassDriverData, icons and setStats; no building or drawing.

-- Throws its payload to a linked driver up to range away: it charges
-- (chargeTime), fires, and the payload flies (transferEffect draws it on
-- the way) into the receiver's arms, grabWidth by grabHeight of them.
--
-- The translation: Point2.class, one config key, is the Point2 module, and
-- Integer.class, the other, is Block.INTEGER (Block's header), as
-- MassDriver's are; the handlers write the building's link as upstream's
-- do. PayloadDriverState is the nested enum (its all, upstream's
-- values()), and PayloadMassDriverData the nested class the transfer
-- effect carries.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: PayloadDriverBuild, upstream's inner class (a
--     RotBlock), comes with the buildings, and with it the aiming,
--     charging and catching.
--   - Rendering: drawPlanRegion and drawPlace. The sounds are nil, as
--     every block's are, and the regions stay nil.
--   - The transfer effect: upstream's field initializer makes an Effect,
--     which registers as effect content. Here transferEffect stays nil in
--     a hand-made driver, as MassDriver's bullet does: a content build's
--     dump carries the effect as its own entry and the reference to it
--     replaces the nil, where making one in construct would register a
--     second, orphan effect in that build (HANDOFF.md, Open problems).
--     Its renderer is in PayloadMassDriver.renderers, where ContentData
--     finds it.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Fx = require("../../../content/Fx")
local Interp = require("../../../arc/math/Interp")
local JavaEnum = require("../../../java/JavaEnum")
local Num = require("../../../java/Num")
local PayloadBlock = require("./PayloadBlock")
local Point2 = require("../../../arc/math/geom/Point2")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

local f32 = Num.f32

local PayloadMassDriver = setmetatable({}, PayloadBlock)
PayloadMassDriver.__index = PayloadMassDriver

export type PayloadMassDriver = any

local PayloadDriverState: { [string]: any } = {
	idle = JavaEnum.value("idle", 0),
	accepting = JavaEnum.value("accepting", 1),
	shooting = JavaEnum.value("shooting", 2),
}
PayloadDriverState.all = table.freeze(JavaEnum.values(PayloadDriverState))
PayloadMassDriver.PayloadDriverState = table.freeze(PayloadDriverState)

local PayloadMassDriverData = {}
PayloadMassDriverData.__index = PayloadMassDriverData
PayloadMassDriver.PayloadMassDriverData = PayloadMassDriverData

export type PayloadMassDriverData = any

function PayloadMassDriverData.new(x: number, y: number, ox: number, oy: number, payload: any): PayloadMassDriverData
	local self = setmetatable({}, PayloadMassDriverData)
	self.x = f32(x)
	self.y = f32(y)
	self.ox = f32(ox)
	self.oy = f32(oy)
	self.payload = payload
	return self
end

local function notPorted(what: string): never
	error(`PayloadMassDriver: not yet ported ({what})`, 3)
end

function PayloadMassDriver.construct(self: PayloadMassDriver, name: string)
	PayloadBlock.construct(self, name)
	self.range = 100
	self.rotateSpeed = 5
	self.length = f32(89 / 8)
	self.knockback = 5
	self.reload = 30
	self.chargeTime = 100
	self.maxPayloadSize = 3
	self.grabWidth = 8
	self.grabHeight = f32(11 / 4)
	self.shootEffect = Fx.shootBig2
	self.smokeEffect = Fx.shootPayloadDriver
	self.receiveEffect = Fx.payloadReceive
	self.shootSound = nil -- Sounds.massdriver (sounds aren't ported)
	self.receiveSound = nil -- Sounds.massdriverReceive (sounds aren't ported)
	self.shootSoundVolume = f32(0.7)
	self.shake = 3

	self.transferEffect = nil -- new Effect(...) (the header)

	self.baseRegion = nil
	self.capRegion = nil
	self.leftRegion = nil
	self.rightRegion = nil
	self.capOutlineRegion = nil
	self.leftOutlineRegion = nil
	self.rightOutlineRegion = nil
	self.arrow = nil

	self.update = true
	self.solid = true
	self.configurable = true
	self.hasPower = true
	self.outlineIcon = true
	self.sync = true
	self.rotate = true
	self.outputsPayload = true
	self.group = BlockGroup.units
	self.regionRotated1 = 1

	--point2 is relative
	self:config(Point2, function(tile: any, point: any)
		tile.link = Point2.pack(point.x + tile:tileX(), point.y + tile:tileY())
	end)
	self:config(Block.INTEGER, function(tile: any, point: any)
		tile.link = point
	end)
end

function PayloadMassDriver.new(name: string): PayloadMassDriver
	local self = setmetatable({}, PayloadMassDriver)
	PayloadMassDriver.construct(self, name)
	return self
end

function PayloadMassDriver.init(self: PayloadMassDriver)
	PayloadBlock.init(self)
	self:updateClipRadius(self.range + 4)
end

function PayloadMassDriver.setStats(self: PayloadMassDriver)
	PayloadBlock.setStats(self)

	self.stats:add(Stat.payloadCapacity, StatValues.squared(self.maxPayloadSize, StatUnit.blocksSquared))
	self.stats:add(Stat.reload, f32(60 / f32(self.chargeTime + self.reload)), StatUnit.perSecond)
	self.stats:add(Stat.shootRange, f32(self.range / Vars.tilesize), StatUnit.blocks)
end

function PayloadMassDriver.icons(self: PayloadMassDriver): { any }
	return { self.baseRegion, self.outRegion, self.region }
end

function PayloadMassDriver.drawPlanRegion(_self: PayloadMassDriver, _plan: any, _list: any)
	notPorted("rendering")
end

function PayloadMassDriver.drawPlace(
	_self: PayloadMassDriver,
	_x: number,
	_y: number,
	_rotation: number,
	_valid: boolean
)
	notPorted("rendering")
end

function PayloadMassDriver.getRegionsToOutline(self: PayloadMassDriver, out: any)
	out:add(self.leftRegion, self.rightRegion, self.capRegion)
end

-- transferEffect's renderer: the payload on its way, from one driver to the other. Each of the two blocks makes its own
-- effect, so it is here twice, by the lambda's class in the dump and then in order.
local function drawTransfer(e: any)
	local data = e.data
	if type(data) ~= "table" or getmetatable(data) ~= PayloadMassDriverData then
		return
	end
	Tmp.v1:set(data.x, data.y):lerp(data.ox, data.oy, Interp.sineIn(e:fin()))
	data.payload:set(Tmp.v1.x, Tmp.v1.y, e.rotation)
	data.payload:draw()
end

PayloadMassDriver.renderers = {
	["mindustry.world.blocks.payloads.PayloadMassDriver"] = { drawTransfer, drawTransfer },
}

-- Whether x is a PayloadMassDriver: its class, or a superclass of its class, is PayloadMassDriver.
function PayloadMassDriver.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PayloadMassDriver then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PayloadMassDriver
