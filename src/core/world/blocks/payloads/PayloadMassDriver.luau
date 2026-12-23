--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/PayloadMassDriver.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but drawPlace's line from the selected driver; updateTile's firing is its own method.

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
-- Not yet ported, each path erroring so (port/status.json):
--   - drawPlace's line from the selected driver: Vars.control (ui's lane). The sounds are nil, as every block's are.
--   - The transfer effect: upstream's field initializer makes an Effect,
--     which registers as effect content. Here transferEffect stays nil in
--     a hand-made driver, as MassDriver's bullet does: a content build's
--     dump carries the effect as its own entry and the reference to it
--     replaces the nil, where making one in construct would register a
--     second, orphan effect in that build (HANDOFF.md, Open problems).
--     Its renderer is in PayloadMassDriver.renderers, where ContentData
--     finds it.
local Angles = require("../../../arc/math/Angles")
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building = require("../../../entities/Building")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Effect = require("../../../entities/Effect")
local Fx = require("../../../content/Fx")
local Interp = require("../../../arc/math/Interp")
local JavaEnum = require("../../../java/JavaEnum")
local LAccess = require("../../../logic/LAccess")
local Layer = require("../../../graphics/Layer")
local Lines = require("../../../arc/graphics/g2d/Lines")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local PayloadBlock = require("./PayloadBlock")
local Point2 = require("../../../arc/math/geom/Point2")
local Queue = require("../../../arc/struct/Queue")
local RotBlock = require("../RotBlock")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local Time = require("../../../arc/util/Time")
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

function PayloadMassDriver.drawPlanRegion(self: PayloadMassDriver, plan: any, _list: any)
	Draw.rect(self.baseRegion, plan:drawx(), plan:drawy())
	Draw.rect(self.topRegion, plan:drawx(), plan:drawy())
	Draw.rect(self.outRegion, plan:drawx(), plan:drawy(), plan.rotation * 90)
	Draw.rect(self.region, plan:drawx(), plan:drawy())
end

function PayloadMassDriver.drawPlace(self: PayloadMassDriver, x: number, y: number, rotation: number, valid: boolean)
	PayloadBlock.drawPlace(self, x, y, rotation, valid)

	local tilesize = Vars.tilesize
	Drawf.dashCircle(x * tilesize, y * tilesize, self.range, Pal.accent)

	--check if a mass driver is selected while placing this driver
	if (Vars :: any).control == nil then
		notPorted("Control")
	end
	local config = (Vars :: any).control.input.config
	if not config:isShown() then
		return
	end
	local selected = config:getSelected()
	if selected == nil or selected.block ~= self or not selected:within(x * tilesize, y * tilesize, self.range) then
		return
	end

	--if so, draw a dotted line towards it while it is in range
	local sin = Mathf.absin(Time.time, 6, 1)
	Tmp.v1
		:set(x * tilesize + self.offset, y * tilesize + self.offset)
		:sub(selected.x, selected.y)
		:limit((self.size / 2 + 1) * tilesize + sin + 0.5)
	local x2, y2 = x * tilesize - Tmp.v1.x, y * tilesize - Tmp.v1.y
	local x1, y1 = selected.x + Tmp.v1.x, selected.y + Tmp.v1.y
	local segs = Num.toInt(f32(selected:dst(x * tilesize, y * tilesize) / tilesize))

	Lines.stroke(4, Pal.gray)
	Lines.dashLine(x1, y1, x2, y2, segs)
	Lines.stroke(2, Pal.placing)
	Lines.dashLine(x1, y1, x2, y2, segs)
	Draw.reset()
end

function PayloadMassDriver.getRegionsToOutline(self: PayloadMassDriver, out: any)
	out:add(self.leftRegion, self.rightRegion, self.capRegion)
end

-- PayloadDriverBuild (a RotBlock). link is the packed position it shoots at, or -1. Its reload is reloadCounter, from 1
-- after a shot down to 0. waitingShooters are the drivers that want to shoot at this one, the first of them being
-- served.
local PayloadBlockBuild = PayloadBlock.PayloadBlockBuild
local PayloadDriverBuild = setmetatable({}, PayloadBlockBuild)
PayloadDriverBuild.__index = PayloadDriverBuild
PayloadDriverBuild[RotBlock] = true
PayloadMassDriver.PayloadDriverBuild = PayloadDriverBuild
PayloadMassDriver.buildClass = PayloadDriverBuild

export type PayloadDriverBuild = any

local idle, accepting, shooting = PayloadDriverState.idle, PayloadDriverState.accepting, PayloadDriverState.shooting

function PayloadDriverBuild.construct(self: PayloadDriverBuild, block: any)
	PayloadBlockBuild.construct(self, block)
	self.link = -1
	self.turretRotation = 90
	self.reloadCounter = 0
	self.charge = 0
	self.targetSize = f32(block.grabWidth * 2)
	self.curSize = self.targetSize
	self.payLength = 0
	self.effectDelayTimer = -1
	self.lastOther = nil
	self.loaded = false
	self.charging = false
	self.state = idle
	self.waitingShooters = Queue.new()
	self.recPayload = nil
end

function PayloadDriverBuild.currentShooter(self: PayloadDriverBuild): any?
	return if self.waitingShooters:isEmpty() then nil else self.waitingShooters:first()
end

function PayloadDriverBuild.acceptUnitPayload(self: PayloadDriverBuild, unit: any): boolean
	return unit ~= nil and unit.hitSize <= f32(self.block.maxPayloadSize * Vars.tilesize)
end

function PayloadDriverBuild.buildRotation(self: PayloadDriverBuild): number
	return self.rotation
end

function PayloadDriverBuild.updateTile(self: PayloadDriverBuild)
	PayloadBlockBuild.updateTile(self)
	local block = self.block
	local length = block.length
	local link = Vars.world:build(self.link)
	local hasLink = self:linkValid()

	--discharge when charging isn't happening
	if not self.charging then
		self.charge = f32(self.charge - f32(Time.delta * 10))
		if self.charge < 0 then
			self.charge = 0
		end
	end

	self.curSize = Mathf.lerpDelta(self.curSize, self.targetSize, f32(0.05))
	self.targetSize = f32(block.grabWidth * 2)

	if self.payload ~= nil then
		self.targetSize = self.payload:size()
	end

	local pos = self.effectDelayTimer > 0
	self.effectDelayTimer = f32(self.effectDelayTimer - Time.delta)
	if self.effectDelayTimer <= 0 and pos and self.lastOther ~= nil then
		local other = self.lastOther
		local cx = Angles.trnsx(other.turretRotation, length)
		local cy = Angles.trnsy(other.turretRotation, length)
		block.receiveEffect:at(f32(self.x - f32(cx / 2)), f32(self.y - f32(cy / 2)), self.turretRotation)
		self.reloadCounter = 1
		Effect.shake(block.shake, block.shake, self)
		-- receiveSound.at(...): sounds aren't ported, but its pitch is drawn from the game's random numbers.
		Mathf.range(f32(0.2))
	end

	self.charging = false

	if hasLink then
		self.link = link:pos()
	end

	--reload regardless of state
	self.reloadCounter = f32(self.reloadCounter - f32(self:edelta() / block.reload))
	if self.reloadCounter < 0 then
		self.reloadCounter = 0
	end

	local current = self:currentShooter()

	--cleanup waiting shooters that are not valid
	if
		current ~= nil
		and not (
			Building.instanceOf(current, PayloadDriverBuild)
			and current:isValid()
			and current.efficiency > 0
			and current.block == block
			and current.link == self:pos()
			and self:within(current, block.range)
		)
	then
		self.waitingShooters:removeFirst()
	end

	--switch states
	if self.state == idle then
		--start accepting when idle and there's space
		if not self.waitingShooters:isEmpty() and self.payload == nil then
			self.state = accepting
		elseif hasLink then --switch to shooting if there's a valid link.
			self.state = shooting
		end
	end

	--dump when idle or accepting
	if (self.state == idle or self.state == accepting) and self.payload ~= nil then
		if self.loaded then
			self.payLength = f32(self.payLength - f32(block.payloadSpeed * self:delta()))
			if self.payLength <= 0 then
				self.loaded = false
				self.payVector:setZero()
				self.payRotation = Angles.moveToward(
					self.payRotation,
					f32(self.turretRotation + 180),
					f32(block.payloadRotateSpeed * self:delta())
				)
			end
		elseif self.effectDelayTimer <= 0 then
			self:moveOutPayload()
		end
	end

	--skip when there's no power
	if self.efficiency <= 0 then
		return
	end

	if self.state == accepting then
		--if there's nothing shooting at this or items are full, bail out
		local shooter = self:currentShooter()
		if shooter == nil or self.payload ~= nil then
			self.state = idle
			return
		end

		if shooter:getPayload() ~= nil then
			self.targetSize = if self.recPayload == nil then shooter:getPayload():size() else self.recPayload:size()
		end

		--align to shooter rotation
		self.turretRotation =
			Angles.moveToward(self.turretRotation, self:angleTo(shooter), f32(block.rotateSpeed * self.efficiency))
	elseif self.state == shooting then
		--if there's nothing to shoot at OR someone wants to shoot at this thing, bail
		if not hasLink or (not self.waitingShooters:isEmpty() and self.payload == nil) then
			self.state = idle
			return
		end

		local targetRotation = self:angleTo(link)
		local movedOut = false

		self.payRotation =
			Angles.moveToward(self.payRotation, self.turretRotation, f32(block.payloadRotateSpeed * self:delta()))
		if self.loaded then
			local loadLength = f32(length - f32(self.reloadCounter * block.knockback))
			self.payLength = f32(self.payLength + f32(block.payloadSpeed * self:delta()))
			if self.payLength >= loadLength then
				self.payLength = loadLength
				movedOut = true
			end
		elseif self:moveInPayload() then
			self.payLength = 0
			self.loaded = true
		end

		--make sure payload firing can happen
		if movedOut and self.payload ~= nil and link:getPayload() == nil then
			local other = link

			if not other.waitingShooters:contains(self) then
				other.waitingShooters:addLast(self)
			end

			if self.reloadCounter <= 0 then
				--align to target location
				self.turretRotation =
					Angles.moveToward(self.turretRotation, targetRotation, f32(block.rotateSpeed * self.efficiency))

				--fire when it's the first in the queue and angles are ready.
				if
					other:currentShooter() == self
					and other.state == accepting
					and other.reloadCounter <= 0
					and Angles.within(self.turretRotation, targetRotation, 1)
					and Angles.within(other.turretRotation, f32(targetRotation + 180), 1)
				then
					self.charge = f32(self.charge + self:edelta())
					self.charging = true

					if self.charge >= block.chargeTime then
						self:fire(other)
					end
				end
			end
		end
	end
end

-- The end of updateTile's shooting branch, apart so that its nesting stays readable: throws the payload to other.
function PayloadDriverBuild.fire(self: PayloadDriverBuild, other: any)
	local block = self.block
	local length = block.length
	local cx = Angles.trnsx(self.turretRotation, length)
	local cy = Angles.trnsy(self.turretRotation, length)
	local fromX, fromY = f32(self.x + cx), f32(self.y + cy)

	--effects
	block.shootEffect:at(fromX, fromY, self.turretRotation)
	block.smokeEffect:at(self.x, self.y, self.turretRotation)

	Effect.shake(block.shake, block.shake, self)
	-- shootSound.at(...): sounds aren't ported, but its pitch is drawn from the game's random numbers.
	Mathf.random(f32(0.9), f32(1.1))
	block.transferEffect:at(
		fromX,
		fromY,
		self.turretRotation,
		PayloadMassDriverData.new(fromX, fromY, f32(other.x - cx), f32(other.y - cy), self.payload)
	)
	local pay = self.payload
	other.recPayload = self.payload
	other.effectDelayTimer = block.transferEffect.lifetime

	--transfer payload
	other:handlePayload(self, pay)
	other.lastOther = self
	other.payVector:set(-cx, -cy)
	other.payRotation = self.turretRotation
	other.payLength = length
	other.loaded = true
	other:updatePayload()
	other.recPayload = nil

	if other.waitingShooters.size ~= 0 and other.waitingShooters:first() == self then
		other.waitingShooters:removeFirst()
	end
	other.state = idle

	--reset state after shooting immediately
	self.payload = nil
	self.payLength = 0
	self.loaded = false
	self.state = idle
	self.reloadCounter = 1
end

function PayloadDriverBuild.sense(self: PayloadDriverBuild, sensor: any): number
	if sensor == LAccess.progress then
		return Mathf.clamp(f32(1 - f32(self.reloadCounter / self.block.reload)))
	end
	return PayloadBlockBuild.sense(self, sensor)
end

function PayloadDriverBuild.updatePayload(self: PayloadDriverBuild, unitHolder: any?, buildingHolder: any?)
	if unitHolder == nil and buildingHolder == nil and self.payload ~= nil and self.loaded then
		self.payload:set(
			f32(self.x + Angles.trnsx(self.turretRotation, self.payLength)),
			f32(self.y + Angles.trnsy(self.turretRotation, self.payLength)),
			self.payRotation
		)
	else
		PayloadBlockBuild.updatePayload(self, unitHolder, buildingHolder)
	end
end

function PayloadDriverBuild.draw(self: PayloadDriverBuild)
	local block = self.block
	local size, turretRotation = block.size, self.turretRotation
	local tx = self.x + Angles.trnsx(turretRotation + 180, self.reloadCounter * block.knockback)
	local ty = self.y + Angles.trnsy(turretRotation + 180, self.reloadCounter * block.knockback)
	local r = turretRotation - 90

	Draw.rect(block.baseRegion, self.x, self.y)

	--draw input
	for i = 0, 3 do
		if self:blends(i) and i ~= self.rotation then
			Draw.rect(block.inRegion, self.x, self.y, i * 90 - 180)
		end
	end

	Draw.rect(block.outRegion, self.x, self.y, self:rotdeg())

	if self.payload ~= nil then
		self:updatePayload()

		if self.effectDelayTimer <= 0 then
			Draw.z(if self.loaded then Layer.blockOver + 0.2 else Layer.blockOver)
			self.payload:draw()
		end
	end

	Draw.z(Layer.blockOver + 0.1)
	Draw.rect(block.topRegion, self.x, self.y)

	Draw.z(Layer.turret)
	Drawf.shadow(block.region, tx - size / 2, ty - size / 2, r)

	Tmp.v1:trns(turretRotation, 0, -(self.curSize / 2 - block.grabWidth))
	Tmp.v2:trns(turretRotation, -math.max(self.curSize / 2 - block.grabHeight - block.length, 0), 0)
	local rx, ry = tx + Tmp.v1.x + Tmp.v2.x, ty + Tmp.v1.y + Tmp.v2.y
	local lx, ly = tx - Tmp.v1.x + Tmp.v2.x, ty - Tmp.v1.y + Tmp.v2.y

	Draw.rect(block.capOutlineRegion, tx, ty, r)
	Draw.rect(block.leftOutlineRegion, lx, ly, r)
	Draw.rect(block.rightOutlineRegion, rx, ry, r)

	Draw.rect(block.leftRegion, lx, ly, r)
	Draw.rect(block.rightRegion, rx, ry, r)
	Draw.rect(block.capRegion, tx, ty, r)

	Draw.z(Layer.effect)

	if self.charge > 0 and self:linkValid() then
		local link = Vars.world:build(self.link)

		local fin = Interp.pow2Out(f32(self.charge / block.chargeTime))
		local fout = 1 - fin
		local len, w = block.length * 1.8, self.curSize / 2 + 7 * fout
		local right = Tmp.v1:trns(turretRotation, len, w)
		local left = Tmp.v2:trns(turretRotation, len, -w)

		Lines.stroke(fin * 1.2, Pal.accent)
		Lines.line(self.x + left.x, self.y + left.y, link.x - right.x, link.y - right.y)
		Lines.line(self.x + right.x, self.y + right.y, link.x - left.x, link.y - left.y)

		for i = 0, 3 do
			Tmp.v3:set(self.x, self.y):lerp(link.x, link.y, 0.5 + (i - 2) * 0.1)
			Draw.scl(fin * 1.1)
			Draw.rect(block.arrow, Tmp.v3.x, Tmp.v3.y, turretRotation)
			Draw.scl()
		end

		Draw.reset()
	end
end

function PayloadDriverBuild.drawConfigure(self: PayloadDriverBuild)
	local tilesize, size = Vars.tilesize, self.block.size
	local sin = Mathf.absin(Time.time, 6, 1)
	local rad = (self.tile:block().size / 2 + 1) * tilesize + sin - 2

	Draw.color(Pal.accent)
	Lines.stroke(1)
	Drawf.circles(self.x, self.y, rad, Pal.accent)

	for _, shooter in self.waitingShooters do
		Drawf.circles(shooter.x, shooter.y, rad, Pal.place)
		Drawf.arrow(shooter.x, shooter.y, self.x, self.y, size * tilesize + sin, 4 + sin, Pal.place)
	end

	if self:linkValid() then
		local target = Vars.world:build(self.link)
		Drawf.circles(target.x, target.y, (target.block.size / 2 + 1) * tilesize + sin - 2, Pal.place)
		Drawf.arrow(self.x, self.y, target.x, target.y, size * tilesize + sin, 4 + sin)
	end

	Drawf.dashCircle(self.x, self.y, self.block.range, Pal.accent)
end

function PayloadDriverBuild.onConfigureBuildTapped(self: PayloadDriverBuild, other: any): boolean
	if self == other then
		if self.link == -1 then
			self:deselect()
		end
		self:configure(-1)
		return false
	end

	if self.link == other:pos() then
		self:configure(-1)
		return false
	elseif
		PayloadMassDriver.instanceOf(other.block)
		and other:dst(self.tile) <= self.block.range
		and other.team == self.team
	then
		self:configure(other:pos())
		return false
	end

	return true
end

function PayloadDriverBuild.acceptPayload(self: PayloadDriverBuild, source: any, payload: any): boolean
	return PayloadBlockBuild.acceptPayload(self, source, payload)
		and payload:size() <= f32(self.block.maxPayloadSize * Vars.tilesize)
end

function PayloadDriverBuild.linkValid(self: PayloadDriverBuild): boolean
	if self.link == -1 then
		return false
	end
	local other = Vars.world:build(self.link)
	return Building.instanceOf(other, PayloadDriverBuild)
		and other.block == self.block
		and other.team == self.team
		and self:within(other, self.block.range)
end

function PayloadDriverBuild.config(self: PayloadDriverBuild): any?
	if self.tile == nil then
		return nil
	end
	return Point2.unpack(self.link):sub(self.tile.x, self.tile.y)
end

function PayloadDriverBuild.version(_self: PayloadDriverBuild): number
	return 1
end

function PayloadDriverBuild.write(self: PayloadDriverBuild, write: any)
	PayloadBlockBuild.write(self, write)
	write:i(self.link)
	write:f(self.turretRotation)
	write:b(self.state.ordinal)

	write:f(self.reloadCounter)
	write:f(self.charge)
	write:bool(self.loaded)
	write:bool(self.charging)
end

function PayloadDriverBuild.read(self: PayloadDriverBuild, read: any, revision: number)
	PayloadBlockBuild.read(self, read, revision)
	self.link = read:i()
	self.turretRotation = read:f()
	self.state = PayloadDriverState.all[read:b() + 1]

	if revision >= 1 then
		self.reloadCounter = read:f()
		self.charge = read:f()
		self.loaded = read:bool()
		self.charging = read:bool()
	end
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
